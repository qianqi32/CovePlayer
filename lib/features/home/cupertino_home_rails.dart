part of 'cupertino_home_components.dart';

String coveCupertinoServerRailMetadata(
  MediaItem item, {
  required bool resume,
  required bool landscape,
  required bool showYear,
  required bool showRating,
}) {
  if (resume && item.type == 'Episode') {
    // Capy 继续观看卡的元数据格式：S1:E3 · 第 3 集（S:E + 集名）。
    final label = [
      if (item.parentIndexNumber != null && item.indexNumber != null)
        'S${item.parentIndexNumber}:E${item.indexNumber}'
      else ...[
        if (item.parentIndexNumber != null) 'S${item.parentIndexNumber}',
        if (item.indexNumber != null) 'E${item.indexNumber}',
      ],
      if (item.name.isNotEmpty) item.name,
    ].join(' · ');
    if (label.isNotEmpty) return label;
  }
  return [
    if (landscape) item.name,
    if (showYear && item.year != null) '${item.year}',
    if (showRating && item.rating != null)
      '★ ${item.rating!.toStringAsFixed(1)}',
  ].join(' · ');
}

class CoveCupertinoContentRail extends StatelessWidget {
  const CoveCupertinoContentRail({
    super.key,
    required this.count,
    required this.titleAt,
    required this.metadataAt,
    required this.imageAt,
    required this.onOpen,
    this.onOpenFrom,
    this.landscape = false,
    this.resume = false,
    this.hero = false,
    this.scale = 1,
    this.showTitle = true,
    this.showRank = false,
  });

  final int count;
  final String Function(int) titleAt;
  final String Function(int) metadataAt;
  final Widget Function(int) imageAt;
  final void Function(int) onOpen;
  final void Function(int, Rect)? onOpenFrom;
  final bool landscape;
  final bool resume;
  final bool hero;
  final double scale;
  final bool showTitle;
  final bool showRank;

  @override
  Widget build(BuildContext context) {
    final width = CoveCupertinoLayout.isAndroidPad(context) && !hero
        ? (landscape || resume ? 240.0 : 132.0) * scale
        : (hero
                  ? 300.0
                  : resume
                  ? (MediaQuery.sizeOf(context).width * .54)
                        .clamp(188.0, 232.0)
                        .toDouble()
                  : landscape
                  ? CoveCupertinoTokens.landscapeCardWidth
                  : CoveCupertinoTokens.posterCardWidth) *
              scale;
    final imageHeight = hero
        ? 190.0 * scale
        : width /
              (landscape || resume
                  ? CoveCupertinoTokens.landscapeAspectRatio
                  : CoveCupertinoTokens.posterAspectRatio);
    return SizedBox(
      height:
          imageHeight +
          (showTitle ? MediaQuery.textScalerOf(context).scale(20) * 2 + 22 : 0),
      child: ListView.separated(
        scrollCacheExtent: CovePosterImage.railCacheExtent,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, _) => SizedBox(
          width: landscape || resume || hero
              ? 12
              : CoveCupertinoTokens.posterCardSpacing,
        ),
        itemBuilder: (context, index) => SizedBox(
          width: width,
          child: Builder(
            builder: (cardContext) => AppleScopedCardButton(
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              onPressed: () {
                final box = cardContext.findRenderObject();
                final callback = onOpenFrom;
                if (callback != null && box is RenderBox && box.hasSize) {
                  callback(index, box.localToGlobal(Offset.zero) & box.size);
                } else {
                  onOpen(index);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: width,
                    height: imageHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        imageAt(index),
                        if (showRank)
                          Positioned(
                            left: 7,
                            top: 7,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: const Color(0xCC000000),
                                shape: RoundedSuperellipseBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  style: const TextStyle(
                                    color: CupertinoColors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (showTitle) ...[
                    const SizedBox(height: 8),
                    Text(
                      titleAt(index),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(
                            color: CoveCupertinoColors.primaryText(context),
                          ),
                    ),
                    Text(
                      metadataAt(index),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.caption1
                          .of(context)
                          .copyWith(
                            color: CoveCupertinoColors.secondaryText(context),
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoLibraryRail extends StatelessWidget {
  const CoveCupertinoLibraryRail({
    super.key,
    required this.server,
    required this.libraries,
    required this.onOpen,
    this.scale = 1,
    this.showTitle = true,
    this.showRank = false,
  });

  final Server server;
  final List<MediaItem> libraries;
  final ValueChanged<MediaItem>? onOpen;
  final double scale;
  final bool showTitle;
  final bool showRank;

  @override
  Widget build(BuildContext context) => SizedBox(
    height:
        (CoveCupertinoLayout.isAndroidPad(context) ? 135 : 124) * scale +
        (showTitle
            ? 14 +
                  MediaQuery.textScalerOf(context)
                          .scale(CoveTextStyle.footnote.size) *
                      CoveTextStyle.footnote.leading /
                      CoveTextStyle.footnote.size +
                  MediaQuery.textScalerOf(context)
                          .scale(CoveTextStyle.caption1.size) *
                      CoveTextStyle.caption1.leading /
                      CoveTextStyle.caption1.size
            : 0),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      itemCount: libraries.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final library = libraries[index];
        final count = library.recursiveItemCount;
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width:
                  (CoveCupertinoLayout.isAndroidPad(context) ? 240 : 188) *
                  scale,
              height:
                  (CoveCupertinoLayout.isAndroidPad(context) ? 135 : 124) *
                  scale,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CoveCupertinoMediaImage(
                      server: server,
                      item: library,
                      landscape: true,
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.thumbnailRadius,
                      ),
                    ),
                  ),
                  if (showRank && !showTitle)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: const Color(0xB3000000),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: CupertinoColors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (showTitle) ...[
              const SizedBox(height: 8),
              Text(
                showRank ? '${index + 1} ${library.name}' : library.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: CoveCupertinoColors.primaryText(context)),
              ),
              if (count != null)
                Text(
                  '$count 项',
                  maxLines: 1,
                  style: CoveTextStyle.caption1
                      .of(context)
                      .copyWith(
                        color: CoveCupertinoColors.secondaryText(context),
                      ),
                ),
            ],
          ],
        );
        return SizedBox(
          width:
              (CoveCupertinoLayout.isAndroidPad(context) ? 240 : 188) * scale,
          child: onOpen == null
              ? content
              : AppleScopedCardButton(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.zero,
                  alignment: Alignment.topLeft,
                  onPressed: () => onOpen!(library),
                  child: content,
                ),
        );
      },
    ),
  );
}
