import 'package:cloud_firestore/cloud_firestore.dart';

class Quote {
  final String id;
  final String text;
  final int? page;
  final DateTime? createdAt;

  const Quote({
    required this.id,
    required this.text,
    this.page,
    this.createdAt,
  });

  factory Quote.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};

    final rawPage = data['page'];
    int? parsedPage;
    if (rawPage is num) {
      parsedPage = rawPage.toInt();
    } else if (rawPage is String) {
      parsedPage = int.tryParse(rawPage.trim());
    }
    if (parsedPage != null && parsedPage <= 0) {
      parsedPage = null;
    }

    final rawDate = data['createdAt'];
    DateTime? createdAt;
    if (rawDate is Timestamp) {
      createdAt = rawDate.toDate();
    } else if (rawDate is DateTime) {
      createdAt = rawDate;
    } else if (doc.metadata.hasPendingWrites) {
      createdAt = DateTime.now();
    }

    return Quote(
      id: doc.id,
      text: (data['text']?.toString() ?? '').trim(),
      page: parsedPage,
      createdAt: createdAt,
    );
  }

  /// Alıntıyı kaynak bilgisiyle edebi biçimde metne dönüştürür.
  String formatCitation({
    required String bookTitle,
    String authors = '',
  }) {
    final buffer = StringBuffer('“$text”\n— $bookTitle');
    if (authors.trim().isNotEmpty) {
      buffer.write(', ${authors.trim()}');
    }
    if (page != null && page! > 0) {
      buffer.write(' (s. $page)');
    }
    return buffer.toString();
  }
}
