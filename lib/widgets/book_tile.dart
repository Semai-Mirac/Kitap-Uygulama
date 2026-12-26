import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/book.dart';
import 'book_cover.dart';

class BookTile extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final bool inLibrary;
  final bool busy;
  final Object? heroTag;

  const BookTile(
    this.book,
    this.onTap, {
    super.key,
    this.inLibrary = false,
    this.busy = false,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final clampedRating = book.rating.clamp(0, 5);
    final displayedMoods =
        inLibrary ? const <String>[] : book.feelings.take(2).toList();
    final extraMoodCount =
        !inLibrary && book.feelings.length > 2 ? book.feelings.length - 2 : 0;

    final isReadingShelf = !inLibrary && book.status == 'reading';
    final currentPage = book.currentPage ?? 0;
    final totalPages = book.pageCount;
    final hasProgressNumbers =
        isReadingShelf && (currentPage > 0 || (totalPages != null && totalPages > 0));
    final double progressValue =
        (totalPages != null && totalPages > 0)
            ? (currentPage / totalPages).clamp(0.0, 1.0)
            : (currentPage > 0 ? 0.15 : 0.0);

    return Card(
      color: panel,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookCover(
                url: book.cover,
                width: 48,
                height: 72,
                radius: 7,
                heroTag: heroTag ?? 'book-cover-${book.id}',
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            book.title,
                            style: serif(20).copyWith(height: 1.15),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (busy) ...[
                          const SizedBox(width: 8),
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: gold,
                              ),
                            ),
                          ),
                        ] else if (clampedRating > 0) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '★' * clampedRating,
                                style: const TextStyle(
                                  color: gold,
                                  fontSize: 12.5,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (book.authors.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        book.authors,
                        style: const TextStyle(color: muted, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (inLibrary || displayedMoods.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (inLibrary)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: gold.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: gold.withValues(alpha: 0.5),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.bookmark_added_outlined,
                                    size: 13,
                                    color: gold,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Kütüphanende',
                                    style: TextStyle(
                                      color: gold,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final mood in displayedMoods)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: 0.45),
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
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          if (extraMoodCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '+$extraMoodCount',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (isReadingShelf) ...[
                      const SizedBox(height: 8),
                      if (hasProgressNumbers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            totalPages != null && totalPages > 0
                                ? '$currentPage / $totalPages sayfa (%${(progressValue * 100).round()})'
                                : '$currentPage. sayfada',
                            style: const TextStyle(
                              color: muted,
                              fontSize: 11.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progressValue,
                          minHeight: 3.5,
                          backgroundColor: ink.withValues(alpha: 0.7),
                          valueColor:
                              const AlwaysStoppedAnimation<Color>(gold),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
