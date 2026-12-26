import 'package:flutter/cupertino.dart';

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_home_card_button.dart';
import '../../ui/typography.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/tmdb_api.dart';
import '../servers/server.dart';
import 'cupertino_home_components.dart';
import 'cupertino_home_content_controller.dart';
import 'cupertino_home_page_management.dart';
import 'cupertino_public_home.dart';

class CupertinoHomeComponentPreview extends StatelessWidget {
  const CupertinoHomeComponentPreview({
    super.key,
    required this.component,
    required this.snapshot,
    this.preferences,
    this.onOpen,
    this.onResume,
    this.onOpenLibrary,
    this.onOpenTmdb,
    this.onCategory,
  });

  final CupertinoHomeComponentConfiguration component;
  final CupertinoHomeContentSnapshot? snapshot;
  final AppPreferences? preferences;
  final void Function(Server server, MediaItem item, {Rect? origin})? onOpen;
  final void Function(Server server, MediaItem item)? onResume;
  final void Function(Server server, MediaItem library)? onOpenLibrary;
  final ValueChanged<TmdbDiscoveryItem>? onOpenTmdb;
  final ValueChanged<HomeCategoryContent>? onCategory;

  @override
  Widget build(BuildContext context) {
    if (component.hidden) return _status(context, '此组件已隐藏');
    final value = snapshot;
    if (value == null || (value.isWaiting && !value.hasData)) {
      return const SizedBox(
        height: 116,
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (value.error != null) {
      return _status(
        context,
        value.error is TmdbApiException &&
                (value.error as TmdbApiException).message == 'TMDB 未配置'
            ? '请先配置 TMDB 访问令牌'
            : '内容加载失败',
      );
    }
    if (!value.hasData) return _status(context, '当前条件没有内容');
    if (value.categories.isNotEmpty) {
      return _categoryRail(context, value.categories);
    }
    if (value.resumeItems.isNotEmpty) {
      final rows = value.resumeItems;
      return _mediaRail(
        context,
        rows.first.server,
        rows.map((row) => row.item).toList(),
        landscape: true,
        origins: rows,
      );
    }
    if (value.statistics != null) {
      return _statistics(context, value.statistics!);
    }

    if (value.mediaItems.isNotEmpty) {
      final items = _arrangeLibraries(value.server!, value.mediaItems);
      if (items.isEmpty) return _status(context, '未选择可见媒体库');
      return _mediaView(context, value.server!, items);
    }
    return _tmdbView(context, value.tmdbItems);
  }

  List<MediaItem> _arrangeLibraries(Server server, List<MediaItem> items) {
    if (component.dataSource.serverSource !=
        CupertinoHomeComponentSource.libraries) {
      return items;
    }
    final configuredIds = component.libraryIds;
    if (configuredIds == null) {
      return server.arrangeLibraries(items, (library) => library.id);
    }
    final byId = {for (final item in items) item.id: item};
    return [
      for (final id in configuredIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Widget _mediaView(
    BuildContext context,
    Server server,
    List<MediaItem> items,
  ) => switch (component.view) {
    CupertinoHomeComponentView.hero => _mediaRail(
      context,
      server,
      items,
      hero: true,
    ),
    CupertinoHomeComponentView.landscape => _mediaRail(
      context,
      server,
      items,
      landscape: true,
    ),
    CupertinoHomeComponentView.poster => _mediaRail(context, server, items),
    CupertinoHomeComponentView.libraries => CoveCupertinoLibraryRail(
      server: server,
      libraries: items,
      onOpen: onOpenLibrary == null
          ? null
          : (library) => onOpenLibrary!(server, library),
      scale: _scale,
      showTitle: component.showTitle,
      showRank: component.showRank,
    ),
    CupertinoHomeComponentView.sideInfo => _sideInfo(
      context,
      items.length,
      (index) => items[index].name,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(server: server, item: items[index]),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.topInfo => _topInfo(
      context,
      items.length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.stack => _stack(
      context,
      items.take(8).length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.posterStack => _posterStack(
      context,
      items.length,
      (index) => items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => CoveCupertinoMediaImage(server: server, item: items[index]),
      (index) => onOpen?.call(server, items[index]),
    ),
    CupertinoHomeComponentView.playlist => _playlist(
      context,
      items.length,
      (index) => items[index].name,
      (index) => items[index].overview,
      (index) => CoveCupertinoMediaImage(
        server: server,
        item: items[index],
        landscape: true,
      ),
      (index) => onOpen?.call(server, items[index]),
      (index) => _mediaRail(context, server, items.skip(1).toList()),
    ),
    CupertinoHomeComponentView.categoryLandscape ||
    CupertinoHomeComponentView.categoryPoster ||
    CupertinoHomeComponentView.categoryStack ||
    CupertinoHomeComponentView.resumeAggregate ||
    CupertinoHomeComponentView.statistics => const SizedBox.shrink(),
  };

  Widget _tmdbView(
    BuildContext context,
    List<TmdbDiscoveryItem> items,
  ) => switch (component.view) {
    CupertinoHomeComponentView.hero => _tmdbRail(context, items, hero: true),
    CupertinoHomeComponentView.landscape => _tmdbRail(
      context,
      items,
      landscape: true,
    ),
    CupertinoHomeComponentView.poster ||
    CupertinoHomeComponentView.libraries => _tmdbRail(context, items),
    CupertinoHomeComponentView.sideInfo => _sideInfo(
      context,
      items.length,
      (index) => items[index].title,
      (index) => items[index].overview,
      (index) =>
          CupertinoPublicImage(item: items[index], preferences: preferences),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.topInfo => _topInfo(
      context,
      items.length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => items[index].overview,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.stack => _stack(
      context,
      items.take(8).length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.posterStack => _posterStack(
      context,
      items.length,
      (index) => items[index].title,
      (index) =>
          component.showYear ? items[index].date?.split('-').first : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) =>
          CupertinoPublicImage(item: items[index], preferences: preferences),
      (index) => onOpenTmdb?.call(items[index]),
    ),
    CupertinoHomeComponentView.playlist => _playlist(
      context,
      items.length,
      (index) => items[index].title,
      (index) => items[index].overview,
      (index) => _tmdbLandscape(items[index]),
      (index) => onOpenTmdb?.call(items[index]),
      (index) => _tmdbRail(context, items.skip(1).toList()),
    ),
    CupertinoHomeComponentView.categoryLandscape ||
    CupertinoHomeComponentView.categoryPoster ||
    CupertinoHomeComponentView.categoryStack ||
    CupertinoHomeComponentView.resumeAggregate ||
    CupertinoHomeComponentView.statistics => const SizedBox.shrink(),
  };

  Widget _topInfo(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => SizedBox(
    height: 292 * _scale,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) => SizedBox(
        width: 310 * _scale,
        child: AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 174 * _scale,
                width: double.infinity,
                child: image(index),
              ),
              const SizedBox(height: 9),
              if (component.showTitle)
                Text(
                  title(index),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: CupertinoColors.label.resolveFrom(context)),
                ),
              _metadata(context, year: year(index), rating: rating(index)),
              const SizedBox(height: 5),
              Text(
                overview(index)?.trim().isNotEmpty == true
                    ? overview(index)!
                    : '暂无简介',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _posterStack(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => SizedBox(
    height: 256 * _scale,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) => SizedBox(
        width: 132 * _scale,
        child: AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(width: double.infinity, child: image(index)),
              ),
              if (component.showTitle) ...[
                const SizedBox(height: 6),
                Text(
                  title(index),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: CupertinoColors.label.resolveFrom(context)),
                ),
              ],
              _metadata(context, year: year(index), rating: rating(index)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _playlist(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
    Widget Function(int) remainingRail,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (count > 0)
        AppleScopedCardButton(
          padding: EdgeInsets.zero,
          onPressed: () => onTap(0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 190 * _scale,
                width: double.infinity,
                child: image(0),
              ),
              if (component.showTitle) ...[
                const SizedBox(height: 8),
                Text(
                  title(0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                ),
              ],
              Text(
                overview(0)?.trim().isNotEmpty == true ? overview(0)! : '暂无简介',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
      if (count > 1) ...[const SizedBox(height: 8), remainingRail(count - 1)],
    ],
  );

  Widget _statistics(BuildContext context, ServerLibrarySummary summary) =>
      SizedBox(
        height: 110,
        child: Row(
          children: [
            _statistic(context, summary.movies, '电影'),
            _statistic(context, summary.series, '节目'),
            _statistic(context, summary.episodes, '集数'),
          ],
        ),
      );

  Widget _statistic(BuildContext context, int value, String label) => Expanded(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$value',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        Text(label, style: CoveCupertinoTypography.metadata(context)),
      ],
    ),
  );

  double get _scale => switch (component.cardSize) {
    CupertinoHomeCardSize.small => .82,
    CupertinoHomeCardSize.medium => 1,
    CupertinoHomeCardSize.large => 1.2,
  };

  Widget _categoryRail(
    BuildContext context,
    List<HomeCategoryContent> entries,
  ) {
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

  Widget _mediaRail(
    BuildContext context,
    Server server,
    List<MediaItem> items, {
    bool landscape = false,
    bool hero = false,
    List<HomeResumeItem>? origins,
  }) {
    Server originAt(int index) => origins?[index].server ?? server;
    final resume =
        component.dataSource.serverSource ==
        CupertinoHomeComponentSource.resume;
    return _rail(
      context,
      items.length,
      (index) => items[index].seriesName ?? items[index].name,
      (index) => component.showYear ? items[index].year?.toString() : null,
      (index) => component.showRating ? items[index].rating : null,
      (index) => resume && landscape
          ? Stack(
              fit: StackFit.expand,
              children: [
                CoveCupertinoResumeArtwork(
                  server: originAt(index),
                  item: items[index],
                  onResume: onResume == null
                      ? null
                      : () => onResume!(originAt(index), items[index]),
                ),
                if (origins != null)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: CupertinoServerPageIcon(
                      server: originAt(index),
                      size: 22,
                    ),
                  ),
              ],
            )
          : CoveCupertinoMediaImage(
              server: server,
              item: items[index],
              landscape: landscape || hero,
            ),
      (index) => onOpen?.call(originAt(index), items[index]),
      landscape: landscape,
      hero: hero,
      resume: resume && landscape,
      onOpenFrom: (index, origin) =>
          onOpen?.call(originAt(index), items[index], origin: origin),
      metadataAt: (index) => coveCupertinoServerRailMetadata(
        items[index],
        resume: resume,
        landscape: landscape,
        showYear: component.showYear,
        showRating: component.showRating,
      ),
    );
  }

  Widget _tmdbRail(
    BuildContext context,
    List<TmdbDiscoveryItem> items, {
    bool landscape = false,
    bool hero = false,
  }) => _rail(
    context,
    items.length,
    (index) => items[index].title,
    (index) => component.showYear ? items[index].date?.split('-').first : null,
    (index) => component.showRating ? items[index].rating : null,
    (index) => landscape || hero
        ? _tmdbLandscape(items[index])
        : CupertinoPublicImage(item: items[index], preferences: preferences),
    (index) => onOpenTmdb?.call(items[index]),
    landscape: landscape,
    hero: hero,
  );

  Widget _rail(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap, {
    required bool landscape,
    required bool hero,
    bool resume = false,
    void Function(int, Rect)? onOpenFrom,
    String Function(int)? metadataAt,
  }) => CoveCupertinoContentRail(
    count: count,
    titleAt: title,
    metadataAt:
        metadataAt ??
        (index) => [
          if (year(index)?.isNotEmpty == true) year(index)!,
          if (rating(index) != null) '★ ${rating(index)!.toStringAsFixed(1)}',
        ].join(' · '),
    imageAt: image,
    onOpen: onTap,
    onOpenFrom: onOpenFrom,
    landscape: landscape,
    resume: resume,
    hero: hero,
    scale: _scale,
    showTitle: component.showTitle,
    showRank: component.showRank,
  );

  Widget _sideInfo(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) overview,
    Widget Function(int) image,
    void Function(int) onTap,
  ) {
    final height = 154.0 * _scale;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) => SizedBox(
          width: 310 * _scale,
          child: AppleScopedCardButton(
            padding: EdgeInsets.zero,
            onPressed: () => onTap(index),
            child: Row(
              children: [
                SizedBox(
                  width: height * .64,
                  height: height,
                  child: image(index),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (component.showRank)
                        Text(
                          '#${index + 1}',
                          style: TextStyle(
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (component.showTitle)
                        Text(
                          title(index),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        overview(index)?.trim().isNotEmpty == true
                            ? overview(index)!
                            : '暂无简介',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stack(
    BuildContext context,
    int count,
    String Function(int) title,
    String? Function(int) year,
    double? Function(int) rating,
    Widget Function(int) image,
    void Function(int) onTap,
  ) => Column(
    children: [
      for (var index = 0; index < count; index++)
        AppleScopedCardButton(
          padding: const EdgeInsets.symmetric(vertical: 6),
          onPressed: () => onTap(index),
          child: Row(
            children: [
              SizedBox(width: 112, height: 68, child: image(index)),
              const SizedBox(width: 12),
              if (component.showRank)
                SizedBox(
                  width: 34,
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (component.showTitle)
                      Text(
                        title(index),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    _metadata(
                      context,
                      year: year(index),
                      rating: rating(index),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _tmdbLandscape(TmdbDiscoveryItem item) {
    final path = item.backdropPath ?? item.posterPath;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: path == null
          ? CupertinoPublicImage(item: item, preferences: preferences)
          : CovePosterImage(
              imageUrl: tmdbImageUrl(
                path,
                size: 'w780',
                preferences: preferences,
              )!,
              fit: BoxFit.cover,
              placeholder: (_, _) =>
                  CupertinoPublicImage(item: item, preferences: preferences),
              errorWidget: (_, _, _) =>
                  CupertinoPublicImage(item: item, preferences: preferences),
            ),
    );
  }

  Widget _metadata(BuildContext context, {String? year, double? rating}) {
    final values = [
      if (year != null && year.isNotEmpty) year,
      if (rating != null) '★ ${rating.toStringAsFixed(1)}',
    ];
    return values.isEmpty
        ? const SizedBox.shrink()
        : Text(
            values.join(' · '),
            maxLines: 1,
            style: CoveCupertinoTypography.metadata(context),
          );
  }

  Widget _status(BuildContext context, String message) => SizedBox(
    height: 116,
    child: Center(
      child: Text(message, style: CoveCupertinoTypography.status(context)),
    ),
  );
}
