import '../../ui/surface.dart';

import 'package:flutter/material.dart' show Theme;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_localizations.dart';
import '../../ui/typography.dart';
import 'media_brand_icons.dart';

class CupertinoDetailScrollController extends ScrollController {
  final identityKey = GlobalKey();

  double? _fadeStart;

  double get titleProgress {
    final start = _fadeStart;
    if (!hasClients || start == null) return 0;
    return ((offset - start) / 36).clamp(0.0, 1.0);
  }

  void measureAfterLayout(double barBottom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!hasClients) return;
      final identity = identityKey.currentContext?.findRenderObject();
      if (identity is! RenderBox || !identity.attached || !identity.hasSize) {
        return;
      }
      final viewport = RenderAbstractViewport.of(identity);
      final start = viewport.getOffsetToReveal(identity, 0).offset - barBottom;
      if (_fadeStart == start) return;
      _fadeStart = start;
      notifyListeners();
    });
  }
}

class CupertinoDetailNavigation extends StatelessWidget {
  const CupertinoDetailNavigation({
    super.key,
    required this.controller,
    required this.title,
    required this.background,
    required this.onMedia,
    this.navigationThumbnail,
  });
  final CupertinoDetailScrollController controller;
  final String title;
  final Color background;
  final bool onMedia;
  final Widget? navigationThumbnail;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    controller.measureAfterLayout(top + 60);
    final inset =
        CoveCupertinoLayout.pageHorizontalInset(context) +
        CoveCupertinoTokens.controlSize +
        12;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: top + 88,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, child) {
          final t = controller.titleProgress;
          return IgnorePointer(
            ignoring: t <= .02,
            child: Opacity(
              opacity: t,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              (onMedia ? CupertinoColors.black : background)
                                  .withValues(alpha: .55),
                              background.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: top + 8,
                    left: inset,
                    right: inset,
                    child: Center(
                      child: Transform.translate(
                        offset: Offset(0, (1 - t) * 8),
                        child: Transform.scale(
                          scale: .94 + .06 * t,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        child: _title(context),
      ),
    );
  }

  Widget _title(BuildContext context) => GestureDetector(
    onTap: () => controller.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    ),
    child: CoveCupertinoFloatingSurface(
      style: onMedia
          ? CoveCupertinoFloatingSurfaceStyle.onMedia
          : CoveCupertinoFloatingSurfaceStyle.neutral,
      allowLargeCorners: true,
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: CoveCupertinoTokens.controlSize,
        child: Padding(
          padding: EdgeInsets.only(
            left: navigationThumbnail == null ? 14 : 5,
            right: 14,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (navigationThumbnail != null) ...[
                ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 22,
                    height: 30,
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0x55FFFFFF),
                        width: .5,
                      ),
                    ),
                    child: navigationThumbnail,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.navigationTitle(context)
                      .copyWith(
                        color: onMedia
                            ? CupertinoColors.white
                            : CupertinoColors.label.resolveFrom(context),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CupertinoDetailTechBadge {
  const CupertinoDetailTechBadge({
    required this.label,
    this.highlighted = false,
  });

  final String label;
  final bool highlighted;
}

class CupertinoDetailRatingBadge {
  const CupertinoDetailRatingBadge({
    required this.source,
    this.value,
    this.onTap,
  });

  final CupertinoRatingSource source;
  final String? value;
  final VoidCallback? onTap;
}

enum CupertinoRatingSource {
  tmdb,
  imdb,
  rottenTomatoes,
  douban,
  tvdb,
  trakt,
  letterboxd,
}

class CupertinoDetailIdentity extends StatelessWidget {
  const CupertinoDetailIdentity({
    super.key,
    required this.title,
    this.titleWidget,
    this.year,
    this.duration,
    this.officialRating,
    this.genres = const [],
    this.secondaryMetadata,
    this.techBadges = const [],
    this.titleStyle,
    this.metadataStyle,
    this.genreStyle,
    this.titleMetadataSpacing = 16,
    this.metadataGenreSpacing = 8,
  });

  final String title;
  final Widget? titleWidget;
  final String? year;
  final String? duration;
  final String? officialRating;
  final List<String> genres;
  final List<String>? secondaryMetadata;
  final List<CupertinoDetailTechBadge> techBadges;

  // Optional so the public-detail callers retain their existing presentation.
  final TextStyle? titleStyle;
  final TextStyle? metadataStyle;
  final TextStyle? genreStyle;
  final double titleMetadataSpacing;
  final double metadataGenreSpacing;

  @override
  Widget build(BuildContext context) {
    final primaryColor = CoveCupertinoColors.primaryText(context);
    final secondaryColor = CoveCupertinoColors.secondaryText(context);
    final metadata = [
      if (secondaryMetadata == null &&
          techBadges.isEmpty &&
          year?.isNotEmpty == true)
        year!,
      if (secondaryMetadata == null &&
          techBadges.isEmpty &&
          duration?.isNotEmpty == true)
        duration!,
    ];
    final effectiveMetaStyle =
        metadataStyle ??
        CoveTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(
              color: primaryColor.withValues(alpha: 0.90),
              fontFeatures: const [FontFeature.tabularFigures()],
            );
    final hasFirstRow =
        metadata.isNotEmpty || officialRating?.trim().isNotEmpty == true;
    final hasSecondRow =
        techBadges.isNotEmpty || secondaryMetadata?.isNotEmpty == true;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        titleWidget ??
            Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style:
                  titleStyle ??
                  CoveTextStyle.pageTitle
                      .of(context, emphasized: true)
                      .copyWith(color: primaryColor),
            ),
        if (hasFirstRow || hasSecondRow || genres.isNotEmpty)
          SizedBox(height: titleMetadataSpacing),
        if (hasFirstRow)
          DefaultTextStyle(
            style: effectiveMetaStyle,
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (var index = 0; index < metadata.length; index++) ...[
                  if (index > 0) const Text('·'),
                  Text(metadata[index]),
                ],
                if (officialRating?.trim().isNotEmpty == true) ...[
                  if (metadata.isNotEmpty) const Text('·'),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: primaryColor.withValues(alpha: .12),
                      shape: const RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.all(Radius.circular(1000)),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      child: Text(
                        officialRating!.trim(),
                        style: effectiveMetaStyle.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          height: 1.15,
                          color: primaryColor.withValues(alpha: 0.94),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (hasSecondRow) ...[
          if (hasFirstRow) const SizedBox(height: 8),
          DefaultTextStyle(
            style: effectiveMetaStyle.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: primaryColor.withValues(alpha: 0.92),
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 5,
              children: techBadges.isNotEmpty
                  ? [
                      for (final badge in techBadges)
                        badge.highlighted
                            ? DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: primaryColor.withValues(alpha: .14),
                                  shape: const RoundedSuperellipseBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(8),
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5.5,
                                    vertical: 1.5,
                                  ),
                                  child: Text(
                                    badge.label,
                                    style: effectiveMetaStyle.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                      color: primaryColor,
                                    ),
                                  ),
                                ),
                              )
                            : Text(badge.label),
                    ]
                  : [
                      for (
                        var index = 0;
                        index < secondaryMetadata!.length;
                        index++
                      )
                        Text(secondaryMetadata![index]),
                    ],
            ),
          ),
        ],
        if (genres.isNotEmpty) ...[
          SizedBox(height: metadataGenreSpacing),
          Text(
            genres.take(4).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style:
                genreStyle ??
                CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: secondaryColor),
          ),
        ],
      ],
    );
  }
}

List<Widget> cupertinoDetailSummary({
  String? overview,
  String? contextPrefix,
  String? tagline,
  List<CupertinoDetailRatingBadge> badges = const [],
  num? rating,
}) {
  final ratings = [
    ...badges,
    if (rating != null && rating > 0)
      CupertinoDetailRatingBadge(
        source: CupertinoRatingSource.tmdb,
        value: rating.toStringAsFixed(1),
      ),
  ];
  return [
    if (overview != null && overview.isNotEmpty) ...[
      const SizedBox(height: 12),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: CupertinoDetailOverview(
            overview: overview,
            contextPrefix: contextPrefix,
            tagline: tagline,
          ),
        ),
      ),
    ],
    if (ratings.isNotEmpty) ...[
      const SizedBox(height: 12),
      CupertinoDetailRatingsRow(badges: ratings),
    ],
  ];
}

class CupertinoDetailOverview extends StatelessWidget {
  const CupertinoDetailOverview({
    super.key,
    required this.overview,
    this.contextPrefix,
    this.tagline,
  });

  final String overview;
  final String? contextPrefix;
  final String? tagline;

  @override
  Widget build(BuildContext context) {
    final prefix = contextPrefix?.trim();
    final quote = tagline?.trim();
    Widget summary(BuildContext context, {required bool preview}) {
      final foreground = CoveCupertinoColors.primaryText(context);
      return Text.rich(
        TextSpan(
          children: [
            if (prefix != null && prefix.isNotEmpty)
              TextSpan(
                text: '$prefix ',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            TextSpan(text: overview),
          ],
        ),
        style: (preview ? CoveTextStyle.footnote : CoveTextStyle.body)
            .of(context)
            .copyWith(height: 1.5, color: foreground.withValues(alpha: .9)),
        maxLines: preview ? 3 : null,
        overflow: preview ? TextOverflow.ellipsis : TextOverflow.visible,
      );
    }

    return Semantics(
      button: true,
      label: context.l10n.text('简介'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showCoveAdaptiveSheet<void>(
          context,
          builder: (sheetContext) => CoveModalSheetContent(
            title: sheetContext.l10n.text('简介'),
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (quote != null && quote.isNotEmpty) ...[
                  Text(
                    '“$quote”',
                    style: CoveTextStyle.footnote.of(sheetContext),
                  ),
                  const SizedBox(height: 10),
                ],
                summary(sheetContext, preview: false),
              ],
            ),
          ),
        ),
        child: summary(context, preview: true),
      ),
    );
  }
}

class CupertinoDetailRatingsRow extends StatelessWidget {
  const CupertinoDetailRatingsRow({
    super.key,
    required this.badges,
    this.textColor,
  });

  final List<CupertinoDetailRatingBadge> badges;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    final primaryText = textColor ?? CoveCupertinoColors.primaryText(context);
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          for (final badge in badges)
            _RatingBadgeItem(badge: badge, textColor: primaryText),
        ],
      ),
    );
  }
}

class _RatingBadgeItem extends StatelessWidget {
  const _RatingBadgeItem({required this.badge, required this.textColor});

  final CupertinoDetailRatingBadge badge;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildMark(),
        if (badge.value?.trim().isNotEmpty == true) ...[
          const SizedBox(width: 5),
          Text(
            badge.value!.trim(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textColor.withValues(alpha: 0.92),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    if (badge.onTap == null) return content;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      minimumSize: Size.zero,
      onPressed: badge.onTap,
      child: content,
    );
  }

  Widget _buildMark() {
    final providerKey = switch (badge.source) {
      CupertinoRatingSource.tmdb => 'tmdb',
      CupertinoRatingSource.imdb => 'imdb',
      CupertinoRatingSource.rottenTomatoes => 'rottentomatoes',
      CupertinoRatingSource.douban => 'douban',
      CupertinoRatingSource.tvdb => 'tvdb',
      CupertinoRatingSource.trakt => 'trakt',
      CupertinoRatingSource.letterboxd => 'letterboxd',
    };
    return MediaBrandIcon(providerKey: providerKey, size: 16);
  }
}

class CupertinoResourceEmpty extends StatelessWidget {
  const CupertinoResourceEmpty({super.key, required this.connected});
  final bool connected;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
      borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(
            CupertinoIcons.tray,
            color: CoveCupertinoColors.secondaryText(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text('暂无可播放资源'),
                  style: CoveCupertinoTypography.body(context),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.text(connected ? '未找到其他版本' : '连接服务器后可自动匹配可播源'),
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class CupertinoDetailRail extends StatelessWidget {
  const CupertinoDetailRail({
    super.key,
    required this.title,
    required this.count,
    required this.builder,
    this.height,
  });
  final String title;
  final int count;
  final IndexedWidgetBuilder builder;
  final double? height;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.l10n.text(title),
        style: CoveCupertinoTypography.sectionTitle(context),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height:
            height ??
            CoveCupertinoTokens.posterCardWidth /
                    CoveCupertinoTokens.posterAspectRatio +
                48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: builder,
        ),
      ),
    ],
  );
  static double peopleHeight(BuildContext context) =>
      84 +
      46 * (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.8);
}

Widget cupertinoCredit(
  BuildContext context, {
  required String name,
  required String? subtitle,
  required Widget? image,
  required VoidCallback? onPressed,
}) {
  return SizedBox(
    width: 82,
    child: CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Column(
        children: [
          SizedBox(
            width: 78,
            height: 78,
            child: ClipOval(
              child:
                  image ??
                  ColoredBox(
                    color: CupertinoColors.white.withValues(alpha: 0.08),
                    child: Icon(
                      CupertinoIcons.person_fill,
                      size: 28,
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                  ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(
                  fontWeight: FontWeight.w700,
                  color: CoveCupertinoColors.primaryText(context),
                ),
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CoveTextStyle.caption2
                  .of(context)
                  .copyWith(color: CoveCupertinoColors.secondaryText(context)),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget cupertinoArtworkRail(
  int count,
  IndexedWidgetBuilder builder, {
  ValueChanged<int>? onTap,
}) => CupertinoDetailRail(
  title: '艺术图',
  height: 120,
  count: count,
  builder: (context, index) => AspectRatio(
    aspectRatio: 16 / 9,
    child: ClipRSuperellipse(
      borderRadius: BorderRadius.circular(14),
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onTap == null ? null : () => onTap(index),
        child: SizedBox.expand(child: builder(context, index)),
      ),
    ),
  ),
);
Widget cupertinoRelatedPoster(
  BuildContext context, {
  required String title,
  required Widget image,
  required VoidCallback onTap,
  String? year,
}) => SizedBox(
  width: CoveCupertinoTokens.posterCardWidth,
  child: CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(12),
            child: image,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: CoveCupertinoColors.primaryText(context)),
        ),
        if (year != null)
          Text(year, style: CoveCupertinoTypography.metadata(context)),
      ],
    ),
  ),
);

Widget cupertinoResourceCard(
  BuildContext context, {
  required Widget child,
  required VoidCallback? onPressed,
  bool selected = false,
  bool compact = false,
  String? label,
}) {
  final scheme = Theme.of(context).colorScheme;
  final card = DecoratedBox(
    decoration: ShapeDecoration(
      color: CoveSurfaceLevel.card.colorOf(scheme),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(18),
        side: selected
            ? BorderSide(
                color: CoveCupertinoColors.primaryText(context),
                width: 1.8,
              )
            : BorderSide.none,
      ),
    ),
    child: Padding(padding: const EdgeInsets.all(10), child: child),
  );
  return Semantics(
    selected: selected,
    label: label,
    child: Padding(
      padding: EdgeInsets.only(bottom: compact ? 10 : 0),
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        alignment: Alignment.topLeft,
        onPressed: onPressed,
        child: SizedBox(
          width: double.infinity,
          height: compact ? null : double.infinity,
          child: card,
        ),
      ),
    ),
  );
}

Widget cupertinoEpisodeCard(
  BuildContext context, {
  required int number,
  required String name,
  required String metadata,
  required String? overview,
  required Widget image,
  required bool selected,
  required double width,
  required VoidCallback onPressed,
  bool compact = false,
}) {
  final imageWidth = compact
      ? (width * .44).clamp(0.0, 420.0).toDouble()
      : width;
  final imageInner = ClipRSuperellipse(
    borderRadius: BorderRadius.circular(
      selected ? 14 : CoveCupertinoTokens.thumbnailRadius,
    ),
    child: image,
  );
  final artwork = SizedBox(
    width: imageWidth,
    height: imageWidth / CoveCupertinoTokens.landscapeAspectRatio,
    child: selected
        ? DecoratedBox(
            decoration: ShapeDecoration(
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: CoveCupertinoColors.primaryText(context),
                  width: 2,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: imageInner,
            ),
          )
        : imageInner,
  );
  final information = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name.isEmpty ? 'E$number' : 'E$number. $name',
        maxLines: compact ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: CoveCupertinoTypography.body(context),
      ),
      if (metadata.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          metadata,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.metadata(context),
        ),
      ],
      if (overview?.isNotEmpty == true) ...[
        const SizedBox(height: 6),
        Text(
          overview!,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.metadata(context)
              .copyWith(height: 1.35),
        ),
      ],
    ],
  );
  final content = compact
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            artwork,
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: information,
              ),
            ),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [artwork, const SizedBox(height: 8), information],
        );
  return SizedBox(
    width: width,
    child: Semantics(
      selected: selected,
      child: CupertinoButton(
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        alignment: Alignment.topLeft,
        onPressed: onPressed,
        child: content,
      ),
    ),
  );
}
