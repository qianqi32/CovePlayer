part of 'media_rail.dart';

class _PosterRatingBadge extends StatelessWidget {
  const _PosterRatingBadge({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final isFluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    if (isFluentWindows) {
      final fg = isDark ? Colors.white : const Color(0xFF262626);
      return Container(
        constraints: const BoxConstraints(minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xC2141414) : const Color(0xF0FFFFFF),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.10),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF5B742)),
            const SizedBox(width: 2.5),
            Text(
              rating.toStringAsFixed(1),
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Colors.white,
      fontSize: 11,
      height: 1,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      constraints: const BoxConstraints(minWidth: 28, minHeight: 20),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .68),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .22),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        rating.toStringAsFixed(1),
        maxLines: 1,
        softWrap: false,
        style: textStyle,
      ),
    );
  }
}

/// Returns the stable grid ratio used by [MediaPosterCard] at a concrete
/// column width. The metadata allowance follows the rendered typography so a
/// two-line title and subtitle fit at every supported text scale.
double mediaPosterCardAspectRatioForWidth(
  BuildContext context,
  double width, {
  bool landscape = false,
}) {
  final imageHeight = landscape ? width * 9 / 16 : width * 1.5;
  final isFluentWindows =
      isWindowsDesktop &&
      CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
  final totalHeight =
      imageHeight +
      (isFluentWindows && !landscape
          ? 64.0
          : mediaPosterCardTextHeight(context));
  return width / totalHeight;
}

String _mediaCardSubtitle(
  MediaItem item, {
  required bool showProgress,
  bool showMediaType = true,
  bool showTechnicalTags = false,
  bool showRemainingTime = true,
  bool compactEpisodeCode = false,
  required CoveLocalizations l10n,
}) {
  final episodeLabel =
      item.parentIndexNumber != null && item.indexNumber != null
      ? 'S${item.parentIndexNumber}${compactEpisodeCode ? '' : ' · '}E${item.indexNumber}'
      : null;
  if (showRemainingTime &&
      showProgress &&
      item.runtimeTicks != null &&
      item.resumeTicks != null) {
    final remaining = item.runtimeTicks! - item.resumeTicks!;
    final minutes = (remaining / 600000000).ceil();
    if (minutes > 0) {
      final remainingText = l10n.format('剩余 {minutes} 分钟', {
        'minutes': minutes,
      });
      return episodeLabel != null
          ? '$episodeLabel · $remainingText'
          : remainingText;
    }
  }
  if (episodeLabel != null) {
    return episodeLabel;
  }
  final values = <String>[
    if (item.year != null) item.year.toString(),
    if (showMediaType && item.type == 'Movie') l10n.text('电影'),
    if (showMediaType && item.type == 'Series') l10n.text('剧集'),
    if (showTechnicalTags) ...item.technicalTags,
  ];
  return values.join(' · ');
}

/// A dense media row used when a page needs comparison-friendly scanning.
/// Keep the image and row height stable so loading and long titles do not
/// move neighboring content.

double mediaPosterCardTextHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return (78 * scale).clamp(78.0, 112.0).toDouble();
}
