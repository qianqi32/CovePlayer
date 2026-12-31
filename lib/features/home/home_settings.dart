part of 'home_page.dart';

class _SettingsTab extends StatefulWidget {
  const _SettingsTab({
    super.key,
    required this.preferences,
    required this.sessionController,
  });
  final AppPreferences preferences;
  final SessionController sessionController;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  static const _wideSettingsBreakpoint = 920.0;

  String? _moviePilotStatus;
  Future<void> _loadMoviePilotStatus() async {
    try {
      final config = await MoviePilotService.read();
      config?.close();
      if (mounted) {
        setState(() => _moviePilotStatus = config == null ? '未配置' : '已配置');
      }
    } catch (_) {
      if (mounted) setState(() => _moviePilotStatus = '读取失败');
    }
  }

  void _openMoviePilot(BuildContext context) {
    _openSettingsContent(
      context,
      'MoviePilot',
      (_) => MoviePilotSettingsPage(
        onConfigured: (configured) {
          if (mounted) {
            setState(() => _moviePilotStatus = configured ? '已配置' : '未配置');
          }
        },
      ),
    );
  }

  String _padSection = '主题';
  WidgetBuilder? _padDetail;
  final _cupertinoSearch = TextEditingController();
  var _selectedDestination = _SettingsDestination.appearance;
  final _windowsDestinationKeys = <_SettingsDestination, GlobalKey>{};
  final _windowsSettingsScrollController = ScrollController();
  final _externalMpvConfigStore = WindowsExternalMpvConfigStore.shared;
  var _selectedWindowsSettingsGroup = 'favorites';
  _SettingsDestination? _highlightedWindowsDestination;
  Timer? _windowsHighlightTimer;

  AppPreferences get preferences => widget.preferences;
  SessionController get sessionController => widget.sessionController;

  void _selectPadSection(String title, WidgetBuilder builder) {
    setState(() {
      _padSection = title;
      _padDetail = builder;
    });
  }

  @override
  void initState() {
    super.initState();
    if (!isWindowsDesktop) _loadMoviePilotStatus();
    if (isWindowsDesktop) {
      _externalMpvConfigStore.addListener(_onExternalMpvConfigChanged);
      unawaited(_externalMpvConfigStore.restore().catchError((_) {}));
    }
  }

  @override
  void dispose() {
    _windowsHighlightTimer?.cancel();
    if (isWindowsDesktop) {
      _externalMpvConfigStore.removeListener(_onExternalMpvConfigChanged);
    }
    _cupertinoSearch.dispose();
    _windowsSettingsScrollController.dispose();
    super.dispose();
  }

  void _onExternalMpvConfigChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      if (isWindowsDesktop) return _buildWindowsSettings(context);
      if (preferences.visualStyle == AppVisualStyle.cupertino) {
        return ListenableBuilder(
          listenable: _cupertinoSearch,
          builder: (context, _) => _buildCupertinoSettings(context),
        );
      }
      return MediaQuery.sizeOf(context).width >= _wideSettingsBreakpoint
          ? _buildWideSettings(context)
          : _buildOverview(context);
    },
  );

  Widget _buildOverview(BuildContext context) {
    return Scrollbar(
      child: ListView(
        primary: true,
        padding: EdgeInsets.only(
          top: CoveDesign.space16,
          bottom:
              CoveDesign.space32 +
              CoveFloatingNavigationInsets.bottomOf(context),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: CoveDesign.space16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.text('设置'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.text('搜索设置'),
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => _showSettingsSearch(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: CoveDesign.space12),
          _settingsList(context),
        ],
      ),
    );
  }

  Widget _buildWideSettings(BuildContext context, {bool showHeader = true}) {
    final scheme = Theme.of(context).colorScheme;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 332,
          child: ColoredBox(
            color: scheme.surfaceContainerLow.withValues(alpha: .42),
            child: Scrollbar(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 22, 12, 32),
                children: [
                  if (showHeader)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 4, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.text('设置'),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _showSettingsSearch(context),
                            icon: const Icon(Icons.search_rounded),
                            tooltip: context.l10n.text('搜索设置'),
                          ),
                        ],
                      ),
                    ),
                  for (final destination in _wideSettingsDestinations)
                    if (!(isWindowsDesktop &&
                        destination == _SettingsDestination.data)) ...[
                      if (_isFirstInGroup(destination))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                          child: Text(
                            context.l10n.text(_settingsGroupLabel(destination)),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      _SettingsMasterItem(
                        destination: destination,
                        selected: destination == _selectedDestination,
                        onTap: () => _openDestination(context, destination),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
        VerticalDivider(
          width: 1,
          thickness: 1,
          color: scheme.outlineVariant.withValues(alpha: .7),
        ),
        Expanded(
          child: Scrollbar(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 40),
              children: [
                Text(
                  context.l10n.text(
                    _settingsDestinationTitle(_selectedDestination),
                  ),
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 24),
                CoveSettingsIconScope.materialDetail(
                  context: context,
                  child: _buildWideDestinationContent(
                    context,
                    _selectedDestination,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    return content;
  }

  Widget _buildWindowsSettings(BuildContext context) =>
      _buildWindowsSettingsWorkspace(context);

  void _flashWindowsDestination(_SettingsDestination destination) {
    _windowsHighlightTimer?.cancel();
    setState(() => _highlightedWindowsDestination = destination);
    _windowsHighlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _highlightedWindowsDestination == destination) {
        setState(() => _highlightedWindowsDestination = null);
      }
    });
  }

  Widget _wrapWindowsHighlightTarget(
    BuildContext context,
    _SettingsDestination destination,
    Widget child,
  ) {
    final highlighted = _highlightedWindowsDestination == destination;
    final accent = fluent.FluentTheme.of(context).accentColor;
    return AnimatedContainer(
      key: _windowsDestinationKeys.putIfAbsent(destination, GlobalKey.new),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.09)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(
          CoveWindowsFluentTokens.sectionRadius,
        ),
        border: highlighted
            ? Border.all(color: accent.withValues(alpha: 0.65), width: 1.5)
            : null,
      ),
      child: child,
    );
  }

  void _scrollToWindowsSettingsGroup(String groupId) {
    if (!mounted) return;
    final resolved = _resolveWindowsWorkspaceCategoryId(groupId);
    setState(() => _selectedWindowsSettingsGroup = resolved);
    if (_windowsSettingsScrollController.hasClients) {
      _windowsSettingsScrollController.jumpTo(0);
    }
  }

  Widget _buildWideDestinationContent(
    BuildContext context,
    _SettingsDestination destination,
  ) => switch (destination) {
    _SettingsDestination.appearance => AppearanceSettingsContent(
      preferences: preferences,
    ),
    _SettingsDestination.layout => DisplayPreferencesContent(
      preferences: preferences,
    ),
    _SettingsDestination.library => Column(
      children: _mediaLibrarySections(context),
    ),
    _SettingsDestination.player => Column(
      children: _playerDirectorySections(context),
    ),
    _SettingsDestination.playback => CoveSettingsSection(
      title: context.l10n.text('播放行为'),
      children: [..._playbackBehaviorTiles(context)],
    ),
    _SettingsDestination.picture => CoveSettingsSection(
      title: context.l10n.text('画面方向'),
      children: _pictureTiles(context),
    ),
    _SettingsDestination.interaction => CoveSettingsSection(
      title: context.l10n.text('交互'),
      children: _interactionTiles(context),
    ),
    _SettingsDestination.tracks => CoveSettingsSection(
      title: context.l10n.text('音频、字幕'),
      children: _trackTiles(context),
    ),
    _SettingsDestination.danmaku => DanmakuSettingsContent(
      preferences: preferences,
    ),
    _SettingsDestination.streaming => CoveSettingsSection(
      title: context.l10n.text('网络'),
      children: _networkTiles(context),
    ),
    _SettingsDestination.mpv => CoveSettingsSection(
      title: 'MPV 设置',
      children: _mpvTiles(context),
    ),
    _SettingsDestination.exoPlayer => CoveSettingsSection(
      title: 'ExoPlayer 设置',
      children: _exoPlayerTiles(context),
    ),
    _SettingsDestination.experiments => CoveSettingsSection(
      title: context.l10n.text('实验性'),
      children: _experimentTiles(context),
    ),
    _SettingsDestination.data => CoveSettingsSection(
      title: context.l10n.text('数据'),
      children: _dataTiles(context),
    ),
    _SettingsDestination.backup => CoveSettingsSection(
      title: context.l10n.text('备份'),
      children: _backupTiles(context),
    ),
    _SettingsDestination.sync => CoveSettingsSection(
      title: context.l10n.text('同步'),
      children: _syncTiles(context),
    ),
    _SettingsDestination.about => CoveSettingsSection(
      title: context.l10n.text('关于'),
      children: [..._aboutTiles(context), ..._diagnosticsTiles(context)],
    ),
    _SettingsDestination.diagnostics => CoveSettingsSection(
      title: context.l10n.text('诊断'),
      children: _diagnosticsTiles(context),
    ),
  };

  String _windowsSettingsGroupId(
    _SettingsDestination destination,
  ) => switch (destination) {
    _SettingsDestination.appearance ||
    _SettingsDestination.layout => 'appearance',
    _SettingsDestination.library || _SettingsDestination.data => 'library',
    _SettingsDestination.backup || _SettingsDestination.sync => 'backup',
    _SettingsDestination.interaction => 'interaction',
    _SettingsDestination.danmaku || _SettingsDestination.tracks => 'danmaku',
    _SettingsDestination.player ||
    _SettingsDestination.playback ||
    _SettingsDestination.picture ||
    _SettingsDestination.streaming ||
    _SettingsDestination.mpv ||
    _SettingsDestination.exoPlayer ||
    _SettingsDestination.experiments => 'player',
    _SettingsDestination.diagnostics || _SettingsDestination.about => 'about',
  };

  _SettingsDestination _windowsScrollTargetFor(
    _SettingsDestination destination,
  ) => switch (destination) {
    _SettingsDestination.playback => _SettingsDestination.player,
    _SettingsDestination.tracks => _SettingsDestination.danmaku,
    _SettingsDestination.diagnostics => _SettingsDestination.about,
    _ => destination,
  };

  bool _isWindowsInlineDestination(_SettingsDestination destination) =>
      switch (destination) {
        _SettingsDestination.appearance ||
        _SettingsDestination.layout ||
        _SettingsDestination.library ||
        _SettingsDestination.backup ||
        _SettingsDestination.sync ||
        _SettingsDestination.interaction ||
        _SettingsDestination.player ||
        _SettingsDestination.playback ||
        _SettingsDestination.danmaku ||
        _SettingsDestination.tracks ||
        _SettingsDestination.experiments ||
        _SettingsDestination.about ||
        _SettingsDestination.diagnostics => true,
        _SettingsDestination.picture ||
        _SettingsDestination.streaming ||
        _SettingsDestination.mpv ||
        _SettingsDestination.exoPlayer ||
        _SettingsDestination.data => false,
      };

  void _openDestination(
    BuildContext context,
    _SettingsDestination destination, {
    bool fromSearch = false,
  }) {
    if (isWindowsDesktop &&
        (_isWindowsInlineDestination(destination) || fromSearch)) {
      final groupId = _windowsSettingsGroupId(destination);
      final scrollTarget = _windowsScrollTargetFor(destination);
      setState(() {
        _selectedDestination = destination;
        _selectedWindowsSettingsGroup = groupId;
      });
      _flashWindowsDestination(scrollTarget);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = _windowsDestinationKeys[scrollTarget]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.12,
          );
        }
      });
      if (_isWindowsInlineDestination(destination)) return;
    }
    if (!isWindowsDesktop &&
        MediaQuery.sizeOf(context).width >= _wideSettingsBreakpoint &&
        preferences.visualStyle != AppVisualStyle.cupertino) {
      setState(() => _selectedDestination = destination);
      return;
    }
    switch (destination) {
      case _SettingsDestination.appearance:
        if (preferences.visualStyle == AppVisualStyle.cupertino) {
          _openSettingsContent(
            context,
            '主题',
            (_) => CupertinoVisualSettingsPage(preferences: preferences),
          );
          return;
        }
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => AppearanceSettingsPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.layout:
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => DisplayPreferencesPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.library:
        _openMediaLibrarySettings(context);
        break;
      case _SettingsDestination.player:
        _openPlayerDirectory(context);
        break;
      case _SettingsDestination.playback:
        _openDetail(
          context,
          title: context.l10n.text(_settingsDestinationTitle(destination)),
          tiles: (context) => [..._playbackBehaviorTiles(context)],
        );
        break;
      case _SettingsDestination.picture:
        _openDetail(
          context,
          title: context.l10n.text('画面方向'),
          tiles: _pictureTiles,
        );
        break;
      case _SettingsDestination.interaction:
        _openDetail(
          context,
          title: context.l10n.text('交互'),
          tiles: _interactionTiles,
        );
        break;
      case _SettingsDestination.tracks:
        _openDetail(
          context,
          title: context.l10n.text('音频、字幕'),
          tiles: _trackTiles,
        );
        break;
      case _SettingsDestination.danmaku:
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => DanmakuSettingsPage(preferences: preferences),
          ),
        );
        break;
      case _SettingsDestination.streaming:
        _openDetail(
          context,
          title: context.l10n.text('网络'),
          tiles: _networkTiles,
        );
        break;
      case _SettingsDestination.mpv:
        _openDetail(context, title: 'MPV 设置', tiles: _mpvTiles);
        break;
      case _SettingsDestination.exoPlayer:
        _openDetail(context, title: 'ExoPlayer 设置', tiles: _exoPlayerTiles);
        break;
      case _SettingsDestination.experiments:
        _openDetail(
          context,
          title: context.l10n.text('实验性'),
          tiles: _experimentTiles,
        );
        break;
      case _SettingsDestination.data:
        _openDetail(context, title: context.l10n.text('数据'), tiles: _dataTiles);
        break;
      case _SettingsDestination.backup:
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => WebDavBackupPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        );
        break;
      case _SettingsDestination.sync:
        _openDetail(context, title: context.l10n.text('同步'), tiles: _syncTiles);
        break;
      case _SettingsDestination.about:
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => AboutPage(
              preferences: preferences,
              sessionController: sessionController,
            ),
          ),
        );
        break;
      case _SettingsDestination.diagnostics:
        Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => const RuntimeDiagnosticsPage(),
          ),
        );
        break;
    }
  }

  Future<void> _showSettingsSearch(BuildContext context) async {
    final setting = await showCoveDialog<_SettingsSearchEntry>(
      context,
      builder: (_) => const _SettingsSearchDialog(),
    );
    if (!context.mounted || setting == null) return;
    _openSearchResult(context, setting);
  }

  void _openSearchResult(BuildContext context, _SettingsSearchEntry setting) {
    if (setting.id == 'webhook') return _openWebhooks(context);
    if (isWindowsDesktop) {
      switch (setting.id) {
        case 'ai-subtitle':
          return _openAiSubtitleSettings(context);
        case 'tmdb':
          return _openTmdbSettings(context);
        case 'custom-buttons':
          return _openCustomButtons(context);
        case 'cache-center':
          return _openCupertinoCacheSettings(context);
      }
    }
    final wideMaterial =
        preferences.visualStyle != AppVisualStyle.cupertino &&
        MediaQuery.sizeOf(context).width >= _wideSettingsBreakpoint;
    if (!isWindowsDesktop && !wideMaterial) {
      switch (setting.mobilePage) {
        case _MobileSettingsPage.general:
          return _openCupertinoGeneralSettings(context);
        case _MobileSettingsPage.display:
          return _openCupertinoDisplaySettings(context);
        case _MobileSettingsPage.components:
          return _openCupertinoComponents(context);
        case _MobileSettingsPage.playback:
          return _openCupertinoPlaybackSettings(context, result: setting);
        case _MobileSettingsPage.gestures:
          return _openGestureSettings(context);
        case _MobileSettingsPage.subtitles:
          return _openCupertinoSubtitleSettings(context);
        case _MobileSettingsPage.audio:
          return _openCupertinoAudioSettings(context);
        case _MobileSettingsPage.sync:
          return _openCupertinoSyncSettings(context);
        case _MobileSettingsPage.moviePilot:
          return _openMoviePilot(context);
        case _MobileSettingsPage.tmdb:
          return _openTmdbSettings(context);
        case _MobileSettingsPage.translation:
          return _openAiSubtitleSettings(context);
        case _MobileSettingsPage.cache:
          return _openCupertinoCacheSettings(context);
        case _MobileSettingsPage.downloads:
          if (setting.id == 'downloads') return _openDownloads(context);
          return _openSettingsContent(
            context,
            '下载设置',
            (_) => DownloadSettingsPage(preferences: preferences),
          );
        case _MobileSettingsPage.theme:
        case _MobileSettingsPage.danmaku:
        case _MobileSettingsPage.backup:
          break;
        case _MobileSettingsPage.about:
          if (setting.destination == _SettingsDestination.diagnostics) {
            return _openDiagnostics(context);
          }
      }
    }
    _openDestination(context, setting.destination, fromSearch: true);
  }

  void _openDetail(
    BuildContext context, {
    required String title,
    required List<Widget> Function(BuildContext) tiles,
  }) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (detailContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) =>
              _SettingsDetailPage(title: title, tiles: tiles(detailContext)),
        ),
      ),
    );
  }

  void _openPlayerDirectory(BuildContext context) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (directoryContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: directoryContext.l10n.text('播放器'),
            children: [
              for (final section in _playerDirectorySections(directoryContext))
                _settingsSectionForPlatform(directoryContext, section),
            ],
          ),
        ),
      ),
    );
  }

  void _openMediaLibrarySettings(BuildContext context) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (settingsContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: settingsContext.l10n.text('媒体库'),
            children: [
              for (final section in _mediaLibrarySections(settingsContext))
                _settingsSectionForPlatform(settingsContext, section),
            ],
          ),
        ),
      ),
    );
  }

  static const _bufferTimeLimitChoices = [
    CoveSettingsChoice(value: BufferTimeLimit.seconds15, label: '15 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds30, label: '30 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds60, label: '60 s'),
    CoveSettingsChoice(value: BufferTimeLimit.seconds90, label: '90 s'),
  ];

  static const _bufferByteLimitChoices = [
    CoveSettingsChoice(value: BufferByteLimit.mib16, label: '16 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib32, label: '32 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib64, label: '64 MiB'),
    CoveSettingsChoice(value: BufferByteLimit.mib128, label: '128 MiB'),
  ];
}
