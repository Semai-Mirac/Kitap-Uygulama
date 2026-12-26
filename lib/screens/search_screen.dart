import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/book.dart';
import '../services/book_repo.dart';
import '../services/books_api.dart';
import '../widgets/book_tile.dart';
import 'detail_screen.dart';

typedef BookSearchCallback = Future<List<Book>> Function(
  String query, {
  int startIndex,
  int maxResults,
});

class SearchScreen extends StatefulWidget {
  final BookSearchCallback? searchBooks;
  final Stream<Set<String>>? savedIdsStream;

  const SearchScreen({
    super.key,
    this.searchBooks,
    this.savedIdsStream,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const int _pageSize = BooksApi.defaultPageSize;

  final TextEditingController _queryController = TextEditingController();
  StreamSubscription<Set<String>>? _savedIdsSub;
  Set<String> _savedIds = const <String>{};

  List<Book> _results = const <Book>[];
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  bool _hasMore = false;
  int _nextStartIndex = 0;
  String? _error;
  String _lastQuery = '';
  String? _openingBookId;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _savedIdsSub = (widget.savedIdsStream ?? Repo.watchIds()).listen(
      (ids) {
        if (!mounted) return;
        setState(() => _savedIds = ids);
      },
      onError: (_) {
        // Çevrimdışı veya yetkisiz durumda sessizce boş rozet kümesi korunur.
      },
    );
  }

  @override
  void dispose() {
    _savedIdsSub?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _go(String rawQuery) async {
    final query = rawQuery.trim();
    final currentRequestId = ++_requestId;

    if (query.isEmpty) {
      setState(() {
        _loading = false;
        _loadingMore = false;
        _hasSearched = false;
        _hasMore = false;
        _nextStartIndex = 0;
        _error = null;
        _results = const <Book>[];
        _lastQuery = '';
      });
      return;
    }

    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasSearched = true;
      _hasMore = false;
      _nextStartIndex = 0;
      _error = null;
      _lastQuery = query;
    });

    try {
      final searchFn = widget.searchBooks ?? BooksApi.search;
      final books = await searchFn(
        query,
        startIndex: 0,
        maxResults: _pageSize,
      );
      if (!mounted || currentRequestId != _requestId) return;

      final unique = <Book>[];
      final seen = <String>{};
      for (final b in books) {
        if (seen.add(b.id)) {
          unique.add(b);
        }
      }

      setState(() {
        _results = unique;
        _nextStartIndex = books.length;
        _hasMore = books.length >= _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || currentRequestId != _requestId) return;
      setState(() {
        _error = e.toString();
        _results = const <Book>[];
        _hasMore = false;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _lastQuery.isEmpty) return;

    final currentRequestId = _requestId;
    setState(() => _loadingMore = true);

    try {
      final searchFn = widget.searchBooks ?? BooksApi.search;
      final moreBooks = await searchFn(
        _lastQuery,
        startIndex: _nextStartIndex,
        maxResults: _pageSize,
      );
      if (!mounted || currentRequestId != _requestId) return;

      final existingIds = _results.map((b) => b.id).toSet();
      final merged = List<Book>.from(_results);
      for (final b in moreBooks) {
        if (existingIds.add(b.id)) {
          merged.add(b);
        }
      }

      setState(() {
        _results = merged;
        _nextStartIndex += moreBooks.length;
        _hasMore = moreBooks.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || currentRequestId != _requestId) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Daha fazla sonuç yüklenemedi: $e')),
        );
    }
  }

  Future<void> _openBook(Book book, Object heroTag) async {
    if (_openingBookId != null) return;
    setState(() => _openingBookId = book.id);

    Book targetBook = book;
    bool alreadySaved = false;

    try {
      final existing = await Repo.getById(book.id);
      if (existing != null) {
        targetBook = existing.mergeMissingMetadataFrom(book);
        alreadySaved = true;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Kayıtlı kitap bilgisi kontrol edilemedi: $e'),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _openingBookId = null);
      }
    }

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(
          targetBook,
          isSaved: alreadySaved,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _queryController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: _go,
          decoration: InputDecoration(
            hintText: 'Kitap veya yazar ara',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            suffixIcon: IconButton(
              icon: const Icon(Icons.search, color: gold),
              tooltip: 'Ara',
              onPressed: () => _go(_queryController.text),
            ),
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: gold),
      );
    }

    if (!_hasSearched) {
      return const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search, color: muted, size: 40),
              SizedBox(height: 12),
              Text(
                'Kitap adı veya yazar yazarak aramaya başla.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, color: gold, size: 40),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: parchment),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _go(_lastQuery),
                icon: const Icon(Icons.refresh),
                label: const Text('Tekrar dene'),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aramanla eşleşen kitap bulunamadı.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
        ),
      );
    }

    final itemCount = _results.length + (_hasMore ? 1 : 0);

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= _results.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: _loadingMore
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: gold,
                        ),
                      )
                    : const Icon(Icons.expand_more, color: gold),
                label: Text(
                  _loadingMore ? 'Yükleniyor...' : 'Daha fazla göster',
                ),
              ),
            ),
          );
        }

        final book = _results[index];
        final heroTag = 'search-cover-${book.id}';
        return BookTile(
          book,
          () => _openBook(book, heroTag),
          inLibrary: _savedIds.contains(book.id),
          busy: _openingBookId == book.id,
          heroTag: heroTag,
        );
      },
    );
  }
}
