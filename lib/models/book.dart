import 'package:cloud_firestore/cloud_firestore.dart';

class Book {
  static const List<String> moods = <String>[
    'Huzur',
    'Hüzün',
    'Merak',
    'Nostalji',
    'Hayranlık',
    'Öfke',
  ];

  static const Set<String> validStatuses = <String>{
    'want_to_read',
    'reading',
    'read',
  };

  static const Set<String> validVisibilities = <String>{
    'private',
    'friends',
    'public',
  };

  static const List<String> _trMonths = <String>[
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static const String _trAlphabet =
      '0123456789abcçdefgğhıijklmnoöpqrsştuüvwxyz';

  final String id;
  final String title;
  final String authors;
  final String cover;
  final String status;
  final String visibility;
  final String comment;
  final int rating;
  final List<String> feelings;
  final DateTime? updatedAt;
  final int? pageCount;
  final int? currentPage;
  final String? publishedDate;
  final String? description;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  const Book({
    required this.id,
    required this.title,
    this.authors = '',
    this.cover = '',
    this.status = 'read',
    this.visibility = 'private',
    this.comment = '',
    this.rating = 0,
    this.feelings = const <String>[],
    this.updatedAt,
    this.pageCount,
    this.currentPage,
    this.publishedDate,
    this.description,
    this.startedAt,
    this.finishedAt,
  });

  /// Basım tarihi metninden 4 haneli yılı ayıklar (örn. "1943-05-10" -> "1943").
  String? get publishedYear {
    final raw = publishedDate?.trim();
    if (raw == null || raw.isEmpty) return null;
    final match = RegExp(r'\b(\d{4})\b').firstMatch(raw);
    return match != null ? match.group(1) : raw;
  }

  /// Tarihi Türkçe okunabilir biçime dönüştürür (örn. "25 Aralık 2026").
  static String formatTrDate(DateTime date) {
    final monthName = _trMonths[(date.month - 1).clamp(0, 11)];
    return '${date.day} $monthName ${date.year}';
  }

  /// Türkçe alfabe sırasına göre iki metni karşılaştırır (`C < Ç < D`, `I < İ`, `O < Ö`, `S < Ş`, `U < Ü`).
  static int compareTrText(String a, String b) {
    final la = trLower(a.trim());
    final lb = trLower(b.trim());
    final minLen = la.length < lb.length ? la.length : lb.length;
    for (var i = 0; i < minLen; i++) {
      if (la[i] == lb[i]) continue;
      final ia = _trAlphabet.indexOf(la[i]);
      final ib = _trAlphabet.indexOf(lb[i]);
      if (ia != -1 && ib != -1) {
        return ia.compareTo(ib);
      }
      return la[i].compareTo(lb[i]);
    }
    return la.length.compareTo(lb.length);
  }

  /// `updatedAt` alanına göre yeniden eskiye sıralar (`null` tarihli kayıtlar sona yerleşir).
  static int compareByUpdatedDesc(Book a, Book b) {
    final aTime = a.updatedAt;
    final bTime = b.updatedAt;
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return bTime.compareTo(aTime);
  }

  /// Puana göre yüksekten düşüğe; eşitlikte son güncellenene ve başlığa göre sıralar.
  static int compareByRatingDesc(Book a, Book b) {
    final byRating = b.rating.compareTo(a.rating);
    if (byRating != 0) return byRating;
    final byRecent = compareByUpdatedDesc(a, b);
    if (byRecent != 0) return byRecent;
    return compareTrText(a.title, b.title);
  }

  /// Google Books açıklamalarındaki HTML etiketlerini ve varlıklarını temizler.
  static String stripHtml(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    var text = raw
        .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</\s*(p|div|h[1-6])\s*>', caseSensitive: false),
          '\n\n',
        )
        .replaceAll(RegExp(r'<\s*li\s*>', caseSensitive: false), '\n• ')
        .replaceAll(RegExp(r'<[^>]*>'), '');

    const entities = <String, String>{
      '&nbsp;': ' ',
      '&amp;': '&',
      '&quot;': '"',
      '&#39;': "'",
      '&apos;': "'",
      '&lt;': '<',
      '&gt;': '>',
      '&mdash;': '—',
      '&ndash;': '–',
      '&hellip;': '…',
    };
    entities.forEach((entity, char) {
      text = text.replaceAll(entity, char);
    });

    text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '');
      return code != null ? String.fromCharCode(code) : '';
    });

    text = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return text;
  }

  /// Kapak ve profil görsel adreslerini güvenli HTTPS biçimine dönüştürür;
  /// HTTPS dışındaki (`file:`, `javascript:`, `data:` vb.) veya geçersiz şemaları reddeder.
  static String normalizeCoverUrl(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return '';
    final upgraded = trimmed.toLowerCase().startsWith('http://')
        ? 'https://${trimmed.substring(7)}'
        : trimmed;
    final uri = Uri.tryParse(upgraded);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.trim().isEmpty) {
      return '';
    }
    return upgraded;
  }

  /// Türkçe karakter duyarlı küçük harf dönüşümü (arama ve sıralama için).
  static String trLower(String input) {
    return input
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .replaceAll('Ğ', 'ğ')
        .replaceAll('Ü', 'ü')
        .replaceAll('Ş', 'ş')
        .replaceAll('Ö', 'ö')
        .replaceAll('Ç', 'ç')
        .toLowerCase();
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim());
    }
    return null;
  }

  static int? _parsePositiveInt(Object? raw, {bool allowZero = false}) {
    if (raw == null) return null;
    int? val;
    if (raw is num) {
      val = raw.toInt();
    } else if (raw is String) {
      val = int.tryParse(raw.trim());
    }
    if (val == null) return null;
    if (allowZero ? val < 0 : val <= 0) return null;
    return val;
  }

  static String? _parseOptionalText(Object? raw, {bool cleanHtml = false}) {
    final text = cleanHtml
        ? stripHtml(raw?.toString())
        : (raw?.toString() ?? '').trim();
    return text.isEmpty ? null : text;
  }

  factory Book.fromVolume(Map<String, dynamic> v) {
    final rawInfo = v['volumeInfo'];
    final info = rawInfo is Map
        ? Map<String, dynamic>.from(rawInfo)
        : const <String, dynamic>{};

    final rawTitle = (info['title']?.toString() ?? '').trim();
    final title = rawTitle.isEmpty ? 'Adsız' : rawTitle;

    final rawAuthors = info['authors'];
    final authors = rawAuthors is Iterable
        ? rawAuthors
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .join(', ')
        : '';

    final rawLinks = info['imageLinks'];
    final links = rawLinks is Map
        ? Map<String, dynamic>.from(rawLinks)
        : const <String, dynamic>{};
    final thumb = (links['thumbnail']?.toString() ?? '').trim();
    final smallThumb = (links['smallThumbnail']?.toString() ?? '').trim();
    final chosenCover = thumb.isNotEmpty ? thumb : smallThumb;

    final rawId = (v['id']?.toString() ?? '').trim();
    final selfLink = (v['selfLink']?.toString() ?? '').trim();
    final fallbackSeed = selfLink.isNotEmpty ? selfLink : '$title|$authors';
    final safeId = rawId.isNotEmpty
        ? rawId
        : 'vol_${fallbackSeed.hashCode.toUnsigned(32)}';

    return Book(
      id: safeId,
      title: title,
      authors: authors,
      cover: normalizeCoverUrl(chosenCover),
      pageCount: _parsePositiveInt(info['pageCount']),
      publishedDate: _parseOptionalText(info['publishedDate']),
      description: _parseOptionalText(info['description'], cleanHtml: true),
    );
  }

  /// Open Library (`openlibrary.org/search.json`) arama öğesinden güvenli `Book` üretir.
  factory Book.fromOpenLibrary(Map<String, dynamic> doc) {
    final rawTitle = (doc['title']?.toString() ?? '').trim();
    final title = rawTitle.isEmpty ? 'Adsız' : rawTitle;

    final rawAuthors = doc['author_name'];
    final authors = rawAuthors is Iterable
        ? rawAuthors
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .join(', ')
        : '';

    final coverId = _parsePositiveInt(doc['cover_i']);
    final coverUrl = coverId != null
        ? 'https://covers.openlibrary.org/b/id/$coverId-M.jpg'
        : '';

    // Open Library key örn. "/works/OL45804W" -> Firestore belge yolu için "/" temizlenir.
    final rawKey = (doc['key']?.toString() ?? '')
        .trim()
        .replaceFirst(RegExp(r'^/works/'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    final safeId = rawKey.isNotEmpty
        ? 'ol_$rawKey'
        : 'ol_${('$title|$authors').hashCode.toUnsigned(32)}';

    return Book(
      id: safeId,
      title: title,
      authors: authors,
      cover: coverUrl,
      pageCount: _parsePositiveInt(doc['number_of_pages_median']),
      publishedDate: _parseOptionalText(doc['first_publish_year']),
    );
  }

  factory Book.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    return Book.fromMap(
      d.id,
      d.data(),
      hasPendingWrites: d.metadata.hasPendingWrites,
    );
  }

  factory Book.fromMap(
    String rawDocId,
    Map<String, dynamic>? rawMap, {
    bool hasPendingWrites = false,
  }) {
    final m = rawMap ?? const <String, dynamic>{};

    final rawTitle = (m['title']?.toString() ?? '').trim();
    final rawStatus = (m['status']?.toString() ?? '').trim();
    final rawVisibility = (m['visibility']?.toString() ?? '').trim();
    final parsedRating = ((m['rating'] as num?)?.toInt() ?? 0).clamp(0, 5);

    final rawFeelings = m['feelings'];
    final feelings = rawFeelings is Iterable
        ? rawFeelings
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    final docId = rawDocId.trim();

    return Book(
      id: docId.isNotEmpty ? docId : 'doc_${rawTitle.hashCode.toUnsigned(32)}',
      title: rawTitle.isEmpty ? 'Adsız' : rawTitle,
      authors: (m['authors']?.toString() ?? '').trim(),
      cover: normalizeCoverUrl(m['cover']?.toString()),
      status: validStatuses.contains(rawStatus) ? rawStatus : 'read',
      visibility:
          validVisibilities.contains(rawVisibility) ? rawVisibility : 'private',
      comment: m['comment']?.toString() ?? '',
      rating: parsedRating,
      feelings: feelings,
      updatedAt:
          _parseDate(m['updatedAt']) ??
          (hasPendingWrites ? DateTime.now() : null),
      pageCount: _parsePositiveInt(m['pageCount']),
      currentPage: _parsePositiveInt(m['currentPage'], allowZero: true),
      publishedDate: _parseOptionalText(m['publishedDate']),
      description: _parseOptionalText(m['description'], cleanHtml: true),
      startedAt: _parseDate(m['startedAt']),
      finishedAt: _parseDate(m['finishedAt']),
    );
  }

  /// Kayıtlı belgeye Google Books kaynağındaki eksik meta verileri tamamlar.
  Book mergeMissingMetadataFrom(Book source) {
    return copyWith(
      cover: cover.isNotEmpty ? cover : source.cover,
      pageCount: pageCount ?? source.pageCount,
      publishedDate: publishedDate ?? source.publishedDate,
      description: description ?? source.description,
    );
  }

  Book copyWith({
    String? id,
    String? title,
    String? authors,
    String? cover,
    String? status,
    String? visibility,
    String? comment,
    int? rating,
    List<String>? feelings,
    DateTime? updatedAt,
    int? pageCount,
    bool clearPageCount = false,
    int? currentPage,
    bool clearCurrentPage = false,
    String? publishedDate,
    String? description,
    DateTime? startedAt,
    bool clearStartedAt = false,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      authors: authors ?? this.authors,
      cover: cover != null ? normalizeCoverUrl(cover) : this.cover,
      status: status ?? this.status,
      visibility: visibility ?? this.visibility,
      comment: comment ?? this.comment,
      rating: (rating ?? this.rating).clamp(0, 5),
      feelings:
          feelings != null ? List<String>.unmodifiable(feelings) : this.feelings,
      updatedAt: updatedAt ?? this.updatedAt,
      pageCount: clearPageCount ? null : (pageCount ?? this.pageCount),
      currentPage: clearCurrentPage ? null : (currentPage ?? this.currentPage),
      publishedDate: publishedDate ?? this.publishedDate,
      description:
          description != null ? stripHtml(description) : this.description,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      finishedAt: clearFinishedAt ? null : (finishedAt ?? this.finishedAt),
    );
  }
}
