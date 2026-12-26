import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/book.dart';

class BookCover extends StatelessWidget {
  final String url;
  final double width;
  final double height;
  final double radius;
  final Object? heroTag;

  const BookCover({
    super.key,
    required this.url,
    this.width = 48,
    this.height = 72,
    this.radius = 7,
    this.heroTag,
  });

  Widget _placeholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: gold.withValues(alpha: 0.25)),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.menu_book_outlined,
        color: gold,
        size: (width * 0.46).clamp(18.0, 38.0),
      ),
    );
  }

  Widget _buildContent() {
    final safeUrl = Book.normalizeCoverUrl(url);
    if (safeUrl.isEmpty) {
      return _placeholder();
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: muted.withValues(alpha: 0.2)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((radius - 0.8).clamp(0.0, radius)),
        child: Image.network(
          safeUrl,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _placeholder(),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return _placeholder();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent();
    if (heroTag == null) return content;
    return Hero(
      tag: heroTag!,
      child: content,
    );
  }
}
