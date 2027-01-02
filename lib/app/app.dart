import '../core/mcp/mcp_controller.dart';
import 'mcp_tools.dart';
import '../core/update/apk_update_downloader.dart';
import '../core/update/update_sheet.dart';

import 'dart:ui' as ui;
import 'dart:async';

import 'portable_catalog_sync.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/cache/cove_image_cache_manager.dart';
import '../core/cache/media_snapshot_store.dart';
import '../core/config/cove_app_config.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';
import '../core/storage/session_store.dart';
import '../core/storage/webdav_auto_sync_coordinator.dart';
import '../core/network/cove_http_client.dart';
import '../core/update/release_update_checker.dart';
import 'app_version.dart';
import '../features/library/android_media_open_coordinator.dart';
import '../features/library/media_swr_controller.dart';
import '../features/library/windows_media_open_coordinator.dart';
import '../features/player/offline_download.dart';
import '../features/player/offline_playback_progress.dart';
import '../features/servers/server_authenticator.dart';
import '../features/player/series_downloads.dart';
import '../features/servers/media_events_stub.dart'
    if (dart.library.io) '../features/servers/media_events_io.dart';
import '../features/servers/session_controller.dart';
import 'cove_motion.dart';
import 'cove_cupertino_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'display_layout.dart';
import 'device_capabilities.dart';
import 'platform_interactions.dart';
import 'router.dart';
import 'theme.dart';
import '../core/storage/app_font_store.dart';
import '../ui/apple_theme.dart';

class CovePlayerApp extends StatefulWidget {
  const CovePlayerApp({
    super.key,
    this.updateChecker,
    this.config,
    this.preferences,
  });

  final ReleaseUpdateChecker? updateChecker;
  final CoveAppConfig? config;
  final AppPreferences? preferences;

  @override
  State<CovePlayerApp> createState() => _CovePlayerAppState();
}

class _CovePlayerAppState extends State<CovePlayerApp>
    with WidgetsBindingObserver {
  late final AppPreferences _preferences;
  late final PortableCatalogSync _catalogSync;
  late final Future<void> _preferencesRestoreFuture;
  late final _AppRootPreferences _rootPreferences;
  final _cupertinoArtwork = ValueNotifier(
    const CoveCupertinoArtwork(null, null),
  );
  late final SessionController _sessionController;
  MediaEventConnections? _mediaEvents;
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final WindowsMediaOpenCoordinator _windowsMediaOpenCoordinator;
  AndroidMediaOpenCoordinator? _androidMediaOpenCoordinator;
  late final WebDavAutoSyncCoordinator _webDavAutoSync;
  StreamSubscription<List<ConnectivityResult>>? _offlineProgressConnectivity;
  Timer? _offlineProgressRetry;
  bool? _lastMusicCacheEnabled;
  MusicCacheSize? _lastMusicCacheSize;

  @override
  void initState() {
    super.initState();
    _preferences = widget.preferences ?? AppPreferences(config: widget.config);
    _catalogSync = PortableCatalogSync(_preferences);
    _webDavAutoSync = WebDavAutoSyncCoordinator(preferences: _preferences);
    CoveNetworkSecurity.setIgnoreInvalidCertificates(
      _preferences.ignoreInvalidCertificates,
    );
    CoveNetworkSecurity.setProxyRoutes(_preferences.networkProxyRoutes);
    WidgetsBinding.instance.addObserver(this);
    _rootPreferences = _AppRootPreferences(_preferences);
    _preferences.addListener(_syncImageCacheCapacity);
    _preferences.addListener(_syncCachePolicies);
    _preferences.addListener(_syncDisplayRefreshRate);
    _preferences.addListener(_syncOfflineDownloadPreferences);
    _preferences.addListener(_syncMusicCachePreferences);
    _preferences.addListener(_syncNetworkSecurity);
    _configureDecodedImageCache();
    _syncImageCacheCapacity();
    _syncCachePolicies();
    _syncDisplayRefreshRate();
    _syncMusicCachePreferences();
    _sessionController = SessionController(
      SessionStore(),
      ServerAuthenticator(),
      deviceLockSupported:
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    );
    _mediaEvents = connectMediaEvents(_sessionController);
    _offlineProgressConnectivity = Connectivity().onConnectivityChanged.listen((
      connections,
    ) {
      if (connections.any((result) => result != ConnectivityResult.none)) {
        MediaSwrController.retryFailedRefreshes();
        _syncOfflineProgress();
        _retryActivitySync();
        if (OfflineDownloads.isSupported) {
          unawaited(SeriesDownloads.shared.refresh());
        }
      }
    });
    if (OfflineDownloads.isSupported) {
      _sessionController.addListener(_syncOfflineProgress);
      _offlineProgressRetry = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _syncOfflineProgress(),
      );
    }
    _windowsMediaOpenCoordinator = WindowsMediaOpenCoordinator(
      session: _sessionController,
      navigatorKey: _navigatorKey,
      preferences: _preferences,
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _androidMediaOpenCoordinator = AndroidMediaOpenCoordinator(
        _preferences,
        _sessionController,
      );
    }
    _preferencesRestoreFuture =
        (_preferences.hasRestoredFromStorage
                ? Future<void>.value()
                : _preferences.restore())
            .then((_) async {
              if (mounted) _syncOfflineDownloadPreferences();
              if (_preferences.cupertinoFontPath.isNotEmpty) {
                unawaited(_restoreFont(_preferences.cupertinoFontPath));
              }
            });
    unawaited(_restorePreferencesAndCheckForUpdates());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _windowsMediaOpenCoordinator.initialize(),
    );
  }

  Future<void> _restoreFont(String path) async {
    try {
      await AppFontRuntime.load(path);
      if (mounted && _preferences.cupertinoFontPath == path) setState(() {});
    } on Object {
      if (mounted && _preferences.cupertinoFontPath == path) {
        try {
          await _preferences.setCupertinoFont('', '');
        } on Object {
          debugPrint('无法清除失效的应用字体配置');
        }
      }
    }
  }

  @override
  void dispose() {
    _offlineProgressRetry?.cancel();
    _mediaEvents?.dispose();
    if (OfflineDownloads.isSupported) SeriesDownloads.shared.stop();
    unawaited(_offlineProgressConnectivity?.cancel());
    _sessionController.removeListener(_syncOfflineProgress);
    WidgetsBinding.instance.removeObserver(this);
    _windowsMediaOpenCoordinator.dispose();
    _androidMediaOpenCoordinator?.dispose();
    _preferences.removeListener(_syncImageCacheCapacity);
    _preferences.removeListener(_syncCachePolicies);
    _preferences.removeListener(_syncDisplayRefreshRate);
    _preferences.removeListener(_syncOfflineDownloadPreferences);
    _preferences.removeListener(_syncMusicCachePreferences);
    _preferences.removeListener(_syncNetworkSecurity);
    _rootPreferences.dispose();
    _cupertinoArtwork.dispose();
    _webDavAutoSync.dispose();
    _catalogSync.dispose();
    _preferences.dispose();
    _spaceTimer?.cancel();
    unawaited(McpController.shared.shutdown());
    _sessionController.dispose();
    super.dispose();
  }

  Timer? _spaceTimer;
  DateTime? _lockAt;
  void _lockPrivateSpace() {
    _lockAt = null;
    if (!mounted || !_sessionController.lockSpace()) return;
    if (_sessionController.hasPrivateServers) {
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.home,
        (_) => false,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _spaceTimer?.cancel();
      if (_lockAt != null && !DateTime.now().isBefore(_lockAt!)) {
        _lockPrivateSpace();
      }
      _lockAt = null;
    } else if (state == AppLifecycleState.paused &&
        _sessionController.lockEnabled &&
        !_sessionController.spaceLocked) {
      _spaceTimer?.cancel();
      final delay = Duration(
        seconds: _sessionController.immediateLock ? 0 : 60,
      );
      _lockAt = DateTime.now().add(delay);
      _spaceTimer = Timer(delay, _lockPrivateSpace);
    }
    switch (state) {
      case AppLifecycleState.resumed:
        _syncDisplayRefreshRate();
        _mediaEvents?.pause(false);
        if (OfflineDownloads.isSupported) {
          unawaited(SeriesDownloads.shared.refresh());
        }
        _webDavAutoSync.onAppResumed();
        _retryActivitySync();
        MediaSwrController.retryFailedRefreshes();
        _syncOfflineProgress();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (state != AppLifecycleState.inactive) _mediaEvents?.pause(true);
        _webDavAutoSync.onAppPaused();
    }
  }

  void _retryActivitySync() {
    if (_preferences.simkl.pendingCount > 0) {
      unawaited(_preferences.simkl.retryPending());
    }
    if (_preferences.wetrakr.pendingCount > 0) {
      unawaited(_preferences.wetrakr.retryPending());
    }
    for (final service in [_preferences.trakt, _preferences.ducklog]) {
      if (service.pendingCount > 0) unawaited(service.retryPending());
    }
  }

  void _syncOfflineProgress() {
    if (!OfflineDownloads.isSupported ||
        !mounted ||
        _sessionController.isLoading ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    unawaited(
      OfflinePlaybackProgress.shared.sync(
        () => mounted ? _sessionController.servers : const [],
      ),
    );
  }

  @override
  void didHaveMemoryPressure() {
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.clear();
    imageCache.clearLiveImages();
  }

  void _configureDecodedImageCache() {
    if (!DeviceCapabilities.prefersReducedEffects) return;
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.maximumSize = 200;
    imageCache.maximumSizeBytes = 32 * 1024 * 1024;
  }

  void _syncImageCacheCapacity() {
    unawaited(
      CoveImageCacheManager.instance
          .configureCapacity(_preferences.imageCacheLimit.maximumBytes)
          .catchError((_) {}),
    );
  }

  void _syncCachePolicies() {
    CoveImageCacheManager.instance.configureExpiry(
      _preferences.imageCacheExpiry.duration,
    );
    MediaSnapshotStore.configure(
      enabled: _preferences.mediaDataCacheEnabled,
      maximumAge: _preferences.mediaDataCacheExpiry.duration,
    );
  }

  void _syncDisplayRefreshRate() {
    unawaited(
      DeviceCapabilities.setHighestRefreshRate(
        _preferences.playerUiPreferences.forceHighestRefreshRate,
      ).catchError((Object _) {}),
    );
  }

  void _syncOfflineDownloadPreferences() {
    if (!_preferences.hasRestoredFromStorage ||
        _preferences.hasRestoreFailure) {
      return;
    }
    unawaited(
      OfflineDownloads.configure(
        networkPolicy: _preferences.offlineDownloadNetworkPolicy,
        storageReserve: _preferences.offlineDownloadStorageReserve,
        storageLimitGb: _preferences.playerUiPreferences.offlineLimitGb,
        maxParallelDownloads:
            _preferences.playerUiPreferences.maxParallelDownloads,
      ).catchError((_) {}),
    );
  }

  void _syncMusicCachePreferences() {
    if (!OfflineDownloads.isSupported) return;
    final enabled = _preferences.musicCacheEnabled;
    final size = _preferences.musicCacheSize;
    if (_lastMusicCacheEnabled == enabled && _lastMusicCacheSize == size) {
      return;
    }
    _lastMusicCacheEnabled = enabled;
    _lastMusicCacheSize = size;
    unawaited(
      OfflineDownloads.configureMusicCache(
        enabled: enabled,
        size: size,
      ).catchError((Object error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.app,
          event: 'music_cache_configuration_failed',
        );
        _lastMusicCacheEnabled = null;
        _lastMusicCacheSize = null;
      }),
    );
  }

  void _syncNetworkSecurity() {
    CoveNetworkSecurity.setIgnoreInvalidCertificates(
      _preferences.ignoreInvalidCertificates,
    );
    CoveNetworkSecurity.setProxyRoutes(_preferences.networkProxyRoutes);
    _mediaEvents?.update();
  }

  Future<void> _restorePreferencesAndCheckForUpdates() async {
    final sessionRestore = _sessionController.restore();
    unawaited(_preferences.simkl.retryPending());
    unawaited(_preferences.wetrakr.retryPending());
    for (final service in [_preferences.trakt, _preferences.ducklog]) {
      unawaited(
        service
            .load()
            .then<void>((_) async {
              if (mounted && service.pendingCount > 0) {
                await service.retryPending();
              }
            })
            .catchError((Object error) {
              if (mounted) service.reportSyncError(error);
            }),
      );
    }
    try {
      await _preferencesRestoreFuture;
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.app,
        event: 'preferences_restore_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }

    // Server sessions use their own store and run independently from the
    // platform preference backend.
    await sessionRestore;
    if (mounted && McpController.supported) {
      unawaited(
        McpController.shared.restore(
          AppMcpTools(_sessionController, _preferences, _navigatorKey),
        ),
      );
    }
    if (mounted &&
        !_sessionController.hasRestoreFailure &&
        _preferences.hasRestoredFromStorage &&
        !_preferences.hasRestoreFailure) {
      try {
        await _preferences.reconcileHomeReferences(
          _sessionController.storedServerIds,
        );
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.app,
          event: 'home_reconciliation_failed',
          fields: {'error_type': error.runtimeType.toString()},
        );
      }
    }
    if (mounted &&
        OfflineDownloads.isSupported &&
        _preferences.hasRestoredFromStorage &&
        !_preferences.hasRestoreFailure) {
      SeriesDownloads.shared.start(_sessionController, _preferences);
    }

    try {
      await _webDavAutoSync.restore();
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.app,
        event: 'webdav_restore_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }

    try {
      if (!_preferences.checkForUpdatesOnStartup || !mounted) return;
      final channel = _preferences.updateChannel;
      final checker = widget.updateChecker ?? await updateCheckerFor(channel);
      final result = await checker.check(
        currentVersion: await CoveAppVersion.loadReleaseVersion(),
      );
      if (!mounted || !result.hasUpdate || result.releasePage == null) return;
      await WidgetsBinding.instance.endOfFrame;
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null ||
          !context.mounted ||
          !_preferences.checkForUpdatesOnStartup ||
          _preferences.updateChannel != channel ||
          _preferences.skippedUpdateVersion ==
              result.latestVersion.toString() ||
          _preferences.updateRemindAfterEpochMs >
              DateTime.now().millisecondsSinceEpoch) {
        return;
      }
      await showUpdateSheet(context, result, _preferences);
    } on Object {
      // Update checks are optional and must never interfere with app startup.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _preferencesRestoreFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasError) {
        return const _CoveStartupSurface();
      }
      return _buildConfiguredApp(context);
    },
  );

  Widget _buildConfiguredApp(BuildContext context) {
    final androidMediaOpen = _androidMediaOpenCoordinator;
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => ListenableBuilder(
        listenable: _rootPreferences,
        builder: (context, _) {
          // Windows always owns the control language. Material remains in the
          // tree for shared Flutter primitives, while Fluent tokens are
          // provided at the application boundary for every reachable page.
          final useWindowsFluent = isWindowsDesktop;
          final useCupertino =
              _preferences.visualStyle == AppVisualStyle.cupertino;
          final visualStyle = _preferences.visualStyle;
          final interfaceStyle = useWindowsFluent
              ? CoveInterfaceStyle.fluent
              : useCupertino
              ? CoveInterfaceStyle.cupertino
              : CoveInterfaceStyle.material3;
          return WebDavAutoSyncScope(
            coordinator: _webDavAutoSync,
            child: MaterialApp(
              navigatorKey: _navigatorKey,
              navigatorObservers: [?androidMediaOpen],
              title: 'CovePlayer',
              debugShowCheckedModeBanner: false,
              locale: _preferences.appLocale,
              supportedLocales: CoveLocalizations.supportedLocales,
              localeResolutionCallback: (locale, supportedLocales) =>
                  CoveLocalizations.resolve(locale),
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                PrismLocalizationsDelegate(),
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.light(
                visualStyle,
                useWindowsFluent || useCupertino ? null : lightDynamic,
                _preferences.accentColor,
                _preferences.motionPreference,
                _preferences.pageTransition,
                useWindowsFluent || useCupertino
                    ? AppPaletteStyle.tonalSpot
                    : _preferences.paletteStyle,
                useWindowsFluent || useCupertino
                    ? AppColorSpec.spec2021
                    : _preferences.colorSpec,
                useWindowsFluent || useCupertino
                    ? false
                    : _preferences.materialDynamicColorEnabled,
                _preferences.themeColorStyle,
              ),
              darkTheme: AppTheme.dark(
                style: visualStyle,
                dynamicScheme: useWindowsFluent || useCupertino
                    ? null
                    : darkDynamic,
                accentColor: _preferences.accentColor,
                amoledDarkMode: _preferences.amoledDarkMode,
                themeColorStyle: _preferences.themeColorStyle,
                motionPreference: _preferences.motionPreference,
                pageTransition: _preferences.pageTransition,
                paletteStyle: useWindowsFluent || useCupertino
                    ? AppPaletteStyle.tonalSpot
                    : _preferences.paletteStyle,
                colorSpec: useWindowsFluent || useCupertino
                    ? AppColorSpec.spec2021
                    : _preferences.colorSpec,
                materialDynamicColorEnabled: useWindowsFluent || useCupertino
                    ? false
                    : _preferences.materialDynamicColorEnabled,
              ),
              scrollBehavior: useCupertino ? const _CoveScrollBehavior() : null,
              themeMode: _preferences.themeMode,
              builder: (context, child) {
                return _CoveScaledChild(
                  scale: _preferences.playerUiPreferences.interfaceScale / 100,
                  factor: fontScaleFactor(_preferences.fontScale),
                  child: CoveMotionScope(
                    preference: _preferences.motionPreference,
                    pageTransition:
                        useCupertino &&
                            !kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.android &&
                            _preferences.pageTransition ==
                                AppPageTransition.system
                        ? AppPageTransition.cupertino
                        : _preferences.pageTransition,
                    child: CoveCupertinoGeneralScope(
                      preferences: _preferences,
                      notifier: _cupertinoArtwork,
                      child: AppDisplayLayoutScope(
                        media: MediaBrowseLayout.fromPreferences(_preferences),
                        imageQuality: _preferences.imageQuality,
                        showPosterRatings: _preferences.showPosterRatings,
                        showSeriesEpisodeCounts:
                            _preferences.showSeriesEpisodeCounts,
                        searchHistoryEnabled: _preferences.searchHistoryEnabled,
                        aggregateMaxRows: _preferences.aggregateMaxRows,
                        showSearchTechnicalTags:
                            _preferences.showSearchTechnicalTags,
                        child: Theme(
                          data:
                              AppFontRuntime.loaded(
                                _preferences.cupertinoFontPath,
                              )
                              ? Theme.of(context).copyWith(
                                  textTheme: Theme.of(context).textTheme
                                      .apply(fontFamily: AppFontRuntime.family),
                                  primaryTextTheme: Theme.of(context)
                                      .primaryTextTheme
                                      .apply(fontFamily: AppFontRuntime.family),
                                )
                              : Theme.of(context),
                          child: CoveDesignSystemScope(
                            style: interfaceStyle,
                            child: useWindowsFluent
                                ? CoveWindowsFluentTheme(child: child!)
                                : useCupertino
                                ? AppleMaterialTheme(
                                    compactMedia: false,
                                    child: Builder(
                                      builder: (context) => CupertinoTheme(
                                        data: CupertinoThemeData(
                                          brightness: Theme.of(context)
                                              .brightness,
                                          primaryColor: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          primaryContrastingColor: Theme.of(
                                            context,
                                          ).colorScheme.onPrimary,
                                          textTheme:
                                              AppFontRuntime.loaded(
                                                _preferences.cupertinoFontPath,
                                              )
                                              ? _cupertinoAppTextTheme(context)
                                              : null,
                                        ),
                                        child: Builder(
                                          builder: (context) {
                                            final liquid =
                                                _preferences
                                                        .cupertinoGlassStyle ==
                                                    CupertinoGlassStyle
                                                        .liquid &&
                                                !kIsWeb &&
                                                ui
                                                    .ImageFilter
                                                    .isShaderFilterSupported &&
                                                !DeviceCapabilities
                                                    .prefersReducedEffects &&
                                                !MediaQuery.highContrastOf(
                                                  context,
                                                ) &&
                                                !MediaQuery.disableAnimationsOf(
                                                  context,
                                                );
                                            return prism.ViewScope(
                                              size: MediaQuery.sizeOf(context),
                                              isMobile:
                                                  !kIsWeb &&
                                                  (defaultTargetPlatform ==
                                                          TargetPlatform
                                                              .android ||
                                                      defaultTargetPlatform ==
                                                          TargetPlatform.iOS),
                                              child: prism.LiquidGlassScope(
                                                enabled: liquid,
                                                quality:
                                                    _preferences
                                                            .cupertinoGlassIntensity ==
                                                        CupertinoGlassIntensity
                                                            .extreme
                                                    ? prism
                                                          .LiquidGlassQuality
                                                          .ultra
                                                    : prism
                                                          .LiquidGlassQuality
                                                          .standard,
                                                child: prism.LiquidGlassHost(
                                                  enabled: liquid,
                                                  child: DefaultTextStyle(
                                                    style: CupertinoTheme.of(
                                                      context,
                                                    ).textTheme.textStyle,
                                                    child: IconTheme(
                                                      data: Theme.of(context)
                                                          .iconTheme,
                                                      child: child!,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  )
                                : child!,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              initialRoute: AppRoutes.home,
              onGenerateRoute: (settings) => AppRoutes.onGenerateRoute(
                settings,
                _sessionController,
                _preferences,
              ),
            ),
          );
        },
      ),
    );
  }
}

@visibleForTesting
typedef CoveScaledChild = _CoveScaledChild;

class _CoveScaledChild extends StatelessWidget {
  const _CoveScaledChild({
    required this.scale,
    required this.factor,
    required this.child,
  });

  final double scale;

  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final scale = this.scale.clamp(0.85, 1.25);
    final textScaler = TextScaler.linear(
      mediaQuery.textScaler.scale(1) * factor,
    );
    if ((scale - 1.0).abs() < 0.001 || mediaQuery.size.isEmpty) {
      return MediaQuery(
        data: mediaQuery.copyWith(textScaler: textScaler),
        child: child,
      );
    }
    final size = mediaQuery.size / scale;
    // 让布局、触摸命中、安全区和软键盘使用同一坐标系。
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: mediaQuery.copyWith(
            size: size,
            devicePixelRatio: mediaQuery.devicePixelRatio * scale,
            padding: mediaQuery.padding / scale,
            viewPadding: mediaQuery.viewPadding / scale,
            viewInsets: mediaQuery.viewInsets / scale,
            systemGestureInsets: mediaQuery.systemGestureInsets / scale,
            textScaler: textScaler,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _CoveStartupSurface extends StatelessWidget {
  const _CoveStartupSurface();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF7F7F7),
    child: Center(child: CupertinoActivityIndicator()),
  );
}

class _CoveScrollBehavior extends CupertinoScrollBehavior {
  const _CoveScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics();
}

CupertinoTextThemeData _cupertinoAppTextTheme(BuildContext context) {
  final base = CupertinoTheme.of(context).textTheme;
  TextStyle withFont(TextStyle style) =>
      style.copyWith(fontFamily: AppFontRuntime.family);
  return base.copyWith(
    textStyle: withFont(base.textStyle),
    actionTextStyle: withFont(base.actionTextStyle),
    actionSmallTextStyle: withFont(base.actionSmallTextStyle),
    tabLabelTextStyle: withFont(base.tabLabelTextStyle),
    navTitleTextStyle: withFont(base.navTitleTextStyle),
    navLargeTitleTextStyle: withFont(base.navLargeTitleTextStyle),
    navActionTextStyle: withFont(base.navActionTextStyle),
    pickerTextStyle: withFont(base.pickerTextStyle),
    dateTimePickerTextStyle: withFont(base.dateTimePickerTextStyle),
  );
}

/// Filters the broad preference model down to values that affect the app
/// shell. Playback, cache, server-list and danmaku changes still notify their
/// local consumers, but no longer rebuild the whole [MaterialApp].
class _AppRootPreferences extends ChangeNotifier {
  _AppRootPreferences(this._preferences)
    : _lastValues = _valuesFor(_preferences) {
    _preferences.addListener(_handlePreferencesChanged);
  }

  final AppPreferences _preferences;
  List<Object?> _lastValues;

  static List<Object?> _valuesFor(AppPreferences preferences) => [
    preferences.themeMode,
    preferences.visualStyle,
    preferences.cupertinoGlassStyle,
    preferences.cupertinoGlassIntensity,
    preferences.cupertinoBackgroundStyle,
    preferences.materialDynamicColorEnabled,
    preferences.paletteStyle,
    preferences.colorSpec,
    preferences.appLocalePreference,
    preferences.accentColor?.toARGB32(),
    preferences.motionPreference,
    preferences.pageTransition,
    preferences.amoledDarkMode,
    preferences.themeColorStyle,
    preferences.playerFollowAccent,
    preferences.fontScale,
    preferences.playerUiPreferences.interfaceScale,
    preferences.cupertinoFontPath,
    preferences.posterSize,
    preferences.listDensity,
    preferences.imageQuality,
    preferences.showPosterRatings,
    preferences.showSeriesEpisodeCounts,
    preferences.searchHistoryEnabled,
    preferences.aggregateMaxRows,
    preferences.showSearchTechnicalTags,
  ];

  void _handlePreferencesChanged() {
    final nextValues = _valuesFor(_preferences);
    if (listEquals(_lastValues, nextValues)) return;
    _lastValues = nextValues;
    notifyListeners();
  }

  @override
  void dispose() {
    _preferences.removeListener(_handlePreferencesChanged);
    super.dispose();
  }
}
