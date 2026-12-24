import 'package:cloud_firestore/cloud_firestore.dart';

import 'book.dart';

/// Paylaşılan kitap incelemesi (`reviews/{uid}_{bookId}`).
/// Özel okuma verileri (sayfa ilerlemesi, tarihler, alıntılar) bu modelde yer almaz.
class Review {
  final String id;
  final String ownerId;
  final String ownerName;
  final String ownerPhoto;
  final String bookId;
  final String bookTitle;
  final String bookAuthors;
  final String bookCover;
  final int rating;
  final List<String> feelings;
  final String comment;
  final String visibility;
  final DateTime? updatedAt;

  const Review({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    this.ownerPhoto = '',
    required this.bookId,
    required this.bookTitle,
    this.bookAuthors = '',
    this.bookCover = '',
    this.rating = 0,
    this.feelings = const <String>[],
    this.comment = '',
    this.visibility = 'public',
    this.updatedAt,
  });

  static String buildId(String ownerId, String bookId) =>
      '${ownerId.trim()}_${bookId.trim()}';

  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};

    final rawOwnerName = (m['ownerName']?.toString() ?? '').trim();
    final rawTitle = (m['bookTitle']?.toString() ?? '').trim();
    final rawVis = (m['visibility']?.toString() ?? '').trim();
    final parsedRating = ((m['rating'] as num?)?.toInt() ?? 0).clamp(0, 5);

    final rawFeelings = m['feelings'];
    final feelings = rawFeelings is Iterable
        ? rawFeelings
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .take(6)
            .toList(growable: false)
        : const <String>[];

    final rawDate = m['updatedAt'];
    DateTime? updatedAt;
    if (rawDate is Timestamp) {
      updatedAt = rawDate.toDate();
    } else if (rawDate is DateTime) {
      updatedAt = rawDate;
    } else if (doc.metadata.hasPendingWrites) {
      updatedAt = DateTime.now();
    }

    return Review(
      id: doc.id,
      ownerId: (m['ownerId']?.toString() ?? '').trim(),
      ownerName: rawOwnerName.isEmpty ? 'Okur' : rawOwnerName,
      ownerPhoto: (m['ownerPhoto']?.toString() ?? '').trim(),
      bookId: (m['bookId']?.toString() ?? '').trim(),
      bookTitle: rawTitle.isEmpty ? 'Adsız' : rawTitle,
      bookAuthors: (m['bookAuthors']?.toString() ?? '').trim(),
      bookCover: Book.normalizeCoverUrl(m['bookCover']?.toString()),
      rating: parsedRating,
      feelings: feelings,
      comment: m['comment']?.toString() ?? '',
      visibility: rawVis == 'friends' ? 'friends' : 'public',
      updatedAt: updatedAt,
    );
  }

  /// İncelemeden temel kitap nesnesi üretir (kullanıcının kendi listesine ekleyebilmesi için).
  Book toBookPreview() {
    return Book(
      id: bookId,
      title: bookTitle,
      authors: bookAuthors,
      cover: bookCover,
      status: 'want_to_read',
      visibility: 'private',
    );
  }
}
