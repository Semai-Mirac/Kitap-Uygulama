import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/book.dart';
import '../models/review.dart';
import '../models/social.dart';
import '../services/book_repo.dart';
import '../services/social_repo.dart';
import '../widgets/book_cover.dart';
import 'detail_screen.dart';

class DiscoverScreen extends StatefulWidget {
  final VoidCallback? onOpenFriendsTab;

  const DiscoverScreen({
    super.key,
    this.onOpenFriendsTab,
  });

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  static const List<String> _trMonths = <String>[
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  late final Stream<List<Review>> _publicStream;
  StreamSubscription<Set<String>>? _blockedSub;
  StreamSubscription<List<FriendProfile>>? _friendsSub;

  Set<String> _blockedIds = const <String>{};
  List<String> _friendIds = const <String>[];
  List<Review> _friendsReviews = const <Review>[];
  bool _loadingFriendsFeed = false;
  String? _friendsFeedError;
  String? _openingReviewId;

  @override
  void initState() {
    super.initState();
    _publicStream = SocialRepo.watchPublicReviews();

    _blockedSub = SocialRepo.watchBlockedIds().listen(
      (ids) {
        if (!mounted) return;
        setState(() => _blockedIds = ids);
      },
      onError: (_) {},
    );

    _friendsSub = SocialRepo.watchFriends().listen(
      (friends) {
        if (!mounted) return;
        final ids = friends.map((f) => f.uid).toList(growable: false);
        _friendIds = ids;
        _reloadFriendsFeed();
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _blockedSub?.cancel();
    _friendsSub?.cancel();
    super.dispose();
  }

  Future<void> _reloadFriendsFeed() async {
    if (!mounted) return;
    if (_friendIds.isEmpty) {
      setState(() {
        _friendsReviews = const <Review>[];
        _loadingFriendsFeed = false;
        _friendsFeedError = null;
      });
      return;
    }

    setState(() {
      _loadingFriendsFeed = true;
      _friendsFeedError = null;
    });

    try {
      final items = await SocialRepo.fetchFriendsReviews(_friendIds);
      if (!mounted) return;
      setState(() {
        _friendsReviews = items;
        _loadingFriendsFeed = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _friendsFeedError = e.toString();
        _loadingFriendsFeed = false;
      });
    }
  }

  static String _formatShortDate(DateTime? date) {
    if (date == null) return '';
    final m = _trMonths[(date.month - 1).clamp(0, 11)];
    return '${date.day} $m ${date.year}';
  }

  Future<void> _openReviewedBook(Review review) async {
    if (_openingReviewId != null || review.bookId.isEmpty) return;
    setState(() => _openingReviewId = review.id);

    Book target = review.toBookPreview();
    var isSaved = false;

    try {
      final existing = await Repo.getById(review.bookId);
      if (existing != null) {
        target = existing.mergeMissingMetadataFrom(target);
        isSaved = true;
      }
    } catch (_) {
      // Çevrimdışıysa temel önizleme ile devam edilir.
    } finally {
      if (mounted) {
        setState(() => _openingReviewId = null);
      }
    }

    if (!mounted) return;
    final heroTag = 'discover-cover-${review.id}';
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(
          target,
          isSaved: isSaved,
          heroTag: heroTag,
        ),
      ),
    );
  }

  Future<void> _showReportDialog(Review review) async {
    var selectedReason = 'offensive';
    final noteController = TextEditingController();
    var sending = false;

    const reasons = <({String key, String label})>[
      (key: 'offensive', label: 'Kırıcı veya uygunsuz ifade'),
      (key: 'spoiler', label: 'İşaretsiz sürprizbozan (Spoiler)'),
      (key: 'spam', label: 'İstenmeyen içerik / Spam'),
      (key: 'other', label: 'Diğer'),
    ];

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: panel,
              title: Text('İncelemeyi şikâyet et', style: serif(24)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Şikâyet nedenini seçin:',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    for (final item in reasons)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: sending
                            ? null
                            : () => setDialogState(
                                  () => selectedReason = item.key,
                                ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Icon(
                                selectedReason == item.key
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                size: 20,
                                color:
                                    selectedReason == item.key ? gold : muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: const TextStyle(
                                    color: parchment,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: noteController,
                      enabled: !sending,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        hintText: 'Ek açıklama (isteğe bağlı)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      sending ? null : () => Navigator.pop(dialogContext, false),
                  child: const Text('Vazgeç', style: TextStyle(color: muted)),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: ink,
                  ),
                  onPressed: sending
                      ? null
                      : () async {
                          setDialogState(() => sending = true);
                          try {
                            await SocialRepo.reportReview(
                              review: review,
                              reason: selectedReason,
                              note: noteController.text,
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext, true);
                            }
                          } catch (e) {
                            setDialogState(() => sending = false);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text('Şikâyet gönderilemedi: $e'),
                                ),
                              );
                          }
                        },
                  child: sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ink,
                          ),
                        )
                      : const Text('Gönder'),
                ),
              ],
            );
          },
        );
      },
    );

    noteController.dispose();

    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Şikâyetiniz alındı. İnceleme ekibimize iletildi.'),
          ),
        );
    }
  }

  Future<void> _confirmBlockUser(Review review) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: Text('Kullanıcıyı engelle', style: serif(24)),
        content: Text(
          '${review.ownerName} adlı okuru engellemek istiyor musun? Bu kullanıcının incelemeleri artık akışında görünmeyecek ve varsa arkadaşlığınız sonlandırılacak.',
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
            child: const Text('Engelle'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await SocialRepo.blockUser(
        targetUid: review.ownerId,
        targetName: review.ownerName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${review.ownerName} engellendi.'),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('İşlem tamamlanamadı: $e')),
        );
    }
  }

  Widget _buildReviewList(
    List<Review> rawReviews, {
    required String emptyTitle,
    required String emptySubtitle,
    Widget? emptyAction,
    Future<void> Function()? onRefresh,
  }) {
    final myUid = SocialRepo.currentUid;
    final visible = rawReviews
        .where((r) => !_blockedIds.contains(r.ownerId))
        .toList(growable: false);

    if (visible.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.explore_outlined,
                size: 40,
                color: gold.withValues(alpha: 0.8),
              ),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: serif(23),
              ),
              const SizedBox(height: 8),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: muted,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              if (emptyAction != null) ...[
                const SizedBox(height: 16),
                emptyAction,
              ],
            ],
          ),
        ),
      );
    }

    final list = ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final review = visible[index];
        final isMine = myUid != null && review.ownerId == myUid;
        final heroTag = 'discover-cover-${review.id}';

        return Card(
          color: panel,
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: ink,
                      child: Text(
                        review.ownerName.characters.first.toUpperCase(),
                        style: const TextStyle(
                          color: gold,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMine
                                ? '${review.ownerName} (Sen)'
                                : review.ownerName,
                            style: const TextStyle(
                              color: parchment,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (review.updatedAt != null)
                            Text(
                              _formatShortDate(review.updatedAt),
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: muted.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        review.visibility == 'friends'
                            ? 'Arkadaşlar'
                            : 'Herkes',
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                    ),
                    if (!isMine)
                      PopupMenuButton<String>(
                        tooltip: 'Seçenekler',
                        icon: const Icon(
                          Icons.more_vert,
                          size: 19,
                          color: muted,
                        ),
                        color: panel,
                        onSelected: (action) {
                          if (action == 'report') {
                            _showReportDialog(review);
                          } else if (action == 'block') {
                            _confirmBlockUser(review);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem<String>(
                            value: 'report',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.flag_outlined,
                                  size: 18,
                                  color: gold,
                                ),
                                SizedBox(width: 10),
                                Flexible(child: Text('Şikâyet et')),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'block',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.block_outlined,
                                  size: 18,
                                  color: Colors.redAccent,
                                ),
                                SizedBox(width: 10),
                                Flexible(child: Text('Kullanıcıyı engelle')),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _openingReviewId != null
                      ? null
                      : () => _openReviewedBook(review),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: gold.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BookCover(
                          url: review.bookCover,
                          width: 46,
                          height: 68,
                          radius: 6,
                          heroTag: heroTag,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                review.bookTitle,
                                style: serif(20).copyWith(height: 1.15),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (review.bookAuthors.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  review.bookAuthors,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              if (review.rating > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '★' * review.rating.clamp(0, 5),
                                  style: const TextStyle(
                                    color: gold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_openingReviewId == review.id)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: gold,
                            ),
                          )
                        else
                          const Icon(
                            Icons.chevron_right,
                            color: muted,
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                ),
                if (review.feelings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final mood in review.feelings)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: gold.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            mood,
                            style: const TextStyle(
                              color: parchment,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (review.comment.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    review.comment.trim(),
                    style: const TextStyle(
                      color: parchment,
                      fontSize: 13.5,
                      height: 1.48,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (onRefresh == null) return list;
    return RefreshIndicator(
      color: gold,
      backgroundColor: panel,
      onRefresh: onRefresh,
      child: list,
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Keşfet', style: serif(30)),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: gold),
              tooltip: 'Arkadaş akışını yenile',
              onPressed: _loadingFriendsFeed ? null : _reloadFriendsFeed,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Topluluk'),
              Tab(text: 'Arkadaşlar'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StreamBuilder<List<Review>>(
              stream: _publicStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: gold),
                  );
                }

                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Topluluk incelemeleri şu an yüklenemedi.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ),
                  );
                }

                return _buildReviewList(
                  snapshot.data ?? const <Review>[],
                  emptyTitle: 'Henüz herkese açık bir inceleme yok',
                  emptySubtitle:
                      'Bir kitabı kaydederken görünürlüğü "Herkes" seçtiğinde incelemen burada okurlarla buluşur.',
                );
              },
            ),
            _buildFriendsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendsTab() {
    if (_loadingFriendsFeed) {
      return const Center(
        child: CircularProgressIndicator(color: gold),
      );
    }

    if (_friendsFeedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, color: muted, size: 36),
              const SizedBox(height: 10),
              const Text(
                'Arkadaş incelemeleri alınamadı.',
                textAlign: TextAlign.center,
                style: TextStyle(color: parchment),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _reloadFriendsFeed,
                child: const Text('Tekrar dene'),
              ),
            ],
          ),
        ),
      );
    }

    if (_friendIds.isEmpty) {
      return _buildReviewList(
        const <Review>[],
        emptyTitle: 'Henüz arkadaş eklemedin',
        emptySubtitle:
            'Davet kodu ile arkadaşlarını eklediğinde "Arkadaşlar" görünürlüğündeki kitap notları burada listelenir.',
        emptyAction: widget.onOpenFriendsTab == null
            ? null
            : OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: gold,
                  side: BorderSide(color: gold.withValues(alpha: 0.6)),
                ),
                onPressed: widget.onOpenFriendsTab,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Arkadaş ekle'),
              ),
      );
    }

    return _buildReviewList(
      _friendsReviews,
      emptyTitle: 'Arkadaşlarından paylaşılan inceleme yok',
      emptySubtitle:
          'Arkadaşların görünürlüğü "Arkadaşlar" veya "Herkes" olan bir yorum paylaştığında burada görünür.',
      onRefresh: _reloadFriendsFeed,
    );
  }
}
