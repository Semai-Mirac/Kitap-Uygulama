import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'models/book.dart';
import 'models/quote.dart';
import 'models/review.dart';
import 'models/social.dart';

class BooksApiException implements Exception {
  final String message;
  final int? statusCode;

  const BooksApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class SocialException implements Exception {
  final String message;
  const SocialException(this.message);

  @override
  String toString() => message;
}

String _truncate(String input, int maxLen) {
  if (input.length <= maxLen) return input;
  return input.substring(0, maxLen);
}

class Auth {
  const Auth._();

  static final GoogleSignIn _googleSignIn = GoogleSignIn();

  static Future<void> signIn() async {
    final account = await _googleSignIn.signIn();
    if (account == null) return;

    final tokens = await account.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: tokens.accessToken,
      idToken: tokens.idToken,
    );

    final userCredential =
        await FirebaseAuth.instance.signInWithCredential(credential);
    final user = userCredential.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'null-user',
        message: 'Kullanıcı oturumu açılamadı.',
      );
    }

    await SocialRepo.syncUserProfile(user);
  }

  static Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // GoogleSignIn hata verse bile FirebaseAuth oturumu finally bloğunda kapatılır.
    } finally {
      await FirebaseAuth.instance.signOut();
    }
  }
}

class BooksApi {
  const BooksApi._();

  static const String _apiKey = String.fromEnvironment('GOOGLE_BOOKS_KEY');
  static const Duration _timeout = Duration(seconds: 12);
  static const int defaultPageSize = 20;

  static Future<List<Book>> search(
    String q, {
    int startIndex = 0,
    int maxResults = defaultPageSize,
  }) async {
    final query = q.trim();
    if (query.isEmpty) return const <Book>[];

    final safeStart = startIndex < 0 ? 0 : startIndex;
    final safeMax = maxResults.clamp(1, 40);

    final params = <String, String>{
      'q': query,
      'startIndex': '$safeStart',
      'maxResults': '$safeMax',
      'printType': 'books',
      if (_apiKey.isNotEmpty) 'key': _apiKey,
    };

    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', params);

    final http.Response response;
    try {
      response = await http.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const BooksApiException(
        'Kitap araması zaman aşımına uğradı. Lütfen bağlantınızı kontrol edip tekrar deneyin.',
      );
    } catch (_) {
      throw const BooksApiException(
        'Kitap servisine bağlanılamadı. İnternet bağlantınızı kontrol edin.',
      );
    }

    if (response.statusCode != 200) {
      if (response.statusCode == 429) {
        throw const BooksApiException(
          'Arama kotası aşıldı (HTTP 429). Lütfen biraz sonra tekrar deneyin.',
          statusCode: 429,
        );
      }
      throw BooksApiException(
        'Kitap servisi yanıt vermedi (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) return const <Book>[];

    final rawItems = decoded['items'];
    if (rawItems is! List) return const <Book>[];

    final books = <Book>[];
    for (final item in rawItems) {
      if (item is Map) {
        books.add(Book.fromVolume(Map<String, dynamic>.from(item)));
      }
    }
    return books;
  }
}

class Repo {
  const Repo._();

  static CollectionReference<Map<String, dynamic>>? get _col {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('books');
  }

  static CollectionReference<Map<String, dynamic>>? _quotesCol(String bookId) {
    final col = _col;
    final id = bookId.trim();
    if (col == null || id.isEmpty) return null;
    return col.doc(id).collection('quotes');
  }

  /// Tüm kütüphaneyi izler (yıllık okuma özeti kartı için).
  static Stream<List<Book>> watchAll() {
    final col = _col;
    if (col == null) {
      return Stream<List<Book>>.value(const <Book>[]);
    }
    return col.snapshots().map(
      (snapshot) => snapshot.docs.map(Book.fromDoc).toList(),
    );
  }

  static Stream<List<Book>> watch(String status) {
    final col = _col;
    if (col == null) {
      return Stream<List<Book>>.value(const <Book>[]);
    }

    return col
        .where('status', isEqualTo: status)
        .snapshots()
        .map((snapshot) {
      final books = snapshot.docs.map(Book.fromDoc).toList();
      books.sort((a, b) {
        final aTime = a.updatedAt;
        final bTime = b.updatedAt;
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });
      return books;
    });
  }

  /// Arama sonuçlarında "Kütüphanende" rozeti göstermek için kayıtlı kitap kimliklerini izler.
  static Stream<Set<String>> watchIds() {
    final col = _col;
    if (col == null) {
      return Stream<Set<String>>.value(const <String>{});
    }
    return col.snapshots().map(
      (snapshot) => snapshot.docs.map((doc) => doc.id).toSet(),
    );
  }

  static Future<Book?> getById(String bookId) async {
    final col = _col;
    final id = bookId.trim();
    if (col == null || id.isEmpty) return null;

    final doc = await col.doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return Book.fromDoc(doc);
  }

  /// Kişisel kitap belgesini ve paylaşılan `reviews/{uid}_{bookId}` belgesini
  /// tek bir `WriteBatch` içinde atomik olarak senkronize eder.
  static Future<void> save(Book b, Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    final col = _col;
    if (user == null || col == null) {
      throw StateError('Kitap kaydetmek için oturum açmalısınız.');
    }
    final id = b.id.trim();
    if (id.isEmpty) {
      throw ArgumentError('Geçersiz kitap kimliği.');
    }

    final rawStatus = (data['status']?.toString() ?? b.status).trim();
    final safeStatus =
        Book.validStatuses.contains(rawStatus) ? rawStatus : 'read';

    final rawVis = (data['visibility']?.toString() ?? b.visibility).trim();
    final safeVis =
        Book.validVisibilities.contains(rawVis) ? rawVis : 'private';

    final rawRating = data.containsKey('rating') ? data['rating'] : b.rating;
    final safeRating = ((rawRating as num?)?.toInt() ?? 0).clamp(0, 5);

    final rawFeelings =
        data.containsKey('feelings') ? data['feelings'] : b.feelings;
    final safeFeelings = rawFeelings is Iterable
        ? rawFeelings
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .take(6)
            .toList(growable: false)
        : const <String>[];

    final rawComment =
        (data.containsKey('comment') ? data['comment'] : b.comment)?.toString() ??
        '';
    final safeComment = _truncate(rawComment.trim(), 4000);

    final safeTitle = _truncate(
      b.title.trim().isEmpty ? 'Adsız' : b.title.trim(),
      300,
    );
    final safeAuthors = _truncate(b.authors.trim(), 300);
    final safeCover = _truncate(Book.normalizeCoverUrl(b.cover), 1000);
    final cleanDesc = _truncate(Book.stripHtml(b.description), 10000);

    final bookPayload = <String, dynamic>{
      if (b.pageCount != null) 'pageCount': b.pageCount!.clamp(1, 50000),
      if (b.publishedDate != null && b.publishedDate!.isNotEmpty)
        'publishedDate': _truncate(b.publishedDate!.trim(), 40),
      if (cleanDesc.isNotEmpty) 'description': cleanDesc,
      ...data,
      'status': safeStatus,
      'visibility': safeVis,
      'rating': safeRating,
      'feelings': safeFeelings,
      'comment': safeComment,
      'title': safeTitle,
      'authors': safeAuthors,
      'cover': safeCover,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    batch.set(col.doc(id), bookPayload, SetOptions(merge: true));

    final reviewRef = db.collection('reviews').doc(Review.buildId(user.uid, id));
    if (safeVis == 'private') {
      batch.delete(reviewRef);
    } else {
      final ownerName = _truncate(
        (user.displayName ?? '').trim().isEmpty
            ? 'Okur'
            : user.displayName!.trim(),
        100,
      );
      final ownerPhoto = _truncate((user.photoURL ?? '').trim(), 600);

      batch.set(reviewRef, {
        'ownerId': user.uid,
        'ownerName': ownerName,
        'ownerPhoto': ownerPhoto,
        'bookId': id,
        'bookTitle': safeTitle,
        'bookAuthors': safeAuthors,
        'bookCover': safeCover,
        'rating': safeRating,
        'feelings': safeFeelings,
        'comment': safeComment,
        'visibility': safeVis,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  /// Kişisel kitabı, alıntılarını ve varsa paylaşılan `reviews/{uid}_{bookId}`
  /// belgesini tek `WriteBatch` içinde siler.
  static Future<void> delete(String bookId) async {
    final user = FirebaseAuth.instance.currentUser;
    final col = _col;
    if (user == null || col == null) {
      throw StateError('Kitap silmek için oturum açmalısınız.');
    }
    final id = bookId.trim();
    if (id.isEmpty) {
      throw ArgumentError('Geçersiz kitap kimliği.');
    }

    final db = FirebaseFirestore.instance;
    final quotesRef = col.doc(id).collection('quotes');
    final quotesSnap = await quotesRef.get();

    final batch = db.batch();
    for (final qDoc in quotesSnap.docs) {
      batch.delete(qDoc.reference);
    }
    batch.delete(col.doc(id));
    batch.delete(db.collection('reviews').doc(Review.buildId(user.uid, id)));
    await batch.commit();
  }

  /// Kitaba ait `quotes` alt koleksiyonunu yeniden eskiye sıralı izler.
  static Stream<List<Quote>> watchQuotes(String bookId) {
    final qCol = _quotesCol(bookId);
    if (qCol == null) {
      return Stream<List<Quote>>.value(const <Quote>[]);
    }

    return qCol
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(Quote.fromDoc)
              .where((q) => q.text.isNotEmpty)
              .toList(),
        );
  }

  /// `users/{uid}/books/{bookId}/quotes` altına yeni alıntı ekler.
  static Future<void> addQuote(
    String bookId, {
    required String text,
    int? page,
  }) async {
    final qCol = _quotesCol(bookId);
    if (qCol == null) {
      throw StateError('Alıntı eklemek için oturum açmalısınız.');
    }
    final cleanedText = _truncate(text.trim(), 1500);
    if (cleanedText.isEmpty) {
      throw ArgumentError('Alıntı metni boş olamaz.');
    }

    await qCol.add({
      'text': cleanedText,
      if (page != null && page > 0) 'page': page.clamp(1, 50000),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Belirtilen alıntıyı siler.
  static Future<void> deleteQuote(String bookId, String quoteId) async {
    final qCol = _quotesCol(bookId);
    if (qCol == null) {
      throw StateError('Alıntı silmek için oturum açmalısınız.');
    }
    final qId = quoteId.trim();
    if (qId.isEmpty) {
      throw ArgumentError('Geçersiz alıntı kimliği.');
    }
    await qCol.doc(qId).delete();
  }
}

/// Arkadaşlık, davet kodu, Keşfet incelemeleri ve şikâyet/engelleme servisleri.
class SocialRepo {
  const SocialRepo._();

  static String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  /// Kullanıcı profilini (e-posta yazmadan!) ve davet kodunu senkronize eder.
  static Future<String> syncUserProfile([User? authUser]) async {
    final user = authUser ?? FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const SocialException('Oturum açık değil.');
    }

    final code = InviteCode.forUid(user.uid);
    final safeName = _truncate(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final safePhoto = _truncate((user.photoURL ?? '').trim(), 600);

    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    batch.set(
      db.collection('users').doc(user.uid),
      {
        'name': safeName,
        'photo': safePhoto,
        'inviteCode': code,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    batch.set(
      db.collection('inviteCodes').doc(code),
      {
        'uid': user.uid,
        'name': safeName,
        'photo': safePhoto,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
    return code;
  }

  /// Davet koduyla arkadaşlık isteği gönderir.
  static Future<void> sendFriendRequestByCode(String rawCode) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const SocialException('Oturum açık değil.');
    }

    final code = InviteCode.normalize(rawCode);
    if (code.length < 6 || code.length > 16) {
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
    if (existingReq.exists &&
        existingReq.data()?['status'] == 'pending') {
      throw const SocialException('Bu okura zaten bekleyen bir isteğiniz var.');
    }

    final myName = _truncate(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final myPhoto = _truncate((user.photoURL ?? '').trim(), 600);
    final toName = _truncate(
      (targetData['name']?.toString() ?? 'Okur').trim(),
      100,
    );
    final toPhoto = _truncate(
      (targetData['photo']?.toString() ?? '').trim(),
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

  /// Gelen arkadaşlık isteğini kabul eder ve her iki tarafın `friends` listesini günceller.
  static Future<void> acceptFriendRequest(FriendRequest request) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != request.toUid) {
      throw const SocialException('Bu isteği kabul etme yetkiniz yok.');
    }

    final myName = _truncate(
      (user.displayName ?? '').trim().isEmpty
          ? 'Okur'
          : user.displayName!.trim(),
      100,
    );
    final myPhoto = _truncate((user.photoURL ?? '').trim(), 600);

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
      'name': _truncate(request.fromName, 100),
      'photo': _truncate(request.fromPhoto, 600),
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

  /// Gelen arkadaşlık isteğini reddeder.
  static Future<void> rejectFriendRequest(FriendRequest request) async {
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

  /// Karşılıklı arkadaşlığı sonlandırır.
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
      list.sort((a, b) => Book.trLower(a.name).compareTo(Book.trLower(b.name)));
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

  /// Keşfet -> Topluluk (`public`) incelemeleri.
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

  /// Keşfet -> Arkadaşların (`friends` + `public`) incelemeleri.
  /// Firestore kural motoru `exists()` sınırına takılmamak için 10'arlı gruplar halinde sorgular.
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

  /// Başkasının incelemesini şikâyet eder (`reports/{reportId}`).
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
    final safeNote = _truncate(note.trim(), 500);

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

  /// Kullanıcıyı engeller ve varsa karşılıklı arkadaşlığı kaldırır.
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
        'name': _truncate(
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
