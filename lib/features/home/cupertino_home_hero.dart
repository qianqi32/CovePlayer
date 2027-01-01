part of 'cupertino_home_components.dart';

Future<Color> coveCupertinoHeroSurfaceColor(
  BuildContext context,
  ImageProvider provider,
) async {
  final theme = Theme.of(context);
  final base = CoveCupertinoColors.background(context);
  final seedColor = await artworkAverageColor(provider);
  final extracted = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: theme.brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  return Color.lerp(base, extracted.surfaceContainer, .68)!;
}

class CoveCupertinoServerHero extends StatelessWidget {
  const CoveCupertinoServerHero({
    super.key,
    required this.server,
    required this.item,
    required this.background,
    required this.onOpen,
    this.onImageProvider,
  });

  final Server server;
  final MediaItem item;
  final Color background;
  final VoidCallback onOpen;
  final ValueChanged<ImageProvider>? onImageProvider;

  @override
  Widget build(BuildContext context) => AppleScopedCardButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    pressedOpacity: .9,
    onPressed: onOpen,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CoveCupertinoMediaImage(
          server: server,
          item: item,
          landscape: true,
          borderRadius: BorderRadius.zero,
          onImageProvider: onImageProvider,
        ),
        CoveCupertinoHeroOverlay(
          background: background,
          title: item.name,
          logo: item.logoImageTag == null ? null : _logo(context),
          metadata: _metadata(context),
          overview: item.overview,
        ),
      ],
    ),
  );

  Widget _logo(BuildContext context) {
    final image = MediaImageRequest.logo(
      server,
      item,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: CovePosterImage(
        imageUrl: image.uri.toString(),
        httpHeaders: image.headers,
        cacheKey: image.cacheKey,
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.contain,
        errorWidget: (_, _, _) => Text(
          item.name,
          maxLines: 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.rootTitle(context),
        ),
      ),
    );
  }

  Widget _metadata(BuildContext context) {
    final labelColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final textStyle = CoveTextStyle.caption1
        .of(context, emphasized: true)
        .copyWith(color: labelColor);
    final genre =
        item.genres.firstOrNull ??
        switch (item.type) {
          'Movie' => context.l10n.text('电影'),
          'Series' => context.l10n.text('剧集'),
          _ => null,
        };
    final metadata = <Widget>[
      if (item.rating case final rating?)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              CupertinoIcons.star_fill,
              size: 13,
              color: CupertinoColors.systemYellow,
            ),
            const SizedBox(width: 3),
            Text(rating.toStringAsFixed(1), style: textStyle),
          ],
        ),
      if (item.year case final year?) Text('$year', style: textStyle),
      if (genre != null) Text(genre, style: textStyle),
      if (item.officialRating?.trim() case final String officialRating
          when officialRating.isNotEmpty)
        DecoratedBox(
          decoration: ShapeDecoration(
            color: labelColor.withValues(alpha: .14),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            child: Text(officialRating, style: textStyle),
          ),
        ),
    ];
    return Semantics(
      label: [
        if (item.rating != null) '评分 ${item.rating!.toStringAsFixed(1)}',
        if (item.year != null) '${item.year}',
        ?genre,
        if (item.officialRating?.trim().isNotEmpty == true)
          item.officialRating!.trim(),
      ].join('，'),
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < metadata.length; index++) ...[
                if (index > 0) ...[
                  const SizedBox(width: 7),
                  Text('·', style: textStyle),
                  const SizedBox(width: 7),
                ],
                metadata[index],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoHeroOverlay extends StatelessWidget {
  const CoveCupertinoHeroOverlay({
    super.key,
    required this.background,
    required this.title,
    required this.metadata,
    this.logo,
    this.overview,
  });

  final Color background;
  final String title;
  final Widget metadata;
  final Widget? logo;
  final String? overview;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // 无黑影：图片后段直接沉入页面环境色，文字压在雾化色上（Capy 观感）。
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .40, .62, .82, 1],
            colors: [
              const Color(0x00000000),
              const Color(0x00000000),
              background.withValues(alpha: .55),
              background.withValues(alpha: .92),
              background,
            ],
          ),
        ),
      ),
      Positioned(
        left: CoveCupertinoTokens.pageHorizontalInset + 6,
        right: CoveCupertinoTokens.pageHorizontalInset + 6,
        bottom: 30,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                logo ??
                    Text(
                      title,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.rootTitle(context),
                    ),
                const SizedBox(height: 8),
                metadata,
                if (overview?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    overview!.trim(),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.status(context)
                        .copyWith(height: 1.25),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
