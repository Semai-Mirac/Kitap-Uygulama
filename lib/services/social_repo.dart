import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/book.dart';
import '../models/review.dart';
import '../models/social.dart';
import 'auth_service.dart';
import 'exceptions.dart';

class SocialRepo {
  const SocialRepo._();

  static String? _cachedUid;
  static String? _cachedInviteCode;

  static String? get currentUid =>
      Auth.isFirebaseReady ? FirebaseAuth.instance.currentUser?.uid : null;

  static String cachedInviteCodeFor(String? uid) {
    if (uid == null || uid.isEmpty) return '';
    return (_cachedUid == uid && _cachedInviteCode != null)
        ? _cachedInviteCode!
        : '';
  }

  static void clearInviteCodeCache() {
    _cachedUid = null;
    _cachedInviteCode = null;
  }

  static Future<String> syncUserProfile([User? authUser]) async {
    final user = authUser ??
        (Auth.isFirebaseReady ? FirebaseAuth.instance.currentUser : null);
    if (user == null) {
      throw const SocialException('Oturum açık değil.');
    }

    final db = FirebaseFirestore.instance;
    final userRef = db.collection('users').doc(user.uid);
    final userSnap = await userRef.get();
    final existingCode = InviteCode.normalize(
      userSnap.data()?['inviteCode']?.toString() ?? '',
    );
    final legacyCode = InviteCode.legacyForUid(user.uid);

    String? chosenCode;
    if (InviteCode.isValid(existingCode) && existingCode != legacyCode) {
      final existingCodeSnap =
          await db.collection('inviteCodes').doc(existingCode).get();
      if (!existingCodeSnap.exists ||
          existingCodeSnap.data()?['uid'] == user.uid) {
        chosenCode = existingCode;
      }
    }

    if (chosenCode == null) {
      for (var attempt = 0; attempt < 6; attempt++) {
        final candidate = InviteCode.generateRandom();
        if (candidate == legacyCode) continue;
        final candSnap =
            await db.collection('inviteCodes').doc(candidate).get();
        if (!candSnap.exists || candSnap.data()?['uid'] == user.uid) {
          chosenCode = candidate;
          break;
        }
      }
    }

    if (chosenCode == null) {
      throw const SocialException(
        'Davet kodu oluşturulamadı. Lütfen tekrar deneyin.',
      );
    }

    final safeName = truncateText(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final safePhoto = truncateText(
      Book.normalizeCoverUrl(user.photoURL),
      600,
    );

    final codesToRetire = <String>{
      if (existingCode.isNotEmpty && existingCode != chosenCode) existingCode,
      if (legacyCode != chosenCode) legacyCode,
    };

    final batch = db.batch();

    for (final oldCode in codesToRetire) {
      final oldRef = db.collection('inviteCodes').doc(oldCode);
      final oldSnap = await oldRef.get();
      if (oldSnap.exists && oldSnap.data()?['uid'] == user.uid) {
        batch.delete(oldRef);
      }
    }

    batch.set(
      userRef,
      {
        'name': safeName,
        'photo': safePhoto,
        'inviteCode': chosenCode,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    batch.set(
      db.collection('inviteCodes').doc(chosenCode),
      {
        'uid': user.uid,
        'name': safeName,
        'photo': safePhoto,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
    _cachedUid = user.uid;
    _cachedInviteCode = chosenCode;
    return chosenCode;
  }

  static Future<void> sendFriendRequestByCode(String rawCode) async {
    if (!Auth.isFirebaseReady) {
      throw const SocialException('Oturum açık değil.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const SocialException('Oturum açık değil.');
    }

    final code = InviteCode.normalize(rawCode);
    if (!InviteCode.isValid(code)) {
      throw const SocialException('Lütfen geçerli bir davet kodu girin.');
    }

    final db = FirebaseFirestore.instance;
    final codeDoc = await db.collection('inviteCodes').doc(code).get();
    if (!codeDoc.exists || codeDoc.data() == null) {
      throw const SocialException('Bu davet koduna sahip bir okur bulunamadı.');
    }

    final targetData = codeDoc.data()!;
    final targetUid = (targetData['uid']?.toString() ?? '').trim();
    if (targetUid.isEmpty) {
      throw const SocialException('Davet kodu geçersiz.');
    }
    if (targetUid == user.uid) {
      throw const SocialException('Kendi davet kodunuzu ekleyemezsiniz.');
    }

    final myBlockDoc = await db
        .collection('users')
        .doc(user.uid)
        .collection('blocked')
        .doc(targetUid)
        .get();
    if (myBlockDoc.exists) {
      throw const SocialException(
        'Engellediğiniz bir okura istek gönderemezsiniz. Önce engeli kaldırın.',
      );
    }

    final existingFriend = await db
        .collection('users')
        .doc(user.uid)
        .collection('friends')
        .doc(targetUid)
        .get();
    if (existingFriend.exists) {
      throw const SocialException('Bu okur zaten arkadaş listenizde.');
    }

    final requestId = '${user.uid}_$targetUid';
    final existingReq =
        await db.collection('friendRequests').doc(requestId).get();
    if (existingReq.exists && existingReq.data()?['status'] == 'pending') {
      throw const SocialException('Bu okura zaten bekleyen bir isteğiniz var.');
    }

    final myName = truncateText(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final myPhoto = truncateText(
      Book.normalizeCoverUrl(user.photoURL),
      600,
    );
    final toName = truncateText(
      (targetData['name']?.toString() ?? 'Okur').trim(),
      100,
    );
    final toPhoto = truncateText(
      Book.normalizeCoverUrl(targetData['photo']?.toString()),
      600,
    );

    await db.collection('friendRequests').doc(requestId).set({
      'fromUid': user.uid,
      'toUid': targetUid,
      'fromName': myName,
      'fromPhoto': myPhoto,
      'toName': toName.isEmpty ? 'Okur' : toName,
      'toPhoto': toPhoto,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> acceptFriendRequest(FriendRequest request) async {
    if (!Auth.isFirebaseReady) {
      throw const SocialException('Oturum açık değil.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != request.toUid) {
      throw const SocialException('Bu isteği kabul etme yetkiniz yok.');
    }

    final myName = truncateText(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final myPhoto = truncateText(
      Book.normalizeCoverUrl(user.photoURL),
      600,
    );

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    final reqRef = db.collection('friendRequests').doc(request.id);
    batch.update(reqRef, {
      'status': 'accepted',
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final myFriendRef = db
        .collection('users')
        .doc(user.uid)
        .collection('friends')
        .doc(request.fromUid);
    batch.set(myFriendRef, {
      'uid': request.fromUid,
      'name': truncateText(request.fromName, 100),
      'photo': truncateText(Book.normalizeCoverUrl(request.fromPhoto), 600),
      'createdAt': FieldValue.serverTimestamp(),
    });

    final senderFriendRef = db
        .collection('users')
        .doc(request.fromUid)
        .collection('friends')
        .doc(user.uid);
    batch.set(senderFriendRef, {
      'uid': user.uid,
      'name': myName,
      'photo': myPhoto,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  static Future<void> rejectFriendRequest(FriendRequest request) async {
    if (!Auth.isFirebaseReady) {
      throw const SocialException('Oturum açık değil.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != request.toUid) {
      throw const SocialException('Bu isteği reddetme yetkiniz yok.');
    }

    await FirebaseFirestore.instance
        .collection('friendRequests')
        .doc(request.id)
        .update({
      'status': 'rejected',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> removeFriend(String friendUid) async {
    final uid = currentUid;
    final target = friendUid.trim();
    if (uid == null || target.isEmpty) return;

    final db = FirebaseFirestore.instance;
    final batch = db.batch();
    batch.delete(
      db.collection('users').doc(uid).collection('friends').doc(target),
    );
    batch.delete(
      db.collection('users').doc(target).collection('friends').doc(uid),
    );
    batch.delete(db.collection('friendRequests').doc('${uid}_$target'));
    batch.delete(db.collection('friendRequests').doc('${target}_$uid'));
    await batch.commit();
  }

  static Stream<List<FriendProfile>> watchFriends() {
    final uid = currentUid;
    if (uid == null) {
      return Stream<List<FriendProfile>>.value(const <FriendProfile>[]);
    }
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('friends')
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(FriendProfile.fromDoc).toList();
      list.sort((a, b) => Book.compareTrText(a.name, b.name));
      return list;
    });
  }

  static Stream<List<FriendRequest>> watchIncomingRequests() {
    final uid = currentUid;
    if (uid == null) {
      return Stream<List<FriendRequest>>.value(const <FriendRequest>[]);
    }
    return FirebaseFirestore.instance
        .collection('friendRequests')
        .where('toUid', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(FriendRequest.fromDoc).toList());
  }

  static Stream<List<FriendRequest>> watchOutgoingRequests() {
    final uid = currentUid;
    if (uid == null) {
      return Stream<List<FriendRequest>>.value(const <FriendRequest>[]);
    }
    return FirebaseFirestore.instance
        .collection('friendRequests')
        .where('fromUid', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(FriendRequest.fromDoc).toList());
  }

  static Stream<List<Review>> watchPublicReviews({int limit = 40}) {
    if (currentUid == null) {
      return Stream<List<Review>>.value(const <Review>[]);
    }
    return FirebaseFirestore.instance
        .collection('reviews')
        .where('visibility', isEqualTo: 'public')
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(Review.fromDoc).toList());
  }

  static Future<List<Review>> fetchFriendsReviews(
    List<String> friendUids,
  ) async {
    if (currentUid == null || friendUids.isEmpty) {
      return const <Review>[];
    }

    final db = FirebaseFirestore.instance;
    final uniqueIds = friendUids
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();

    final results = <Review>[];
    for (var i = 0; i < uniqueIds.length; i += 10) {
      final end = (i + 10 < uniqueIds.length) ? i + 10 : uniqueIds.length;
      final chunk = uniqueIds.sublist(i, end);

      final snap = await db
          .collection('reviews')
          .where('ownerId', whereIn: chunk)
          .where('visibility', whereIn: const ['friends', 'public'])
          .orderBy('updatedAt', descending: true)
          .limit(30)
          .get();

      results.addAll(snap.docs.map(Review.fromDoc));
    }

    results.sort((a, b) {
      final aTime = a.updatedAt;
      final bTime = b.updatedAt;
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return bTime.compareTo(aTime);
    });

    return results;
  }

  static Future<void> reportReview({
    required Review review,
    required String reason,
    String note = '',
  }) async {
    final uid = currentUid;
    if (uid == null) {
      throw const SocialException('Şikâyet göndermek için oturum açmalısınız.');
    }
    if (review.ownerId == uid) {
      throw const SocialException('Kendi incelemenizi şikâyet edemezsiniz.');
    }

    const allowedReasons = {'spam', 'spoiler', 'offensive', 'other'};
    final safeReason = allowedReasons.contains(reason) ? reason : 'other';
    final safeNote = truncateText(note.trim(), 500);

    await FirebaseFirestore.instance.collection('reports').add({
      'reporterId': uid,
      'targetOwnerId': review.ownerId,
      'reviewId': review.id,
      'bookId': review.bookId,
      'reason': safeReason,
      if (safeNote.isNotEmpty) 'note': safeNote,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> blockUser({
    required String targetUid,
    String targetName = '',
  }) async {
    final uid = currentUid;
    final blocked = targetUid.trim();
    if (uid == null || blocked.isEmpty || blocked == uid) return;

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    batch.set(
      db.collection('users').doc(uid).collection('blocked').doc(blocked),
      {
        'blockedUid': blocked,
        'name': truncateText(
          targetName.trim().isEmpty ? 'Kullanıcı' : targetName.trim(),
          100,
        ),
        'createdAt': FieldValue.serverTimestamp(),
      },
    );

    batch.delete(
      db.collection('users').doc(uid).collection('friends').doc(blocked),
    );
    batch.delete(
      db.collection('users').doc(blocked).collection('friends').doc(uid),
    );
    batch.delete(db.collection('friendRequests').doc('${uid}_$blocked'));
    batch.delete(db.collection('friendRequests').doc('${blocked}_$uid'));

    await batch.commit();
  }

  static Future<void> unblockUser(String targetUid) async {
    final uid = currentUid;
    final blocked = targetUid.trim();
    if (uid == null || blocked.isEmpty) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('blocked')
        .doc(blocked)
        .delete();
  }

  static Stream<List<BlockedUser>> watchBlockedUsers() {
    final uid = currentUid;
    if (uid == null) {
      return Stream<List<BlockedUser>>.value(const <BlockedUser>[]);
    }
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('blocked')
        .snapshots()
        .map((snap) => snap.docs.map(BlockedUser.fromDoc).toList());
  }

  static Stream<Set<String>> watchBlockedIds() {
    return watchBlockedUsers().map(
      (users) => users.map((u) => u.uid).toSet(),
    );
  }
}
