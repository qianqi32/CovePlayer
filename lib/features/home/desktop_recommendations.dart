part of 'server_home_page.dart';

class _DesktopRecommendations extends StatelessWidget {
  const _DesktopRecommendations({
    required this.server,
    required this.recommended,
    required this.episodes,
    required this.onOpen,
    required this.gutter,
  });
  final Server server;
  final MediaSwrController<List<MediaItem>> recommended, episodes;
  final ValueChanged<MediaItem> onOpen;
  final double gutter;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([recommended, episodes]),
    builder: (context, _) {
      final ranked =
          (recommended.data ?? const <MediaItem>[])
              .where((item) => item.rating != null)
              .toList()
            ..sort((a, b) => b.rating!.compareTo(a.rating!));
      final days = <int, List<MediaItem>>{};
      for (final item in episodes.data ?? const <MediaItem>[]) {
        final date = DateTime.tryParse(item.premiereDate ?? '');
        if (date != null) (days[date.weekday] ??= []).add(item);
      }
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ranked.isNotEmpty) ...[
              _heading(context, '推荐口碑榜'),
              SizedBox(
                height: 168,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ranked.length.clamp(0, 10),
                  separatorBuilder: (_, _) => const SizedBox(width: 20),
                  itemBuilder: (_, index) {
                    final item = ranked[index];
                    final image = MediaImageRequest.bestAvailable(
                      server,
                      item,
                      landscape: false,
                      role: MediaImageRole.poster,
                      quality: AppDisplayLayoutScope.imageQualityOf(context),
                    );
                    return InkWell(
                      onTap: () => onOpen(item),
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 292,
                        child: Row(
                          spacing: 16,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: SizedBox(
                                width: 112,
                                height: 168,
                                child: CovePosterImage(
                                  imageUrl: image.uri.toString(),
                                  httpHeaders: image.headers,
                                  cacheKey: image.cacheKey,
                                  cacheManager: CoveImageCacheManager.instance,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      const Icon(Icons.movie_outlined),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                spacing: 6,
                                children: [
                                  Text(
                                    (index + 1).toString().padLeft(2, '0'),
                                    style: TextStyle(
                                      fontSize: 50,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      height: 1,
                                      fontWeight: FontWeight.w900,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: .24),
                                    ),
                                  ),
                                  Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      height: 1.2,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    '★ ${item.rating!.toStringAsFixed(1)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    [
                                      ?item.year?.toString(),
                                      item.genres.firstOrNull ??
                                          (item.isSeries ? '剧集' : '电影'),
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            if (days.isNotEmpty) ...[
              _heading(context, '追剧日历'),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: 7,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, index) =>
                      _day(context, index, days[index + 1] ?? const []),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
  Widget _heading(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
  Widget _day(BuildContext context, int index, List<MediaItem> items) {
    final images = items
        .take(3)
        .map(
          (item) => MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: false,
            role: MediaImageRole.episode,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          ),
        )
        .toList();
    return InkWell(
      borderRadius: BorderRadius.circular(40),
      onTap: items.isEmpty
          ? null
          : () => showDialog<void>(
              context: context,
              builder: (ctx) => SimpleDialog(
                children: [
                  for (final item in items)
                    SimpleDialogOption(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onOpen(item);
                      },
                      child: Text(item.title),
                    ),
                ],
              ),
            ),
      child: CoveDesktopSurface(
        radius: 40,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          spacing: 10,
          children: [
            Text('周${'一二三四五六日'[index]}'),
            if (images.isNotEmpty)
              SizedBox(
                width: 68,
                child: Stack(
                  children: [
                    for (final (i, image) in images.indexed)
                      Positioned(
                        left: i * 13,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 42,
                            height: 62,
                            child: CovePosterImage(
                              imageUrl: image.uri.toString(),
                              httpHeaders: image.headers,
                              cacheKey: image.cacheKey,
                              cacheManager: CoveImageCacheManager.instance,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => const Icon(Icons.tv),
                            ),
                          ),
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

class _DesktopHomeFeed extends StatelessWidget {
  const _DesktopHomeFeed({
    required this.canvas,
    required this.fadeFromHero,
    required this.child,
  });
  final Color canvas;
  final bool fadeFromHero;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (fadeFromHero)
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 120,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [canvas, canvas.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
          ),
          child: child,
        ),
      ),
    ],
  );
}
