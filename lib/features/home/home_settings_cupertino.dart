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
    Widget section({required String title, required List<Widget> children}) =>
        cupertino
        ? AppleSettingsSection(title: title, children: children)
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
        title: context.l10n.text('外观与首页'),
        children: [
          destination(
            '主题与外观',
            CupertinoIcons.circle_lefthalf_fill,
            const Color(0xFFAF52DE),
            () => _openDestination(context, _SettingsDestination.appearance),
            padBuilder: (_) =>
                CupertinoVisualSettingsPage(preferences: preferences),
            subtitle: themeSummary(),
            showValueOnAndroid: true,
          ),
          destination(
            '界面与展示',
            CupertinoIcons.paintbrush_fill,
            const Color(0xFF32ADE6),
            () => _openCupertinoDisplaySettings(context),
            subtitle: displaySummary(),
          ),
          destination(
            '媒体徽章包',
            CupertinoIcons.tag_fill,
            const Color(0xFFFF9500),
            () => _openSettingsContent(
              context,
              '媒体徽章包',
              (_) => BadgeSettingsPage(preferences),
            ),
            padBuilder: (_) => BadgeSettingsPage(preferences),
          ),
          destination(
            '首页与组件',
            CupertinoIcons.square_grid_2x2_fill,
            const Color(0xFF5856D6),
            () => _openCupertinoComponents(context),
          ),
          destination(
            '语言',
            CupertinoIcons.globe,
            const Color(0xFF007AFF),
            () => _selectCupertinoLanguage(context),
            padBuilder: (_) => ListenableBuilder(
              listenable: preferences,
              builder: (context, _) => CoveSettingsPage(
                title: context.l10n.text('语言'),
                children: [
                  CoveSettingsSection(
                    children: [
                      for (final locale in AppLocalePreference.values)
                        CoveSettingsTile(
                          icon: CupertinoIcons.globe,
                          title: context.l10n.localeLabel(locale),
                          trailing: locale == preferences.appLocalePreference
                              ? const Icon(CupertinoIcons.check_mark)
                              : null,
                          onTap: () =>
                              preferences.setAppLocalePreference(locale),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            subtitle: context.l10n.localeLabel(preferences.appLocalePreference),
            showValueOnAndroid: true,
          ),
        ],
      ),
      section(
        title: context.l10n.text('播放与画质'),
        children: [
          destination(
            '播放与画质',
            CupertinoIcons.play_fill,
            const Color(0xFF34C759),
            () => _openCupertinoPlaybackSettings(context),
            subtitle: playerEngineSummary(),
            showValueOnAndroid: true,
          ),
          destination(
            '播放行为与手势',
            CupertinoIcons.hand_draw_fill,
            const Color(0xFF5856D6),
            () => _openCupertinoPlaybackSettings(context, behavior: true),
          ),
          destination(
            '网络与缓冲',
            CupertinoIcons.wifi,
            const Color(0xFF007AFF),
            () => _openNetworkSettings(context),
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
        title: context.l10n.text('同步与第三方服务'),
        children: [
          destination(
            '观影与追番同步',
            CupertinoIcons.arrow_2_circlepath,
            const Color(0xFF34C759),
            () => _openCupertinoSyncSettings(context),
          ),
          destination(
            'MoviePilot 订阅',
            CupertinoIcons.bookmark_fill,
            const Color(0xFF007AFF),
            () => _openMoviePilot(context),
            showValueOnAndroid: true,
            subtitle: _moviePilotStatus,
          ),
          destination(
            'TMDB 元数据',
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
            'AI 字幕翻译',
            CupertinoIcons.sparkles,
            const Color(0xFF5856D6),
            () => _openAiSubtitleSettings(context),
            padBuilder: (_) => AiSubtitleSettingsPage(preferences: preferences),
          ),
        ],
      ),
      section(
        title: context.l10n.text('隐私与数据'),
        children: [
          destination(
            '隐私与隐藏空间',
            CupertinoIcons.lock_shield_fill,
            const Color(0xFF007AFF),
            () => _openPrivacySettings(context),
          ),
          destination(
            '离线下载',
            CupertinoIcons.arrow_down_circle_fill,
            const Color(0xFFFF9500),
            () => _openCupertinoDownloadSettings(context),
          ),
          destination(
            '缓存管理',
            CupertinoIcons.archivebox_fill,
            const Color(0xFF8E8E93),
            () => _openCupertinoCacheSettings(context),
          ),
          destination(
            '备份与恢复',
            CupertinoIcons.cloud_upload_fill,
            const Color(0xFF007AFF),
            () => _openDestination(context, _SettingsDestination.backup),
            padBuilder: (_) => WebDavBackupPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        ],
      ),
      section(
        title: context.l10n.text('通用与支持'),
        children: [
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
            '诊断与日志',
            CupertinoIcons.waveform_path_ecg,
            const Color(0xFFFF2D55),
            () => _openDiagnostics(context),
            padBuilder: (_) => _diagnosticsPage(),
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
    return CoveCupertinoPage(
      title: '设置',
      children: [search, const SizedBox(height: 16), ...groups],
    );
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
      '观影与追番同步',
      (_) => SyncSettingsPage(preferences: preferences),
    );
  }

  Widget _diagnosticsPage() => DiagnosticsCenterPage(
    sessionController: sessionController,
    onConnectionCheck: _openConnectionDiagnostics,
  );

  void _openDiagnostics(BuildContext context) =>
      _openSettingsContent(context, '诊断与日志', (_) => _diagnosticsPage());

  void _openPrivacySettings(BuildContext context) => _openCupertinoSettingsPage(
    context,
    title: '隐私与隐藏空间',
    sections: (page) => [CoveSettingsSection(children: _privacyTiles(page))],
  );

  void _openCupertinoGeneralSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '通用',
      sections: (page) => [
        CoveSettingsSection(
          children: [
            CoveSettingsChoiceTile<bool>(
              icon: CupertinoIcons.house,
              title: 'APP 启动时打开',
              value: preferences.autoOpenLastLibraryOnStartup,
              choices: const [
                CoveSettingsChoice(value: false, label: '首页'),
                CoveSettingsChoice(value: true, label: '资源'),
              ],
              onSelected: preferences.setAutoOpenLastLibraryOnStartup,
            ),
          ],
        ),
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
              if (!server.isPrivate || preferences.showPrivateServers)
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
      ],
    );
  }

  void _openNetworkSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '网络与缓冲',
      sections: (page) => [
        CoveSettingsSection(
          title: '预缓冲',
          children: [
            CoveSettingsChoiceTile<BufferByteLimit>(
              icon: CupertinoIcons.wifi,
              title: 'Wi-Fi 预缓冲上限 · MPV',
              value: preferences.mpvBufferByteLimit,
              choices: _SettingsTabState._bufferByteLimitChoices,
              onSelected: preferences.setMpvBufferByteLimit,
            ),
            if (defaultTargetPlatform == TargetPlatform.android)
              CoveSettingsChoiceTile<BufferByteLimit>(
                icon: CupertinoIcons.wifi,
                title: 'Wi-Fi 预缓冲上限 · ExoPlayer',
                value: preferences.exoBufferByteLimit,
                choices: _SettingsTabState._bufferByteLimitChoices,
                onSelected: preferences.setExoBufferByteLimit,
              ),
            _cellularBufferTile(),
          ],
        ),
        CoveSettingsSection(
          title: '码率与代理',
          children: _cupertinoTrailingValues(page, _networkTiles(page), {
            'Wi-Fi 最大码率',
            '移动网络最大码率',
            for (final service in CoveNetworkService.values)
              _proxyServiceLabel(service),
          }),
        ),
        CoveSettingsSection(
          title: '网络连接',
          children: [
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.lock,
              title: '忽略证书错误',
              subtitle: '可能降低安全性，请谨慎开启。更改会立即用于后续请求',
              value: preferences.ignoreInvalidCertificates,
              onChanged: preferences.setIgnoreInvalidCertificates,
            ),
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
      title: '界面与展示',
      sections: (pageContext) {
        final l10n = pageContext.l10n;
        return [
          CoveSettingsSection(
            title: l10n.text('显示'),
            children: [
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
                if (_cupertinoSettingIs(pageContext, row, {
                  '轮播排除类型与分级',
                  '聚合页最大行数',
                }))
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
    _openCupertinoSettingsPage(
      context,
      title: '首页与组件',
      sections: (page) => [
        CoveSettingsSection(
          children: [
            CoveSettingsTile(
              icon: CupertinoIcons.square_grid_2x2,
              title: '页面管理',
              onTap: () => _manageCupertinoPages(page),
            ),
            CoveSettingsTile(
              icon: CupertinoIcons.list_bullet,
              title: '片单广场',
              onTap: () => _manageCupertinoPages(page, discover: true),
            ),
            if (forwardWidgetsAvailable)
              CoveSettingsTile(
                icon: CupertinoIcons.cube_box,
                title: 'Forward 组件中心',
                onTap: () => _openSettingsContent(
                  page,
                  'Forward 组件中心',
                  (_) => ForwardWidgetCenter(preferences: preferences),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _manageCupertinoPages(
    BuildContext context, {
    bool discover = false,
  }) async {
    final data = CupertinoLibraryController(
      sessionController,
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

  void _openCupertinoSubtitleSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '字幕',
      sections: (pageContext) {
        const selectionTitles = {
          '记住字幕',
          '默认字幕语言',
          '默认次字幕语言',
          '自动字幕简繁转换',
          'OpenSubtitles',
          '射手网字幕',
        };
        final rows = _cupertinoTrailingValues(
          pageContext,
          _subtitleTiles(pageContext),
          {'默认字幕语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕选择'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, selectionTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕样式'),
            children: [
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, selectionTitles))
                  row,
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoAudioSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '音频',
      sections: (pageContext) {
        const trackTitles = {'记住音轨', '默认音频语言', '音频输出'};
        const musicTitles = {'边听边存', '音乐音效', '音乐 ReplayGain'};
        final rows = _cupertinoTrailingValues(
          pageContext,
          _audioTiles(pageContext),
          {'默认音频语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('音轨'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, trackTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('视频音效'),
            children: [
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, trackTitles) &&
                    !_cupertinoSettingIs(pageContext, row, musicTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('音乐'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, musicTitles)) row,
            ],
          ),
        ];
      },
    );
  }

  void _openMpvPicture(BuildContext context) {
    final original = preferences.mpvCustomConfiguration;
    const controls = MpvCustomConfiguration.pictureControls;
    final values = {for (final name in controls.keys) name: 0};
    for (final option in MpvCustomConfiguration.parse(original).options) {
      if (controls.containsKey(option.name)) {
        values[option.name] = int.parse(option.value);
      }
    }
    _openCupertinoSettingsPage(
      context,
      title: 'MPV 画面调整',
      sections: (page) => [
        StatefulBuilder(
          builder: (context, update) => CoveSettingsSection(
            description: '保存到 mpv.conf，下次使用 MPV 播放时生效。',
            children: [
              for (final entry in controls.entries)
                CoveSettingsSliderTile(
                  icon: CupertinoIcons.slider_horizontal_3,
                  title: entry.value,
                  min: -100,
                  max: 100,
                  divisions: 200,
                  value: values[entry.key]!.toDouble(),
                  valueLabel: '${values[entry.key]}',
                  onChanged: (value) =>
                      update(() => values[entry.key] = value.round()),
                ),
              CoveSettingsTile(
                icon: CupertinoIcons.arrow_counterclockwise,
                title: '全部归零',
                onTap: () => update(() => values.updateAll((_, _) => 0)),
              ),
              CoveSettingsTile(
                icon: CupertinoIcons.check_mark,
                title: '保存画面参数',
                onTap: () async {
                  final lines = preferences.mpvCustomConfiguration
                      .split('\n')
                      .where((line) {
                        final key = line
                            .split('=')
                            .first
                            .trim()
                            .replaceFirst(RegExp(r'^--'), '');
                        return !controls.containsKey(key);
                      })
                      .toList();
                  for (final entry in values.entries) {
                    if (entry.value != 0) {
                      lines.add('${entry.key}=${entry.value}');
                    }
                  }
                  try {
                    await preferences.setMpvCustomConfiguration(
                      lines.join('\n'),
                    );
                    if (page.mounted) Navigator.pop(page);
                  } on Object {
                    if (page.mounted) {
                      showCoveFeedback(
                        page,
                        '保存失败，请检查 mpv.conf',
                        severity: CoveFeedbackSeverity.error,
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openConnectionDiagnostics(BuildContext context) {
    final results = <String, String>{};
    final running = <String>{};
    _openCupertinoSettingsPage(
      context,
      title: '连接诊断',
      sections: (_) => [
        StatefulBuilder(
          builder: (page, update) => CoveSettingsSection(
            title: '媒体库访问',
            description: sessionController.servers.isEmpty
                ? '请先添加服务器'
                : '点按服务器，用当前账号读取媒体库列表。耗时包含线路重试，不代表播放速度。',
            children: [
              for (final server in sessionController.servers)
                CoveSettingsTile(
                  icon: CupertinoIcons.antenna_radiowaves_left_right,
                  title: server.displayName,
                  subtitle: running.contains(server.id)
                      ? '正在读取…'
                      : results[server.id] ?? '点按检测',
                  enabled: !running.contains(server.id),
                  onTap: () async {
                    if (!running.add(server.id)) return;
                    update(() {});
                    final repository = MediaServerRepository();
                    final watch = Stopwatch()..start();
                    try {
                      final items = await repository.libraries(server);
                      results[server.id] =
                          '${items.length} 个媒体库 · ${watch.elapsedMilliseconds} ms';
                    } on MediaServerException catch (error) {
                      final code = error.statusCode;
                      final hint = switch (code) {
                        401 => '请重新登录',
                        403 => '请检查访问权限',
                        404 || 405 => '请检查服务器地址及代理路径',
                        429 => '请求过于频繁，请稍后再试',
                        522 || 524 => '上游连接超时',
                        525 || 526 => '上游证书异常',
                        int status when status >= 500 => '服务器或网关异常',
                        _ => '请检查网络、证书和线路',
                      };
                      results[server.id] =
                          '${code == null ? '连接失败' : 'HTTP $code'} · $hint';
                    } on Object {
                      results[server.id] = '媒体库读取失败，请查看诊断日志';
                    } finally {
                      repository.dispose();
                      running.remove(server.id);
                      if (page.mounted) update(() {});
                    }
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _openCupertinoPlaybackSettings(
    BuildContext context, {
    bool behavior = false,
  }) {
    _openCupertinoSettingsPage(
      context,
      title: behavior ? '播放行为与手势' : '播放与画质',
      sections: (pageContext) {
        final ui = preferences.playerUiPreferences;
        Widget toggle(
          String label,
          bool value,
          PlayerUiPreferences Function(bool) change,
        ) => CoveSettingsSwitchTile(
          icon: CupertinoIcons.slider_horizontal_3,
          title: label,
          value: value,
          onChanged: (enabled) =>
              preferences.setPlayerUiPreferences(change(enabled)),
        );
        void open(Widget child) => Navigator.of(pageContext).push(
          covePageRoute<void>(preferences: preferences, builder: (_) => child),
        );
        if (!behavior) {
          final engineTiles = switch (preferences.playerEngine) {
            PlayerEnginePreference.automatic =>
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                  ? _exoPlayerTiles(pageContext, grouped: true)
                  : const <Widget>[],
            PlayerEnginePreference.mpv => _mpvTiles(pageContext, grouped: true),
            PlayerEnginePreference.mdk => const <Widget>[],
            PlayerEnginePreference.exoPlayer => _exoPlayerTiles(
              pageContext,
              grouped: true,
            ),
          };
          final segmentedEngine =
              preferences.visualStyle == AppVisualStyle.cupertino &&
              defaultTargetPlatform == TargetPlatform.android &&
              MediaQuery.sizeOf(pageContext).width >= 360 &&
              MediaQuery.textScalerOf(pageContext).scale(15) <= 17;
          return [
            CoveSettingsSection(
              title: '画质',
              children: [
                _enhancementTile(pageContext),
                if (!kIsWeb)
                  CoveSettingsTile(
                    icon: CupertinoIcons.sun_max,
                    title: 'MPV 画面调整',
                    onTap: () => _openMpvPicture(pageContext),
                  ),
                ...androidPlaybackPlatformSettings(
                  pageContext,
                  preferences,
                  network: false,
                ),
              ],
            ),
            CoveSettingsSection(
              title: pageContext.l10n.text('播放引擎'),
              description:
                  segmentedEngine &&
                      preferences.playerEngine ==
                          PlayerEnginePreference.automatic
                  ? pageContext.l10n.text(
                      'Android 默认使用 ExoPlayer；遇到解码错误时可改用 MPV 重试',
                    )
                  : null,
              children: [
                if (segmentedEngine)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: CoveSegmentedControl<PlayerEnginePreference>(
                      expanded: true,
                      value: preferences.playerEngine,
                      items: [
                        CoveSegmentedItem(
                          value: PlayerEnginePreference.automatic,
                          label: pageContext.l10n.text('自动'),
                        ),
                        const CoveSegmentedItem(
                          value: PlayerEnginePreference.mpv,
                          label: 'MPV',
                        ),
                        const CoveSegmentedItem(
                          value: PlayerEnginePreference.exoPlayer,
                          label: 'ExoPlayer',
                        ),
                        const CoveSegmentedItem(
                          value: PlayerEnginePreference.mdk,
                          label: 'MDK',
                        ),
                      ],
                      onChanged: preferences.setPlayerEngine,
                    ),
                  )
                else
                  CoveSettingsChoiceTile<PlayerEnginePreference>(
                    icon: CupertinoIcons.play_circle,
                    title: pageContext.l10n.text('播放引擎'),
                    description:
                        preferences.playerEngine ==
                            PlayerEnginePreference.automatic
                        ? pageContext.l10n.text(
                            'Android 默认使用 ExoPlayer；遇到解码错误时可改用 MPV 重试',
                          )
                        : null,
                    value: preferences.playerEngine,
                    choices: [
                      CoveSettingsChoice(
                        value: PlayerEnginePreference.automatic,
                        label: pageContext.l10n.text('自动选择'),
                      ),
                      const CoveSettingsChoice(
                        value: PlayerEnginePreference.mpv,
                        label: 'MPV',
                      ),
                      if (!isWindowsDesktop)
                        const CoveSettingsChoice(
                          value: PlayerEnginePreference.exoPlayer,
                          label: 'ExoPlayer',
                        ),
                      if (!kIsWeb)
                        const CoveSettingsChoice(
                          value: PlayerEnginePreference.mdk,
                          label: 'MDK',
                        ),
                    ],
                    onSelected: preferences.setPlayerEngine,
                  ),
              ],
            ),
            if (engineTiles.isNotEmpty)
              CoveSettingsSection(title: '内核参数', children: engineTiles),
            CoveSettingsSection(
              title: pageContext.l10n.text('画面与方向'),
              children: _cupertinoTrailingValues(
                pageContext,
                _pictureTiles(pageContext),
                {'默认方向'},
              ),
            ),
          ];
        }
        const backgroundTitles = {'离开应用时自动进入画中画', '返回桌面时', '画中画显示快进/快退按钮'};
        const gestureTitles = {
          '中心双击播放/暂停',
          '两侧双击定位',
          '横向进度手势',
          '亮度手势',
          '音量手势',
          '双击快进/快退',
          '拖动定位',
          '长按临时倍速',
          '长按倍速',
          '左侧长按慢放',
          '左侧长按倍率',
          '长按滑动调整倍速',
        };
        final interactionRows = _interactionTiles(pageContext);
        return [
          CoveSettingsSection(
            title: '自动恢复',
            description: '仅在启动失败时尝试备用线路或其他版本，手动选定的版本保持锁定。',
            children: [
              toggle(
                'ExoPlayer 失败时切换 MPV',
                ui.autoEngine,
                (value) => ui.copyWith(autoEngine: value),
              ),
              toggle(
                '尝试备用线路',
                ui.autoRoute,
                (value) => ui.copyWith(autoRoute: value),
              ),
              toggle(
                '尝试其他媒体版本',
                ui.autoVersion,
                (value) => ui.copyWith(autoVersion: value),
              ),
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('播放行为'),
            children: [
              toggle(
                '预取下一集章节与预览信息',
                ui.prefetchEpisode,
                (value) => ui.copyWith(prefetchEpisode: value),
              ),
              ..._playbackBehaviorTiles(pageContext),
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('后台播放'),
            children: [
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, backgroundTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('手势与长按'),
            children: [
              toggle(
                '屏幕中间上下滑动换集',
                ui.swipeEpisodes,
                (value) => ui.copyWith(swipeEpisodes: value),
              ),
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, gestureTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('控制栏'),
            children: [
              if (defaultTargetPlatform == TargetPlatform.android)
                CoveSettingsTile(
                  icon: CupertinoIcons.rectangle_grid_1x2,
                  title: '横屏播放器布局',
                  onTap: () =>
                      open(PlayerToolbarEditor(preferences: preferences)),
                ),
              toggle(
                '播放技术摘要',
                ui.playerBadges,
                (value) => ui.copyWith(playerBadges: value),
              ),
              toggle(
                '资源规格徽章',
                ui.resourceBadges,
                (value) => ui.copyWith(resourceBadges: value),
              ),
              for (final row in interactionRows)
                if (!_cupertinoSettingIs(pageContext, row, backgroundTitles) &&
                    !_cupertinoSettingIs(pageContext, row, gestureTitles))
                  row,
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoCacheSettings(BuildContext context) {
    var cacheRevision = 0;
    _openSettingsContent(
      context,
      '缓存管理',
      (pageContext) => StatefulBuilder(
        builder: (pageContext, setCacheState) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: '缓存管理',
            children: [
              CoveSettingsSection(
                key: ValueKey('image-cache-$cacheRevision'),
                title: pageContext.l10n.text('图片缓存'),
                children: _imageCacheTiles(pageContext),
              ),
              CoveSettingsSection(
                key: ValueKey('data-cache-$cacheRevision'),
                title: pageContext.l10n.text('媒体数据缓存'),
                children: _mediaDataCacheTiles(pageContext),
              ),
              const CoveSettingsSection(
                title: '缩略图缓存',
                children: [
                  CoveSettingsTile(
                    icon: CupertinoIcons.photo,
                    title: '进度条预览',
                    subtitle: '缩略图仅在播放器内存中缓存，退出播放时自动释放。',
                  ),
                ],
              ),
              _CupertinoCacheSummarySection(
                key: ValueKey('summary-cache-$cacheRevision'),
                onCleared: () => setCacheState(() => cacheRevision++),
              ),
            ].map(cupertinoSettingsSectionDensity).toList(),
          ),
        ),
      ),
    );
  }

  void _openCupertinoDownloadSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '离线下载',
      sections: (pageContext) => [
        CoveSettingsSection(children: _downloadTiles(pageContext)),
      ],
    );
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
