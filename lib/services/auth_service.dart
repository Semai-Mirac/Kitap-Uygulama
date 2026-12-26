import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/social.dart';
import 'exceptions.dart';
import 'social_repo.dart';

class Auth {
  const Auth._();

  static final GoogleSignIn _googleSignIn = GoogleSignIn();

  static bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  static User? get currentUser =>
      isFirebaseReady ? FirebaseAuth.instance.currentUser : null;

  static Future<void> signIn() async {
    if (!isFirebaseReady) {
      throw const SocialException(
        'Firebase bağlantısı henüz kurulmadı (`flutterfire configure` çalıştırın veya Önizleme Modu ile göz atın).',
      );
    }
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
      SocialRepo.clearInviteCodeCache();
      if (isFirebaseReady) {
        await FirebaseAuth.instance.signOut();
      }
    }
  }

  /// Hassas işlemler (`user.delete()`) öncesinde Google ile yeniden kimlik doğrulama yapar.
  static Future<void> reauthenticateWithGoogle(User user) async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      throw const AccountDeletionException(
        'Yeniden kimlik doğrulama iptal edildi; hesabınız silinmedi.',
        cancelled: true,
      );
    }

    final tokens = await account.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: tokens.accessToken,
      idToken: tokens.idToken,
    );
    await user.reauthenticateWithCredential(credential);
  }

  /// Play Store ve App Store hesap silme politikalarına uygun tam hesap ve veri silme akışı.
  static Future<void> deleteAccount() async {
    if (!isFirebaseReady) {
      throw const AccountDeletionException('Firebase başlatılmamış.');
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AccountDeletionException(
        'Açık bir kullanıcı oturumu bulunamadı.',
      );
    }

    final lastSignIn = user.metadata.lastSignInTime;
    final needsProactiveReauth = lastSignIn == null ||
        DateTime.now().difference(lastSignIn) > const Duration(minutes: 4);

    if (needsProactiveReauth) {
      await reauthenticateWithGoogle(user);
    }

    await _purgeUserFirestoreData(user.uid);
    SocialRepo.clearInviteCodeCache();

    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        await reauthenticateWithGoogle(user);
        await user.delete();
      } else {
        throw AccountDeletionException(
          'Hesap silinirken kimlik doğrulama hatası oluştu (${e.code}).',
        );
      }
    }

    try {
      await _googleSignIn.disconnect();
    } catch (_) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }

  static Future<void> _purgeUserFirestoreData(String uid) async {
    final db = FirebaseFirestore.instance;
    final userRef = db.collection('users').doc(uid);
    final refsToDelete = <DocumentReference<Map<String, dynamic>>>[];

    // 1. Kitaplar ve her kitabın altındaki `quotes` belgeleri
    final booksSnap = await userRef.collection('books').get();
    for (final bookDoc in booksSnap.docs) {
      final quotesSnap = await bookDoc.reference.collection('quotes').get();
      for (final quoteDoc in quotesSnap.docs) {
        refsToDelete.add(quoteDoc.reference);
      }
      refsToDelete.add(bookDoc.reference);
    }

    // 2. Paylaşılan incelemeler (`reviews` where ownerId == uid)
    final reviewsSnap = await db
        .collection('reviews')
        .where('ownerId', isEqualTo: uid)
        .get();
    for (final revDoc in reviewsSnap.docs) {
      refsToDelete.add(revDoc.reference);
    }

    // 3. Arkadaş listesi (hem kendi alt koleksiyonu hem karşı tarafın kaydı)
    final friendsSnap = await userRef.collection('friends').get();
    for (final friendDoc in friendsSnap.docs) {
      refsToDelete.add(friendDoc.reference);
      refsToDelete.add(
        db
            .collection('users')
            .doc(friendDoc.id)
            .collection('friends')
            .doc(uid),
      );
    }

    // 4. Engellenen kullanıcı kayıtları
    final blockedSnap = await userRef.collection('blocked').get();
    for (final blockedDoc in blockedSnap.docs) {
      refsToDelete.add(blockedDoc.reference);
    }

    // 5. Gönderilen ve alınan arkadaşlık istekleri
    final outgoingReqSnap = await db
        .collection('friendRequests')
        .where('fromUid', isEqualTo: uid)
        .get();
    for (final reqDoc in outgoingReqSnap.docs) {
      refsToDelete.add(reqDoc.reference);
    }

    final incomingReqSnap = await db
        .collection('friendRequests')
        .where('toUid', isEqualTo: uid)
        .get();
    for (final reqDoc in incomingReqSnap.docs) {
      refsToDelete.add(reqDoc.reference);
    }

    // 6. Davet kodu (rastgele yeni kod + olası eski UID tabanlı kod) ve kullanıcı ana profili
    final userSnap = await userRef.get();
    final storedCode = InviteCode.normalize(
      userSnap.data()?['inviteCode']?.toString() ?? '',
    );
    final candidateCodes = <String>{
      if (storedCode.isNotEmpty) storedCode,
      InviteCode.legacyForUid(uid),
    };
    for (final code in candidateCodes) {
      final codeRef = db.collection('inviteCodes').doc(code);
      final codeSnap = await codeRef.get();
      if (codeSnap.exists && codeSnap.data()?['uid'] == uid) {
        refsToDelete.add(codeRef);
      }
    }
    refsToDelete.add(userRef);

    // Tekrarlanan referansları temizle ve 400'erli WriteBatch parçalarıyla sil
    final uniquePaths = <String>{};
    final uniqueRefs = <DocumentReference<Map<String, dynamic>>>[];
    for (final ref in refsToDelete) {
      if (uniquePaths.add(ref.path)) {
        uniqueRefs.add(ref);
      }
    }

    await _commitDeleteChunks(db, uniqueRefs, chunkSize: 400);
  }

  static Future<void> _commitDeleteChunks(
    FirebaseFirestore db,
    List<DocumentReference<Map<String, dynamic>>> refs, {
    int chunkSize = 400,
  }) async {
    for (var i = 0; i < refs.length; i += chunkSize) {
      final end = (i + chunkSize < refs.length) ? i + chunkSize : refs.length;
      final batch = db.batch();
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      await batch.commit();
    }
  }
}
