import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/mdblist/mdblist_service.dart';
import '../../core/mdblist/mdblist_models.dart';
import 'cupertino_detail_components.dart';
import 'media_item.dart';
import 'media_rating_snapshot_store.dart';
import 'douban_public_rating.dart';
import 'tmdb_api.dart';

class MediaExternalRatings extends StatefulWidget {
  const MediaExternalRatings({
    super.key,
    required this.item,
    this.serverId = '',
    this.builder,
    this.poster,
    this.heroBuilder,
    this.heroColor = Colors.white,
    this.tmdb,
  });
  final String serverId;
  final MediaItem item;
  final TmdbClient? tmdb;
  final Widget Function(List<CupertinoDetailRatingBadge>)? builder;
  final Widget Function(double)? poster;
  final Widget Function(Widget? ratings)? heroBuilder;
  final Color heroColor;
  @override
  State<MediaExternalRatings> createState() => _RatingsState();
}

class _RatingsState extends State<MediaExternalRatings> {
  final service = MdblistService.shared;
  List<MdblistRating> values = const [];
  bool painted = false;
  int generation = 0;
  final store = MediaRatingSnapshotStore.shared;
  List<String> get keys => store.keys(widget.serverId, widget.item);
  void _merge(int run, List<MdblistRating> result) {
    if (!mounted || generation != run || result.isEmpty) return;
    store.merge(keys, result);
    setState(() => values = keys.isEmpty ? result : store.read(keys));
  }

  bool get _loadOnPaint => widget.poster != null || widget.heroBuilder != null;
  @override
  void initState() {
    super.initState();
    service.addListener(_reload);
    values = store.read(keys);
    if (!_loadOnPaint) _load();
  }

  @override
  void didUpdateWidget(MediaExternalRatings old) {
    super.didUpdateWidget(old);
    if (widget.item.id != old.item.id ||
        widget.serverId != old.serverId ||
        widget.item.tmdbId != old.item.tmdbId ||
        widget.item.type != old.item.type) {
      painted = false;
      values = store.read(keys);
      generation++;
      if (!_loadOnPaint) _load();
    }
  }

  @override
  void dispose() {
    service.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    setState(() {
      values = store.read(keys);
      painted = false;
      generation++;
    });
    if (!_loadOnPaint) _load();
  }

  Future<void> _baseline(MediaItem item, int run) async {
    try {
      final info = await widget.tmdb!
          .media(item)
          .timeout(const Duration(seconds: 6));
      if (mounted && run == generation && info != null) {
        final score = info.voteAverage;
        if (score != null && score > 0) {
          _merge(run, [MdblistRating('tmdb', score * 10, null)]);
        }
      }
    } on Exception {
      return;
    }
  }

  Future<void> _load() async {
    if (!mounted || painted) return;
    painted = true;
    final item = widget.item;
    if (!const {'Movie', 'Series'}.contains(item.type)) return;
    final run = ++generation;
    final fresh = store
        .read(keys, age: MediaRatingSnapshotStore.fresh)
        .map((e) => e.source)
        .toSet();
    final douban = item.providerIds.entries
        .where((e) => e.key.toLowerCase() == 'douban')
        .firstOrNull
        ?.value;
    if (!_loadOnPaint && douban != null && !fresh.contains('douban')) {
      unawaited(
        DoubanPublicRating.lookup(douban, item.isSeries).then((v) {
          if (v != null) _merge(run, [v]);
        }),
      );
    }
    final id = int.tryParse(item.tmdbId ?? '');
    if (id == null || id <= 0) return;
    if (!fresh.contains('tmdb')) {
      if ((item.rating ?? 0) > 0) {
        store.merge(keys, [MdblistRating('tmdb', item.rating! * 10, null)]);
      } else if (widget.tmdb != null) {
        unawaited(_baseline(item, run));
      }
    }
    if (fresh.contains('imdb')) return;
    final result = await service.ratings(
      item.isSeries ? 'show' : 'movie',
      id,
      visible: _loadOnPaint,
    );
    _merge(run, result);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final poster = widget.poster;
    if (poster != null) {
      if ((item.rating ?? 0) > 0) return poster(item.rating!);
      final external = values
          .where((e) => e.source == 'tmdb' || e.source == 'imdb')
          .firstOrNull;
      if (external == null) {
        return _OnPaint(
          key: ValueKey((item.tmdbId, generation)),
          onPaint: _load,
        );
      }
      return poster(external.score / 10);
    }
    final hero = widget.heroBuilder;
    if (hero != null) {
      if (values.isEmpty) {
        return _OnPaint(
          key: ValueKey((item.tmdbId, generation)),
          onPaint: _load,
          child: hero(null),
        );
      }
      // 轮播整页点击进入详情，评分仅展示，避免抢占点击和横滑手势。
      return hero(
        IgnorePointer(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: CupertinoDetailRatingsRow(
              badges: ratingBadges(item, values),
              textColor: widget.heroColor,
            ),
          ),
        ),
      );
    }
    final badges = ratingBadges(item, values);
    if (badges.isEmpty) return const SizedBox.shrink();
    return widget.builder?.call(badges) ??
        CupertinoDetailRatingsRow(badges: badges);
  }
}

List<CupertinoDetailRatingBadge> ratingBadges(
  MediaItem item,
  List<MdblistRating> values, [
  double? tmdbScore,
]) {
  final baseline = (item.rating ?? 0) > 0 ? item.rating : tmdbScore;
  final result = <CupertinoDetailRatingBadge>[];
  final tv = item.isSeries || item.isSeason || item.type == 'Episode';
  final title = Uri.encodeComponent(item.name);
  String? provider(String name) => item.providerIds.entries
      .where((e) => e.key.toLowerCase() == name)
      .firstOrNull
      ?.value;
  final trakt = provider('trakt'), douban = provider('douban');
  void add(
    String key,
    CupertinoRatingSource source,
    String? link, [
    String? fallback,
  ]) {
    final remote = values.where((v) => v.source == key).firstOrNull;
    final value = remote?.value ?? fallback;
    if (value == null) return;
    final url = remote?.url ?? link;
    result.add(
      CupertinoDetailRatingBadge(
        source: source,
        value: value,
        onTap: url == null
            ? null
            : () => unawaited(
                launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
              ),
      ),
    );
  }

  add(
    'tmdb',
    CupertinoRatingSource.tmdb,
    item.tmdbId == null
        ? null
        : 'https://www.themoviedb.org/${tv ? "tv" : "movie"}/${item.tmdbId}',
    (baseline ?? 0) > 0 ? baseline!.toStringAsFixed(1) : null,
  );
  add(
    'imdb',
    CupertinoRatingSource.imdb,
    item.imdbId == null
        ? 'https://www.imdb.com/find/?q=$title'
        : 'https://www.imdb.com/title/${item.imdbId}/',
  );
  add(
    'tomatoes',
    CupertinoRatingSource.rottenTomatoes,
    'https://www.rottentomatoes.com/search?search=$title',
    (item.criticRating ?? 0) > 0 ? '${item.criticRating!.round()}%' : null,
  );
  add(
    'letterboxd',
    CupertinoRatingSource.letterboxd,
    'https://letterboxd.com/search/$title/',
  );
  add(
    'trakt',
    CupertinoRatingSource.trakt,
    trakt == null
        ? 'https://trakt.tv/search?query=$title'
        : 'https://trakt.tv/${tv ? "shows" : "movies"}/$trakt',
  );
  add(
    'douban',
    CupertinoRatingSource.douban,
    douban == null
        ? 'https://search.douban.com/movie/subject_search?search_text=$title'
        : 'https://movie.douban.com/subject/$douban/',
  );
  return result;
}

// 只在海报或轮播进入绘制阶段后排队，跳过预布局的屏外条目。
class _OnPaint extends SingleChildRenderObjectWidget {
  const _OnPaint({
    super.key,
    required this.onPaint,
    super.child = const SizedBox.square(dimension: 1),
  });
  final VoidCallback onPaint;
  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _VisibleRating(onPaint);
}

class _VisibleRating extends RenderProxyBox {
  _VisibleRating(this.callback);
  VoidCallback? callback;
  @override
  void paint(PaintingContext context, Offset offset) {
    final notify = callback;
    callback = null;
    if (notify != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (attached) notify();
      });
    }
    super.paint(context, offset);
  }
}
