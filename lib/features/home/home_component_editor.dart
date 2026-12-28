part of 'cupertino_home_page_editor.dart';

class _CupertinoHomeComponentEditor extends StatefulWidget {
  const _CupertinoHomeComponentEditor({
    required this.data,
    required this.initial,
    required this.servers,
    required this.session,
    required this.tmdbToken,
    required this.preferences,
    required this.isNew,
    this.lockedServerId,
  });

  final CupertinoLibraryController data;
  final CupertinoHomeComponentConfiguration initial;
  final List<Server> servers;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences preferences;
  final bool isNew;
  final String? lockedServerId;

  @override
  State<_CupertinoHomeComponentEditor> createState() =>
      _CupertinoHomeComponentEditorState();
}

class _CupertinoHomeComponentEditorState
    extends State<_CupertinoHomeComponentEditor> {
  void _refreshView(VoidCallback change) => setState(change);

  late final _title = TextEditingController(text: widget.initial.title);
  late final _filterId = TextEditingController(
    text: widget.initial.dataSource.filterId,
  );
  late final _filterName = TextEditingController(
    text: widget.initial.dataSource.filterName,
  );
  late final _language = TextEditingController(
    text: widget.initial.dataSource.language,
  );
  late final _page = TextEditingController(
    text: '${widget.initial.dataSource.page}',
  );
  late final _itemCount = TextEditingController(
    text: '${widget.initial.dataSource.itemCount}',
  );
  late var _source = widget.initial.dataSource;
  late var _view = widget.initial.view;
  late var _cardSize = widget.initial.cardSize;
  late var _showTitle = widget.initial.showTitle;
  late var _showYear = widget.initial.showYear;
  late var _showRating = widget.initial.showRating;
  late var _showRank = widget.initial.showRank;
  late List<String>? _libraryIds = widget.initial.libraryIds == null
      ? null
      : List<String>.of(widget.initial.libraryIds!);
  late final CupertinoHomeContentController _previewContent;
  late var _choosingView = widget.isNew;
  late final _categories = [...widget.initial.categories];
  late final _aggregateIds = widget.initial.aggregateServerIds.toSet();
  bool get _aggregate => _view == CupertinoHomeComponentView.resumeAggregate;
  String get _defaultTitle => _view.isCategory
      ? '媒体分类'
      : _aggregate
      ? '继续观看聚合'
      : cupertinoHomeDataSourceLabel(_source);

  CupertinoHomeDataSourceConfiguration get _configuredSource =>
      _source.copyWith(
        filterId: _filterId.text.trim().isEmpty ? null : _filterId.text.trim(),
        clearFilterId: _filterId.text.trim().isEmpty,
        filterName: _filterName.text.trim().isEmpty
            ? null
            : _filterName.text.trim(),
        clearFilterName: _filterName.text.trim().isEmpty,
        language: _language.text.trim().isEmpty
            ? _source.language
            : _language.text.trim(),
        page: int.tryParse(_page.text.trim()) ?? _source.page,
        itemCount: int.tryParse(_itemCount.text.trim()) ?? _source.itemCount,
      );

  CupertinoHomeComponentConfiguration get _draft => widget.initial.copyWith(
    dataSource: _configuredSource,
    source: _source.serverSource,
    view: _view,
    categories: _view.isCategory ? List.of(_categories) : const [],
    aggregateServerIds: _aggregate ? _aggregateIds.toList() : const [],
    title: _title.text.trim().isEmpty ? null : _title.text.trim(),
    clearTitle: _title.text.trim().isEmpty,
    hidden: false,
    showTitle: _showTitle,
    showYear: _showYear,
    showRating: _showRating,
    showRank: _showRank,
    cardSize: _cardSize,
    libraryIds: _libraryIds,
    clearLibraryIds: _libraryIds == null,
  );

  @override
  void initState() {
    super.initState();
    _previewContent = CupertinoHomeContentController(
      cache: widget.data.homeCache,
      seed: widget.data.initialItems,
      session: widget.session,
      tmdbToken: widget.tmdbToken,
      preferences: widget.preferences,
      page: _previewPage,
      defaultServerId: widget.lockedServerId,
    );
  }

  CupertinoHomePageConfiguration get _previewPage =>
      CupertinoHomePageConfiguration(
        id: '__component_editor__',
        name: '组件预览',
        icon: CupertinoHomePageIcon.rectangleStack,
        carouselEnabled: false,
        components: [_draft],
      );

  @override
  void dispose() {
    _previewContent.dispose();
    _title.dispose();
    _filterId.dispose();
    _filterName.dispose();
    _language.dispose();
    _page.dispose();
    _itemCount.dispose();
    super.dispose();
  }

  void _selectSource(CupertinoHomeDataSourceConfiguration result) {
    setState(() {
      if (result.provider != CupertinoHomeDataProvider.server ||
          result.serverSource != CupertinoHomeComponentSource.libraries ||
          result.serverId != _source.serverId) {
        _libraryIds = null;
      }
      _source = result;
      _filterId.text = result.filterId ?? '';
      _filterName.text = result.filterName ?? '';
      _language.text = result.language;
      _page.text = '${result.page}';
      _itemCount.text = '${result.itemCount}';
      if (!CupertinoHomeComponentConfiguration.supportsView(_source, _view)) {
        _view = CupertinoHomeComponentConfiguration.defaultView(_source);
      }
    });
    _syncPreview();
  }

  CupertinoHomeDataSourceConfiguration _sourceForView(
    CupertinoHomeComponentView view,
  ) {
    if (view.isCategory) {
      return const CupertinoHomeDataSourceConfiguration.server(
        CupertinoHomeComponentSource.libraries,
      );
    }
    if (view == CupertinoHomeComponentView.resumeAggregate) {
      return const CupertinoHomeDataSourceConfiguration.server(
        CupertinoHomeComponentSource.resume,
      );
    }
    if (!_view.isCategory &&
        !_aggregate &&
        CupertinoHomeComponentConfiguration.supportsView(_source, view)) {
      return _source;
    }
    return CupertinoHomeDataSourceConfiguration.server(
      view == CupertinoHomeComponentView.libraries
          ? CupertinoHomeComponentSource.libraries
          : view == CupertinoHomeComponentView.statistics
          ? CupertinoHomeComponentSource.statistics
          : CupertinoHomeComponentSource.featured,
      serverId: widget.lockedServerId ?? widget.servers.firstOrNull?.id,
    );
  }

  void _syncPreview() => _previewContent.update(
    page: _previewPage,
    defaultServerId: widget.lockedServerId,
  );

  void _save() {
    final page = int.tryParse(_page.text.trim());
    if (page == null || page < 1 || page > 500) {
      showCoveFeedback(
        context,
        '页码必须在 1 到 500 之间',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final itemCount = int.tryParse(_itemCount.text.trim());
    if (itemCount == null || itemCount < 1 || itemCount > 40) {
      showCoveFeedback(
        context,
        '显示数量必须在 1 到 40 之间',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (_view.isCategory && _categories.isEmpty) {
      showCoveFeedback(context, '请至少添加一个分类');
      return;
    }
    final source = _configuredSource;
    if (source.provider == CupertinoHomeDataProvider.tmdb &&
        widget.tmdbToken.trim().isEmpty) {
      showCoveFeedback(
        context,
        '当前安装包未配置 TMDB',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (source.provider == CupertinoHomeDataProvider.server &&
        !_view.isCategory &&
        !_aggregate &&
        source.serverId == null &&
        widget.lockedServerId == null) {
      showCoveFeedback(
        context,
        '请选择媒体服务器',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final needsFilter =
        source.provider == CupertinoHomeDataProvider.server &&
            source.serverSource == CupertinoHomeComponentSource.library ||
        source.provider == CupertinoHomeDataProvider.tmdb &&
            const {
              CupertinoHomeTmdbQuery.genre,
              CupertinoHomeTmdbQuery.watchProvider,
              CupertinoHomeTmdbQuery.company,
            }.contains(source.tmdbQuery);
    if (needsFilter && source.filterId == null) {
      showCoveFeedback(
        context,
        '请先选择具体数据项',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (source.provider == CupertinoHomeDataProvider.tmdb &&
        source.language.trim().isEmpty) {
      showCoveFeedback(
        context,
        '请输入语言代码',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    Navigator.pop(context, _draft.copyWith(hidden: widget.initial.hidden));
  }

  @override
  Widget build(BuildContext context) =>
      _choosingView ? _viewPicker(context) : _editor(context);

  Widget _editor(BuildContext context) => Column(
    children: [
      _sheetHeader(
        context,
        title: widget.isNew ? '配置组件' : '编辑组件',
        leading: widget.isNew ? '上一步' : '取消',
        onLeading: widget.isNew
            ? () => setState(() => _choosingView = true)
            : () => Navigator.pop(context),
        trailing: widget.isNew ? '添加' : '保存',
        onTrailing: _save,
      ),
      Expanded(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 28),
          children: [
            Row(
              children: [
                Expanded(child: _groupLabel(context, '预览')),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 34),
                  onPressed: () => setState(() => _choosingView = true),
                  foregroundColor: CoveCupertinoColors.controlAccent(context),
                  child: const Text('更换'),
                ),
              ],
            ),
            AnimatedBuilder(
              animation: _previewContent,
              builder: (context, _) => CupertinoHomeComponentPreview(
                component: _draft,
                snapshot: _previewContent.snapshots[widget.initial.id],
                preferences: widget.preferences,
              ),
            ),
            const SizedBox(height: 22),
            _groupLabel(context, '组件标题'),
            CoveCupertinoGroupedSurface(
              child: CupertinoTextField.borderless(
                controller: _title,
                placeholder: _defaultTitle,
                maxLength: 40,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 22),
            if (_view != CupertinoHomeComponentView.statistics) ...[
              _groupLabel(context, '视图调整'),
              CoveCupertinoGroupedSurface(
                child: Column(
                  children: [
                    if (_supportsRank)
                      _switchRow(
                        context,
                        title: '显示排序',
                        value: _showRank,
                        onChanged: (value) {
                          setState(() => _showRank = value);
                          _syncPreview();
                        },
                      ),
                    _switchRow(
                      context,
                      title: '显示标题',
                      value: _showTitle,
                      onChanged: (value) {
                        setState(() => _showTitle = value);
                        _syncPreview();
                      },
                    ),
                    if (_supportsMetadata && _showTitle) ...[
                      _switchRow(
                        context,
                        title: '显示年份',
                        value: _showYear,
                        onChanged: (value) {
                          setState(() => _showYear = value);
                          _syncPreview();
                        },
                      ),
                      _switchRow(
                        context,
                        title: '显示评分',
                        value: _showRating,
                        onChanged: (value) {
                          setState(() => _showRating = value);
                          _syncPreview();
                        },
                      ),
                    ],
                    if (_supportsCardSize)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                        child: Row(
                          children: [
                            const Expanded(child: Text('卡片大小')),
                            _cardSizeSelector(context),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
            ],
            _groupLabel(
              context,
              _aggregate
                  ? '聚合服务器'
                  : _view.isCategory
                  ? '分类入口'
                  : '数据源',
            ),
            if (_aggregate)
              _aggregatePicker(context)
            else if (_view.isCategory)
              _categoryPicker(context)
            else
              _CupertinoHomeSourcePicker(
                value: _configuredSource,
                tmdbToken: widget.tmdbToken,
                preferences: widget.preferences,
                servers: widget.servers,
                requiredView: _view,
                lockedServerId: widget.lockedServerId,
                onChanged: _selectSource,
              ),
            if (_needsSourceParameters) ...[
              const SizedBox(height: 22),
              _groupLabel(context, '参数配置'),
              AnimatedBuilder(
                animation: _previewContent,
                builder: (context, _) => _sourceParameters(context),
              ),
            ],
            if (!_view.isCategory &&
                _source.provider == CupertinoHomeDataProvider.server &&
                _source.serverSource ==
                    CupertinoHomeComponentSource.libraries) ...[
              const SizedBox(height: 22),
              _groupLabel(context, '媒体库'),
              AnimatedBuilder(
                animation: _previewContent,
                builder: (context, _) => _libraryScope(context),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
