part of 'cupertino_home_page_editor.dart';

class _TmdbFilterPicker extends StatefulWidget {
  const _TmdbFilterPicker({
    required this.token,
    required this.preferences,
    required this.query,
    required this.mediaType,
    required this.watchRegion,
    required this.language,
  });

  final String token;
  final AppPreferences preferences;
  final CupertinoHomeTmdbQuery query;
  final CupertinoHomeTmdbMediaType mediaType;
  final String watchRegion;
  final String language;

  @override
  State<_TmdbFilterPicker> createState() => _TmdbFilterPickerState();
}

class _TmdbFilterPickerState extends State<_TmdbFilterPicker> {
  late final _client = TmdbClient(
    token: widget.token,
    preferences: widget.preferences,
  );
  final _search = TextEditingController();
  Future<List<TmdbFilterOption>>? _options;

  String get _kind => switch (widget.query) {
    CupertinoHomeTmdbQuery.genre => 'genre',
    CupertinoHomeTmdbQuery.watchProvider => 'watchProvider',
    CupertinoHomeTmdbQuery.company => 'company',
    _ => throw StateError('当前数据源不支持筛选'),
  };

  @override
  void initState() {
    super.initState();
    if (widget.query != CupertinoHomeTmdbQuery.company) _load();
  }

  void _load() => setState(() {
    _options = _client.filterOptions(
      kind: _kind,
      isMovie: widget.mediaType == CupertinoHomeTmdbMediaType.movie,
      language: widget.language,
      query: _search.text,
      watchRegion: widget.watchRegion,
    );
  });

  @override
  void dispose() {
    _client.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CoveCupertinoColors.background(context),
    navigationBar: CoveCupertinoNavigationBar(
      middle: Text(switch (widget.query) {
        CupertinoHomeTmdbQuery.genre => '选择分类',
        CupertinoHomeTmdbQuery.watchProvider => '选择平台',
        _ => '选择出品公司',
      }),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: CupertinoSearchTextField(
              controller: _search,
              placeholder: widget.query == CupertinoHomeTmdbQuery.company
                  ? '输入公司名称后搜索'
                  : '搜索名称',
              onSubmitted: (_) {
                if (widget.query == CupertinoHomeTmdbQuery.company) _load();
              },
              onChanged: (_) {
                if (widget.query != CupertinoHomeTmdbQuery.company) {
                  setState(() {});
                }
              },
            ),
          ),
          if (widget.query == CupertinoHomeTmdbQuery.company)
            CupertinoButton(onPressed: _load, child: const Text('搜索')),
          Expanded(
            child: _options == null
                ? Center(
                    child: Text(
                      widget.query == CupertinoHomeTmdbQuery.company
                          ? '输入公司名称并搜索'
                          : '正在加载筛选项',
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  )
                : FutureBuilder<List<TmdbFilterOption>>(
                    future: _options,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                error is TmdbApiException &&
                                        error.message == 'TMDB 未配置'
                                    ? '请先配置 TMDB 访问令牌'
                                    : error is TimeoutException
                                    ? 'TMDB 请求超时，请检查网络后重试'
                                    : '筛选项加载失败',
                              ),
                              CupertinoButton(
                                onPressed: _load,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CupertinoActivityIndicator(),
                        );
                      }
                      final search = _search.text.trim().toLowerCase();
                      final options = snapshot.data!
                          .where(
                            (option) =>
                                widget.query ==
                                    CupertinoHomeTmdbQuery.company ||
                                option.name.toLowerCase().contains(search),
                          )
                          .toList(growable: false);
                      if (options.isEmpty) {
                        return const Center(child: Text('没有找到筛选项'));
                      }
                      return ListView.builder(
                        itemCount: options.length,
                        itemBuilder: (context, index) => _row(
                          context,
                          title: options[index].name,
                          onTap: () => Navigator.pop(context, options[index]),
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

enum _ComponentCardAction { edit, toggleHidden, delete }

enum _EditorExitAction { save, discard }

Widget _expansionIndicator(BuildContext context, bool expanded) => Container(
  width: 32,
  height: 32,
  decoration: BoxDecoration(
    color: CupertinoColors.systemGrey5.resolveFrom(context),
    shape: BoxShape.circle,
  ),
  child: Icon(
    expanded ? CupertinoIcons.chevron_down : CupertinoIcons.chevron_right,
    size: 16,
    color: CupertinoColors.secondaryLabel.resolveFrom(context),
  ),
);

Widget _groupLabel(BuildContext context, String value) => Padding(
  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
  child: Text(
    value,
    style: TextStyle(
      color: CupertinoColors.secondaryLabel.resolveFrom(context),
      fontSize: 15,
      fontWeight: FontWeight.w600,
    ),
  ),
);

Widget _row(
  BuildContext context, {
  required String title,
  required VoidCallback onTap,
  required Widget trailing,
}) => CupertinoButton(
  minimumSize: const Size(0, 54),
  padding: const EdgeInsets.symmetric(horizontal: 16),
  onPressed: onTap,
  child: Row(
    children: [
      Text(
        title,
        style: TextStyle(color: CupertinoColors.label.resolveFrom(context)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: trailing,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Icon(
        CupertinoIcons.chevron_forward,
        size: 16,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ],
  ),
);

Widget _switchRow(
  BuildContext context, {
  required String title,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
  final row = Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
    child: Row(
      children: [
        Expanded(child: Text(title)),
        CoveCupertinoSwitch(value: value, onChanged: onChanged),
      ],
    ),
  );
  if (!useAndroidStyle) return row;
  return Semantics(
    label: title,
    toggled: value,
    onTap: () => onChanged(!value),
    child: ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: row,
      ),
    ),
  );
}

Widget _divider(BuildContext context) => Container(
  height: .5,
  margin: const EdgeInsets.only(left: 16),
  color: CupertinoColors.separator.resolveFrom(context),
);

Future<void> showListPlaza(
  BuildContext context,
  CupertinoHomePageConfiguration initial,
  Future<void> Function(CupertinoHomePageConfiguration) save,
) async {
  final lists = [
    ('全部', '本周热门', '近 7 天电影与剧集', CupertinoHomeTmdbQuery.trending, null),
    ('电影', '正在热映', '院线新片', CupertinoHomeTmdbQuery.nowPlaying, null),
    ('电影', '即将上映', '新片预告', CupertinoHomeTmdbQuery.upcoming, null),
    ('电影', '今日趋势', '今日热门电影', CupertinoHomeTmdbQuery.dailyTrend, null),
    ('剧集', '正在热播', '近期播出', CupertinoHomeTmdbQuery.onTheAir, null),
    ('剧集', '华语热剧', '中国大陆热门剧集', CupertinoHomeTmdbQuery.chineseDrama, null),
    ('剧集', '热门综艺', '真人秀与脱口秀', CupertinoHomeTmdbQuery.variety, null),
    ('动画', '热门国漫', '中国大陆动画', CupertinoHomeTmdbQuery.chineseAnimation, null),
    ('动画', '热门日漫', '日本动画', CupertinoHomeTmdbQuery.japaneseAnimation, null),
    for (final (name, id) in tmdbFeaturedStudios)
      ('出品方', name, '出品电影', CupertinoHomeTmdbQuery.company, id),
    ('电影', '热门电影', '人气电影榜', CupertinoHomeTmdbQuery.movies, null),
    ('电影', '高分电影', 'TMDB 经典 Top', CupertinoHomeTmdbQuery.topRated, null),
    ('剧集', '热门剧集', '人气剧集榜', CupertinoHomeTmdbQuery.series, null),
    ('动画', '热门动画', '动画剧集人气榜', CupertinoHomeTmdbQuery.animation, null),
    ('剧集', '高分剧集', 'TMDB 剧集 Top', CupertinoHomeTmdbQuery.topRated, null),
    ('动画', '动画电影', '动画长片精选', CupertinoHomeTmdbQuery.genre, '16'),
    for (final (name, id) in streamingProviders)
      ('平台', name, '美国区平台电影', CupertinoHomeTmdbQuery.watchProvider, id),
    for (final start in [1970, 1980, 1990, 2000, 2010])
      ('年代', '$start 年代经典', '高分电影精选', CupertinoHomeTmdbQuery.decade, '$start'),
    ('合集', '科幻电影', '科幻类型精选', CupertinoHomeTmdbQuery.genre, '878'),
    ('合集', '悬疑电影', '悬疑类型精选', CupertinoHomeTmdbQuery.genre, '9648'),
  ];
  const categories = ['全部', '电影', '剧集', '动画', '合集', '平台', '年代', '出品方'];
  Color groupColor(String group) => switch (group) {
    '电影' => const Color(0xFF007AFF),
    '剧集' => const Color(0xFF5856D6),
    '动画' => const Color(0xFFFF2D55),
    '合集' => const Color(0xFFFF9500),
    _ => const Color(0xFF34C759),
  };
  IconData groupIcon(String group) => switch (group) {
    '电影' => CupertinoIcons.film_fill,
    '剧集' => CupertinoIcons.tv_fill,
    '动画' => CupertinoIcons.sparkles,
    '合集' => CupertinoIcons.square_stack_3d_up_fill,
    _ => CupertinoIcons.flame_fill,
  };
  var page = initial;
  var category = '全部';
  var saving = false;
  await showCoveAdaptiveSheet<void>(
    context,
    longList: true,
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, refresh) {
        final accent = CoveCupertinoColors.selectionAccent(sheetContext);
        final filtered = [
          for (final entry in lists)
            if (category == '全部' || category == entry.$1) entry,
        ];
        return Column(
          children: [
            CoveModalHeader(title: '片单广场', subtitle: page.name),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final label = categories[index];
                  final selected = label == category;
                  return CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 32),
                    borderRadius: BorderRadius.circular(16),
                    color: selected
                        ? accent.withValues(alpha: .14)
                        : CupertinoColors.tertiarySystemFill.resolveFrom(
                            context,
                          ),
                    onPressed: () => refresh(() => category = label),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected
                            ? accent
                            : CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  CoveCupertinoFormSection(
                    children: [
                      for (final (group, title, description, query, filter)
                          in filtered)
                        Builder(
                          builder: (context) {
                            final tv =
                                group == '剧集' ||
                                query.fixedType ==
                                    CupertinoHomeTmdbMediaType.series ||
                                query == CupertinoHomeTmdbQuery.animation;
                            final topRatedSeries =
                                group == '剧集' &&
                                query == CupertinoHomeTmdbQuery.topRated;
                            final id =
                                'tmdb_${query.name}${filter ?? (topRatedSeries ? "_tv" : "")}';
                            final wide =
                                group == '合集' ||
                                group == '剧集' ||
                                group == '平台' ||
                                group == '年代';
                            final added = page.components.any(
                              (item) => item.id == id,
                            );
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: groupColor(group),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      groupIcon(group),
                                      size: 18,
                                      color: CupertinoColors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              CoveCupertinoTypography.settingsTitle(
                                                context,
                                              ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          '$description · ${wide ? "横向" : "竖向"}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              CoveCupertinoTypography.metadata(
                                                context,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    minimumSize: const Size(64, 30),
                                    borderRadius: BorderRadius.circular(15),
                                    color: added
                                        ? CupertinoColors.tertiarySystemFill
                                              .resolveFrom(context)
                                        : accent.withValues(alpha: .14),
                                    onPressed: saving
                                        ? null
                                        : () async {
                                            refresh(() => saving = true);
                                            final updated = page.copyWith(
                                              components: [
                                                ...page.components.where(
                                                  (item) => item.id != id,
                                                ),
                                                if (!added)
                                                  CupertinoHomeComponentConfiguration(
                                                    id: id,
                                                    title: title,
                                                    source:
                                                        CupertinoHomeComponentSource
                                                            .featured,
                                                    view: wide
                                                        ? CupertinoHomeComponentView
                                                              .landscape
                                                        : CupertinoHomeComponentView
                                                              .poster,
                                                    dataSource: CupertinoHomeDataSourceConfiguration.tmdb(
                                                      query,
                                                      filterId: filter,
                                                      watchRegion: group == '平台'
                                                          ? 'US'
                                                          : 'CN',
                                                      tmdbMediaType: tv
                                                          ? CupertinoHomeTmdbMediaType
                                                                .series
                                                          : CupertinoHomeTmdbMediaType
                                                                .movie,
                                                    ),
                                                  ),
                                              ],
                                            );
                                            try {
                                              await save(updated);
                                              page = updated;
                                            } catch (_) {
                                              if (context.mounted) {
                                                showCoveFeedback(
                                                  context,
                                                  '榜单保存失败，请检查页面组件数量或稍后重试',
                                                );
                                              }
                                            } finally {
                                              if (sheetContext.mounted) {
                                                refresh(() => saving = false);
                                              }
                                            }
                                          },
                                    child: Text(
                                      added ? '已加入' : '加入',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: added
                                            ? CupertinoColors.secondaryLabel
                                                  .resolveFrom(context)
                                            : accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
