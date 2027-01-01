part of 'home_page.dart';

extension _CupertinoSettings on _SettingsTabState {
  bool _splitSettings(BuildContext context) =>
      preferences.visualStyle == AppVisualStyle.cupertino &&
      CoveCupertinoLayout.isTabletLandscape(context);

  Widget _buildCupertinoSettings(BuildContext context) {
    final master = _settingsList(context);
    if (!CoveCupertinoLayout.isTablet(context)) return master;
    final background = CoveCupertinoColors.background(context);
    if (!_splitSettings(context)) {
      return ColoredBox(
        color: background,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: master,
          ),
        ),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final sidebar = (width * .28).clamp(320.0, 340.0);
    final detail =
        _padDetail ??
        (_) => CupertinoVisualSettingsPage(preferences: preferences);
    return CoveSettingsSplitSurface(
      child: ColoredBox(
        color: background,
        child: Row(
          children: [
            SizedBox(width: sidebar, child: master),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: CoveCupertinoColors.hairline(context),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top + 64,
                  bottom: CoveCupertinoLayout.bottomClearance(context),
                ),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  removeBottom: true,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Navigator(
                        key: ValueKey(_padSection),
                        onGenerateRoute: (settings) =>
                            settings.name != Navigator.defaultRouteName
                            ? AppRoutes.onGenerateRoute(
                                settings,
                                sessionController,
                                preferences,
                              )
                            : PageRouteBuilder<void>(
                                settings: settings,
                                transitionDuration: Duration.zero,
                                pageBuilder: (context, _, _) => detail(context),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsList(BuildContext context) {
    final split = _splitSettings(context);
    final cupertino = preferences.visualStyle == AppVisualStyle.cupertino;
    Widget section({
      required String title,
      required List<Widget> children,
      double topGap = prism.listSectionGap,
    }) => cupertino
        ? AppleSettingsSection(title: title, topGap: topGap, children: children)
        : CoveSettingsSection(title: title, children: children);
    Widget destination(
      String title,
      IconData icon,
      Color iconColor,
      VoidCallback onTap, {
      String? subtitle,
      bool showValueOnAndroid = false,
      bool sidebarItem = true,
      WidgetBuilder? padBuilder,
      ValueChanged<BuildContext>? onDirectSelection,
    }) {
      void open() {
        if (split && sidebarItem && padBuilder != null) {
          _selectPadSection(title, padBuilder);
        } else {
          onTap();
        }
      }

      if (!cupertino) {
        return CoveSettingsTile(
          title: context.l10n.text(title),
          icon: icon,
          value: subtitle,
          onTap: open,
        );
      }
      final row = _CupertinoRootSettingsRow(
        title: context.l10n.text(title),
        value: subtitle,
        showValueOnAndroid: showValueOnAndroid,
        inSidebar: split && sidebarItem,
        icon: icon,
        iconColor: iconColor,
        onTap: open,
        onDirectSelection: onDirectSelection,
      );
      if (!split || !sidebarItem) return row;
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: title == _padSection
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .12)
              : null,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: row,
      );
    }

    String themeSummary() => context.l10n.text(switch (preferences.themeMode) {
      ThemeMode.system => '跟随系统',
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
    });

    String playerEngineSummary() =>
        context.l10n.text(switch (preferences.playerEngine) {
          PlayerEnginePreference.automatic => '自动选择',
          PlayerEnginePreference.exoPlayer => 'ExoPlayer',
          PlayerEnginePreference.mpv => 'MPV',
          PlayerEnginePreference.mdk => 'MDK',
        });

    String displaySummary() => context.l10n.format('字体：{font} · 海报：{poster}', {
      'font': context.l10n.text(switch (preferences.fontScale) {
        AppFontScale.small => '小',
        AppFontScale.standard => '标准',
        AppFontScale.large => '大',
        AppFontScale.extraLarge => '特大',
      }),
      'poster': context.l10n.text(switch (preferences.posterSize) {
        PosterSize.small => '小',
        PosterSize.standard => '标准',
        PosterSize.large => '大',
      }),
    });

    final query = _cupertinoSearch.text.trim().toLowerCase();
    final search = prism.SearchField(
      controller: _cupertinoSearch,
      hintText: context.l10n.text('搜索设置'),
    );
    if (query.isNotEmpty) {
      final matches = _matchingSettings(context, query);
      return CoveCupertinoPage(
        title: '设置',
        children: [
          search,
          if (matches.isEmpty) const CoveCupertinoStatus(message: '没有匹配的设置项'),
          for (final setting in matches)
            CoveSettingsTile(
              key: ValueKey('settings-search-${setting.id}'),
              icon: _settingsDestinationIcon(setting.destination),
              title: context.l10n.text(setting.title),
              subtitle: _cupertinoSearchPath(context.l10n, setting),
              onTap: () {
                FocusScope.of(context).unfocus();
                _openSearchResult(context, setting);
              },
            ),
        ],
      );
    }
    final groups = <Widget>[
      section(
        title: context.l10n.text('常规'),
        topGap: 16,
        children: [
          destination(
            '主题',
            CupertinoIcons.circle_lefthalf_fill,
            const Color(0xFFAF52DE),
            () => _openDestination(context, _SettingsDestination.appearance),
            padBuilder: (_) =>
                CupertinoVisualSettingsPage(preferences: preferences),
            subtitle: themeSummary(),
            showValueOnAndroid: true,
          ),
          destination(
            '展示',
            CupertinoIcons.paintbrush_fill,
            const Color(0xFF32ADE6),
            () => _openCupertinoDisplaySettings(context),
            subtitle: displaySummary(),
            showValueOnAndroid: true,
          ),
          destination(
            '通用',
            CupertinoIcons.gear_solid,
            const Color(0xFF8E8E93),
            () => _openCupertinoGeneralSettings(context),
            subtitle: context.l10n.text(
              preferences.autoOpenLastLibraryOnStartup ? '启动：资源' : '启动：首页',
            ),
          ),
          destination(
            '组件',
            CupertinoIcons.square_grid_2x2_fill,
            const Color(0xFF5856D6),
            () => _openCupertinoComponents(context),
          ),
        ],
      ),
      section(
        title: context.l10n.text('播放'),
        children: [
          destination(
            '播放',
            CupertinoIcons.play_fill,
            const Color(0xFF34C759),
            () => _openCupertinoPlaybackSettings(context),
            subtitle: playerEngineSummary(),
            showValueOnAndroid: true,
          ),
          destination(
            '手势',
            CupertinoIcons.hand_raised_fill,
            const Color(0xFFFF9500),
            () => _openGestureSettings(context),
          ),
          destination(
            '字幕',
            CupertinoIcons.captions_bubble_fill,
            const Color(0xFF007AFF),
            () => _openCupertinoSubtitleSettings(context),
            subtitle: context.l10n.format('默认语言：{language}', {
              'language': context.l10n.text(
                _trackLanguageLabel(preferences.subtitleLanguage),
              ),
            }),
          ),
          destination(
            '音频',
            CupertinoIcons.speaker_2_fill,
            const Color(0xFFFF2D55),
            () => _openCupertinoAudioSettings(context),
            subtitle: context.l10n.format('默认语言：{language}', {
              'language': context.l10n.text(
                _trackLanguageLabel(preferences.audioLanguage),
              ),
            }),
          ),
          destination(
            '弹幕',
            CupertinoIcons.text_bubble_fill,
            const Color(0xFF5AC8FA),
            () => _openDestination(context, _SettingsDestination.danmaku),
            padBuilder: (_) => DanmakuSettingsPage(preferences: preferences),
            subtitle: context.l10n.text(
              preferences.danmakuEnabled ? '已启用' : '已关闭',
            ),
          ),
        ],
      ),
      section(
        title: context.l10n.text('服务'),
        children: [
          destination(
            '同步',
            CupertinoIcons.arrow_2_circlepath,
            const Color(0xFF34C759),
            () => _openCupertinoSyncSettings(context),
          ),
          if (McpController.supported)
            destination(
              'MCP 远程控制（Agent）',
              CupertinoIcons.link,
              const Color(0xFF007AFF),
              () => _openMcp(context),
            ),
          destination(
            'MoviePilot',
            CupertinoIcons.bookmark_fill,
            const Color(0xFF007AFF),
            () => _openMoviePilot(context),
            showValueOnAndroid: true,
            subtitle: _moviePilotStatus,
          ),
          destination(
            '订阅 Webhook',
            CupertinoIcons.link,
            const Color(0xFF657389),
            () => _openWebhooks(context),
          ),
          destination(
            'TMDB',
            CupertinoIcons.film_fill,
            const Color(0xFF32ADE6),
            () => _openTmdbSettings(context),
            showValueOnAndroid: true,
            subtitle: preferences.tmdbReadAccessToken.trim().isEmpty
                ? '未配置'
                : '已配置',
            padBuilder: (_) => TmdbSettingsPage(preferences: preferences),
          ),
          destination(
            'AI 翻译',
            CupertinoIcons.sparkles,
            const Color(0xFF5856D6),
            () => _openAiSubtitleSettings(context),
            padBuilder: (_) => AiSubtitleSettingsPage(preferences: preferences),
          ),
        ],
      ),
      section(
        title: context.l10n.text('数据'),
        children: [
          destination(
            '下载',
            CupertinoIcons.arrow_down_circle_fill,
            const Color(0xFFFF9500),
            () => _openDownloads(context),
          ),
          destination(
            '缓存',
            CupertinoIcons.archivebox_fill,
            const Color(0xFF8E8E93),
            () => _openCupertinoCacheSettings(context),
          ),
          destination(
            '备份',
            CupertinoIcons.cloud_upload_fill,
            const Color(0xFF007AFF),
            () => _openDestination(context, _SettingsDestination.backup),
            padBuilder: (_) => WebDavBackupPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
          destination(
            '关于',
            CupertinoIcons.info,
            const Color(0xFF007AFF),
            () => _openDestination(context, _SettingsDestination.about),
            padBuilder: (_) => AboutPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        ],
      ),
    ];
    if (!cupertino) return _CenteredSettingsContent(children: groups);
    return CoveCupertinoPage(title: '设置', children: [search, ...groups]);
  }

  Future<void> _selectCupertinoLanguage(BuildContext context) async {
    final selected = await showCoveCupertinoPicker<AppLocalePreference>(
      context,
      title: '语言',
      options: {
        for (final value in AppLocalePreference.values)
          value: context.l10n.localeLabel(value),
      },
      selected: preferences.appLocalePreference,
    );
    if (selected != null) await preferences.setAppLocalePreference(selected);
  }

  void _openSettingsContent(
    BuildContext context,
    String title,
    WidgetBuilder builder,
  ) {
    if (_splitSettings(context) &&
        Navigator.of(context) == Navigator.of(this.context)) {
      _selectPadSection(title, builder);
      return;
    }
    Navigator.of(context)
        .push(covePageRoute<void>(preferences: preferences, builder: builder));
  }

  void _openCupertinoSettingsPage(
    BuildContext context, {
    required String title,
    required List<Widget> Function(BuildContext) sections,
  }) {
    _openSettingsContent(
      context,
      title,
      (pageContext) => AnimatedBuilder(
        animation: Listenable.merge([preferences, sessionController]),
        builder: (_, _) => CoveSettingsPage(
          title: title,
          children: sections(pageContext)
              .map(cupertinoSettingsSectionDensity)
              .toList(),
        ),
      ),
    );
  }

  void _openCupertinoSyncSettings(BuildContext context) {
    _openSettingsContent(
      context,
      '同步',
      (_) => SyncSettingsPage(preferences: preferences),
    );
  }

  void _openDiagnostics(BuildContext context) => _openSettingsContent(
    context,
    '日志',
    (_) => const RuntimeDiagnosticsPage(),
  );

  void _openCupertinoGeneralSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '通用',
      sections: (page) => [
        CoveSettingsSection(
          title: '应用',
          children: [
            CoveSettingsTile(
              icon: CupertinoIcons.globe,
              title: '语言',
              value: page.l10n.localeLabel(preferences.appLocalePreference),
              onTap: () => _selectCupertinoLanguage(page),
            ),
            CoveSettingsChoiceTile<bool>(
              icon: CupertinoIcons.house,
              title: '启动页',
              value: preferences.autoOpenLastLibraryOnStartup,
              choices: const [
                CoveSettingsChoice(value: false, label: '首页'),
                CoveSettingsChoice(value: true, label: '资源'),
              ],
              onSelected: preferences.setAutoOpenLastLibraryOnStartup,
            ),
          ],
        ),
        CoveSettingsSection(title: '隐私', children: _privacyTiles(page)),
        CoveSettingsSection(
          title: '保号提醒',
          children: [
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.bell,
              title: '显示保号提醒',
              value: preferences.retentionReminders,
              onChanged: preferences.setRetentionReminders,
            ),
            for (final server in sessionController.servers)
              if (!server.isPrivate ||
                  (!sessionController.spaceLocked &&
                      preferences.showPrivateServers))
                CoveSettingsTile(
                  icon: CupertinoIcons.tv,
                  title: server.displayName,
                  value: server.retentionLabel,
                  onTap: () async {
                    final days = await chooseRetentionDays(page, server);
                    if (days != null && page.mounted) {
                      await sessionController.setKeepAliveDays(server, days);
                    }
                  },
                ),
          ],
        ),
        CoveSettingsSection(
          title: '网络代理',
          children: _cupertinoTrailingValues(page, _proxyTiles(page), {
            for (final service in CoveNetworkService.values)
              _proxyServiceLabel(service),
          }),
        ),
        CoveSettingsSection(
          title: '网络连接',
          children: [
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.lock,
              title: 'MPV 忽略证书错误',
              subtitle: certificateNotice,
              value: preferences.ignoreInvalidCertificates,
              onChanged: preferences.setIgnoreInvalidCertificates,
            ),
            _certificateTile(page),
            ...androidPlaybackPlatformSettings(
              page,
              preferences,
              rendering: false,
            ),
          ],
        ),
      ],
    );
  }

  String? _cupertinoSettingTitle(Widget row) {
    if (row is CoveSettingsTile) return row.title;
    if (row is CoveSettingsChoiceTile) return row.title;
    if (row is CoveSettingsSwitchTile) return row.title;
    if (row is CoveSettingsSliderTile) return row.title;
    return null;
  }

  bool _cupertinoSettingIs(
    BuildContext context,
    Widget row,
    Set<String> titles,
  ) {
    final title = _cupertinoSettingTitle(row);
    return titles.any((candidate) => context.l10n.text(candidate) == title);
  }

  // Some shared rows use a subtitle for a current value. Keep their original
  // action and state while placing that value on the trailing edge on Cupertino.
  List<Widget> _cupertinoTrailingValues(
    BuildContext context,
    List<Widget> rows,
    Set<String> titles,
  ) => [
    for (final row in rows)
      if (row is CoveSettingsTile &&
          row.subtitle != null &&
          row.value == null &&
          row.trailing == null &&
          _cupertinoSettingIs(context, row, titles))
        CoveSettingsTile(
          key: row.key,
          icon: row.icon,
          title: row.title,
          description: row.description,
          value: row.subtitle,
          badge: row.badge,
          onTap: row.onTap,
          enabled: row.enabled,
          requiresRestart: row.requiresRestart,
          autofocus: row.autofocus,
        )
      else
        row,
  ];

  void _openCupertinoDisplaySettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '展示',
      sections: (pageContext) {
        final l10n = pageContext.l10n;
        return [
          CoveSettingsSection(
            title: l10n.text('显示'),
            children: [
              CoveSettingsTile(
                icon: CupertinoIcons.tag_fill,
                title: '徽章',
                onTap: () => _openSettingsContent(
                  pageContext,
                  '徽章',
                  (_) => BadgeSettingsPage(preferences),
                ),
              ),
              _scaleTile(),
              CoveSettingsChoiceTile<AppFontScale>(
                icon: CupertinoIcons.textformat_size,
                title: l10n.text('字体大小'),
                value: preferences.fontScale,
                choices: [
                  for (final value in AppFontScale.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        AppFontScale.small => '小',
                        AppFontScale.standard => '标准',
                        AppFontScale.large => '大',
                        AppFontScale.extraLarge => '特大',
                      }),
                    ),
                ],
                onSelected: preferences.setFontScale,
              ),
              CoveSettingsChoiceTile<PosterSize>(
                icon: CupertinoIcons.rectangle_grid_1x2,
                title: l10n.text('海报大小'),
                value: preferences.posterSize,
                choices: [
                  for (final value in PosterSize.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        PosterSize.small => '小',
                        PosterSize.standard => '标准',
                        PosterSize.large => '大',
                      }),
                    ),
                ],
                onSelected: preferences.setPosterSize,
              ),
              CoveSettingsChoiceTile<ListDensity>(
                icon: CupertinoIcons.list_bullet,
                title: l10n.text('列表密度'),
                value: preferences.listDensity,
                choices: [
                  for (final value in ListDensity.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        ListDensity.compact => '紧凑',
                        ListDensity.standard => '标准',
                        ListDensity.comfortable => '宽松',
                      }),
                    ),
                ],
                onSelected: preferences.setListDensity,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('封面显示'),
            children: [
              CoveSettingsSwitchTile(
                icon: CupertinoIcons.star,
                title: l10n.text('显示评分角标'),
                value: preferences.showPosterRatings,
                onChanged: preferences.setShowPosterRatings,
              ),
              CoveSettingsSwitchTile(
                icon: CupertinoIcons.tv,
                title: l10n.text('显示未观看集数角标'),
                value: preferences.showSeriesEpisodeCounts,
                onChanged: preferences.setShowSeriesEpisodeCounts,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('首页'),
            children: [
              CoveSettingsSwitchTile(
                icon: CupertinoIcons.rectangle_stack,
                title: l10n.text('首页轮播图'),
                value: preferences.showFeaturedCarousel,
                onChanged: preferences.setShowFeaturedCarousel,
              ),
              for (final row in _libraryDisplayTiles(pageContext))
                if (_cupertinoSettingIs(pageContext, row, {'轮播排除项', '聚合页最大行数'}))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('搜索'),
            children: [
              for (final row in _libraryDisplayTiles(pageContext))
                if (_cupertinoSettingIs(pageContext, row, {
                  '保存搜索历史',
                  '搜索结果显示媒体技术标签',
                }))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('详情页'),
            children: [
              CoveSettingsSwitchTile(
                icon: CupertinoIcons.photo_on_rectangle,
                title: l10n.text('在服务器详情页显示艺术图'),
                value: preferences.showDetailArtwork,
                onChanged: preferences.setShowDetailArtwork,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('图片显示'),
            children: [..._imageDisplayTiles(pageContext)],
          ),
          CoveSettingsSection(
            title: '媒体库',
            children: libraryPreferenceTiles(preferences),
          ),
        ];
      },
    );
  }

  void _openCupertinoComponents(BuildContext context) {
    if (!forwardWidgetsAvailable) {
      _manageCupertinoPages(context);
      return;
    }
    _openSettingsContent(
      context,
      '组件',
      (_) => ForwardWidgetCenter(
        preferences: preferences,
        onManagePages: (page) => _manageCupertinoPages(page),
        onDiscover: (page) => _manageCupertinoPages(page, discover: true),
      ),
    );
  }

  Future<void> _manageCupertinoPages(
    BuildContext context, {
    bool discover = false,
  }) async {
    final data = CupertinoLibraryController(
      sessionController,
      loadHome: false,
      preferences: preferences,
    );
    try {
      if (discover &&
          (preferences.tmdbReadAccessToken.trim().isEmpty ||
              (preferences.cupertinoHomePageSelection?.type !=
                      CupertinoHomePageSelectionType.custom &&
                  data.server == null))) {
        showCoveFeedback(context, '请先配置 TMDB 并选择一个首页');
        return;
      }
      await coordinateCupertinoHomePages(
        context,
        directAction: discover
            ? const CupertinoHomeManagerAction(
                CupertinoHomeManagerActionType.discover,
              )
            : null,
        preferences: preferences,
        session: sessionController,
        data: data,
      );
    } finally {
      data.dispose();
    }
  }
}

/// Keeps overview rows compact without discarding their full status or semantics.
class _CupertinoRootSettingsRow extends StatelessWidget {
  const _CupertinoRootSettingsRow({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.value,
    this.showValueOnAndroid = false,
    required this.inSidebar,
    this.onDirectSelection,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final String? value;
  final bool showValueOnAndroid;
  final bool inSidebar;
  final ValueChanged<BuildContext>? onDirectSelection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final detail = value?.trim();
    final hasDetail = detail != null && detail.isNotEmpty;
    final showDetail = hasDetail && (!useAndroidStyle || showValueOnAndroid);
    BuildContext? valueAnchor;
    void activate() {
      final anchor = valueAnchor;
      final select = onDirectSelection;
      if (useAndroidStyle && select != null && anchor != null) {
        select(anchor);
      } else {
        onTap();
      }
    }

    final titleStyle = CoveCupertinoTypography.settingsTitle(context);
    final valueStyle = CoveCupertinoTypography.settingsValue(context);

    return Semantics(
      button: true,
      label: hasDetail ? '$title，$detail' : title,
      onTap: activate,
      child: ExcludeSemantics(
        child: CovePressable(
          scale: .985,
          child: InkWell(
            onTap: activate,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      MediaQuery.textScalerOf(context)
                              .scale(titleStyle.fontSize!) >
                          20 ||
                      constraints.maxWidth < 280;
                  Widget detailText() => Tooltip(
                    message: detail!,
                    excludeFromSemantics: true,
                    child: Text(
                      detail,
                      textAlign: stacked ? TextAlign.start : TextAlign.end,
                      maxLines: stacked ? null : 1,
                      overflow: stacked ? null : TextOverflow.ellipsis,
                      style: valueStyle,
                    ),
                  );
                  Widget selectionValue() {
                    if (!useAndroidStyle || onDirectSelection == null) {
                      return detailText();
                    }
                    return CoveCupertinoMenuAnchor(
                      onPointerOpen: onDirectSelection,
                      builder: (anchorContext) {
                        valueAnchor = anchorContext;
                        return detailText();
                      },
                    );
                  }

                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: useAndroidStyle ? 6 : 8,
                    ),
                    child: Row(
                      children: [
                        AppleSettingsIcon(icon: icon, color: iconColor),
                        const SizedBox(width: 12),
                        Expanded(
                          child: stacked
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(title, style: titleStyle),
                                    if (showDetail) ...[
                                      const SizedBox(height: 2),
                                      selectionValue(),
                                    ],
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: Text(title, style: titleStyle),
                                    ),
                                    if (showDetail) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerEnd,
                                          child: selectionValue(),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                        if (!inSidebar) ...[
                          const SizedBox(width: 6),
                          Icon(
                            CupertinoIcons.chevron_forward,
                            size: 14,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: .8,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
