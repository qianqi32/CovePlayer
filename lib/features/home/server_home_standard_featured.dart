part of 'server_home_page.dart';

class _FeaturedMetadata extends StatelessWidget {
  const _FeaturedMetadata({
    required this.item,
    required this.fields,
    required this.style,
    this.labelKey,
  });

  final MediaItem item;
  final List<String> fields;
  final TextStyle? style;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) => MediaExternalRatings(
    item: item,
    heroColor: style?.color ?? Colors.white,
    heroBuilder: (ratings) {
      final label = Text(
        [
          ...fields,
          if (ratings == null && (item.rating ?? 0) > 0)
            '★ ${item.rating!.toStringAsFixed(1)}',
        ].join(' · '),
        key: labelKey,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
      if (ratings == null) return label;
      if (fields.isEmpty) return ratings;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: label),
          const SizedBox(width: 10),
          Flexible(flex: 3, child: ratings),
        ],
      );
    },
  );
}

class _FeaturedMedia extends StatelessWidget {
  const _FeaturedMedia({
    required this.server,
    required this.item,
    required this.onTap,
    required this.onArtworkLoaded,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback onArtworkLoaded;

  static const _borderRadius = BorderRadius.all(Radius.circular(28));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = isWindowsDesktop
        ? const BorderRadius.all(Radius.circular(8))
        : _borderRadius;
    final metadata = <String>[
      if (item.year != null) '${item.year}',
      ...item.genres.take(2),
    ];
    final overview = item.overview?.trim();
    final image = item.backdropImageTag == null
        ? MediaImageRequest.primary(
            server,
            item,
            role: MediaImageRole.featuredHero,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : MediaImageRequest.backdrop(
            server,
            item,
            role: MediaImageRole.featuredHero,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    return Material(
      color: Colors.transparent,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CovePosterImage(
              imageUrl: image.uri.toString(),
              httpHeaders: image.headers,
              cacheKey: image.cacheKey,
              cacheManager: CoveImageCacheManager.instance,
              fit: BoxFit.cover,
              imageBuilder: (_, provider) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  onArtworkLoaded();
                });
                return Image(
                  image: provider,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                );
              },
              placeholder: (_, _) =>
                  ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
              errorWidget: (_, _, _) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  onArtworkLoaded();
                });
                return ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: Icon(Icons.movie_outlined, size: 48),
                  ),
                );
              },
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: isWindowsDesktop
                    ? const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        stops: [0, .54, 1],
                        colors: [
                          Color(0xD9000000),
                          Color(0x62000000),
                          Color(0x10000000),
                        ],
                      )
                    : LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        stops: const [0, .52, 1],
                        colors: [
                          Colors.black.withValues(alpha: .84),
                          Colors.black.withValues(alpha: .10),
                          Colors.black.withValues(alpha: .04),
                        ],
                      ),
              ),
            ),
            Positioned(
              left: isWindowsDesktop ? 28 : 20,
              right: isWindowsDesktop ? 44 : 20,
              bottom: isWindowsDesktop ? 24 : 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: isWindowsDesktop ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (isWindowsDesktop
                                ? theme.textTheme.headlineSmall
                                : theme.textTheme.titleLarge)
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                  ),
                  if (metadata.isNotEmpty ||
                      item.rating != null ||
                      item.tmdbId != null) ...[
                    const SizedBox(height: 7),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: Colors.black.withValues(alpha: .36),
                        shape: StadiumBorder(
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: .28),
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: _FeaturedMetadata(
                          item: item,
                          fields: metadata,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white.withValues(alpha: .88),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (isWindowsDesktop &&
                      overview != null &&
                      overview.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Text(
                        overview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: .78),
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
