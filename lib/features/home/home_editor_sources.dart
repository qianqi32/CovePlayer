part of 'cupertino_home_page_editor.dart';

class _CupertinoCarouselSourceSheet extends StatefulWidget {
  const _CupertinoCarouselSourceSheet({
    required this.initial,
    required this.tmdbToken,
    required this.preferences,
    required this.servers,
    required this.data,
    this.lockedServerId,
  });

  final CupertinoHomeDataSourceConfiguration initial;
  final String tmdbToken;
  final AppPreferences preferences;
  final List<Server> servers;
  final CupertinoLibraryController data;
  final String? lockedServerId;

  @override
  State<_CupertinoCarouselSourceSheet> createState() =>
      _CupertinoCarouselSourceSheetState();
}

class _CupertinoCarouselSourceSheetState
    extends State<_CupertinoCarouselSourceSheet> {
  late var _selected = widget.initial;

  bool get _canSave {
    final needsFilter =
        _selected.provider == CupertinoHomeDataProvider.tmdb &&
        const {
          CupertinoHomeTmdbQuery.genre,
          CupertinoHomeTmdbQuery.watchProvider,
          CupertinoHomeTmdbQuery.company,
        }.contains(_selected.tmdbQuery);
    return (_selected.provider != CupertinoHomeDataProvider.tmdb ||
            widget.tmdbToken.trim().isNotEmpty) &&
        (!needsFilter || _selected.filterId != null) &&
        !(_selected.provider == CupertinoHomeDataProvider.server &&
            _selected.serverSource == CupertinoHomeComponentSource.library &&
            _selected.filterId == null);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 58,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              '轮播图设置',
              style: CoveCupertinoTypography.navigationTitle(context),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: () => Navigator.pop(context),
                child: Text(
                  '取消',
                  style: TextStyle(
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: _canSave
                    ? () => Navigator.pop(context, _selected)
                    : null,
                foregroundColor: CoveCupertinoColors.controlAccent(context),
                child: const Text('保存'),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            28,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _groupLabel(context, '数据源'),
            _CupertinoHomeSourcePicker(
              value: _selected,
              tmdbToken: widget.tmdbToken,
              preferences: widget.preferences,
              servers: widget.servers,
              data: widget.data,
              lockedServerId: widget.lockedServerId,
              serverSources: const [
                CupertinoHomeComponentSource.featured,
                CupertinoHomeComponentSource.resume,
                CupertinoHomeComponentSource.library,
              ],
              onChanged: (value) => setState(() => _selected = value),
            ),
          ],
        ),
      ),
    ],
  );
}

class _CupertinoHomeSourcePicker extends StatefulWidget {
  const _CupertinoHomeSourcePicker({
    required this.value,
    required this.tmdbToken,
    required this.preferences,
    required this.servers,
    required this.onChanged,
    this.data,
    this.lockedServerId,
    this.requiredView,
    this.serverSources = CupertinoHomeComponentSource.values,
  });

  final CupertinoHomeDataSourceConfiguration value;
  final String tmdbToken;
  final AppPreferences preferences;
  final List<Server> servers;
  final ValueChanged<CupertinoHomeDataSourceConfiguration> onChanged;
  final CupertinoLibraryController? data;
  final String? lockedServerId;
  final CupertinoHomeComponentView? requiredView;
  final List<CupertinoHomeComponentSource> serverSources;

  @override
  State<_CupertinoHomeSourcePicker> createState() =>
      _CupertinoHomeSourcePickerState();
}

class _CupertinoHomeSourcePickerState
    extends State<_CupertinoHomeSourcePicker> {
  CupertinoHomeDataSourceConfiguration get _selected => widget.value;
  String? get _selectedServerId => _selected.serverId ?? widget.lockedServerId;
  late var _expandedTmdb =
      widget.value.provider == CupertinoHomeDataProvider.tmdb;
  late String? _expandedServerId =
      widget.value.provider == CupertinoHomeDataProvider.server
      ? widget.value.serverId ?? widget.lockedServerId
      : null;
  final _repository = MediaServerRepository();
  final _libraryRequests = <String, Future<List<MediaItem>>>{};

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  Future<List<MediaItem>> _libraries(Server server) =>
      _libraryRequests.putIfAbsent(server.id, () {
        final cached = widget.data?.server?.id == server.id
            ? widget.data?.sections[CupertinoMediaSection.libraries]?.data
            : null;
        return cached == null
            ? _repository.libraries(server)
            : Future.value(cached);
      });

  void _selectTmdbQuery(CupertinoHomeTmdbQuery query) {
    final previous = _selected;
    final isSameQuery =
        previous.provider == CupertinoHomeDataProvider.tmdb &&
        previous.tmdbQuery == query;
    final next = CupertinoHomeDataSourceConfiguration.tmdb(
      query,
      filterId: isSameQuery ? previous.filterId : null,
      filterName: isSameQuery ? previous.filterName : null,
      language: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.language
          : 'zh-CN',
      page: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.page
          : 1,
      watchRegion: isSameQuery ? previous.watchRegion : 'CN',
      originCountry: isSameQuery ? previous.originCountry : null,
      sortBy: isSameQuery ? previous.sortBy : null,
      tmdbMediaType: query.fixedType ?? previous.tmdbMediaType,
      itemCount: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.itemCount
          : 20,
    );
    setState(() => _expandedServerId = null);
    widget.onChanged(next);
  }

  Future<void> _selectTmdbMediaType() async {
    final result = await showCoveCupertinoPicker<CupertinoHomeTmdbMediaType>(
      context,
      title: '内容类型',
      options: const {
        CupertinoHomeTmdbMediaType.movie: '电影',
        CupertinoHomeTmdbMediaType.series: '剧集',
      },
      selected: _selected.tmdbMediaType,
    );
    if (!mounted || result == null || result == _selected.tmdbMediaType) return;
    widget.onChanged(
      _selected.copyWith(
        tmdbMediaType: result,
        clearFilterId: true,
        clearFilterName: true,
      ),
    );
  }

  Future<void> _selectTmdbFilter() async {
    final result = await Navigator.of(context).push<TmdbFilterOption>(
      CupertinoPageRoute(
        builder: (_) => _TmdbFilterPicker(
          token: widget.tmdbToken,
          preferences: widget.preferences,
          query: _selected.tmdbQuery,
          mediaType: _selected.tmdbMediaType,
          language: _selected.language,
          watchRegion: _selected.watchRegion,
        ),
      ),
    );
    if (!mounted || result == null) return;
    widget.onChanged(
      _selected.copyWith(filterId: result.id, filterName: result.name),
    );
  }

  Widget _tmdbCategory(
    BuildContext context,
    CupertinoHomeTmdbQuery query,
    String description,
  ) {
    final active =
        _selected.provider == CupertinoHomeDataProvider.tmdb &&
        _selected.tmdbQuery == query;
    final needsFilter = const {
      CupertinoHomeTmdbQuery.genre,
      CupertinoHomeTmdbQuery.watchProvider,
      CupertinoHomeTmdbQuery.company,
    }.contains(query);
    return Column(
      children: [
        CupertinoButton(
          minimumSize: const Size(0, 58),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onPressed: () => _selectTmdbQuery(query),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cupertinoHomeTmdbQueryLabel(query),
                      style: CoveCupertinoTypography.body(context),
                    ),
                    Text(
                      active && _selected.filterName != null
                          ? _selected.filterName!
                          : description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ],
                ),
              ),
              if (active)
                Icon(
                  CupertinoIcons.check_mark_circled_solid,
                  size: 20,
                  color: CoveCupertinoColors.controlAccent(context),
                ),
            ],
          ),
        ),
        if (active &&
            (needsFilter ||
                query == CupertinoHomeTmdbQuery.topRated ||
                query == CupertinoHomeTmdbQuery.weeklyTrend ||
                query == CupertinoHomeTmdbQuery.dailyTrend)) ...[
          ..._queryOptions(context, query, needsFilter),
        ],
      ],
    );
  }

  List<Widget> _queryOptions(
    BuildContext context,
    CupertinoHomeTmdbQuery query,
    bool needsFilter,
  ) => [
    if (query.fixedType == null) ...[
      _divider(context),
      _row(
        context,
        title: '内容类型',
        onTap: _selectTmdbMediaType,
        trailing: Text(
          _selected.tmdbMediaType == CupertinoHomeTmdbMediaType.movie
              ? '电影'
              : '剧集',
        ),
      ),
    ],
    if (query == CupertinoHomeTmdbQuery.watchProvider)
      _row(
        context,
        title: '片源地区',
        trailing: Text(
          tmdbRegions[_selected.watchRegion] ?? _selected.watchRegion,
        ),
        onTap: () async {
          final region = await showCoveCupertinoPicker<String>(
            context,
            title: '片源地区',
            options: tmdbRegions,
            selected: _selected.watchRegion,
          );
          if (mounted && region != null && region != _selected.watchRegion) {
            widget.onChanged(
              _selected.copyWith(
                watchRegion: region,
                clearFilterId: true,
                clearFilterName: true,
              ),
            );
          }
        },
      ),
    if (needsFilter) _divider(context),
    if (needsFilter)
      _row(
        context,
        title: query == CupertinoHomeTmdbQuery.genre
            ? '分类'
            : query == CupertinoHomeTmdbQuery.watchProvider
            ? '流媒体平台'
            : '出品公司',
        onTap: _selectTmdbFilter,
        trailing: Text(_selected.filterName ?? '请选择'),
      ),
  ];

  bool _supports(CupertinoHomeDataSourceConfiguration source) =>
      widget.requiredView == null ||
      CupertinoHomeComponentConfiguration.supportsView(
        source,
        widget.requiredView!,
      );

  List<CupertinoHomeComponentSource> _serverSourcesFor(Server server) => widget
      .serverSources
      .where(
        (source) => _supports(
          CupertinoHomeDataSourceConfiguration.server(
            source,
            serverId: server.id,
          ),
        ),
      )
      .toList(growable: false);

  void _selectServer(Server server) {
    final sources = _serverSourcesFor(server);
    if (sources.isEmpty) return;
    final selectingServer =
        _selected.provider != CupertinoHomeDataProvider.server ||
        _selectedServerId != server.id;
    setState(() {
      _expandedTmdb = false;
      _expandedServerId = _expandedServerId == server.id ? null : server.id;
    });
    if (selectingServer) {
      widget.onChanged(
        CupertinoHomeDataSourceConfiguration.server(
          sources.first,
          serverId: server.id,
        ),
      );
    }
  }

  void _selectCategory(Server server, CupertinoHomeComponentSource category) {
    if (_selected.provider != CupertinoHomeDataProvider.server ||
        _selectedServerId != server.id ||
        _selected.serverSource != category) {
      widget.onChanged(
        CupertinoHomeDataSourceConfiguration.server(
          category,
          serverId: server.id,
        ),
      );
    }
  }

  Widget _category(
    BuildContext context,
    Server server,
    CupertinoHomeComponentSource category,
  ) {
    final active =
        _selected.provider == CupertinoHomeDataProvider.server &&
        _selectedServerId == server.id &&
        _selected.serverSource == category;
    final label = category == CupertinoHomeComponentSource.library
        ? '媒体库'
        : cupertinoHomeComponentTitle(category);
    return CupertinoButton(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      onPressed: () => _selectCategory(server, category),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ),
          if (category == CupertinoHomeComponentSource.library &&
              active &&
              _selected.filterName != null)
            Flexible(
              child: Text(
                _selected.filterName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                CupertinoIcons.check_mark,
                size: 18,
                color: CoveCupertinoColors.controlAccent(context),
              ),
            ),
        ],
      ),
    );
  }

  Widget _libraryChoices(BuildContext context, Server server) =>
      FutureBuilder<List<MediaItem>>(
        future: _libraries(server),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return CoveCupertinoStatus(
              message: '媒体库列表加载失败',
              onRetry: () => setState(() => _libraryRequests.remove(server.id)),
            );
          }
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: CupertinoActivityIndicator(),
            );
          }
          final libraries = snapshot.data!;
          if (libraries.isEmpty) {
            return const CoveCupertinoStatus(message: '当前服务器没有媒体库');
          }
          return Column(
            children: [
              for (final library in libraries)
                CupertinoButton(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.only(left: 30, right: 16),
                  onPressed: () => widget.onChanged(
                    CupertinoHomeDataSourceConfiguration.server(
                      CupertinoHomeComponentSource.library,
                      serverId: server.id,
                      filterId: library.id,
                      filterName: library.name,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          library.name,
                          maxLines: 2,
                          style: TextStyle(
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      ),
                      if (_selectedServerId == server.id &&
                          _selected.filterId == library.id)
                        Icon(
                          CupertinoIcons.check_mark,
                          size: 18,
                          color: CoveCupertinoColors.controlAccent(context),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      );

  Widget _serverCard(BuildContext context, Server server) {
    final expanded = _expandedServerId == server.id;
    final active =
        _selected.provider == CupertinoHomeDataProvider.server &&
        _selectedServerId == server.id;
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          CupertinoButton(
            minimumSize: const Size(0, 64),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: () => _selectServer(server),
            child: Row(
              children: [
                CupertinoServerPageIcon(server: server, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(context),
                      ),
                      Text(
                        '${server.kind.label} · ${server.hostName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ),
                ),
                if (active)
                  Icon(
                    CupertinoIcons.check_mark_circled_solid,
                    size: 20,
                    color: CoveCupertinoColors.controlAccent(context),
                  ),
                const SizedBox(width: 10),
                _expansionIndicator(context, expanded),
              ],
            ),
          ),
          if (expanded) ...[
            for (final category in _serverSourcesFor(server)) ...[
              _divider(context),
              _category(context, server, category),
            ],
            if (active &&
                _selected.serverSource == CupertinoHomeComponentSource.library)
              _libraryChoices(context, server),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tmdbSupported = _supports(
      const CupertinoHomeDataSourceConfiguration.tmdb(
        CupertinoHomeTmdbQuery.trending,
      ),
    );
    final servers = widget.servers
        .where(
          (server) =>
              (widget.lockedServerId == null ||
                  widget.lockedServerId == server.id) &&
              _serverSourcesFor(server).isNotEmpty,
        )
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tmdbSupported && forwardWidgetsAvailable) ...[
          CoveCupertinoGroupedSurface(
            child: CupertinoListTile(
              leading: Icon(
                CupertinoIcons.square_grid_2x2,
                color: CoveCupertinoColors.secondaryText(context),
              ),
              title: const Text('内置与插件数据源'),
              subtitle: _selected.provider == CupertinoHomeDataProvider.script
                  ? Text(cupertinoHomeDataSourceLabel(_selected))
                  : null,
              trailing: const CupertinoListTileChevron(),
              onTap: () async {
                final source = await Navigator.of(context)
                    .push<CupertinoHomeDataSourceConfiguration>(
                      CupertinoPageRoute(
                        builder: (_) => ForwardModulePicker(
                          initial: _selected,
                          preferences: widget.preferences,
                          tmdbToken: widget.tmdbToken,
                        ),
                      ),
                    );
                if (mounted && source != null) widget.onChanged(source);
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (tmdbSupported)
          CoveCupertinoGroupedSurface(
            child: Column(
              children: [
                CupertinoButton(
                  minimumSize: const Size(0, 64),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: widget.tmdbToken.trim().isEmpty
                      ? null
                      : () => setState(() {
                          _expandedTmdb = !_expandedTmdb;
                          if (_expandedTmdb) _expandedServerId = null;
                        }),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.film_fill, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TMDB',
                              style: CoveCupertinoTypography.body(context),
                            ),
                            Text(
                              widget.tmdbToken.trim().isEmpty
                                  ? '当前安装包未配置 TMDB'
                                  : '公开电影、剧集与动画',
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                        ),
                      ),
                      if (_selected.provider == CupertinoHomeDataProvider.tmdb)
                        Icon(
                          CupertinoIcons.check_mark_circled_solid,
                          size: 20,
                          color: CoveCupertinoColors.controlAccent(context),
                        ),
                      const SizedBox(width: 10),
                      _expansionIndicator(context, _expandedTmdb),
                    ],
                  ),
                ),
                if (_expandedTmdb)
                  for (final (query, description) in const [
                    (CupertinoHomeTmdbQuery.nowPlaying, '影院上映中的电影'),
                    (CupertinoHomeTmdbQuery.upcoming, '即将上映的电影'),
                    (CupertinoHomeTmdbQuery.dailyTrend, '按电影或剧集查看今日趋势'),
                    (CupertinoHomeTmdbQuery.weeklyTrend, '按电影或剧集查看本周趋势'),
                    (CupertinoHomeTmdbQuery.onTheAir, '近期播出的剧集'),
                    (CupertinoHomeTmdbQuery.chineseDrama, '中国大陆热门剧集'),
                    (CupertinoHomeTmdbQuery.chineseAnimation, '中国大陆动画剧集'),
                    (CupertinoHomeTmdbQuery.japaneseAnimation, '日本动画剧集'),
                    (CupertinoHomeTmdbQuery.variety, '真人秀和脱口秀'),
                    (CupertinoHomeTmdbQuery.trending, 'TMDB 全站本周趋势'),
                    (CupertinoHomeTmdbQuery.movies, 'TMDB 热门电影'),
                    (CupertinoHomeTmdbQuery.topRated, 'TMDB 高分电影'),
                    (CupertinoHomeTmdbQuery.genre, '按电影或剧集分类筛选'),
                    (CupertinoHomeTmdbQuery.watchProvider, '按播出平台筛选'),
                    (CupertinoHomeTmdbQuery.company, '按出品公司筛选作品'),
                    (CupertinoHomeTmdbQuery.series, 'TMDB 热门剧集'),
                    (CupertinoHomeTmdbQuery.animation, 'TMDB 动画剧集'),
                  ]) ...[
                    _divider(context),
                    _tmdbCategory(context, query, description),
                  ],
              ],
            ),
          ),
        if (tmdbSupported && servers.isNotEmpty) const SizedBox(height: 22),
        if (servers.isNotEmpty) _groupLabel(context, '媒体服务器'),
        if (servers.isEmpty && !tmdbSupported)
          const CoveCupertinoStatus(message: '没有可用的数据源'),
        for (final server in servers) ...[
          _serverCard(context, server),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
