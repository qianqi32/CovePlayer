part of 'cupertino_home_page_editor.dart';

extension _HomeComponentOptions on _CupertinoHomeComponentEditorState {
  Widget _aggregatePicker(BuildContext context) {
    final servers = widget.servers
        .where((s) => !s.isPrivate && s.includeInAggregation)
        .toList();
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          CupertinoListTile(
            title: const Text('全部允许聚合的服务器'),
            trailing: _aggregateIds.isEmpty
                ? const Icon(CupertinoIcons.check_mark_circled_solid)
                : null,
            onTap: () {
              _refreshView(_aggregateIds.clear);
              _syncPreview();
            },
          ),
          for (final server in servers)
            CupertinoListTile(
              leading: CupertinoServerPageIcon(server: server, size: 30),
              title: Text(server.displayName),
              trailing: Icon(
                _aggregateIds.contains(server.id)
                    ? CupertinoIcons.check_mark_circled_solid
                    : CupertinoIcons.circle,
              ),
              onTap: () {
                _refreshView(() {
                  if (!_aggregateIds.add(server.id)) {
                    _aggregateIds.remove(server.id);
                  }
                });
                _syncPreview();
              },
            ),
        ],
      ),
    );
  }

  Widget _categoryPicker(BuildContext context) => CoveCupertinoGroupedSurface(
    child: Column(
      children: [
        for (final (index, category) in _categories.indexed)
          CupertinoListTile(
            title: Text(category.title),
            subtitle: Text(cupertinoHomeDataSourceLabel(category.source)),
            onTap: () => _editCategory(index),
            trailing: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () {
                _refreshView(() => _categories.removeAt(index));
                _syncPreview();
              },
              child: Icon(
                CupertinoIcons.minus_circle,
                semanticLabel: '删除分类',
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            ),
          ),
        CupertinoButton(
          onPressed: () => _editCategory(null),
          child: const Text('＋ 添加分类'),
        ),
      ],
    ),
  );

  Future<void> _editCategory(int? index) async {
    final existing = index == null ? null : _categories[index];
    var icon = existing?.icon;
    var name = existing?.title ?? '';
    var source =
        existing?.source ??
        const CupertinoHomeDataSourceConfiguration.server(
          CupertinoHomeComponentSource.library,
        );
    final category = await showCoveAdaptiveSheet<HomeCategory>(
      context,
      longList: true,
      builder: (_) => StatefulBuilder(
        builder: (sheet, refresh) {
          final needsFilter =
              source.provider == CupertinoHomeDataProvider.server ||
              (source.provider == CupertinoHomeDataProvider.tmdb &&
                  const {
                    CupertinoHomeTmdbQuery.genre,
                    CupertinoHomeTmdbQuery.company,
                    CupertinoHomeTmdbQuery.watchProvider,
                  }.contains(source.tmdbQuery));
          final label =
              source.filterName ?? cupertinoHomeDataSourceLabel(source);
          return Column(
            children: [
              CoveModalHeader(
                title: '分类设置',
                cupertinoTrailing: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: needsFilter && source.filterId == null
                      ? null
                      : () => Navigator.pop(
                          sheet,
                          HomeCategory(
                            name.isEmpty ? label : name,
                            source,
                            icon: icon,
                          ),
                        ),
                  child: const Text('保存'),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    CoveCupertinoGroupedSurface(
                      child: CupertinoTextFormFieldRow(
                        prefix: const Text('标题'),
                        initialValue: name,
                        placeholder: label,
                        maxLength: 40,
                        onChanged: (value) => name = value.trim(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _groupLabel(sheet, '分类图标'),
                    SizedBox(
                      height: 46,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final option in <CupertinoHomePageIcon?>[
                            null,
                            ...CupertinoHomePageIcon.values,
                          ])
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => refresh(() => icon = option),
                              child: Icon(
                                option == null
                                    ? CupertinoIcons.nosign
                                    : cupertinoHomePageIconData(option),
                                color: option == icon
                                    ? CoveCupertinoColors.controlAccent(sheet)
                                    : CupertinoColors.secondaryLabel
                                          .resolveFrom(sheet),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _CupertinoHomeSourcePicker(
                      value: source,
                      tmdbToken: widget.tmdbToken,
                      preferences: widget.preferences,
                      servers: widget.servers,
                      serverSources: const [
                        CupertinoHomeComponentSource.library,
                      ],
                      onChanged: (value) => refresh(() => source = value),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || category == null) return;
    _refreshView(() {
      if (index == null) {
        _categories.add(category);
      } else {
        _categories[index] = category;
      }
    });
    _syncPreview();
  }

  Widget _cardSizeSelector(BuildContext context) => Flexible(
    flex: 2,
    child: prism.SegmentedControl<CupertinoHomeCardSize>(
      value: _cardSize,
      segments: [
        for (final size in CupertinoHomeCardSize.values)
          (size, cupertinoHomeCardSizeLabel(size)),
      ],
      onChanged: (size) {
        _refreshView(() => _cardSize = size);
        _syncPreview();
      },
    ),
  );

  bool get _supportsMetadata => const {
    CupertinoHomeComponentView.landscape,
    CupertinoHomeComponentView.resumeAggregate,
    CupertinoHomeComponentView.poster,
    CupertinoHomeComponentView.sideInfo,
    CupertinoHomeComponentView.topInfo,
    CupertinoHomeComponentView.stack,
    CupertinoHomeComponentView.posterStack,
    CupertinoHomeComponentView.playlist,
  }.contains(_view);

  bool get _supportsRank => const {
    CupertinoHomeComponentView.hero,
    CupertinoHomeComponentView.landscape,
    CupertinoHomeComponentView.resumeAggregate,
    CupertinoHomeComponentView.poster,
    CupertinoHomeComponentView.libraries,
  }.contains(_view);

  bool get _supportsCardSize =>
      _view.isCategory ||
      const {
        CupertinoHomeComponentView.landscape,
        CupertinoHomeComponentView.resumeAggregate,
        CupertinoHomeComponentView.poster,
        CupertinoHomeComponentView.libraries,
      }.contains(_view);

  bool get _needsSourceParameters =>
      _source.provider == CupertinoHomeDataProvider.tmdb;

  Widget _sourceParameters(BuildContext context) {
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('语言'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _language,
                    textAlign: TextAlign.end,
                    placeholder: 'zh-CN',
                    onChanged: (_) => _refreshView(() {}),
                  ),
                ),
              ],
            ),
          ),
          _divider(context),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('显示数量'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _itemCount,
                    textAlign: TextAlign.end,
                    keyboardType: TextInputType.number,
                    placeholder: '20',
                    onChanged: (_) => _refreshView(() {}),
                  ),
                ),
              ],
            ),
          ),
          _divider(context),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('页码'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _page,
                    textAlign: TextAlign.end,
                    keyboardType: TextInputType.number,
                    placeholder: '1',
                    onChanged: (_) => _refreshView(() {}),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _libraryScope(BuildContext context) {
    final snapshot = _previewContent.snapshots[widget.initial.id];
    if (snapshot == null || (snapshot.isWaiting && !snapshot.hasData)) {
      return const SizedBox(
        height: 92,
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (snapshot.error != null) {
      return const CoveCupertinoStatus(message: '媒体库加载失败');
    }
    final all = snapshot.mediaItems;
    final byId = {for (final library in all) library.id: library};
    final selectedIds = _libraryIds == null
        ? snapshot.server!
              .arrangeLibraries(all, (library) => library.id)
              .map((library) => library.id)
              .toList()
        : _libraryIds!.where(byId.containsKey).toList();
    final selected = selectedIds.map((id) => byId[id]!).toList();
    final selectedSet = selectedIds.toSet();
    final unselected = all
        .where((library) => !selectedSet.contains(library.id))
        .toList();
    final libraries = [...selected, ...unselected];
    if (libraries.isEmpty) {
      return const CoveCupertinoStatus(message: '当前服务器没有媒体库');
    }
    return CoveCupertinoGroupedSurface(
      child: ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: libraries.length,
        onReorderItem: (oldIndex, newIndex) {
          if (oldIndex >= selected.length || newIndex > selected.length) return;
          final next = List<String>.of(selectedIds);
          next.insert(newIndex, next.removeAt(oldIndex));
          _refreshView(() => _libraryIds = next);
          _syncPreview();
        },
        itemBuilder: (context, index) {
          final library = libraries[index];
          final selected = selectedSet.contains(library.id);
          return Column(
            key: ValueKey(library.id),
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      onPressed: () {
                        final next = List<String>.of(selectedIds);
                        if (selected) {
                          next.remove(library.id);
                        } else {
                          next.add(library.id);
                        }
                        _refreshView(() => _libraryIds = next);
                        _syncPreview();
                      },
                      child: Icon(
                        selected
                            ? CupertinoIcons.check_mark_circled_solid
                            : CupertinoIcons.circle,
                        color: selected
                            ? CoveCupertinoColors.selectionAccent(context)
                            : CupertinoColors.tertiaryLabel.resolveFrom(
                                context,
                              ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        library.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (selected)
                      ReorderableDragStartListener(
                        index: index,
                        child: const SizedBox.square(
                          dimension: 48,
                          child: Icon(CupertinoIcons.line_horizontal_3),
                        ),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
              if (index < libraries.length - 1) _divider(context),
            ],
          );
        },
      ),
    );
  }

  Widget _viewPicker(BuildContext context) {
    const views = CupertinoHomeComponentView.values;
    return Column(
      children: [
        _sheetHeader(
          context,
          title: '选择视图',
          leading: '取消',
          onLeading: widget.isNew
              ? () => Navigator.pop(context)
              : () => _refreshView(() => _choosingView = false),
        ),
        Expanded(
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            itemCount: views.length,
            separatorBuilder: (_, _) => const SizedBox(height: 26),
            itemBuilder: (context, index) {
              final view = views[index];
              final resume = view == CupertinoHomeComponentView.resumeAggregate;
              final selected = view == _view;
              final preview = _draft.copyWith(view: view, hidden: false);
              return CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () {
                  final source = _sourceForView(view);
                  _refreshView(() {
                    _view = view;
                    _choosingView = false;
                  });
                  if (source != _source) {
                    _selectSource(source);
                  } else {
                    _syncPreview();
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            cupertinoHomeComponentViewLabel(view),
                            style: TextStyle(
                              color: CupertinoColors.label.resolveFrom(context),
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            CupertinoIcons.check_mark_circled_solid,
                            color: CoveCupertinoColors.controlAccent(context),
                            size: 22,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _viewDescription(view),
                      style: CoveCupertinoTypography.status(context),
                    ),
                    const SizedBox(height: 12),
                    ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.groupRadius,
                      ),
                      child: AnimatedBuilder(
                        animation: _previewContent,
                        builder: (context, _) {
                          final snapshot =
                              _previewContent.snapshots[widget.initial.id];
                          if (resume != _aggregate ||
                              view.isCategory != _view.isCategory ||
                              snapshot == null ||
                              !snapshot.hasData ||
                              !CupertinoHomeComponentConfiguration.supportsView(
                                snapshot.source,
                                view,
                              )) {
                            return _viewIllustration(context, view, resume);
                          }
                          return IgnorePointer(
                            child: CupertinoHomeComponentPreview(
                              component: preview,
                              preferences: widget.preferences,
                              snapshot: snapshot,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sheetHeader(
    BuildContext context, {
    required String title,
    required String leading,
    required VoidCallback onLeading,
    String? trailing,
    VoidCallback? onTrailing,
  }) => SizedBox(
    height: 58,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Text(title, style: CoveCupertinoTypography.navigationTitle(context)),
        Align(
          alignment: Alignment.centerLeft,
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: onLeading,
            child: Text(
              leading,
              style: TextStyle(
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          ),
        ),
        if (trailing != null)
          Align(
            alignment: Alignment.centerRight,
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: onTrailing,
              foregroundColor: CoveCupertinoColors.controlAccent(context),
              child: Text(trailing),
            ),
          ),
      ],
    ),
  );

  Widget _viewIllustration(
    BuildContext context,
    CupertinoHomeComponentView view,
    bool resume,
  ) {
    final (count, ratio, icon) = switch (view) {
      CupertinoHomeComponentView.resumeAggregate => (
        2,
        16 / 9,
        CupertinoIcons.play_circle_fill,
      ),
      CupertinoHomeComponentView.categoryLandscape => (
        2,
        16 / 9,
        CupertinoIcons.folder_fill,
      ),
      CupertinoHomeComponentView.categoryPoster => (
        4,
        2 / 3,
        CupertinoIcons.folder_fill,
      ),
      CupertinoHomeComponentView.categoryStack => (
        3,
        .9,
        CupertinoIcons.square_stack_3d_up_fill,
      ),
      CupertinoHomeComponentView.hero => (1, 2.5, CupertinoIcons.photo),
      CupertinoHomeComponentView.poster => (4, 2 / 3, CupertinoIcons.film),
      CupertinoHomeComponentView.posterStack => (
        4,
        2 / 3,
        CupertinoIcons.square_stack,
      ),
      CupertinoHomeComponentView.libraries => (
        3,
        1.5,
        CupertinoIcons.folder_fill,
      ),
      CupertinoHomeComponentView.statistics => (
        3,
        1.2,
        CupertinoIcons.chart_bar_fill,
      ),
      CupertinoHomeComponentView.playlist => (
        2,
        1.3,
        CupertinoIcons.music_note_list,
      ),
      CupertinoHomeComponentView.stack => (3, 1.0, CupertinoIcons.list_bullet),
      CupertinoHomeComponentView.sideInfo => (
        2,
        1.5,
        CupertinoIcons.rectangle_grid_1x2,
      ),
      CupertinoHomeComponentView.topInfo => (
        2,
        1.5,
        CupertinoIcons.text_alignleft,
      ),
      CupertinoHomeComponentView.landscape => (
        2,
        16 / 9,
        CupertinoIcons.play_fill,
      ),
    };
    final tint = CoveCupertinoColors.controlAccent(context);
    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: AspectRatio(
              aspectRatio: ratio,
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: tint.withValues(alpha: .1),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (view == CupertinoHomeComponentView.categoryStack)
                        for (final angle in [-.22, .22, 0.0])
                          Transform.rotate(
                            angle: angle,
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              widthFactor: .48,
                              heightFactor: .68,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: angle == 0
                                      ? tint
                                      : tint.withValues(alpha: .35),
                                  shape: RoundedSuperellipseBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: angle == 0
                                    ? Icon(
                                        icon,
                                        color: prism.ColorScheme.of(context)
                                            .onPrimary,
                                      )
                                    : null,
                              ),
                            ),
                          )
                      else
                        Icon(icon, color: tint),
                      if (resume)
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: FractionallySizedBox(
                            widthFactor: i == 0 ? .6 : .3,
                            child: Container(height: 4, color: tint),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _viewDescription(CupertinoHomeComponentView view) => switch (view) {
    CupertinoHomeComponentView.resumeAggregate => '合并多个服务器的续播记录，最近播放的排在最前',
    CupertinoHomeComponentView.categoryLandscape => '横向封面展示媒体库、TMDB 或组件分类',
    CupertinoHomeComponentView.categoryPoster => '用竖版海报横排展示自选分类',
    CupertinoHomeComponentView.categoryStack => '扇形叠放前三张封面，显示分类名称与数量',
    CupertinoHomeComponentView.hero => '大幅横向内容卡片',
    CupertinoHomeComponentView.landscape => '16:9 横向内容卡片',
    CupertinoHomeComponentView.poster => '2:3 竖向海报卡片',
    CupertinoHomeComponentView.sideInfo => '左侧图片与右侧信息',
    CupertinoHomeComponentView.topInfo => '顶部信息与横向封面',
    CupertinoHomeComponentView.stack => '紧凑纵向内容列表',
    CupertinoHomeComponentView.posterStack => '竖向海报堆叠',
    CupertinoHomeComponentView.playlist => '片单与后续推荐',
    CupertinoHomeComponentView.libraries => '横向媒体库入口卡片',
    CupertinoHomeComponentView.statistics => '媒体库资源统计',
  };
}
