import 'package:flutter/cupertino.dart';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';

class TmdbDiscoverFilterBar extends StatefulWidget {
  const TmdbDiscoverFilterBar({
    super.key,
    required this.source,
    required this.filters,
    required this.client,
    required this.onChanged,
  });
  final CupertinoHomeDataSourceConfiguration source;
  final TmdbDiscoverFilters filters;
  final TmdbClient client;
  final ValueChanged<TmdbDiscoverFilters> onChanged;
  @override
  State<TmdbDiscoverFilterBar> createState() => _FilterState();
}

class _FilterState extends State<TmdbDiscoverFilterBar> {
  TmdbDiscoverFilters get f => widget.filters;
  final _names = <(String, String), String>{};

  void _change(VoidCallback update) {
    update();
    f.edited = true;
    widget.onChanged(f);
  }

  Future<void> _select(
    String title,
    Map<String, String> choices,
    String? selected,
    ValueChanged<String> apply, {
    Future<List<TmdbFilterOption>>? options,
  }) async {
    final result = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(title),
        message: SizedBox(
          height: MediaQuery.sizeOf(context).height * .42,
          child: FutureBuilder<List<TmdbFilterOption>>(
            future: options,
            builder: (context, snapshot) {
              final list = {
                ...choices,
                for (final item in snapshot.data ?? const <TmdbFilterOption>[])
                  item.id: item.name,
              };
              return ListView(
                children: [
                  for (final entry in list.entries)
                    CupertinoButton(
                      onPressed: () => Navigator.pop(context, entry.key),
                      child: Text(
                        '${entry.value}${entry.key == selected ? "  ✓" : ""}',
                      ),
                    ),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const CupertinoActivityIndicator(),
                  if (snapshot.hasError) const Text('更多选项加载失败，请重新打开重试'),
                ],
              );
            },
          ),
        ),
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ),
    );
    if (!mounted || result == null || result == selected) return;
    _change(() => apply(result));
  }

  Future<List<TmdbFilterOption>> _options(String kind) async {
    final list = await widget.client.filterOptions(
      kind: kind,
      isMovie: f.movie,
      language: widget.source.language,
      watchRegion: f.region,
    );
    for (final item in list) {
      _names[(kind, item.id)] = item.name;
    }
    return list;
  }

  Widget _chip(
    String text,
    VoidCallback? action, {
    bool active = false,
    bool removable = false,
  }) {
    final accent = CupertinoTheme.of(context).primaryColor;
    return CupertinoButton(
      onPressed: action,
      minimumSize: const Size(44, 36),
      padding: const EdgeInsets.symmetric(horizontal: 13),
      borderRadius: BorderRadius.circular(20),
      color: active
          ? accent.withValues(alpha: .14)
          : CupertinoColors.tertiarySystemFill.resolveFrom(context),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: active
                  ? accent
                  : CupertinoColors.label.resolveFrom(context),
            ),
          ),
          if (action != null)
            Icon(
              removable ? CupertinoIcons.xmark : CupertinoIcons.chevron_down,
              size: 11,
            ),
        ],
      ),
    );
  }

  void _type(String value) {
    f.movie = value == 'movie';
    f.genre = null;
    f.excluded = null;
    f.airDate = null;
    if (!f.movie && f.sort == TmdbDiscoverSort.revenueDesc) f.sort = null;
  }

  @override
  Widget build(BuildContext context) {
    final all = f.mixed && !f.combined;
    final sort =
        f.sort ??
        (f.decade != null || f.query == CupertinoHomeTmdbQuery.topRated
            ? TmdbDiscoverSort.voteAverageDesc
            : null);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          _chip(
            all
                ? '电影与剧集'
                : f.movie
                ? '电影'
                : '剧集',
            f.query.fixedType != null
                ? null
                : () => _select(
                    '媒体类型',
                    const {'movie': '电影', 'tv': '剧集'},
                    all ? null : f.type,
                    _type,
                  ),
          ),
          _chip(
            sort?.label ?? '排序',
            () => _select(
              '排序',
              {
                for (final s in TmdbDiscoverSort.values)
                  if (f.movie || s != TmdbDiscoverSort.revenueDesc)
                    s.name: s == TmdbDiscoverSort.releaseDateDesc && !f.movie
                        ? '最新首播'
                        : s.label,
              },
              f.sort?.name,
              (v) => f.sort = TmdbDiscoverSort.values.byName(v),
            ),
            active: sort != null,
          ),
          ..._categoryFilters(),
          ..._facets(),
          if (f.combined)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _reset,
              child: const Text('重置筛选'),
            ),
        ],
      ),
    );
  }

  List<Widget> _categoryFilters() {
    final genre = f.genre;
    return [
      if (f.airDate case final date?)
        _chip(
          '播出日 $date',
          () => _change(() => f.airDate = null),
          active: true,
          removable: true,
        ),
      if (f.decade case final decade?)
        _chip(
          '$decade 年代',
          () => _change(() => f.decade = null),
          active: true,
          removable: true,
        ),
      if (f.excluded != null)
        _chip(
          '排除动画与综艺',
          () => _change(() => f.excluded = null),
          active: true,
          removable: true,
        ),
      _chip(
        genre == null
            ? '分类'
            : _names[('genre', genre)] ??
                  (genre == '16'
                      ? '动画'
                      : genre.contains('|')
                      ? '综艺'
                      : widget.source.filterName ?? '分类 $genre'),
        () => _select(
          '分类',
          const {'': '全部分类'},
          f.excluded != null || f.airDate != null ? genre : genre ?? '',
          (v) {
            f.genre = v.isEmpty ? null : v;
            f.excluded = null;
            f.airDate = null;
          },
          options: _options('genre'),
        ),
        active: genre != null,
      ),
    ];
  }

  List<Widget> _facets() {
    final providers = {for (final (label, id) in tmdbProviders) id: label};
    final provider = f.provider;
    return [
      _chip(
        provider == null
            ? '平台'
            : providers[provider] ??
                  _names[('watchProvider', provider)] ??
                  widget.source.filterName ??
                  '平台 $provider',
        () => _select(
          '流媒体平台',
          {'': '全部平台', ...providers},
          provider ?? '',
          (v) => f.provider = v.isEmpty ? null : v,
          options: _options('watchProvider'),
        ),
        active: provider != null,
      ),
      _chip(
        '片源 · ${tmdbRegions[f.region] ?? f.region}',
        () => _select('片源地区', tmdbRegions, f.region, (v) {
          f.region = v;
          f.airDate = null;
          f.excluded = null;
        }),
      ),
      _chip(
        tmdbRegions[f.country] ?? f.country ?? '国家与地区',
        () => _select(
          '出品国家与地区',
          const {'': '全部地区', ...tmdbRegions},
          f.country ?? '',
          (v) {
            f.country = v.isEmpty ? null : v;
            f.airDate = null;
            f.excluded = null;
          },
        ),
        active: f.country != null,
      ),
      _chip(
        f.company == null
            ? '出品方'
            : tmdbFeaturedStudios
                      .where((entry) => entry.$2 == f.company)
                      .firstOrNull
                      ?.$1 ??
                  widget.source.filterName ??
                  '出品方',
        () => _select(
          '出品方',
          {'': '全部出品方', for (final (name, id) in tmdbFeaturedStudios) id: name},
          f.company ?? '',
          (v) => f.company = v.isEmpty ? null : v,
        ),
        active: f.company != null,
      ),
    ];
  }

  void _reset() {
    final initial = TmdbDiscoverFilters(widget.source);
    if (!initial.combined) {
      widget.onChanged(initial);
      return;
    }
    widget.onChanged(
      TmdbDiscoverFilters(
        CupertinoHomeDataSourceConfiguration.tmdb(
          initial.movie
              ? CupertinoHomeTmdbQuery.movies
              : CupertinoHomeTmdbQuery.series,
          watchRegion: widget.source.watchRegion,
        ),
      ),
    );
  }
}
