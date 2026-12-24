import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/book.dart';
import '../models/quote.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/book_cover.dart';

class DetailScreen extends StatefulWidget {
  final Book book;
  final bool isSaved;
  final Object? heroTag;

  const DetailScreen(
    this.book, {
    super.key,
    this.isSaved = false,
    this.heroTag,
  });

  @override
  State<DetailScreen> createState() => _DetailState();
}

class _DetailState extends State<DetailScreen> {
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

  late String status;
  late String vis;
  late int rating;
  late Set<String> feelings;
  late final TextEditingController note;
  late final TextEditingController _currentPageController;
  late final TextEditingController _pageCountController;
  late final Stream<List<Quote>> _quotesStream;
  DateTime? _startedAt;
  DateTime? _finishedAt;
  bool _descExpanded = false;
  bool _saving = false;
  bool _savedInSession = false;

  bool get _isAlreadySaved =>
      _savedInSession || widget.isSaved || widget.book.updatedAt != null;

  @override
  void initState() {
    super.initState();
    status = Book.validStatuses.contains(widget.book.status)
        ? widget.book.status
        : 'read';
    vis = Book.validVisibilities.contains(widget.book.visibility)
        ? widget.book.visibility
        : 'private';
    rating = widget.book.rating.clamp(0, 5);
    feelings = {...widget.book.feelings};
    note = TextEditingController(text: widget.book.comment);
    _currentPageController = TextEditingController(
      text: widget.book.currentPage != null ? '${widget.book.currentPage}' : '',
    );
    _pageCountController = TextEditingController(
      text: widget.book.pageCount != null ? '${widget.book.pageCount}' : '',
    );
    _startedAt = widget.book.startedAt;
    _finishedAt = widget.book.finishedAt;
    _quotesStream = Repo.watchQuotes(widget.book.id);
  }

  @override
  void dispose() {
    note.dispose();
    _currentPageController.dispose();
    _pageCountController.dispose();
    super.dispose();
  }

  static String _formatTrDate(DateTime date) {
    final monthName = _trMonths[(date.month - 1).clamp(0, 11)];
    return '${date.day} $monthName ${date.year}';
  }

  int? get _parsedCurrentPage {
    final text = _currentPageController.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  int? get _parsedPageCount {
    final text = _pageCountController.text.trim();
    if (text.isEmpty) return null;
    final parsed = int.tryParse(text);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  Map<String, dynamic> _buildSavePayload({
    required int? currentPage,
    required int? pageCount,
  }) {
    final data = <String, dynamic>{
      'status': status,
      'visibility': vis,
      'rating': rating.clamp(0, 5),
      'feelings': feelings.toList(),
      'comment': note.text.trim(),
    };

    if (pageCount != null && pageCount > 0) {
      data['pageCount'] = pageCount;
    } else if (widget.book.pageCount != null) {
      data['pageCount'] = FieldValue.delete();
    }

    if (status == 'reading' && currentPage != null) {
      data['currentPage'] = currentPage;
    } else if (status != 'reading' && widget.book.currentPage != null) {
      data['currentPage'] = FieldValue.delete();
    } else if (status == 'reading' &&
        currentPage == null &&
        widget.book.currentPage != null) {
      data['currentPage'] = FieldValue.delete();
    }

    if (status == 'reading' || status == 'read') {
      if (_startedAt != null) {
        data['startedAt'] = Timestamp.fromDate(_startedAt!);
      } else if (widget.book.startedAt != null) {
        data['startedAt'] = FieldValue.delete();
      }

      if (_finishedAt != null) {
        data['finishedAt'] = Timestamp.fromDate(_finishedAt!);
      } else if (widget.book.finishedAt != null) {
        data['finishedAt'] = FieldValue.delete();
      }
    }

    return data;
  }

  Future<void> _pickDate({required bool isStart}) async {
    if (_saving) return;
    final now = DateTime.now();
    final current = isStart ? _startedAt : _finishedAt;
    final firstDate = (!isStart && _startedAt != null)
        ? DateTime(_startedAt!.year, _startedAt!.month, _startedAt!.day)
        : DateTime(1950);
    final lastDate = DateTime(now.year + 5, 12, 31);

    DateTime initial = current ?? now;
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;

    final picked = await showDatePicker(
      context: context,
      locale: const Locale('tr', 'TR'),
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: isStart ? 'Başlangıç tarihi seç' : 'Bitiş tarihi seç',
      cancelText: 'İptal',
      confirmText: 'Tamam',
    );

    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startedAt = picked;
        if (_finishedAt != null && _finishedAt!.isBefore(picked)) {
          _finishedAt = picked;
        }
      } else {
        _finishedAt = picked;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;

    final currentPage = _parsedCurrentPage;
    final pageCount = _parsedPageCount ?? widget.book.pageCount;

    if (status == 'reading' &&
        currentPage != null &&
        pageCount != null &&
        pageCount > 0 &&
        currentPage > pageCount) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Mevcut sayfa, toplam sayfa sayısından büyük olamaz.'),
          ),
        );
      return;
    }

    if ((status == 'reading' || status == 'read') &&
        _startedAt != null &&
        _finishedAt != null &&
        _finishedAt!.isBefore(_startedAt!)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Bitiş tarihi, başlangıç tarihinden önce olamaz.'),
          ),
        );
      return;
    }

    setState(() => _saving = true);
    try {
      final data = _buildSavePayload(
        currentPage: currentPage,
        pageCount: pageCount,
      );
      await Repo.save(widget.book, data);
      if (!mounted) return;
      Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Kaydedilemedi: $e')),
        );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmAndDelete() async {
    if (_saving || !_isAlreadySaved) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: Text('Kütüphaneden kaldır', style: serif(24)),
        content: Text(
          '"${widget.book.title}" kütüphanenden kaldırılsın mı? Bu kitaba ait puanın, notların ve alıntıların silinecek.',
          style: const TextStyle(color: parchment),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç', style: TextStyle(color: muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent.shade200,
              foregroundColor: ink,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final removedTitle = widget.book.title;

    try {
      await Repo.delete(widget.book.id);
      if (!mounted) return;
      Navigator.popUntil(context, (r) => r.isFirst);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('"$removedTitle" kütüphaneden kaldırıldı.'),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Kaldırılamadı: $e')),
        );
      setState(() => _saving = false);
    }
  }

  Future<void> _showAddQuoteSheet() async {
    if (_saving) return;

    final textController = TextEditingController();
    final pageController = TextEditingController();
    var submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ink,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: muted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('Yeni alıntı ekle', style: serif(24)),
                    const SizedBox(height: 4),
                    const Text(
                      'Kitaptan sende iz bırakan bir cümleyi kaydet.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: textController,
                      autofocus: true,
                      enabled: !submitting,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        hintText: 'Altını çizdiğin satırları buraya yaz...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pageController,
                      enabled: !submitting,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Sayfa numarası (isteğe bağlı)',
                        hintText: 'Örn. 74',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: gold,
                          foregroundColor: ink,
                        ),
                        onPressed: submitting
                            ? null
                            : () async {
                                final quoteText = textController.text.trim();
                                if (quoteText.isEmpty) {
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Lütfen önce alıntı metnini yazın.',
                                        ),
                                      ),
                                    );
                                  return;
                                }

                                final pageText = pageController.text.trim();
                                final parsedPage = pageText.isEmpty
                                    ? null
                                    : int.tryParse(pageText);

                                setSheetState(() => submitting = true);
                                try {
                                  if (!_isAlreadySaved) {
                                    await Repo.save(
                                      widget.book,
                                      _buildSavePayload(
                                        currentPage: _parsedCurrentPage,
                                        pageCount:
                                            _parsedPageCount ??
                                            widget.book.pageCount,
                                      ),
                                    );
                                    if (mounted) {
                                      setState(() => _savedInSession = true);
                                    }
                                  }

                                  await Repo.addQuote(
                                    widget.book.id,
                                    text: quoteText,
                                    page: parsedPage,
                                  );
                                  if (sheetContext.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                } catch (e) {
                                  setSheetState(() => submitting = false);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Alıntı kaydedilemedi: $e',
                                        ),
                                      ),
                                    );
                                }
                              },
                        child: submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ink,
                                ),
                              )
                            : const Text('Alıntıyı kaydet'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    textController.dispose();
    pageController.dispose();
  }

  Future<void> _copyQuoteText(String content, String notice) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  Future<void> _showShareQuoteSheet(Quote quote) async {
    final formatted = quote.formatCitation(
      bookTitle: widget.book.title,
      authors: widget.book.authors,
    );

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ink,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Alıntıyı paylaş', style: serif(24)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: gold.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      formatted,
                      style: const TextStyle(
                        color: parchment,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: ink,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _copyQuoteText(
                        formatted,
                        'Alıntı kaynak bilgisiyle kopyalandı; dilediğin uygulamada paylaşabilirsin.',
                      );
                    },
                    icon: const Icon(Icons.ios_share_outlined, size: 18),
                    label: const Text('Kaynakla birlikte kopyala / paylaş'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: parchment,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _copyQuoteText(
                        quote.text,
                        'Alıntı metni panoya kopyalandı.',
                      );
                    },
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('Yalnızca metni kopyala'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteQuote(Quote quote) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: Text('Alıntıyı sil', style: serif(22)),
        content: const Text(
          'Bu alıntı kalıcı olarak silinsin mi?',
          style: TextStyle(color: parchment),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç', style: TextStyle(color: muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent.shade200,
              foregroundColor: ink,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await Repo.deleteQuote(widget.book.id, quote.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Alıntı silinemedi: $e')),
        );
    }
  }

  Widget _buildMetaPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: muted.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: gold),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(color: parchment, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateRow({
    required String label,
    required DateTime? value,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    return InkWell(
      onTap: _saving ? null : onPick,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: muted.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, size: 18, color: gold),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value != null
                        ? _formatTrDate(value)
                        : 'Tarih seç (isteğe bağlı)',
                    style: TextStyle(
                      color: value != null ? parchment : muted,
                      fontWeight:
                          value != null ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            if (value != null)
              IconButton(
                icon: const Icon(Icons.close, size: 18, color: muted),
                tooltip: 'Tarihi temizle',
                visualDensity: VisualDensity.compact,
                onPressed: _saving ? null : onClear,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuotesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Altı Çizili Satırlar', style: serif(22)),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: gold),
              onPressed: _saving ? null : _showAddQuoteSheet,
              icon: const Icon(Icons.format_quote_rounded, size: 18),
              label: const Text('Alıntı ekle'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        StreamBuilder<List<Quote>>(
          stream: _quotesStream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: gold,
                    ),
                  ),
                ),
              );
            }

            final quotes = snapshot.data ?? const <Quote>[];
            if (quotes.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: panel.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: muted.withValues(alpha: 0.2)),
                ),
                child: const Text(
                  'Bu kitaptan henüz bir alıntı kaydetmedin. Seni etkileyen cümleleri sayfa numarasıyla saklayabilirsin.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              );
            }

            return Column(
              children: [
                for (final quote in quotes)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: const Border(
                        left: BorderSide(color: gold, width: 2.8),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '“${quote.text}”',
                          style: const TextStyle(
                            color: parchment,
                            fontSize: 14,
                            height: 1.48,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  if (quote.page != null) 'Sayfa ${quote.page}',
                                  if (quote.createdAt != null)
                                    _formatTrDate(quote.createdAt!),
                                ].join(' • '),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.copy_outlined,
                                size: 17,
                                color: muted,
                              ),
                              tooltip: 'Alıntıyı kopyala',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _copyQuoteText(
                                quote.formatCitation(
                                  bookTitle: widget.book.title,
                                  authors: widget.book.authors,
                                ),
                                'Alıntı panoya kopyalandı.',
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.ios_share_outlined,
                                size: 17,
                                color: gold,
                              ),
                              tooltip: 'Paylaş',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _showShareQuoteSheet(quote),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: muted,
                              ),
                              tooltip: 'Alıntıyı sil',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _confirmDeleteQuote(quote),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final cleanDescription = Book.stripHtml(b.description);
    final displayYear = b.publishedYear;
    final displayPages = _parsedPageCount ?? b.pageCount;

    final currentPageVal = _parsedCurrentPage ?? 0;
    final totalPageVal = _parsedPageCount;
    final double? readingRatio = (totalPageVal != null && totalPageVal > 0)
        ? (currentPageVal / totalPageVal).clamp(0.0, 1.0)
        : null;

    final noteLength = note.text.characters.length;

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (_isAlreadySaved)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Kütüphaneden kaldır',
              onPressed: _saving ? null : _confirmAndDelete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panel.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: gold.withValues(alpha: 0.22)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookCover(
                  url: b.cover,
                  width: 96,
                  height: 144,
                  radius: 9,
                  heroTag: widget.heroTag ?? 'book-cover-${b.id}',
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.title,
                        style: serif(27).copyWith(height: 1.15),
                      ),
                      if (b.authors.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          b.authors,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 14,
                            height: 1.3,
                          ),
                        ),
                      ],
                      if (displayYear != null || displayPages != null) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (displayYear != null)
                              _buildMetaPill(
                                Icons.event_note_outlined,
                                displayYear,
                              ),
                            if (displayPages != null)
                              _buildMetaPill(
                                Icons.menu_book_outlined,
                                '$displayPages sayfa',
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (cleanDescription.isNotEmpty) ...[
            const SizedBox(height: 14),
            InkWell(
              onTap: () => setState(() => _descExpanded = !_descExpanded),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: muted.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Kitap hakkında',
                            style: serif(19).copyWith(color: gold),
                          ),
                        ),
                        Icon(
                          _descExpanded
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          color: gold,
                          size: 20,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      cleanDescription,
                      maxLines: _descExpanded ? null : 3,
                      overflow: _descExpanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: parchment,
                        fontSize: 13.5,
                        height: 1.48,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _descExpanded ? 'Daralt' : 'Devamını oku',
                      style: const TextStyle(
                        color: gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'want_to_read', label: Text('Okuyacağım')),
              ButtonSegment(value: 'reading', label: Text('Okuyorum')),
              ButtonSegment(value: 'read', label: Text('Okudum')),
            ],
            selected: {status},
            onSelectionChanged:
                _saving ? null : (s) => setState(() => status = s.first),
          ),
          if (status == 'reading') ...[
            const SizedBox(height: 16),
            const Text('Okuma ilerlemesi', style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _currentPageController,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Mevcut sayfa',
                      hintText: '0',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _pageCountController,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Toplam sayfa',
                      hintText: 'Örn. 240',
                    ),
                  ),
                ),
              ],
            ),
            if (readingRatio != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: readingRatio,
                  minHeight: 7,
                  backgroundColor: panel,
                  valueColor: const AlwaysStoppedAnimation<Color>(gold),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '%${(readingRatio * 100).round()} tamamlandı ($currentPageVal / $totalPageVal sayfa)',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ],
          if (status == 'reading' || status == 'read') ...[
            const SizedBox(height: 16),
            const Text('Okuma tarihleri', style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            _buildDateRow(
              label: 'Başlangıç tarihi',
              value: _startedAt,
              onPick: () => _pickDate(isStart: true),
              onClear: () => setState(() => _startedAt = null),
            ),
            const SizedBox(height: 8),
            _buildDateRow(
              label: 'Bitiş tarihi',
              value: _finishedAt,
              onPick: () => _pickDate(isStart: false),
              onClear: () => setState(() => _finishedAt = null),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: rating == i ? 'Puanı kaldır' : '$i yıldız',
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            rating = (rating == i) ? 0 : i;
                          }),
                  icon: Icon(
                    i <= rating ? Icons.star : Icons.star_border,
                    color: gold,
                    size: 32,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('Neler hissettirdi?', style: TextStyle(color: muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final m in Book.moods)
                FilterChip(
                  label: Text(
                    m,
                    style: TextStyle(
                      color: feelings.contains(m) ? gold : parchment,
                      fontWeight: feelings.contains(m)
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  selected: feelings.contains(m),
                  selectedColor: gold.withValues(alpha: 0.24),
                  backgroundColor: panel,
                  checkmarkColor: gold,
                  side: BorderSide(
                    color: feelings.contains(m)
                        ? gold
                        : muted.withValues(alpha: 0.32),
                    width: feelings.contains(m) ? 1.35 : 1.0,
                  ),
                  onSelected: _saving
                      ? null
                      : (v) => setState(
                            () => v ? feelings.add(m) : feelings.remove(m),
                          ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Kişisel notun',
                  style: TextStyle(color: muted),
                ),
              ),
              Flexible(
                flex: 0,
                child: Text(
                  '$noteLength / 4000 karakter',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            enabled: !_saving,
            minLines: 6,
            maxLines: 12,
            inputFormatters: [LengthLimitingTextInputFormatter(4000)],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(height: 1.5),
            decoration: const InputDecoration(
              hintText:
                  'Bu kitap sende nasıl bir iz bıraktı? Düşüncelerini özgürce not düş...',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 22),
          _buildQuotesSection(),
          const SizedBox(height: 20),
          const Text(
            'Bu yorumu kim görebilsin?',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'private', label: Text('Özel')),
              ButtonSegment(value: 'friends', label: Text('Arkadaşlar')),
              ButtonSegment(value: 'public', label: Text('Herkes')),
            ],
            selected: {vis},
            onSelectionChanged:
                _saving ? null : (s) => setState(() => vis = s.first),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 56,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: ink,
                disabledBackgroundColor: gold.withValues(alpha: 0.5),
                disabledForegroundColor: ink,
              ),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: ink,
                      ),
                    )
                  : const Text('Kütüphaneme kaydet'),
            ),
          ),
          if (_isAlreadySaved) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent.shade100,
                  side: BorderSide(
                    color: Colors.redAccent.shade100.withValues(alpha: 0.45),
                  ),
                ),
                onPressed: _saving ? null : _confirmAndDelete,
                icon: const Icon(Icons.delete_outline, size: 20),
                label: const Text('Kütüphaneden kaldır'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
