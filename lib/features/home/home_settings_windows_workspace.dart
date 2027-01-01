part of 'home_page.dart';

extension _WindowsSettingCommands on _HomePageState {
  void _openWindowsSetting(int tab, _SettingsSearchEntry entry) {
    _selectTab(tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = _windowsSettingsKey.currentState;
      if (settings != null) settings._openSearchResult(settings.context, entry);
    });
  }
}

class _WindowsWorkspaceCategory {
  const _WindowsWorkspaceCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
}

extension _SettingsTabWindowsWorkspace on _SettingsTabState {
  static const _categories = <_WindowsWorkspaceCategory>[
    _WindowsWorkspaceCategory(
      id: 'favorites',
      title: '主页',
      subtitle: '常用设置',
      icon: Icons.home_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'appearance',
      title: '外观与材质',
      subtitle: '主题色彩、字号与桌面排版',
      icon: Icons.palette_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'library',
      title: '媒体库',
      subtitle: '首页展示、海报角标与缓存清理',
      icon: Icons.photo_library_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'player',
      title: '播放器',
      subtitle: 'MDK / MPV 内核、画面与解码参数',
      icon: Icons.play_circle_outline_rounded,
    ),
    _WindowsWorkspaceCategory(
      id: 'interaction',
      title: '交互与快捷键',
      subtitle: '指针手势与桌面物理键帽快捷键',
      icon: Icons.keyboard_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'danmaku',
      title: '弹幕与字幕',
      subtitle: '弹幕源、热力曲线与字幕样式',
      icon: Icons.comment_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'backup',
      title: '备份与同步',
      subtitle: 'WebDAV 配置备份与播放状态同步',
      icon: Icons.cloud_sync_outlined,
    ),
    _WindowsWorkspaceCategory(
      id: 'about',
      title: '关于此应用',
      subtitle: '版本信息、日志诊断与故障排查',
      icon: Icons.info_outline_rounded,
    ),
  ];

  String _resolveWindowsWorkspaceCategoryId(String groupId) =>
      switch (groupId) {
        'general' => 'appearance',
        'favorites' ||
        'appearance' ||
        'library' ||
        'player' ||
        'interaction' ||
        'danmaku' ||
        'backup' ||
        'about' => groupId,
        _ => 'favorites',
      };

  Widget _buildWindowsSettingsWorkspace(BuildContext context) {
    return CoveWindowsFluentTheme(
      child: Builder(
        builder: (context) {
          final fluentTheme = fluent.FluentTheme.of(context);
          final pageBg = Theme.of(context).colorScheme.surface;

          final selectedId = _resolveWindowsWorkspaceCategoryId(
            _selectedWindowsSettingsGroup,
          );
          final activeCategory = _categories.firstWhere(
            (cat) => cat.id == selectedId,
            orElse: () => _categories.first,
          );
          final canPop = Navigator.of(context).canPop();

          return Material(
            color: pageBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 24, 10),
                  child: Row(
                    children: [
                      if (canPop) ...[
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        context.l10n.text(activeCategory.title),
                        key: const ValueKey('windows-settings-title'),
                        style: fluentTheme.typography.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (MediaQuery.sizeOf(context).width < 860)
                        IconButton(
                          tooltip: '搜索设置',
                          onPressed: () => _showSettingsSearch(context),
                          icon: const Icon(Icons.search),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = MediaQuery.sizeOf(context).width < 860;
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              key: const ValueKey(
                                'windows-settings-category-strip',
                              ),
                              height: 44,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  8,
                                ),
                                children: [
                                  for (final cat in _categories)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 6,
                                      ),
                                      child: _WindowsWorkspaceCategoryButton(
                                        key: ValueKey(
                                          'windows-settings-category-${cat.id}',
                                        ),
                                        category: cat,
                                        selected: selectedId == cat.id,
                                        compactHorizontal: true,
                                        onPressed: () =>
                                            _scrollToWindowsSettingsGroup(
                                              cat.id,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Scrollbar(
                                controller: _windowsSettingsScrollController,
                                child: SingleChildScrollView(
                                  key: const ValueKey(
                                    'windows-settings-content',
                                  ),
                                  controller: _windowsSettingsScrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    8,
                                    18,
                                    36,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: _buildWindowsWorkspaceBody(
                                      context,
                                      selectedId,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }

                      final floatingCardNav = Align(
                        alignment: Alignment.topLeft,
                        child: Container(
                          key: const ValueKey(
                            'windows-settings-category-strip',
                          ),
                          width: 204,
                          margin: const EdgeInsets.fromLTRB(20, 4, 0, 20),
                          padding: const EdgeInsets.all(6),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Autocomplete<_SettingsSearchEntry>(
                                  displayStringForOption: (entry) =>
                                      entry.title,
                                  optionsBuilder: (value) =>
                                      value.text.trim().isEmpty
                                      ? const <_SettingsSearchEntry>[]
                                      : _matchingSettings(
                                          context,
                                          value.text.trim().toLowerCase(),
                                        ),
                                  onSelected: (entry) =>
                                      _openSearchResult(context, entry),
                                  fieldViewBuilder:
                                      (context, controller, focus, submit) =>
                                          TextField(
                                            key: const ValueKey(
                                              'windows-settings-search',
                                            ),
                                            focusNode: focus,
                                            controller: controller,
                                            onSubmitted: (_) => submit(),
                                            decoration: InputDecoration(
                                              isDense: true,
                                              hintText: '搜索设置',
                                              focusedBorder: OutlineInputBorder(
                                                borderSide: BorderSide(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary,
                                                ),
                                                borderRadius:
                                                    const BorderRadius.all(
                                                      Radius.circular(999),
                                                    ),
                                              ),
                                              filled: true,
                                              fillColor: desktopSoftFill(
                                                context,
                                              ),
                                              border: OutlineInputBorder(
                                                borderSide: BorderSide.none,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.search,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                ),
                                for (final cat in _categories)
                                  _WindowsWorkspaceCategoryButton(
                                    key: ValueKey(
                                      'windows-settings-category-${cat.id}',
                                    ),
                                    category: cat,
                                    selected: selectedId == cat.id,
                                    onPressed: () =>
                                        _scrollToWindowsSettingsGroup(cat.id),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                      final body = Expanded(
                        child: Scrollbar(
                          controller: _windowsSettingsScrollController,
                          child: SingleChildScrollView(
                            key: const ValueKey('windows-settings-content'),
                            controller: _windowsSettingsScrollController,
                            padding: const EdgeInsets.fromLTRB(22, 4, 24, 40),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 760,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: _buildWindowsWorkspaceBody(
                                    context,
                                    selectedId,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [floatingCardNav, body],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildWindowsWorkspaceBody(
    BuildContext context,
    String categoryId,
  ) => switch (categoryId) {
    'favorites' => [_buildWindowsFavoritesHome(context)],
    'appearance' => [
      _desktopAppearance(context),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.appearance,
        Column(
          children: [
            CoveSettingsSection(
              title: '字体与页面背景',
              children: appAppearanceTiles(context, preferences),
            ),
            _buildWideDestinationContent(
              context,
              _SettingsDestination.appearance,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.layout,
        _buildWideDestinationContent(context, _SettingsDestination.layout),
      ),
    ],
    'library' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.library,
        _buildWideDestinationContent(context, _SettingsDestination.library),
      ),
    ],
    'player' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.player,
        _buildWideDestinationContent(context, _SettingsDestination.player),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.experiments,
        _buildWideDestinationContent(context, _SettingsDestination.experiments),
      ),
    ],
    'interaction' => [
      const _WindowsShortcutKeycapSection(),
      const SizedBox(height: 20),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.interaction,
        _buildWideDestinationContent(context, _SettingsDestination.interaction),
      ),
    ],
    'danmaku' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.danmaku,
        _buildWideDestinationContent(context, _SettingsDestination.danmaku),
      ),
      const SizedBox(height: 16),
      CoveSettingsSection(
        title: context.l10n.text('音频与字幕'),
        children: _trackTiles(context),
      ),
    ],
    'backup' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.backup,
        _buildWideDestinationContent(context, _SettingsDestination.backup),
      ),
      const SizedBox(height: 16),
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.sync,
        Column(
          children: [
            _buildWideDestinationContent(context, _SettingsDestination.sync),
            SyncSettingsPage(preferences: preferences, embedded: true),
          ],
        ),
      ),
    ],
    'about' => [
      _wrapWindowsHighlightTarget(
        context,
        _SettingsDestination.about,
        _buildWideDestinationContent(context, _SettingsDestination.about),
      ),
    ],
    _ => [_buildWindowsFavoritesHome(context)],
  };

  Widget _buildWindowsFavoritesHome(BuildContext context) {
    final l10n = context.l10n;
    final engineLabel = switch (preferences.playerEngine) {
      PlayerEnginePreference.automatic => l10n.text('自动'),
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.exoPlayer => 'ExoPlayer',
    };

    final cards = <Widget>[
      CoveSettingsTile(
        key: const ValueKey('windows-favorite-engine'),
        icon: Icons.memory_rounded,
        title: l10n.text('播放内核'),
        description: l10n.text('选择默认桌面硬解引擎（MDK 或 MPV）'),
        trailing: _FavoriteCycleButton(
          label: engineLabel,
          onPressed: () {
            final next = switch (preferences.playerEngine) {
              PlayerEnginePreference.automatic => PlayerEnginePreference.mdk,
              PlayerEnginePreference.mdk => PlayerEnginePreference.mpv,
              _ => PlayerEnginePreference.automatic,
            };
            unawaited(preferences.setPlayerEngine(next));
          },
        ),
        onTap: () => _scrollToWindowsSettingsGroup('player'),
      ),
      CoveSettingsTile(
        key: const ValueKey('windows-favorite-autoplay'),
        icon: Icons.skip_next_rounded,
        title: l10n.text('自动连播下一集'),
        description: l10n.text('当前集播放完毕后自动无缝衔接下一集'),
        trailing: CoveDesktopSwitch(
          checked: preferences.autoPlayNext,
          onChanged: preferences.setAutoPlayNext,
        ),
        onTap: () => _scrollToWindowsSettingsGroup('player'),
      ),
      CoveSettingsTile(
        key: const ValueKey('windows-favorite-danmaku'),
        icon: Icons.comment_outlined,
        title: l10n.text('默认开启弹幕'),
        description: l10n.text('起播时自动匹配并显示实时弹幕轨道'),
        trailing: CoveDesktopSwitch(
          checked: preferences.danmakuEnabled,
          onChanged: preferences.setDanmakuEnabled,
        ),
        onTap: () => _scrollToWindowsSettingsGroup('danmaku'),
      ),
      CoveSettingsTile(
        key: const ValueKey('windows-favorite-spotlight'),
        icon: Icons.view_carousel_outlined,
        title: l10n.text('首页 Spotlight 推荐'),
        description: l10n.text('展示全宽影院轮播海报与右下预览岛'),
        trailing: CoveDesktopSwitch(
          checked: preferences.showFeaturedCarousel,
          onChanged: preferences.setShowFeaturedCarousel,
        ),
        onTap: () => _scrollToWindowsSettingsGroup('library'),
      ),
      CoveSettingsTile(
        key: const ValueKey('windows-favorite-shortcuts'),
        icon: Icons.keyboard_alt_outlined,
        title: l10n.text('快捷键速查'),
        description: l10n.text('查看桌面播放控制、倍速与搜索键位映射'),
        trailing: CoveDesktopPill(
          onPressed: () => _scrollToWindowsSettingsGroup('interaction'),
          child: Text(l10n.text('查看')),
        ),
        onTap: () => _scrollToWindowsSettingsGroup('interaction'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: const ValueKey('windows-favorite-theme'),
          child: _desktopAppearance(context, compact: true),
        ),
        const SizedBox(height: 20),
        CoveSettingsSection(title: l10n.text('常用设置'), children: cards),
        const SizedBox(height: 22),
        CoveSettingsSection(
          title: l10n.text('缓存与快速跳转'),
          children: [
            const _ImageCacheTile(),
            const _MediaDataCacheTile(),
            CoveSettingsTile(
              icon: Icons.bug_report_outlined,
              title: l10n.text('日志与崩溃诊断'),
              subtitle: l10n.text('查看播放日志和崩溃报告'),
              onTap: () => _scrollToWindowsSettingsGroup('about'),
            ),
          ],
        ),
      ],
    );
  }
}
