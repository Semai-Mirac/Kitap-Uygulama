import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/book.dart';
import '../models/quote.dart';
import '../models/review.dart';
import 'auth_service.dart';
import 'exceptions.dart';

class Repo {
  const Repo._();

  static CollectionReference<Map<String, dynamic>>? get _col {
    if (!Auth.isFirebaseReady) return null;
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
      books.sort(Book.compareByUpdatedDesc);
      return books;
    });
  }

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

  static Future<void> save(Book b, Map<String, dynamic> data) async {
    if (!Auth.isFirebaseReady) {
      throw StateError('Kitap kaydetmek için oturum açmalısınız.');
    }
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
        (data.containsKey('comment') ? data['comment'] : b.comment)
                ?.toString() ??
            '';
    final safeComment = truncateText(rawComment.trim(), 4000);

    final safeTitle = truncateText(
      b.title.trim().isEmpty ? 'Adsız' : b.title.trim(),
      300,
    );
    final safeAuthors = truncateText(b.authors.trim(), 300);
    final safeCover = truncateText(Book.normalizeCoverUrl(b.cover), 1000);
    final cleanDesc = truncateText(Book.stripHtml(b.description), 10000);

    final bookPayload = <String, dynamic>{
      if (b.pageCount != null) 'pageCount': b.pageCount!.clamp(1, 50000),
      if (b.publishedDate != null && b.publishedDate!.isNotEmpty)
        'publishedDate': truncateText(b.publishedDate!.trim(), 40),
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

    final reviewRef =
        db.collection('reviews').doc(Review.buildId(user.uid, id));
    if (safeVis == 'private') {
      batch.delete(reviewRef);
    } else {
      final ownerName = truncateText(
        (user.displayName ?? '').trim().isEmpty
            ? 'Okur'
            : user.displayName!.trim(),
        100,
      );
      final ownerPhoto = truncateText(
        Book.normalizeCoverUrl(user.photoURL),
        600,
      );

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

  static Future<void> delete(String bookId) async {
    if (!Auth.isFirebaseReady) {
      throw StateError('Kitap silmek için oturum açmalısınız.');
    }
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

  static Future<void> addQuote(
    String bookId, {
    required String text,
    int? page,
  }) async {
    final qCol = _quotesCol(bookId);
    if (qCol == null) {
      throw StateError('Alıntı eklemek için oturum açmalısınız.');
    }
    final cleanedText = truncateText(text.trim(), 1500);
    if (cleanedText.isEmpty) {
      throw ArgumentError('Alıntı metni boş olamaz.');
    }

    await qCol.add({
      'text': cleanedText,
      if (page != null && page > 0) 'page': page.clamp(1, 50000),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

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
