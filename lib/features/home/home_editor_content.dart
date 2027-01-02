part of 'cupertino_home_page_editor.dart';

extension _HomeEditorContent on _CupertinoHomePageEditorState {
  Widget _editorContent(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: Listenable.merge([_content, widget.data]),
          builder: (context, _) => _componentList(
            context,
            bottomPadding: 92,
            itemBuilder: _sourceComponentCard,
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 12 + MediaQuery.viewPaddingOf(context).bottom,
        child: Center(child: _addButton(context)),
      ),
    ],
  );

  Widget _componentList(
    BuildContext context, {
    required double bottomPadding,
    required Widget Function(BuildContext, int) itemBuilder,
  }) => ReorderableListView.builder(
    physics: const BouncingScrollPhysics(),
    buildDefaultDragHandles: false,
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      bottomPadding + MediaQuery.viewPaddingOf(context).bottom,
    ),
    header: _editorHeader(context),
    footer: _editorFooter(context),
    itemCount: _components.length,
    onReorderItem: _reorder,
    proxyDecorator: (child, _, animation) =>
        FadeTransition(opacity: animation, child: child),
    itemBuilder: (context, index) => Padding(
      key: ValueKey(_components[index].id),
      padding: const EdgeInsets.only(bottom: 12),
      child: itemBuilder(context, index),
    ),
  );

  Widget _navigation(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: CoveCupertinoTokens.pageHorizontalInset,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.back,
            label: '返回',
            onPressed: _saving ? null : () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _identityLocked
                      ? widget.sourceServer!.displayName
                      : _name.text.trim().isEmpty
                      ? '空白页面'
                      : _name.text.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.rootTitle(context),
                ),
                Text(
                  '${_components.length} 个组件',
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ),
          ),
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.check_mark,
            label: '保存',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    ),
  );

  Widget _editorHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoFormSection(
        title: '探索',
        children: [
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            onPressed: () => showListPlaza(
              context,
              _draftPage.copyWith(components: List.of(_components)),
              (page) async {
                await widget.onSave(page);
                if (!mounted) return;
                _refreshView(() {
                  _components
                    ..clear()
                    ..addAll(page.components);
                  _initialComponents
                    ..clear()
                    ..addAll(page.components);
                  _initialDraft = page;
                });
                _syncPreview();
              },
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9500),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    CupertinoIcons.compass_fill,
                    size: 17,
                    color: CupertinoColors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '片单广场',
                        style: CoveCupertinoTypography.settingsTitle(context),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '一键加入热门影视榜单',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 16,
                  color: CupertinoColors.tertiaryLabel.resolveFrom(context),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      _identityLocked ? _layoutHeader(context) : _customEditorHeader(context),
    ],
  );

  Widget _layoutHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _groupLabel(context, '轮播图'),
      CoveCupertinoGroupedSurface(
        child: Column(
          children: [
            _switchRow(
              context,
              title: '启用轮播图',
              value: _carouselEnabled,
              onChanged: (value) {
                _refreshView(() => _carouselEnabled = value);
                _syncPreview();
              },
            ),
            if (_carouselEnabled) ...[
              _divider(context),
              _row(
                context,
                title: '数据源',
                onTap: _editCarouselSource,
                trailing: Text(
                  cupertinoHomeDataSourceLabel(_carouselSource),
                  style: CoveCupertinoTypography.status(context),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      _groupLabel(context, '组件'),
      if (_components.isEmpty) _emptyComponents(context),
    ],
  );

  Widget _customEditorHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoFormSection(
        title: '页面外观',
        children: [
          _row(
            context,
            title: '图标',
            onTap: _selectIcon,
            trailing: CupertinoHomePageIconArtwork(
              icon: _icon,
              artwork: _iconArtwork,
              image: _iconImage,
              size: _iconArtwork == null && _iconImage == null ? 21 : 28,
              color: CupertinoColors.label.resolveFrom(context),
            ),
          ),
          CoveCupertinoInputRow(
            label: '名称',
            controller: _name,
            enabled: !_saving,
            placeholder: '输入页面名称',
            onChanged: (_) => _refreshView(() {}),
          ),
        ],
      ),
      const SizedBox(height: 18),
      _layoutHeader(context),
    ],
  );

  Widget _editorFooter(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_identityLocked) ...[
        _statisticsCard(context),
        const SizedBox(height: 16),
      ],
      if (!_identityLocked &&
          (_carouselSource.provider == CupertinoHomeDataProvider.tmdb ||
              widget.initialPage.id == 'recommended' ||
              _components.any(
                (c) => c.dataSource.provider == CupertinoHomeDataProvider.tmdb,
              )))
        CoveCupertinoFormAction(
          '恢复 TMDB 推荐布局',
          onPressed: _saving
              ? null
              : () async {
                  final confirmed = await showCoveConfirmationDialog(
                    context,
                    title: '恢复 TMDB 推荐布局？',
                    message: '当前轮播和栏目将替换为新版推荐模板。保存页面后生效。',
                    confirmLabel: '恢复布局',
                    destructive: true,
                  );
                  if (!confirmed || !mounted) return;
                  final page = recommendedHomePage(widget.initialPage.id);
                  _refreshView(() {
                    _carouselEnabled = true;
                    _carouselSource = page.carouselSource;
                    _components
                      ..clear()
                      ..addAll(page.components);
                  });
                  _syncPreview();
                },
        ),
      if (widget.onReset != null || widget.onDelete != null)
        CoveCupertinoFormSection(
          children: [
            if (widget.onReset != null)
              CoveCupertinoFormAction(
                '恢复默认布局',
                onPressed: _saving ? null : _delete,
              ),
            if (widget.onDelete != null)
              CoveCupertinoFormAction(
                '删除页面',
                destructive: true,
                onPressed: _saving ? null : _delete,
              ),
          ],
        ),
    ],
  );

  Future<void> _manageStatistics(BuildContext anchorContext) async {
    final visible = widget.preferences.showServerStatistics;
    final next = await showCoveCupertinoAnchoredMenu<bool>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭资源统计菜单',
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: !visible,
          label: visible ? '隐藏组件' : '显示组件',
          icon: visible ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
        ),
      ],
    );
    if (next == null || next == visible) return;
    await widget.preferences.setShowServerStatistics(next);
    if (mounted) _refreshView(() {});
  }

  Widget _statisticsCard(BuildContext context) {
    final visible = widget.preferences.showServerStatistics;
    final summary = widget.data.summary;
    final counts = summary?.data;
    return Opacity(
      opacity: visible ? 1 : .55,
      child: CoveCupertinoGroupedSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox.square(
                    dimension: 42,
                    child: Icon(
                      CupertinoIcons.chart_bar,
                      size: 20,
                      color: CupertinoColors.tertiaryLabel.resolveFrom(context),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '资源统计',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.sourceServer!.displayName} · 资源统计卡片${visible ? '' : ' · 已隐藏'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                    ),
                  ),
                  CoveCupertinoMenuAnchor(
                    enabled: CoveCupertinoLayout.usesAndroidStyle(context),
                    onPointerOpen: _manageStatistics,
                    builder: (anchorContext) => CupertinoButton(
                      minimumSize: const Size.square(42),
                      padding: EdgeInsets.zero,
                      onPressed: () => _manageStatistics(anchorContext),
                      child: Icon(
                        CupertinoIcons.ellipsis,
                        size: 22,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (counts != null)
                Row(
                  children: [
                    for (final entry in [
                      ('电影', counts.movies),
                      ('剧集', counts.series),
                      ('集数', counts.episodes),
                    ])
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              entry.$1,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${entry.$2}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                )
              else if (summary?.isLoading == true)
                const SizedBox(
                  height: 54,
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else
                CoveCupertinoStatus(
                  message: '暂时无法读取媒体库统计',
                  onRetry: summary?.refresh,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceComponentCard(BuildContext context, int index) {
    final component = _components[index];
    final snapshot = _content.snapshots[component.id];
    return Opacity(
      opacity: component.hidden ? .55 : 1,
      child: CoveCupertinoGroupedSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: SizedBox.square(
                      dimension: 42,
                      child: Icon(
                        CupertinoIcons.line_horizontal_3,
                        size: 20,
                        color: CupertinoColors.tertiaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          component.title?.trim().isNotEmpty == true
                              ? component.title!
                              : component.view.isCategory
                              ? '媒体分类'
                              : component.view ==
                                    CupertinoHomeComponentView.resumeAggregate
                              ? '继续观看聚合'
                              : cupertinoHomeDataSourceLabel(
                                  component.dataSource,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            _componentSourceLabel(component),
                            cupertinoHomeComponentViewLabel(component.view),
                            if (component.hidden) '已隐藏',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                    ),
                  ),
                  CoveCupertinoMenuAnchor(
                    enabled: CoveCupertinoLayout.usesAndroidStyle(context),
                    onPointerOpen: (_) => _showComponentActions(index),
                    builder: (_) => CupertinoButton(
                      key: _componentMenuKeys.putIfAbsent(
                        component.id,
                        GlobalKey.new,
                      ),
                      minimumSize: const Size.square(42),
                      padding: EdgeInsets.zero,
                      onPressed: () => _showComponentActions(index),
                      child: Icon(
                        CupertinoIcons.ellipsis,
                        size: 22,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: CupertinoHomeComponentPreview(
                  component: component,
                  snapshot: snapshot,
                  preferences: widget.preferences,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _componentSourceLabel(CupertinoHomeComponentConfiguration component) {
    if (component.view.isCategory) return '${component.categories.length} 个分类';
    if (component.view == CupertinoHomeComponentView.resumeAggregate) {
      return component.aggregateServerIds.isEmpty
          ? '全部可聚合服务器'
          : '${component.aggregateServerIds.length} 个服务器';
    }
    final source = component.dataSource;
    if (source.provider != CupertinoHomeDataProvider.server) {
      return cupertinoHomeDataSourceLabel(source);
    }
    final server = widget.servers
        .where(
          (entry) => entry.id == (source.serverId ?? widget.sourceServer?.id),
        )
        .firstOrNull;
    final label = cupertinoHomeDataSourceLabel(source);
    return server == null ? label : '${server.displayName} · $label';
  }

  Widget _addButton(BuildContext context) => Semantics(
    button: true,
    label: '添加组件',
    child: CupertinoButton(
      minimumSize: const Size.square(64),
      padding: EdgeInsets.zero,
      onPressed: _addComponent,
      foregroundColor: CoveCupertinoColors.primaryText(context),
      child: CoveCupertinoFloatingSurface(
        shape: BoxShape.circle,
        child: const SizedBox.square(
          dimension: 64,
          child: Icon(CupertinoIcons.add, size: 30),
        ),
      ),
    ),
  );

  Widget _emptyComponents(BuildContext context) => Container(
    height: 150,
    margin: const EdgeInsets.only(bottom: 10),
    decoration: ShapeDecoration(
      color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
        context,
      ),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
      ),
    ),
    child: const Center(child: Text('还没有组件')),
  );
}
