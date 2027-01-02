import 'dart:io';

import 'package:cove_player/app/app_version.dart';
import 'package:cove_player/core/update/release_update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

String source(String path) => File(path).readAsStringSync();

void requires(String path, List<String> references) {
  final text = source(path);
  for (final reference in references) {
    expect(text, contains(reference), reason: '$path 缺少 $reference');
  }
}

void main() {
  test('Android 专属字幕和本机解码设置登记与检索', () {
    for (final path in [
      'docs/PLATFORM_PARITY.md',
      'lib/features/home/home_settings_search.dart',
    ]) {
      requires(path, ['Exo 特效字幕渲染模式', '重置本机解码兼容记录', 'DV P5 GPU 兼容渲染']);
    }
  });

  test('第三阶段桌面与 Android 使用相同的画面和诊断入口', () {
    requires('docs/PLATFORM_PARITY.md', ['起播首帧耗时', '评分快照', '内置矢量徽章', '画面水平镜像']);
    requires('lib/features/player/player_page_windows_tabs.dart', ['画面水平镜像']);
    requires('lib/features/player/player_page_media_options.dart', ['画面水平镜像']);
    requires('lib/player/mdk_video.dart', [
      'Transform.flip',
      'Texture(textureId: texture)',
    ]);
    requires(
      'android/app/src/main/kotlin/com/coveplayer/app/Media3Playback.kt',
      ['videoSurfaceView?.scaleX'],
    );
    requires('assets/shaders/Cove_HFlip.glsl', [
      '//!HOOK OUTPUT',
      '1.0 - HOOKED_pos.x',
    ]);
  });
  test('Windows 聚合视界与手机推荐页共用 TMDB 发现入口', () {
    requires('lib/features/home/desktop_aggregate_page.dart', [
      'TmdbDesktopHome(',
    ]);
    requires('lib/features/home/tmdb_desktop_home.dart', [
      'CupertinoCustomHomePage(',
      'CupertinoHomePageEditor(',
    ]);
    requires('lib/features/home/cupertino_custom_home_page.dart', [
      'TmdbCalendarRail(',
    ]);
    requires('lib/features/home/cupertino_home_rail_navigation.dart', [
      'TmdbDiscoverBrowsePage(',
      'TmdbRailControls(',
    ]);
  });

  test('双端共用控制栏常驻，系统状态栏只在 Android 展示', () {
    requires('lib/features/home/home_settings_choices.dart', [
      "value: 0, label: context.l10n.text('常驻（不自动隐藏）')",
    ]);
    requires('lib/features/player/player_page_control_visibility.dart', [
      'if (seconds <= 0) return;',
    ]);
    for (final path in [
      'lib/features/home/home_settings_playback.dart',
      'lib/features/player/player_page_control_options.dart',
    ]) {
      requires(path, [
        '!kIsWeb && defaultTargetPlatform == TargetPlatform.android',
        '常显系统状态栏',
        'ui.alwaysShowStatusBar',
      ]);
    }
  });

  test('MCP 双端共用设置与授权，局域网发现按平台注册', () {
    requires('lib/features/home/home_settings_services.dart', [
      'McpSettingsPage',
    ]);
    requires('lib/core/mcp/mcp_controller.dart', [
      'TargetPlatform.android',
      'TargetPlatform.windows',
      'allowPlaybackControl',
      'allowWatchUpdates',
      'mcpNetworkTypes',
      'mcpRegisterMdns',
      '_mdns.start(',
      'coveSecureStorage.write',
    ]);
    requires('lib/features/home/mcp_settings_page.dart', [
      '一键复制 MCP 配置',
      '展示配对二维码',
      '只读模式',
      '高级设置',
      '允许修改已看和收藏',
    ]);
    requires('lib/app/app.dart', ['AppMcpTools(']);
  });
  test('详情艺术图在两端均可浏览并保存原图', () {
    requires('lib/features/library/media_detail_fluent.dart', [
      '_cupertinoArtworkSection(',
    ]);
    requires('lib/features/library/cupertino_artwork_viewer.dart', [
      'getSingleFile(',
      'saveGalleryImage',
      'getSaveLocation(',
      'saveTo(',
    ]);
    requires('android/app/src/main/kotlin/com/coveplayer/app/FrameGallery.kt', [
      'saveImageBytes(',
      'Pictures/CovePlayer',
      'it.write(bytes)',
    ]);
  });

  const home = 'lib/features/home';
  test('双端订阅、分项偏好与 Android 专属入口', () {
    for (final page in ['cupertino_body', 'fluent']) {
      requires('lib/features/library/media_detail_$page.dart', [
        'SubscriptionButton.forDetail',
      ]);
    }
    requires('$home/home_settings_search.dart', [
      '订阅 Webhook',
      '字幕场景预设',
      '跨服找源范围',
      '详情页背景图源',
      '快进灵敏度',
    ]);
    requires('lib/features/player/player_page_windows_tabs.dart', [
      'SubtitleStylePreviewCard',
    ]);
    requires('lib/features/player/player_page_control_subtitles.dart', [
      'SubtitleStylePreviewCard',
    ]);
    requires('lib/features/player/player_page_commands.dart', [
      'effectivePolicy',
    ]);
    requires('lib/app/app.dart', ['maxParallelDownloads']);
    requires('android/app/src/main/AndroidManifest.xml', [
      'android:host="play"',
      'android:host="oauth"',
      'android:host="x-callback-url"',
    ]);
  });
  test('两端共享字幕策略与截图预览', () {
    requires('$home/home_settings_tracks.dart', ['foreignSubtitlesOnly']);
    requires('lib/features/player/player_page_track_defaults.dart', [
      'foreignSubtitleLanguage(',
    ]);
    requires('lib/features/player/frame_preview.dart', [
      'frameAction',
      'launchUrl',
      'Duration(seconds: 5)',
    ]);
    requires('lib/core/cache/cove_image_cache_config_io.dart', [
      'OriginImageClient()',
    ]);
  });
  const player = 'lib/features/player';
  test('MPV 并发加速设置进入实际中继', () {
    requires('lib/features/home/home_settings_player_directory.dart', [
      'rangeWorkers',
    ]);
    requires('lib/player/mpv_video_state.dart', [
      'ParallelRangeProxy(',
      'widget.rangeWorkers',
    ]);
    requires('lib/player/mpv_tls_relay.dart', [
      'parallelProxy?.open',
      'AbortableRequest',
    ]);
  });
  test('MDBList 连接和两端详情共用评分栏', () {
    requires('lib/features/home/tmdb_settings_page.dart', [
      'MdblistSettings()',
    ]);
    for (final page in ['cupertino_body', 'fluent']) {
      requires('lib/features/library/media_detail_$page.dart', [
        'MediaExternalRatings(',
      ]);
    }
    requires('lib/features/home/media_rail_cards.dart', [
      'MediaExternalRatings(',
    ]);
  });
  test('只读请求先验证线路身份', () {
    requires('lib/features/library/media_server_repository_requests.dart', [
      'failover.read(',
      'publicServerId(url)',
    ]);
    requires('lib/features/servers/server_authenticator.dart', ['instanceId:']);
  });
  test('批量迁移须先预览再登录', () {
    requires('lib/features/home/home_server_actions.dart', [
      'pickAndDecodeBackupFile',
      'confirmServerImport',
      'ExternalServerImportLink.parse',
      'lpbak',
    ]);
    requires('lib/features/servers/server_import_flow.dart', [
      'ServerBatchImporter.decode',
      'EncryptedBackupRequiredException',
      'ServerImportPreview(',
      'importBatch(drafts)',
    ]);
    requires('lib/features/home/resource_toolbar.dart', [
      'submenuTitle:',
      '_ResourceAddAction.importMenu',
      'pickAndDecodeBackupFile',
    ]);
    for (final platform in [
      'android_media_open_coordinator',
      'windows_media_open_coordinator_io',
    ]) {
      requires('lib/features/library/$platform.dart', [
        'openServerImport',
        'ExternalPlayLink.parse',
      ]);
    }
    requires('android/app/src/main/AndroidManifest.xml', [
      'android:host="import-server"',
      'android:path="/import"',
    ]);
    requires('windows/runner/windows_open_request.cpp', [
      'coveplayer://import',
      'coveplayer://play',
    ]);
  });
  test('追剧订阅使用原生空间预算并保护播放项', () {
    requires('$player/series_downloads.dart', [
      'AutoDownloadPlanner.checkSpace',
      'OfflineDownloads.storageStatus()',
      'removeSubscription(',
      '_playing(source',
    ]);
    requires('$player/offline_downloads_content.dart', [
      'showSeriesSubscriptions',
    ]);
  });
  test('拍子校准与路由记忆', () {
    requires('$player/player_page_control_subtitles.dart', [
      'BeatCalibration(',
    ]);
    requires('$player/player_page_windows_tabs.dart', ['BeatCalibration(']);
    requires('lib/core/storage/player_ui_preferences.dart', [
      'audioRouteDelays',
    ]);
  });
  test('MPV 平滑插帧和证书管理共用桌面与移动入口', () {
    requires('lib/features/home/home_settings_search.dart', [
      "id: 'mpv-smooth'",
      "id: 'trusted-certificates'",
    ]);
    requires('lib/player/mpv_native_options_io.dart', [
      'applySmoothMotion(',
      'musicSoundFilters(preferences)',
    ]);
    requires('lib/core/storage/player_ui_decode.dart', [
      "readBool('mpvSmoothMotionEnabled', false)",
    ]);
  });
  const library = 'lib/features/library';
  const android = 'android/app/src/main/kotlin/com/coveplayer/app';

  test('MPV 主流中断走双端恢复，Android 内存事件转发至 MPV', () {
    requires('$android/MainActivity.kt', [
      'invokeMethod("memoryPressure", level)',
    ]);
    requires('$player/player_page.dart', ['_mpvController.onMemoryPressure']);
    requires('$player/player_page_completion_recovery.dart', [
      'end.transportInterrupted',
      '_playbackRuns.streamRecovery.available',
    ]);
    requires('lib/player/mpv_video_opening.dart', [
      'start503Watchdog',
      '_player.stop()',
    ]);
  });

  test('Media3 手势结束、滑块结束、取消和销毁都复位拖拽模式', () {
    final gestures = source('$player/player_page_interactions.dart');
    final reset = RegExp(r"'setScrubbingMode',\s*\{\s*'enabled': false,?\s*\}");
    for (final name in [
      '_onGestureSeekEnd',
      '_onSliderSeekEnd',
      '_cancelTransientPlayerInteractions',
    ]) {
      final start = gestures.indexOf(' $name(');
      expect(start, greaterThanOrEqualTo(0));
      expect(
        gestures.substring(start, gestures.indexOf('\n  }', start)),
        matches(reset),
      );
    }
    expect(source('$player/player_page.dart'), matches(reset));
    requires('$android/Media3Playback.kt', [
      'setScrubbingModeEnabled(enabled)',
      'Media3MkvFonts.schedule(',
    ]);
    requires('$android/MainActivity.kt', [
      'postDelayed(delayedDisplayReset, 400L)',
    ]);
  });

  test('双端共享起播与预加载分组，内核接收策略', () {
    requires('$home/home_settings_cupertino_player.dart', [
      '_startupSection()',
    ]);
    requires('$home/home_settings_player_directory.dart', [
      '_startupSection()',
      '起播与预加载',
      'setStartupSpeedProfile',
      'setDetailPrewarmEnabled',
      'setDetailHeadPrefetchEnabled',
      'setNextPreloadWifiOnly',
      'setMpvPreloadNextEpisode',
      'setExoPreloadNextEpisode',
    ]);
    requires('$player/player_page_view.dart', [
      'startupSpeedProfile:',
      'simpleStartupStream',
    ]);
    requires('$android/Media3Playback.kt', [
      'startupBuffers(',
      'memoryBoundBytes(',
    ]);
  });

  test('双端网络恢复后重试媒体快照', () {
    requires('lib/app/app.dart', [
      'onConnectivityChanged',
      'MediaSwrController.retryFailedRefreshes()',
    ]);
  });

  test('本地和 NAS 海报墙在两端共用分页查询和播放队列', () {
    const scraped = 'lib/features/scraped_library';
    requires('$scraped/scraped_library_pages.dart', [
      'ScrapedWallController(',
      'if (isWindowsDesktop) return _desktopWall()',
      'CupertinoSearchTextField(',
      'wall.loadMore()',
      '重试扫描',
      '重新关联',
      'await store.relink(current, connection)',
    ]);
    requires('$scraped/scraped_wall_windows.dart', [
      'SliverGrid.builder(',
      'wall.works[index]',
      'ScrapedWorkDetailPage(',
    ]);
    requires('$scraped/scraped_work_detail_page.dart', [
      'LocalMediaPlayerPage(',
      'MediaQueue(',
      'playSelected',
      '_desktopDetail(',
    ]);
  });

  test('文件服务、命令面板、搜索和详情共用业务入口', () {
    requires('$home/desktop_resources_page.dart', [
      'ServerLibrarySummaryController(',
      'EmbyDomainRoutesRepository(',
      'DesktopBackupAction.exportLocal',
      'DesktopBackupAction.importLocal',
    ]);
    requires('$home/desktop_aggregate_page.dart', [
      '继续播放',
      '聚合收藏',
      '追剧日历',
      '按时间混排',
      'TraktCalendarView(',
    ]);
    requires('$home/home_page.dart', [
      'mediaSourceDestinations: mediaSources',
      'for (final source in mediaSources)',
      '_WindowsMediaWorkspace.scraped => ScrapedLibraryPage(',
      '_WindowsMediaWorkspace.widgets => ForwardWidgetCenter(',
      'showLibraries: true',
      'AggregateSearchPage(',
    ]);
    requires('lib/app/cove_navigation_windows.dart', [
      '...widget.commandActions',
      'showCoveWindowsCommandPalette(',
    ]);
    requires('$library/aggregate_search_page.dart', [
      'ScrapedLibrariesSection(preferences, query: _query)',
    ]);
    for (final page in ['local', 'remote']) {
      requires('$library/${page}_media_page.dart', ['addScrapedLibrary(']);
    }
    requires('lib/features/scraped_library/scraped_library_pages.dart', [
      'ScrapedMatchManagerPage(',
      'job.start(',
      'ScrapedWorkDetailPage(',
    ]);
    requires('$home/forward_widget_pages.dart', [
      'TargetPlatform.windows',
      'PendingWidgetSection(',
    ]);
    requires('$library/media_detail_body.dart', [
      'ForwardResourceCards.server(',
    ]);
    requires('lib/features/widgets/forward_widget_resources.dart', [
      'TargetPlatform.windows',
      'episode: widget.episode',
      'playForward(',
    ]);
  });

  test('备份与同步内嵌六个追剧服务及桌面授权', () {
    requires('$home/home_settings_windows_workspace.dart', [
      'SyncSettingsPage(',
      'embedded: true',
    ]);
    requires('$home/sync_settings_page.dart', [
      'AppRoutes.traktAccount',
      'AppRoutes.ducklogAccount',
      'AppRoutes.simklAccount',
      'AppRoutes.wetrakrAccount',
      'AnimeService.values',
      'AnimeSyncAccountPage(service)',
    ]);
    requires('$library/anime_tracking.dart', [
      "bangumi('Bangumi')",
      "anilist('AniList')",
    ]);
    requires('$home/simkl_account_page.dart', [
      'TargetPlatform.windows',
      'authorizeDevice(',
      'FlutterWebAuth2.authenticate(',
    ]);
    requires('$home/wetrakr_account_page.dart', [
      'Platform.isWindows',
      '_run(_device)',
      '_run(_browser)',
    ]);
  });

  test('Windows 工作台和 Ctrl+K 可达同一设置索引及执行路径', () {
    requires('$home/home_page.dart', [
      '_matchingSettings(context,',
      '_openWindowsSetting(',
      'CoveWindowsCommandAction(',
    ]);
    requires('$home/home_settings_support.dart', [
      '..._windowsSearchEntries',
      '..._settingsSearchEntries',
    ]);
    requires('$home/home_settings_search.dart', [
      "id: 'custom-font'",
      "id: 'page-background'",
      "id: 'remember-quality'",
      "id: 'engine-fallback'",
      "id: 'episode-panel'",
      "id: 'custom-buttons'",
      "id: 'volume-gain'",
      "id: 'mpv-reconnect'",
      "id: 'mpv-dolby'",
      "id: 'cache-center'",
      "id: 'danmaku-filter'",
      "id: 'danmaku-order'",
      "id: 'mdk-seek'",
      "id: 'playback-version-preference'",
      "id: 'player-engine'",
      "id: 'tmdb'",
      "id: 'ai-subtitle'",
    ]);
    requires('$home/home_settings_windows_workspace.dart', [
      'appAppearanceTiles(',
      '_openSearchResult(',
      '_SettingsDestination.player',
      '_SettingsDestination.danmaku',
    ]);
    requires('lib/app/cove_fluent.dart', [
      'AppFontRuntime.family',
      'fluent.FluentThemeData(',
      'fontFamily: fontFamily',
    ]);
    requires('$home/server_home_page.dart', [
      'AppBackgroundMode.backdropImage',
      'AppBackgroundMode.dynamicColor',
    ]);
    requires('$home/home_settings_player_directory.dart', [
      '_windowsEngineSections(',
      '_windowsPlaybackOptions(',
      '_playbackBehaviorTiles(',
    ]);
    requires('$home/home_settings_windows_player.dart', [
      '_EngineSection(',
      'volumeGainDb',
      'PlaybackFallbackEngine.values',
      'EpisodePanelStyle.bottom',
      '_customButtonsTile(',
      '_mpvTiles(',
    ]);
    requires('$home/home_settings_playback.dart', [
      'PreferredVideoQuality.values',
      'setRememberVideoQuality',
    ]);
    requires('$home/home_settings_engines.dart', [
      'setMpvReconnectEnabled',
      'setMpvDolbyVisionMode',
    ]);
    requires('$player/player_page_transport.dart', [
      'showSeekBackwardButton',
      'onToggleWindowsSideDrawer(index)',
    ]);
    requires('$player/player_page_dialogs.dart', ['EpisodePanelStyle.bottom']);
    requires('$player/player_page_completion_recovery.dart', [
      'playerUiPreferences.volumeGainDb',
    ]);
    requires('$home/home_settings_services.dart', [
      'AiSubtitleSettingsPage(',
      'TmdbSettingsPage(',
    ]);
    requires('$home/home_settings_library.dart', ['_CacheSummarySection()']);
    requires('$player/danmaku/danmaku_settings_page.dart', [
      '_BlockedKeywords(preferences)',
      'danmakuOrderOptions',
    ]);
  });

  test('两端注册相同 Forward 通道并加载唯一共享脚本', () {
    const asset = 'assets/scripts/forward.js';
    expect(File(asset).existsSync(), isTrue);
    expect(
      File('android/app/src/main/assets/forward.js').existsSync(),
      isFalse,
    );
    requires('pubspec.yaml', [asset]);
    requires('$android/ForwardRuntime.kt', ['flutter_assets/$asset']);
    requires('windows/runner/forward_runtime.cpp', [
      'flutter_assets/$asset',
      'window.coveReply',
      'WebResourceRequested',
    ]);
    requires('$android/MainActivity.kt', [
      r'ForwardRuntime(this, messenger, "cove/forward/$it")',
    ]);
    for (final lane in [
      'builtin',
      'external',
      'tmdb',
      'douban',
      'bangumi',
      'stream0',
      'stream1',
      'stream2',
    ]) {
      requires('$android/MainActivity.kt', ['"$lane"']);
      requires('windows/runner/flutter_window.cpp', [
        '"cove/forward/$lane"',
        'make_unique<ForwardRuntime>',
      ]);
    }
  });

  test('桌面播放器置顶随窗口复位，Android 系统拒绝画中画时返回错误', () {
    requires('windows/runner/flutter_window.cpp', [
      'HWND target = ActiveWindow()',
      'SetWindowPos(main_window, HWND_NOTOPMOST',
      'PlayerWindowMode::kPictureInPicture && !enabled',
    ]);
    requires('$player/player_page_windows_actions.dart', [
      'WindowsPlayerWindow.setAlwaysOnTop(false)',
    ]);
    requires('$android/MainActivity.kt', [
      'if (enterPip()) result.success(null)',
      'result.error("pip_unavailable"',
    ]);
  });

  test('双渠道、版本声明和跨平台规范一致', () {
    for (final doc in ['VERSIONING', 'PLATFORM_PARITY']) {
      expect(File('docs/$doc.md').lengthSync(), greaterThan(0));
    }
    expect(UpdateChannel.values.map((value) => value.name), [
      'stable',
      'preview',
    ]);
    final version = source('pubspec.yaml')
        .split('\n')
        .singleWhere((line) => line.startsWith('version:'))
        .substring(8)
        .trim()
        .split('+');
    expect(version, hasLength(2));
    expect(int.parse(version.last), greaterThan(0));
    expect(version.first, CoveAppVersion.releaseVersion);
    expect(
      CoveAppVersion.releaseStage,
      version.first.contains('-dev.') ? 'preview' : 'stable',
    );
    requires('lib/core/update/update_sheet.dart', [
      'CoveDesktopDialog(',
      'WindowsUpdateDownloader(',
    ]);
    requires('lib/core/update/apk_update_downloader.dart', [
      'AppDataDirectory.shared.portableRequested',
    ]);
  });
}
