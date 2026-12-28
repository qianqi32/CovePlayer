part of 'cupertino_home_component_preview.dart';

extension _PublicHomeCards on CupertinoHomeComponentPreview {
  Widget _rankedArtwork(TmdbDiscoveryItem item, int index, bool landscape) {
    final image = _tmdbLandscape(item);
    if (!landscape || !component.showRank) return image;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.center,
                colors: [Color(0xAA000000), Color(0x00000000)],
              ),
            ),
          ),
          Positioned(
            left: 10,
            bottom: 5,
            child: Text(
              (index + 1).toString(),
              style: TextStyle(
                fontSize: 40 * _scale,
                height: 1,
                fontWeight: FontWeight.w800,
                color: CupertinoColors.white,
                letterSpacing: -1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stackedPoster(List<TmdbDiscoveryItem> items, int index) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var layer = 2; layer >= 0; layer--)
          if (index + layer < items.length)
            Positioned(
              left: layer * 6.0,
              right: layer * 6.0,
              top: (2 - layer) * 8.0,
              bottom: 0,
              child: Opacity(
                opacity: 1 - layer * .28,
                child: CupertinoPublicImage(
                  item: items[index + layer],
                  preferences: preferences,
                ),
              ),
            ),
      ],
    );
  }

  Widget _publicPlaylist(BuildContext context, List<TmdbDiscoveryItem> items) {
    final title =
        component.title ?? cupertinoHomeDataSourceLabel(component.dataSource);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onCategory == null
          ? null
          : () => onCategory!(
              HomeCategoryContent(
                HomeCategory(title, component.dataSource),
                publicItems: items,
                total: items.length,
              ),
            ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(child: _tmdbLandscape(items.first)),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x44000000), Color(0xDA000000)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 32),
                  Text(
                    title,
                    style: CoveCupertinoTypography.sectionTitle(context)
                        .copyWith(color: CupertinoColors.white),
                  ),
                  Text(
                    '${items.length} 部作品',
                    style: const TextStyle(
                      color: CupertinoColors.white,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final item in items.take(3))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: SizedBox(
                            width: 54,
                            height: 81,
                            child: CupertinoPublicImage(
                              item: item,
                              preferences: preferences,
                            ),
                          ),
                        ),
                      const Spacer(),
                      const Icon(
                        CupertinoIcons.chevron_right,
                        color: CupertinoColors.white,
                        size: 18,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _calendar(BuildContext context, List<HomeCategoryContent> entries) =>
      SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final entry = entries[index];
            final item = entry.publicItems.firstOrNull;
            final today =
                DateTime.now()
                    .toUtc()
                    .add(const Duration(hours: 8))
                    .weekday
                    .toString() ==
                entry.category.source.filterId;
            return CupertinoButton(
              padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
              borderRadius: BorderRadius.circular(32),
              color: today
                  ? CoveCupertinoColors.selectionAccent(context)
                        .withValues(alpha: .15)
                  : CupertinoColors.tertiarySystemFill.resolveFrom(context),
              onPressed: onCategory == null ? null : () => onCategory!(entry),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 50,
                    child: ClipOval(
                      child: item == null
                          ? const Icon(CupertinoIcons.calendar)
                          : CupertinoPublicImage(
                              item: item,
                              preferences: preferences,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    entry.category.title,
                    style: CoveCupertinoTypography.body(context),
                  ),
                ],
              ),
            );
          },
        ),
      );
  Widget _categoryRail(
    BuildContext context,
    List<HomeCategoryContent> entries,
  ) {
    if (entries.every(
      (entry) =>
          entry.category.source.tmdbQuery ==
          CupertinoHomeTmdbQuery.animationDay,
    )) {
      return _calendar(context, entries);
    }
    final wide = component.view == CupertinoHomeComponentView.categoryLandscape;
    final stack = component.view == CupertinoHomeComponentView.categoryStack;
    final width =
        (wide
            ? 200.0
            : stack
            ? 172.0
            : 116.0) *
        _scale;
    return SizedBox(
      height: wide
          ? width * 9 / 16
          : stack
          ? width * 1.14
          : width * 1.5,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final count = entry.media.length + entry.publicItems.length;
          Widget cover(int i) {
            if (entry.server != null) {
              return CoveCupertinoMediaImage(
                server: entry.server!,
                item: entry.media[i],
                landscape: wide,
              );
            }
            return wide
                ? _tmdbLandscape(entry.publicItems[i])
                : CupertinoPublicImage(
                    item: entry.publicItems[i],
                    preferences: preferences,
                  );
          }

          return SizedBox(
            width: width,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onCategory == null ? null : () => onCategory!(entry),
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: CupertinoColors.systemGrey5.resolveFrom(context),
                    ),
                    if (count == 0)
                      const Center(child: Icon(CupertinoIcons.folder_fill))
                    else if (!stack)
                      cover(0)
                    else
                      for (final i in [2, 1, 0])
                        if (i < count)
                          Positioned(
                            top: width * (i == 0 ? .06 : .13),
                            left:
                                width *
                                (i == 0
                                    ? .2
                                    : i == 1
                                    ? .03
                                    : .37),
                            width: width * .6,
                            height: width * .9,
                            child: Transform.rotate(
                              angle: i == 0
                                  ? 0
                                  : i == 1
                                  ? -.16
                                  : .16,
                              child: DecoratedBox(
                                decoration: const BoxDecoration(
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x44000000),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: ClipRSuperellipse(
                                  borderRadius: BorderRadius.circular(10),
                                  child: cover(i),
                                ),
                              ),
                            ),
                          ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x00000000),
                            Color(0x11000000),
                            Color(0xC0000000),
                          ],
                          stops: [0, .45, 1],
                        ),
                      ),
                    ),
                    if (entry.category.icon case final icon?)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0x66000000),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              cupertinoHomePageIconData(icon),
                              color: CupertinoColors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (component.showTitle)
                            Text(
                              entry.category.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: CupertinoColors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (stack)
                            Text(
                              '${entry.total} 项',
                              style: const TextStyle(
                                color: CupertinoColors.white,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
