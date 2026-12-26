import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/book.dart';
import 'exceptions.dart';

class _CachedSearchEntry {
  final List<Book> books;
  final DateTime expiresAt;

  const _CachedSearchEntry(this.books, this.expiresAt);

  bool get isFresh => DateTime.now().isBefore(expiresAt);
}

class BooksApi {
  const BooksApi._();

  // `--dart-define=GOOGLE_BOOKS_KEY=...` ile derleme/çalışma zamanında dışarıdan verilir;
  // kaynak kodda hiçbir gizli anahtar tutulmaz.
  static const String _apiKey = String.fromEnvironment('GOOGLE_BOOKS_KEY');
  static const Duration _timeout = Duration(seconds: 12);
  static const Duration _cacheTtl = Duration(minutes: 10);
  static const Duration _googleCooldown = Duration(minutes: 10);
  static const int defaultPageSize = 20;

  static final Map<String, _CachedSearchEntry> _cache =
      <String, _CachedSearchEntry>{};
  static DateTime? _googleRateLimitedUntil;

  static void clearCache() {
    _cache.clear();
    _googleRateLimitedUntil = null;
  }

  /// Google Books ham UTF-8 yanıt baytlarını Türkçe karakter kaybı olmadan çözer.
  static List<Book> parseResponseBytes(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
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

  /// Open Library ham UTF-8 yanıt baytlarını Türkçe karakter kaybı olmadan çözer.
  static List<Book> parseOpenLibraryBytes(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! Map) return const <Book>[];

    final rawDocs = decoded['docs'];
    if (rawDocs is! List) return const <Book>[];

    final books = <Book>[];
    for (final doc in rawDocs) {
      if (doc is Map) {
        books.add(Book.fromOpenLibrary(Map<String, dynamic>.from(doc)));
      }
    }
    return books;
  }

  static Future<List<Book>> search(
    String q, {
    int startIndex = 0,
    int maxResults = defaultPageSize,
  }) async {
    final query = q.trim();
    if (query.isEmpty) return const <Book>[];

    final safeStart = startIndex < 0 ? 0 : startIndex;
    final safeMax = maxResults.clamp(1, 40);
    final cacheKey = '${Book.trLower(query)}|$safeStart|$safeMax';

    final cached = _cache[cacheKey];
    if (cached != null && cached.isFresh) {
      return cached.books;
    }

    final now = DateTime.now();
    final skipGoogleForCooldown =
        _apiKey.isEmpty &&
        _googleRateLimitedUntil != null &&
        now.isBefore(_googleRateLimitedUntil!);

    List<Book> results;
    if (skipGoogleForCooldown) {
      results = await _searchOpenLibrary(
        query,
        startIndex: safeStart,
        maxResults: safeMax,
      );
    } else {
      try {
        results = await _searchGoogleBooks(
          query,
          startIndex: safeStart,
          maxResults: safeMax,
        );
      } on BooksApiException catch (e) {
        // Google Books kota (429 / 403) veya geçici sunucu (5xx) hatası verirse
        // otomatik olarak anahtarsız Open Library servisine geçilir.
        final shouldFallback =
            e.statusCode == 429 ||
            e.statusCode == 403 ||
            (e.statusCode != null && e.statusCode! >= 500);
        if (!shouldFallback) rethrow;

        if (e.statusCode == 429 || e.statusCode == 403) {
          _googleRateLimitedUntil = DateTime.now().add(_googleCooldown);
        }
        results = await _searchOpenLibrary(
          query,
          startIndex: safeStart,
          maxResults: safeMax,
        );
      }
    }

    if (_cache.length >= 50) {
      _cache.remove(_cache.keys.first);
    }
    _cache[cacheKey] = _CachedSearchEntry(
      List<Book>.unmodifiable(results),
      DateTime.now().add(_cacheTtl),
    );
    return results;
  }

  static Future<List<Book>> _searchGoogleBooks(
    String query, {
    required int startIndex,
    required int maxResults,
  }) async {
    final params = <String, String>{
      'q': query,
      'startIndex': '$startIndex',
      'maxResults': '$maxResults',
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

    return parseResponseBytes(response.bodyBytes);
  }

  static Future<List<Book>> _searchOpenLibrary(
    String query, {
    required int startIndex,
    required int maxResults,
  }) async {
    final uri = Uri.https('openlibrary.org', '/search.json', <String, String>{
      'q': query,
      'offset': '$startIndex',
      'limit': '$maxResults',
      'fields':
          'key,title,author_name,cover_i,first_publish_year,number_of_pages_median',
    });

    final http.Response response;
    try {
      response = await http
          .get(
            uri,
            headers: const <String, String>{
              'Accept': 'application/json',
              'User-Agent': 'BirKitapBirBen/0.1 (Flutter Mobile Reading App)',
            },
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const BooksApiException(
        'Kitap araması zaman aşımına uğradı. Lütfen bağlantınızı kontrol edip tekrar deneyin.',
      );
    } catch (_) {
      throw const BooksApiException(
        'Yedek kitap servisine bağlanılamadı. İnternet bağlantınızı kontrol edin.',
      );
    }

    if (response.statusCode != 200) {
      throw BooksApiException(
        'Kitap arama servisleri şu an yoğun (HTTP ${response.statusCode}). Lütfen biraz sonra tekrar deneyin.',
        statusCode: response.statusCode,
      );
    }

    return parseOpenLibraryBytes(response.bodyBytes);
  }
}
