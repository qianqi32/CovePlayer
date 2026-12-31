import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/mdblist/mdblist_service.dart';
import '../../core/mdblist/mdblist_models.dart';
import 'cupertino_detail_components.dart';
import 'media_item.dart';
import 'tmdb_api.dart';

class MediaExternalRatings extends StatefulWidget {
  const MediaExternalRatings({
    super.key,
    required this.item,
    this.builder,
    this.poster,
    this.tmdb,
  });
  final MediaItem item;
  final TmdbClient? tmdb;
  final Widget Function(List<CupertinoDetailRatingBadge>)? builder;
  final Widget Function(double)? poster;
  @override
  State<MediaExternalRatings> createState() => _RatingsState();
}

class _RatingsState extends State<MediaExternalRatings> {
  final service = MdblistService.shared;
  List<MdblistRating> values = const [];
  bool painted = false;
  int generation = 0;
  TmdbMediaDetail? fallback;
  @override
  void initState() {
    super.initState();
    service.addListener(_reload);
    if (widget.poster == null) _load();
  }

  @override
  void didUpdateWidget(MediaExternalRatings old) {
    super.didUpdateWidget(old);
    if (widget.item.tmdbId != old.item.tmdbId ||
        widget.item.type != old.item.type) {
      painted = false;
      values = [];
      fallback = null;
      generation++;
      if (widget.poster == null) _load();
    }
  }

  @override
  void dispose() {
    service.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    setState(() {
      values = [];
      fallback = null;
      painted = false;
      generation++;
    });
    if (widget.poster == null) _load();
  }

  Future<void> _baseline(MediaItem item, int run) async {
    try {
      final info = await widget.tmdb!
          .media(item)
          .timeout(const Duration(seconds: 6));
      if (mounted && run == generation && info != null) {
        setState(() => fallback = info);
      }
    } on Exception {
      return;
    }
  }

  Future<void> _load() async {
    if (!mounted || painted) return;
    painted = true;
    final item = widget.item;
    final id = int.tryParse(item.tmdbId ?? '');
    if (id == null ||
        id <= 0 ||
        !const {'Movie', 'Series'}.contains(item.type)) {
      return;
    }
    final run = ++generation;
    if (widget.tmdb != null && (item.rating ?? 0) <= 0) {
      unawaited(_baseline(item, run));
    }
    final result = await service.ratings(
      item.isSeries ? 'show' : 'movie',
      id,
      visible: widget.poster != null,
    );
    if (mounted && run == generation && result.isNotEmpty) {
      setState(() => values = result);
    }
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
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          poster(external.score / 10),
          const ColoredBox(
            color: Colors.black54,
            child: Text(
              'Data via MDBList',
              style: TextStyle(color: Colors.white, fontSize: 9),
            ),
          ),
        ],
      );
    }
    final badges = ratingBadges(item, values, fallback?.voteAverage);
    if (badges.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.builder?.call(badges) ??
            CupertinoDetailRatingsRow(badges: badges),
        if (values.isNotEmpty)
          const Text(
            'Data via MDBList',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.normal),
          ),
      ],
    );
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

// 只在海报真正进入绘制阶段后排队，跳过列表预布局的屏外条目。
class _OnPaint extends SingleChildRenderObjectWidget {
  const _OnPaint({super.key, required this.onPaint})
    : super(child: const SizedBox.square(dimension: 1));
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
