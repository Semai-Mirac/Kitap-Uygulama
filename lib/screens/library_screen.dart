import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/book_tile.dart';
import 'detail_screen.dart';
import 'search_screen.dart';

enum LibrarySort {
  recent('Son güncellenen'),
  rating('En yüksek puan'),
  title('Başlık A-Z');

  final String label;
  const LibrarySort(this.label);
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final Stream<List<Book>> _allBooksStream;
  String _searchQuery = '';
  String? _selectedMood;
  LibrarySort _sort = LibrarySort.recent;

  @override
  void initState() {
    super.initState();
    _allBooksStream = Repo.watchAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty || _selectedMood != null;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedMood = null;
    });
  }

  void _openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
    );
  }

  Future<void> _handleSignOut(BuildContext context) async {
    try {
      await Auth.signOut();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Çıkış yapılırken hata oluştu: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Kütüphanem', style: serif(30)),
          actions: [
            PopupMenuButton<LibrarySort>(
              tooltip: 'Sırala (${_sort.label})',
              icon: const Icon(Icons.sort, color: gold),
              color: panel,
              initialValue: _sort,
              onSelected: (selected) => setState(() => _sort = selected),
              itemBuilder: (context) => [
                for (final option in LibrarySort.values)
                  PopupMenuItem<LibrarySort>(
                    value: option,
                    child: Row(
                      children: [
                        Icon(
                          _sort == option
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 18,
                          color: _sort == option ? gold : muted,
                        ),
                        const SizedBox(width: 10),
                        Flexible(child: Text(option.label)),
                      ],
                    ),
                  ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Çıkış',
              onPressed: () => _handleSignOut(context),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Okuyacağım'),
              Tab(text: 'Okuyorum'),
              Tab(text: 'Okudum'),
            ],
          ),
        ),
        body: Column(
          children: [
            StreamBuilder<List<Book>>(
              stream: _allBooksStream,
              builder: (context, snapshot) {
                final books = snapshot.data ?? const <Book>[];
                return _YearlySummaryCard(books: books);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _searchQuery = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Kütüphanende başlık veya yazar ara...',
                  prefixIcon: const Icon(Icons.search, color: muted, size: 20),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, color: muted, size: 18),
                          tooltip: 'Aramayı temizle',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Row(
                children: [
                  if (_hasActiveFilters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        avatar: const Icon(Icons.clear, size: 16, color: gold),
                        label: const Text('Temizle'),
                        onPressed: _clearFilters,
                      ),
                    ),
                  for (final mood in Book.moods)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(mood),
                        selected: _selectedMood == mood,
                        onSelected: (selected) {
                          setState(() {
                            _selectedMood = selected ? mood : null;
                          });
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: TabBarView(
                children: [
                  _Shelf(
                    status: 'want_to_read',
                    searchQuery: _searchQuery,
                    selectedMood: _selectedMood,
                    sort: _sort,
                    onClearFilters: _clearFilters,
                    onOpenSearch: _openSearch,
                  ),
                  _Shelf(
                    status: 'reading',
                    searchQuery: _searchQuery,
                    selectedMood: _selectedMood,
                    sort: _sort,
                    onClearFilters: _clearFilters,
                    onOpenSearch: _openSearch,
                  ),
                  _Shelf(
                    status: 'read',
                    searchQuery: _searchQuery,
                    selectedMood: _selectedMood,
                    sort: _sort,
                    onClearFilters: _clearFilters,
                    onOpenSearch: _openSearch,
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: gold,
          foregroundColor: ink,
          tooltip: 'Kitap ekle',
          onPressed: _openSearch,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}

class _YearlySummaryCard extends StatelessWidget {
  final List<Book> books;

  const _YearlySummaryCard({required this.books});

  @override
  Widget build(BuildContext context) {
    final currentYear = DateTime.now().year;

    var readCount = 0;
    var totalPages = 0;
    final moodCounts = <String, int>{};

    for (final book in books) {
      final refYear =
          (book.finishedAt ?? book.startedAt ?? book.updatedAt)?.year ??
          currentYear;

      if (book.status == 'read' && refYear == currentYear) {
        readCount++;
        totalPages += book.pageCount ?? 0;
        for (final mood in book.feelings) {
          moodCounts[mood] = (moodCounts[mood] ?? 0) + 1;
        }
      } else if (book.status == 'reading' && refYear == currentYear) {
        final current = book.currentPage ?? 0;
        final cap = book.pageCount;
        totalPages +=
            (cap != null && cap > 0 && current > cap) ? cap : current;
        for (final mood in book.feelings) {
          moodCounts[mood] = (moodCounts[mood] ?? 0) + 1;
        }
      }
    }

    if (moodCounts.isEmpty) {
      for (final book in books) {
        for (final mood in book.feelings) {
          moodCounts[mood] = (moodCounts[mood] ?? 0) + 1;
        }
      }
    }

    String topMood = '—';
    var topMoodScore = 0;
    moodCounts.forEach((mood, count) {
      if (count > topMoodScore) {
        topMoodScore = count;
        topMood = mood;
      }
    });

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: gold.withValues(alpha: 0.28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_stories_outlined, size: 15, color: gold),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$currentYear Okuma Günlüğün',
                    style: serif(18).copyWith(color: gold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryMetric(
                      value: '$readCount',
                      label: 'Okunan kitap',
                    ),
                  ),
                  VerticalDivider(
                    width: 16,
                    thickness: 0.8,
                    color: muted.withValues(alpha: 0.2),
                  ),
                  Expanded(
                    child: _SummaryMetric(
                      value: '$totalPages',
                      label: 'Toplam sayfa',
                    ),
                  ),
                  VerticalDivider(
                    width: 16,
                    thickness: 0.8,
                    color: muted.withValues(alpha: 0.2),
                  ),
                  Expanded(
                    child: _SummaryMetric(
                      value: topMood,
                      label: 'Baskın duygu',
                      isTextValue: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final String value;
  final String label;
  final bool isTextValue;

  const _SummaryMetric({
    required this.value,
    required this.label,
    this.isTextValue = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: isTextValue
              ? serif(19).copyWith(height: 1.1)
              : serif(22).copyWith(height: 1.05),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(color: muted, fontSize: 11.5),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _Shelf extends StatefulWidget {
  final String status;
  final String searchQuery;
  final String? selectedMood;
  final LibrarySort sort;
  final VoidCallback onClearFilters;
  final VoidCallback onOpenSearch;

  const _Shelf({
    required this.status,
    required this.searchQuery,
    required this.selectedMood,
    required this.sort,
    required this.onClearFilters,
    required this.onOpenSearch,
  });

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> with AutomaticKeepAliveClientMixin {
  static const String _trAlphabet =
      '0123456789abcçdefgğhıijklmnoöpqrsştuüvwxyz';

  late Stream<List<Book>> _stream;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _stream = Repo.watch(widget.status);
  }

  @override
  void didUpdateWidget(covariant _Shelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _stream = Repo.watch(widget.status);
    }
  }

  static int _compareTr(String a, String b) {
    final la = Book.trLower(a.trim());
    final lb = Book.trLower(b.trim());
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

  static int _compareRecent(Book a, Book b) {
    final aTime = a.updatedAt;
    final bTime = b.updatedAt;
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return bTime.compareTo(aTime);
  }

  List<Book> _applyFilterAndSort(List<Book> source) {
    final query = Book.trLower(widget.searchQuery.trim());
    final mood = widget.selectedMood;

    final filtered = source.where((book) {
      if (mood != null && !book.feelings.contains(mood)) {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = Book.trLower(book.title).contains(query);
        final inAuthors = Book.trLower(book.authors).contains(query);
        if (!inTitle && !inAuthors) return false;
      }
      return true;
    }).toList();

    switch (widget.sort) {
      case LibrarySort.recent:
        filtered.sort(_compareRecent);
      case LibrarySort.rating:
        filtered.sort((a, b) {
          final byRating = b.rating.compareTo(a.rating);
          if (byRating != 0) return byRating;
          final byRecent = _compareRecent(a, b);
          if (byRecent != 0) return byRecent;
          return _compareTr(a.title, b.title);
        });
      case LibrarySort.title:
        filtered.sort((a, b) => _compareTr(a.title, b.title));
    }

    return filtered;
  }

  ({IconData icon, String title, String subtitle}) _emptyCopyForStatus() {
    switch (widget.status) {
      case 'want_to_read':
        return (
          icon: Icons.bookmark_border_rounded,
          title: 'Okuma listen yeni keşifleri bekliyor',
          subtitle:
              'Merak ettiğin, bir gün kapağını aralamak istediğin kitapları buraya ekleyebilirsin.',
        );
      case 'reading':
        return (
          icon: Icons.menu_book_outlined,
          title: 'Şu an başucunda açık bir kitap yok',
          subtitle:
              'Okumaya başladığın kitabı ekleyip sayfa ilerlemeni ve ilk izlenimlerini kaydedebilirsin.',
        );
      default:
        return (
          icon: Icons.auto_awesome_outlined,
          title: 'Kitaplığının ilk izi henüz düşülmedi',
          subtitle:
              'Bitirdiğin kitapları, sende bıraktığı duyguları ve altı çizili satırları burada sakla.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return StreamBuilder<List<Book>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: gold),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, color: muted, size: 36),
                  const SizedBox(height: 12),
                  const Text(
                    'Kitaplar yüklenirken bir sorun oluştu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: parchment),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _stream = Repo.watch(widget.status);
                      });
                    },
                    child: const Text('Tekrar dene'),
                  ),
                ],
              ),
            ),
          );
        }

        final allBooks = snapshot.data ?? const <Book>[];
        if (allBooks.isEmpty) {
          final copy = _emptyCopyForStatus();
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    copy.icon,
                    color: gold.withValues(alpha: 0.8),
                    size: 38,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    copy.title,
                    textAlign: TextAlign.center,
                    style: serif(23),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    copy.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: gold,
                      side: BorderSide(color: gold.withValues(alpha: 0.6)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                    ),
                    onPressed: widget.onOpenSearch,
                    icon: const Icon(Icons.search, size: 18),
                    label: const Text('Kitap ara'),
                  ),
                ],
              ),
            ),
          );
        }

        final books = _applyFilterAndSort(allBooks);
        if (books.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.filter_list_off, color: muted, size: 36),
                  const SizedBox(height: 10),
                  const Text(
                    'Arama veya duygu filtresiyle eşleşen kitap bulunamadı.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: widget.onClearFilters,
                    child: const Text('Filtreleri temizle'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount: books.length,
          itemBuilder: (context, index) {
            final book = books[index];
            final heroTag = 'library-cover-${widget.status}-${book.id}';
            return BookTile(
              book,
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DetailScreen(
                    book,
                    isSaved: true,
                    heroTag: heroTag,
                  ),
                ),
              ),
              heroTag: heroTag,
            );
          },
        );
      },
    );
  }
}
