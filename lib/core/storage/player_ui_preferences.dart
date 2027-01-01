part of 'app_preferences_models.dart';

enum PlayerGestureSensitivity { low, medium, high }

enum DetailHeroImageStyle { backdrop, poster }

enum DoubleTapAction { seek, toggle, off }

enum LongPressAction { off, slow, fast }

enum ExoHdrMode { original, hdr10Plus, hdr10, hlg, all }

class PlayerUiPreferences {
  int get seekBackwardSeconds => rewindSeconds;
  int get seekForwardSeconds => forwardSeconds;
  double get longPressSlowSpeed => leftLongPressSlowSpeed;

  static const defaultTop = [
    PlayerTool.pip,
    PlayerTool.danmaku,
    PlayerTool.rotate,
  ];
  static const defaultBottom = [
    PlayerTool.speed,
    PlayerTool.audio,
    PlayerTool.tracks,
    PlayerTool.queue,
  ];

  const PlayerUiPreferences({
    this.topTools = defaultTop,
    this.bottomTools = defaultBottom,
    this.toolLabels = false,
    this.longPressFastSpeed = 2,
    this.rightLongPressAction = LongPressAction.fast,
    this.leftLongPressAction = LongPressAction.fast,
    this.rightDoubleTapAction = DoubleTapAction.seek,
    this.leftDoubleTapAction = DoubleTapAction.seek,
    this.horizontalSwipeSeekEnabled = true,
    this.verticalSwipeBrightnessVolumeEnabled = true,
    this.showLockButton = true,
    this.showRotationButton = true,
    this.showQualityVersionButton = true,
    this.showCrossServerSourceButton = true,
    this.showSeekForwardButton = false,
    this.showNextEpisodeButton = true,
    this.showPreviousEpisodeButton = true,
    this.showSeekBackwardButton = false,
    this.showScreenshotButton = true,
    this.showPipButton = true,
    this.showDanmakuButton = true,
    this.playbackFallbackEngine = PlaybackFallbackEngine.mpv,
    this.episodePanelStyle,
    this.rangeWorkers = 0,
    this.autoVersion = true,
    this.autoRoute = false,
    this.brightnessVolumeSensitivity = PlayerGestureSensitivity.medium,
    this.seekGestureSensitivity = PlayerGestureSensitivity.medium,
    this.externalSearchServerIds = const [],
    this.externalSearchMaxServers = 0,
    this.maxParallelDownloads = 3,
    this.serverPrivacyMode = false,
    this.detailHeroImageStyle = DetailHeroImageStyle.backdrop,
    this.detailHeroPreferTmdb = false,
    this.playerBadges = true,
    this.badgesFollowControls = false,
    this.rollingDurationDigits = true,
    this.interfaceScale = 100,
    this.danmakuSkipMinutes = 0,
    this.volumeGainDb = 0,
    this.danmakuOrder = 'local,server,api',
    this.discLaunchTransition = true,
    this.resourceBadges = true,
    this.swipeEpisodes = false,
    this.prefetchEpisode = false,
    this.showCenterPlayButton = true,
    this.rewindSeconds = 10,
    this.forwardSeconds = 10,
    this.longPressSwipeSpeedEnabled = true,
    this.leftLongPressSlowSpeed = .5,
    this.showClock = true,
    this.showNetworkSpeed = true,
    this.showBattery = true,
    this.ignoreSafeArea = false,
    this.showSeekThumbnail = true,
    this.chapterDisplayMode = PlayerChapterDisplayMode.full,
    this.matchFrameRate = false,
    this.foreignSubtitlesOnly = false,
    this.audioRouteDelays = const {},
    this.normalizeMovies = false,
    this.boostDialogue = false,
    this.offlineLimitGb = 0,
    this.forceHighestRefreshRate = false,
    this.hdrSubtitleBrightnessEnabled = false,
    this.hdrSubtitlePeakNits = 400,
    this.mpvHdrToneMapping = MpvHdrToneMapping.automatic,
    this.mpvHdrTargetPeakNits = 0,
    this.exoHdrMode = ExoHdrMode.original,
    this.exoInterpolation = false,
    this.mpvSmoothMotionEnabled = false,
    this.videoAudioMode = VideoAudioMode.original,
    this.danmakuHeatmapStyle = DanmakuHeatmapStyle.area,
    this.danmakuRenderer = DanmakuRenderer.canvas,
    this.rememberDanmakuSources = true,
    this.speedCarryMode = SpeedCarryMode.queue,
    this.lastManualSpeed,
  });

  final List<PlayerTool> topTools;
  final List<PlayerTool> bottomTools;
  final bool toolLabels;
  bool get autoEngine => playbackFallbackEngine != PlaybackFallbackEngine.off;
  final double longPressFastSpeed;
  final LongPressAction rightLongPressAction;
  final LongPressAction leftLongPressAction;
  final DoubleTapAction rightDoubleTapAction;
  final DoubleTapAction leftDoubleTapAction;
  final bool horizontalSwipeSeekEnabled;
  final bool verticalSwipeBrightnessVolumeEnabled;
  final bool showLockButton;
  final bool showRotationButton;
  final bool showQualityVersionButton;
  final bool showCrossServerSourceButton;
  final bool showSeekForwardButton;
  final bool showNextEpisodeButton;
  final bool showPreviousEpisodeButton;
  final bool showSeekBackwardButton;
  final bool showScreenshotButton;
  final bool showPipButton;
  final bool showDanmakuButton;
  final PlaybackFallbackEngine playbackFallbackEngine;
  final EpisodePanelStyle? episodePanelStyle;
  final int rangeWorkers;
  final bool autoVersion;
  final bool autoRoute;
  final PlayerGestureSensitivity brightnessVolumeSensitivity;
  final PlayerGestureSensitivity seekGestureSensitivity;
  List<String> retainedSearchServers(Set<String> valid) =>
      externalSearchServerIds.where(valid.contains).toList(growable: false);

  final List<String> externalSearchServerIds;
  final int externalSearchMaxServers;
  final int maxParallelDownloads;
  final bool serverPrivacyMode;
  final DetailHeroImageStyle detailHeroImageStyle;
  final bool detailHeroPreferTmdb;
  final bool playerBadges;
  final bool badgesFollowControls;
  final bool rollingDurationDigits;
  final int interfaceScale;
  static const interfaceScaleOptions = [
    85,
    90,
    95,
    100,
    105,
    110,
    115,
    120,
    125,
  ];
  final int danmakuSkipMinutes;
  static const danmakuSkipMinutesOptions = [0, 1, 3, 5, 10];
  Iterable<String> danmakuSourcesFor(Duration duration, {bool manual = false}) {
    if (!manual &&
        duration > Duration.zero &&
        duration < Duration(minutes: danmakuSkipMinutes)) {
      return const [];
    }
    return danmakuOrder.split(',');
  }

  final int volumeGainDb;
  final String danmakuOrder;
  static const danmakuOrderOptions = [
    'local,server,api',
    'local,api,server',
    'server,local,api',
    'server,api,local',
    'api,server,local',
    'api,local,server',
  ];
  final bool discLaunchTransition;
  final bool resourceBadges;
  final bool swipeEpisodes;
  final bool prefetchEpisode;
  final bool showCenterPlayButton;
  bool get showSeekButtons => showSeekBackwardButton || showSeekForwardButton;
  final int rewindSeconds;
  final int forwardSeconds;
  final bool longPressSwipeSpeedEnabled;
  bool get leftLongPressSlowEnabled =>
      leftLongPressAction == LongPressAction.slow;
  final double leftLongPressSlowSpeed;
  final bool showClock;
  final bool showNetworkSpeed;
  final bool showBattery;
  final bool ignoreSafeArea;
  final bool showSeekThumbnail;
  final PlayerChapterDisplayMode chapterDisplayMode;
  final bool matchFrameRate;
  final bool foreignSubtitlesOnly;
  final Map<String, int> audioRouteDelays;
  final bool normalizeMovies;
  final bool boostDialogue;
  final int offlineLimitGb;
  final bool forceHighestRefreshRate;
  final bool hdrSubtitleBrightnessEnabled;
  final int hdrSubtitlePeakNits;
  final MpvHdrToneMapping mpvHdrToneMapping;
  final int mpvHdrTargetPeakNits;
  final ExoHdrMode exoHdrMode;
  final bool exoInterpolation;
  final bool mpvSmoothMotionEnabled;
  final VideoAudioMode videoAudioMode;
  final DanmakuHeatmapStyle danmakuHeatmapStyle;
  final DanmakuRenderer danmakuRenderer;
  final bool rememberDanmakuSources;
  final SpeedCarryMode speedCarryMode;
  final double? lastManualSpeed;

  PlayerUiPreferences copyWith({
    List<PlayerTool>? topTools,
    List<PlayerTool>? bottomTools,
    bool? toolLabels,
    int? seekBackwardSeconds,
    int? seekForwardSeconds,
    double? longPressSlowSpeed,
    bool? autoEngine,
    double? longPressFastSpeed,
    LongPressAction? rightLongPressAction,
    LongPressAction? leftLongPressAction,
    DoubleTapAction? rightDoubleTapAction,
    DoubleTapAction? leftDoubleTapAction,
    bool? horizontalSwipeSeekEnabled,
    bool? verticalSwipeBrightnessVolumeEnabled,
    bool? showLockButton,
    bool? showRotationButton,
    bool? showQualityVersionButton,
    bool? showCrossServerSourceButton,
    bool? showSeekForwardButton,
    bool? showNextEpisodeButton,
    bool? showPreviousEpisodeButton,
    bool? showSeekBackwardButton,
    bool? showScreenshotButton,
    bool? showPipButton,
    bool? showDanmakuButton,
    PlaybackFallbackEngine? playbackFallbackEngine,
    EpisodePanelStyle? episodePanelStyle,
    int? rangeWorkers,
    bool? autoVersion,
    bool? autoRoute,
    PlayerGestureSensitivity? brightnessVolumeSensitivity,
    PlayerGestureSensitivity? seekGestureSensitivity,
    List<String>? externalSearchServerIds,
    int? externalSearchMaxServers,
    int? maxParallelDownloads,
    bool? serverPrivacyMode,
    DetailHeroImageStyle? detailHeroImageStyle,
    bool? detailHeroPreferTmdb,
    bool? playerBadges,
    bool? badgesFollowControls,
    bool? rollingDurationDigits,
    int? interfaceScale,
    int? danmakuSkipMinutes,
    int? volumeGainDb,
    String? danmakuOrder,
    bool? discLaunchTransition,
    bool? resourceBadges,
    bool? swipeEpisodes,
    bool? prefetchEpisode,
    bool? showCenterPlayButton,
    bool? showSeekButtons,
    int? rewindSeconds,
    int? forwardSeconds,
    bool? longPressSwipeSpeedEnabled,
    bool? leftLongPressSlowEnabled,
    double? leftLongPressSlowSpeed,
    bool? showClock,
    bool? showNetworkSpeed,
    bool? showBattery,
    bool? ignoreSafeArea,
    bool? showSeekThumbnail,
    PlayerChapterDisplayMode? chapterDisplayMode,
    bool? matchFrameRate,
    bool? foreignSubtitlesOnly,
    Map<String, int>? audioRouteDelays,
    bool? normalizeMovies,
    bool? boostDialogue,
    int? offlineLimitGb,
    bool? forceHighestRefreshRate,
    bool? hdrSubtitleBrightnessEnabled,
    int? hdrSubtitlePeakNits,
    MpvHdrToneMapping? mpvHdrToneMapping,
    int? mpvHdrTargetPeakNits,
    ExoHdrMode? exoHdrMode,
    bool? exoInterpolation,
    bool? mpvSmoothMotionEnabled,
    VideoAudioMode? videoAudioMode,
    DanmakuHeatmapStyle? danmakuHeatmapStyle,
    DanmakuRenderer? danmakuRenderer,
    bool? rememberDanmakuSources,
    SpeedCarryMode? speedCarryMode,
    double? lastManualSpeed,
  }) => PlayerUiPreferences(
    topTools: topTools ?? this.topTools,
    bottomTools: bottomTools ?? this.bottomTools,
    toolLabels: toolLabels ?? this.toolLabels,
    longPressFastSpeed: longPressFastSpeed ?? this.longPressFastSpeed,
    rightLongPressAction: rightLongPressAction ?? this.rightLongPressAction,
    leftLongPressAction:
        leftLongPressAction ??
        (leftLongPressSlowEnabled == null
            ? this.leftLongPressAction
            : leftLongPressSlowEnabled
            ? LongPressAction.slow
            : LongPressAction.fast),
    rightDoubleTapAction: rightDoubleTapAction ?? this.rightDoubleTapAction,
    leftDoubleTapAction: leftDoubleTapAction ?? this.leftDoubleTapAction,
    horizontalSwipeSeekEnabled:
        horizontalSwipeSeekEnabled ?? this.horizontalSwipeSeekEnabled,
    verticalSwipeBrightnessVolumeEnabled:
        verticalSwipeBrightnessVolumeEnabled ??
        this.verticalSwipeBrightnessVolumeEnabled,
    showLockButton: showLockButton ?? this.showLockButton,
    showRotationButton: showRotationButton ?? this.showRotationButton,
    showQualityVersionButton:
        showQualityVersionButton ?? this.showQualityVersionButton,
    showCrossServerSourceButton:
        showCrossServerSourceButton ?? this.showCrossServerSourceButton,
    showSeekForwardButton:
        showSeekForwardButton ?? showSeekButtons ?? this.showSeekForwardButton,
    showNextEpisodeButton: showNextEpisodeButton ?? this.showNextEpisodeButton,
    showPreviousEpisodeButton:
        showPreviousEpisodeButton ?? this.showPreviousEpisodeButton,
    showSeekBackwardButton:
        showSeekBackwardButton ??
        showSeekButtons ??
        this.showSeekBackwardButton,
    showScreenshotButton: showScreenshotButton ?? this.showScreenshotButton,
    showPipButton: showPipButton ?? this.showPipButton,
    showDanmakuButton: showDanmakuButton ?? this.showDanmakuButton,
    playbackFallbackEngine:
        playbackFallbackEngine ??
        switch (autoEngine) {
          false => PlaybackFallbackEngine.off,
          true when !this.autoEngine => PlaybackFallbackEngine.mpv,
          _ => this.playbackFallbackEngine,
        },
    episodePanelStyle: episodePanelStyle ?? this.episodePanelStyle,
    rangeWorkers: rangeWorkers ?? this.rangeWorkers,
    autoVersion: autoVersion ?? this.autoVersion,
    autoRoute: autoRoute ?? this.autoRoute,
    brightnessVolumeSensitivity:
        brightnessVolumeSensitivity ?? this.brightnessVolumeSensitivity,
    seekGestureSensitivity:
        seekGestureSensitivity ?? this.seekGestureSensitivity,
    externalSearchServerIds:
        externalSearchServerIds ?? this.externalSearchServerIds,
    externalSearchMaxServers:
        externalSearchMaxServers ?? this.externalSearchMaxServers,
    maxParallelDownloads: maxParallelDownloads ?? this.maxParallelDownloads,
    serverPrivacyMode: serverPrivacyMode ?? this.serverPrivacyMode,
    detailHeroImageStyle: detailHeroImageStyle ?? this.detailHeroImageStyle,
    detailHeroPreferTmdb: detailHeroPreferTmdb ?? this.detailHeroPreferTmdb,
    playerBadges: playerBadges ?? this.playerBadges,
    badgesFollowControls: badgesFollowControls ?? this.badgesFollowControls,
    rollingDurationDigits: rollingDurationDigits ?? this.rollingDurationDigits,
    interfaceScale: interfaceScale ?? this.interfaceScale,
    danmakuSkipMinutes: danmakuSkipMinutes ?? this.danmakuSkipMinutes,
    volumeGainDb: volumeGainDb ?? this.volumeGainDb,
    danmakuOrder: danmakuOrder ?? this.danmakuOrder,
    discLaunchTransition: discLaunchTransition ?? this.discLaunchTransition,
    resourceBadges: resourceBadges ?? this.resourceBadges,
    swipeEpisodes: swipeEpisodes ?? this.swipeEpisodes,
    prefetchEpisode: prefetchEpisode ?? this.prefetchEpisode,
    showCenterPlayButton: showCenterPlayButton ?? this.showCenterPlayButton,
    rewindSeconds: seekBackwardSeconds ?? rewindSeconds ?? this.rewindSeconds,
    forwardSeconds: seekForwardSeconds ?? forwardSeconds ?? this.forwardSeconds,
    longPressSwipeSpeedEnabled:
        longPressSwipeSpeedEnabled ?? this.longPressSwipeSpeedEnabled,
    leftLongPressSlowSpeed:
        longPressSlowSpeed ??
        leftLongPressSlowSpeed ??
        this.leftLongPressSlowSpeed,
    showClock: showClock ?? this.showClock,
    showNetworkSpeed: showNetworkSpeed ?? this.showNetworkSpeed,
    showBattery: showBattery ?? this.showBattery,
    ignoreSafeArea: ignoreSafeArea ?? this.ignoreSafeArea,
    showSeekThumbnail: showSeekThumbnail ?? this.showSeekThumbnail,
    chapterDisplayMode: chapterDisplayMode ?? this.chapterDisplayMode,
    matchFrameRate: matchFrameRate ?? this.matchFrameRate,
    foreignSubtitlesOnly: foreignSubtitlesOnly ?? this.foreignSubtitlesOnly,
    audioRouteDelays: audioRouteDelays ?? this.audioRouteDelays,
    normalizeMovies: normalizeMovies ?? this.normalizeMovies,
    boostDialogue: boostDialogue ?? this.boostDialogue,
    offlineLimitGb: offlineLimitGb ?? this.offlineLimitGb,
    forceHighestRefreshRate:
        forceHighestRefreshRate ?? this.forceHighestRefreshRate,
    hdrSubtitleBrightnessEnabled:
        hdrSubtitleBrightnessEnabled ?? this.hdrSubtitleBrightnessEnabled,
    hdrSubtitlePeakNits: hdrSubtitlePeakNits ?? this.hdrSubtitlePeakNits,
    mpvHdrToneMapping: mpvHdrToneMapping ?? this.mpvHdrToneMapping,
    mpvHdrTargetPeakNits: mpvHdrTargetPeakNits ?? this.mpvHdrTargetPeakNits,
    exoHdrMode: exoHdrMode ?? this.exoHdrMode,
    exoInterpolation: exoInterpolation ?? this.exoInterpolation,
    mpvSmoothMotionEnabled:
        mpvSmoothMotionEnabled ?? this.mpvSmoothMotionEnabled,
    videoAudioMode: videoAudioMode ?? this.videoAudioMode,
    danmakuHeatmapStyle: danmakuHeatmapStyle ?? this.danmakuHeatmapStyle,
    danmakuRenderer: danmakuRenderer ?? this.danmakuRenderer,
    rememberDanmakuSources:
        rememberDanmakuSources ?? this.rememberDanmakuSources,
    speedCarryMode: speedCarryMode ?? this.speedCarryMode,
    lastManualSpeed: lastManualSpeed ?? this.lastManualSpeed,
  );

  Map<String, Object?> toJson() => {
    'toolbarVersion': 4,
    'topTools': topTools.map((tool) => tool.name).toList(),
    'bottomTools': bottomTools.map((tool) => tool.name).toList(),
    'toolLabels': toolLabels,
    'autoEngine': autoEngine,
    'longPressFastSpeed': longPressFastSpeed,
    'rightLongPressAction': rightLongPressAction.name,
    'leftLongPressAction': leftLongPressAction.name,
    'rightDoubleTapAction': rightDoubleTapAction.name,
    'leftDoubleTapAction': leftDoubleTapAction.name,
    'horizontalSwipeSeekEnabled': horizontalSwipeSeekEnabled,
    'verticalSwipeBrightnessVolumeEnabled':
        verticalSwipeBrightnessVolumeEnabled,
    'showLockButton': showLockButton,
    'showRotationButton': showRotationButton,
    'showQualityVersionButton': showQualityVersionButton,
    'showCrossServerSourceButton': showCrossServerSourceButton,
    'showSeekForwardButton': showSeekForwardButton,
    'showNextEpisodeButton': showNextEpisodeButton,
    'showPreviousEpisodeButton': showPreviousEpisodeButton,
    'showSeekBackwardButton': showSeekBackwardButton,
    'showScreenshotButton': showScreenshotButton,
    'showPipButton': showPipButton,
    'showDanmakuButton': showDanmakuButton,
    'playbackFallbackEngine': playbackFallbackEngine.name,
    'episodePanelStyle': episodePanelStyle?.name,
    'rangeWorkers': rangeWorkers,
    'autoVersion': autoVersion,
    'autoRoute': autoRoute,
    'brightnessVolumeSensitivity': brightnessVolumeSensitivity.name,
    'seekGestureSensitivity': seekGestureSensitivity.name,
    'externalSearchServerIds': externalSearchServerIds,
    'externalSearchMaxServers': externalSearchMaxServers,
    'maxParallelDownloads': maxParallelDownloads,
    'serverPrivacyMode': serverPrivacyMode,
    'detailHeroImageStyle': detailHeroImageStyle.name,
    'detailHeroPreferTmdb': detailHeroPreferTmdb,
    'playerBadges': playerBadges,
    'badgesFollowControls': badgesFollowControls,
    'rollingDurationDigits': rollingDurationDigits,
    'interfaceScale': interfaceScale,
    'danmakuSkipMinutes': danmakuSkipMinutes,
    'volumeGainDb': volumeGainDb,
    'danmakuOrder': danmakuOrder,
    'discLaunchTransition': discLaunchTransition,
    'resourceBadges': resourceBadges,
    'swipeEpisodes': swipeEpisodes,
    'prefetchEpisode': prefetchEpisode,
    'showCenterPlayButton': showCenterPlayButton,
    'showSeekButtons': showSeekButtons,
    'rewindSeconds': rewindSeconds,
    'forwardSeconds': forwardSeconds,
    'longPressSwipeSpeedEnabled': longPressSwipeSpeedEnabled,
    'leftLongPressSlowEnabled': leftLongPressSlowEnabled,
    'leftLongPressSlowSpeed': leftLongPressSlowSpeed,
    'showClock': showClock,
    'showNetworkSpeed': showNetworkSpeed,
    'showBattery': showBattery,
    'ignoreSafeArea': ignoreSafeArea,
    'showSeekThumbnail': showSeekThumbnail,
    'chapterDisplayMode': chapterDisplayMode.name,
    'matchFrameRate': matchFrameRate,
    'foreignSubtitlesOnly': foreignSubtitlesOnly,
    if (audioRouteDelays.isNotEmpty) 'audioRouteDelays': audioRouteDelays,
    'normalizeMovies': normalizeMovies,
    'boostDialogue': boostDialogue,
    'offlineLimitGb': offlineLimitGb,
    'forceHighestRefreshRate': forceHighestRefreshRate,
    'hdrSubtitleBrightnessEnabled': hdrSubtitleBrightnessEnabled,
    'hdrSubtitlePeakNits': hdrSubtitlePeakNits,
    'mpvHdrToneMapping': mpvHdrToneMapping.name,
    'mpvHdrTargetPeakNits': mpvHdrTargetPeakNits,
    'exoHdrMode': exoHdrMode.name,
    'exoInterpolation': exoInterpolation,
    'mpvSmoothMotionEnabled': mpvSmoothMotionEnabled,
    'videoAudioMode': videoAudioMode.name,
    'danmakuHeatmapStyle': danmakuHeatmapStyle.name,
    'danmakuRenderer': danmakuRenderer.name,
    'rememberDanmakuSources': rememberDanmakuSources,
    'speedCarryMode': speedCarryMode.name,
    'lastManualSpeed': lastManualSpeed,
  };

  static (List<PlayerTool>, List<PlayerTool>) _toolbar(Map value) {
    final used = <PlayerTool>{};
    List<PlayerTool> tools(String key, List<PlayerTool> defaults) {
      final names = value[key];
      if (names is! List) return defaults.where(used.add).toList();
      return [
        for (final name in names)
          for (final tool in PlayerTool.values)
            if (tool.name == name && used.add(tool)) tool,
      ];
    }

    final top = tools('topTools', defaultTop);
    final bottom = tools('bottomTools', defaultBottom);
    // 旧版也保存默认排列，只迁移整套旧默认布局，保留新版手动添加的下一集。
    if ((value['toolbarVersion'], top, bottom) case (
      null,
      [PlayerTool.pip, PlayerTool.danmaku, PlayerTool.rotate],
      [PlayerTool.speed, PlayerTool.next, PlayerTool.tracks, PlayerTool.queue],
    )) {
      bottom.remove(PlayerTool.next);
    }
    // 从第 3 版起，布局中缺少音轨表示用户主动隐藏。
    if (value['toolbarVersion'] case null || 1 || 2) {
      if (used.contains(PlayerTool.tracks) &&
          !used.contains(PlayerTool.audio)) {
        final row = top.contains(PlayerTool.tracks) ? top : bottom;
        row.insert(row.indexOf(PlayerTool.tracks), PlayerTool.audio);
      }
    }
    return (top, bottom);
  }

  static PlayerUiPreferences? fromJson(Object? value) {
    if (value is! Map) return null;
    final routes = value['audioRouteDelays'];
    if (routes != null &&
        (routes is! Map ||
            routes.entries.any(
              (entry) =>
                  entry.key is! String ||
                  (entry.key as String).isEmpty ||
                  entry.value is! int ||
                  (entry.value as int).abs() > 2000,
            ))) {
      return null;
    }
    if (value.containsKey('foreignSubtitlesOnly') &&
        value['foreignSubtitlesOnly'] is! bool) {
      return null;
    }
    if (value case {'rewindSeconds': int rewind, 'forwardSeconds': int forward}
        when rewind >= 1 && rewind <= 60 && forward >= 1 && forward <= 60) {
      return _decode(value, rewind, forward);
    }
    return null;
  }

  static PlaybackFallbackEngine _fallback(Map value) =>
      PlaybackFallbackEngine.values
          .where((e) => e.name == value['playbackFallbackEngine'])
          .firstOrNull ??
      (value['autoEngine'] == false
          ? PlaybackFallbackEngine.off
          : PlaybackFallbackEngine.mpv);
  static PlayerUiPreferences _decode(Map value, int rewind, int forward) {
    T choice<T extends Enum>(List<T> options, String key, T fallback) =>
        options.where((v) => v.name == value[key]).firstOrNull ?? fallback;
    bool readBool(String key, bool fallback) =>
        value[key] is bool ? value[key] as bool : fallback;
    final base = _decodePlayerUi(value, rewind, forward);
    return base.copyWith(
      playbackFallbackEngine: _fallback(value),
      episodePanelStyle: EpisodePanelStyle.values
          .where((e) => e.name == value['episodePanelStyle'])
          .firstOrNull,

      longPressFastSpeed: switch (value['longPressFastSpeed'] ??
          value['longPressSpeed']) {
        final num speed
            when (speed >= 1.5 && speed <= 4) || speed == 6 || speed == 8 =>
          speed.toDouble(),
        _ => 2.0,
      },
      rightLongPressAction: choice(
        LongPressAction.values,
        'rightLongPressAction',
        LongPressAction.fast,
      ),
      leftLongPressAction: choice(
        LongPressAction.values,
        'leftLongPressAction',
        readBool('leftLongPressSlowEnabled', false)
            ? LongPressAction.slow
            : LongPressAction.fast,
      ),
      rightDoubleTapAction: choice(
        DoubleTapAction.values,
        'rightDoubleTapAction',
        DoubleTapAction.seek,
      ),
      leftDoubleTapAction: choice(
        DoubleTapAction.values,
        'leftDoubleTapAction',
        DoubleTapAction.seek,
      ),
      horizontalSwipeSeekEnabled: readBool('horizontalSwipeSeekEnabled', true),
      verticalSwipeBrightnessVolumeEnabled: readBool(
        'verticalSwipeBrightnessVolumeEnabled',
        true,
      ),
      showLockButton: readBool('showLockButton', true),
      showRotationButton: readBool('showRotationButton', true),
      showQualityVersionButton: readBool('showQualityVersionButton', true),
      showCrossServerSourceButton: readBool(
        'showCrossServerSourceButton',
        true,
      ),
      showSeekForwardButton: readBool(
        'showSeekForwardButton',
        readBool('showSeekButtons', false),
      ),
      showNextEpisodeButton: readBool('showNextEpisodeButton', true),
      showPreviousEpisodeButton: readBool('showPreviousEpisodeButton', true),
      showSeekBackwardButton: readBool(
        'showSeekBackwardButton',
        readBool('showSeekButtons', false),
      ),
      showScreenshotButton: readBool('showScreenshotButton', true),
      showPipButton: readBool('showPipButton', true),
      showDanmakuButton: readBool('showDanmakuButton', true),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerUiPreferences &&
          listEquals(topTools, other.topTools) &&
          listEquals(bottomTools, other.bottomTools) &&
          toolLabels == other.toolLabels &&
          longPressFastSpeed == other.longPressFastSpeed &&
          rightLongPressAction == other.rightLongPressAction &&
          leftLongPressAction == other.leftLongPressAction &&
          rightDoubleTapAction == other.rightDoubleTapAction &&
          leftDoubleTapAction == other.leftDoubleTapAction &&
          horizontalSwipeSeekEnabled == other.horizontalSwipeSeekEnabled &&
          verticalSwipeBrightnessVolumeEnabled ==
              other.verticalSwipeBrightnessVolumeEnabled &&
          showLockButton == other.showLockButton &&
          showRotationButton == other.showRotationButton &&
          showQualityVersionButton == other.showQualityVersionButton &&
          showCrossServerSourceButton == other.showCrossServerSourceButton &&
          showSeekForwardButton == other.showSeekForwardButton &&
          showNextEpisodeButton == other.showNextEpisodeButton &&
          showPreviousEpisodeButton == other.showPreviousEpisodeButton &&
          showSeekBackwardButton == other.showSeekBackwardButton &&
          showScreenshotButton == other.showScreenshotButton &&
          showPipButton == other.showPipButton &&
          showDanmakuButton == other.showDanmakuButton &&
          playbackFallbackEngine == other.playbackFallbackEngine &&
          episodePanelStyle == other.episodePanelStyle &&
          rangeWorkers == other.rangeWorkers &&
          autoVersion == other.autoVersion &&
          autoRoute == other.autoRoute &&
          brightnessVolumeSensitivity == other.brightnessVolumeSensitivity &&
          seekGestureSensitivity == other.seekGestureSensitivity &&
          listEquals(externalSearchServerIds, other.externalSearchServerIds) &&
          externalSearchMaxServers == other.externalSearchMaxServers &&
          maxParallelDownloads == other.maxParallelDownloads &&
          serverPrivacyMode == other.serverPrivacyMode &&
          detailHeroImageStyle == other.detailHeroImageStyle &&
          detailHeroPreferTmdb == other.detailHeroPreferTmdb &&
          playerBadges == other.playerBadges &&
          badgesFollowControls == other.badgesFollowControls &&
          rollingDurationDigits == other.rollingDurationDigits &&
          interfaceScale == other.interfaceScale &&
          danmakuSkipMinutes == other.danmakuSkipMinutes &&
          volumeGainDb == other.volumeGainDb &&
          danmakuOrder == other.danmakuOrder &&
          discLaunchTransition == other.discLaunchTransition &&
          resourceBadges == other.resourceBadges &&
          swipeEpisodes == other.swipeEpisodes &&
          prefetchEpisode == other.prefetchEpisode &&
          showCenterPlayButton == other.showCenterPlayButton &&
          rewindSeconds == other.rewindSeconds &&
          forwardSeconds == other.forwardSeconds &&
          longPressSwipeSpeedEnabled == other.longPressSwipeSpeedEnabled &&
          leftLongPressSlowSpeed == other.leftLongPressSlowSpeed &&
          showClock == other.showClock &&
          showNetworkSpeed == other.showNetworkSpeed &&
          showBattery == other.showBattery &&
          ignoreSafeArea == other.ignoreSafeArea &&
          showSeekThumbnail == other.showSeekThumbnail &&
          chapterDisplayMode == other.chapterDisplayMode &&
          matchFrameRate == other.matchFrameRate &&
          foreignSubtitlesOnly == other.foreignSubtitlesOnly &&
          audioRouteDelays.length == other.audioRouteDelays.length &&
          audioRouteDelays.entries.every(
            (entry) => other.audioRouteDelays[entry.key] == entry.value,
          ) &&
          normalizeMovies == other.normalizeMovies &&
          boostDialogue == other.boostDialogue &&
          offlineLimitGb == other.offlineLimitGb &&
          forceHighestRefreshRate == other.forceHighestRefreshRate &&
          hdrSubtitleBrightnessEnabled == other.hdrSubtitleBrightnessEnabled &&
          hdrSubtitlePeakNits == other.hdrSubtitlePeakNits &&
          mpvHdrToneMapping == other.mpvHdrToneMapping &&
          mpvHdrTargetPeakNits == other.mpvHdrTargetPeakNits &&
          exoHdrMode == other.exoHdrMode &&
          exoInterpolation == other.exoInterpolation &&
          mpvSmoothMotionEnabled == other.mpvSmoothMotionEnabled &&
          videoAudioMode == other.videoAudioMode &&
          danmakuHeatmapStyle == other.danmakuHeatmapStyle &&
          danmakuRenderer == other.danmakuRenderer &&
          rememberDanmakuSources == other.rememberDanmakuSources &&
          speedCarryMode == other.speedCarryMode &&
          lastManualSpeed == other.lastManualSpeed;

  @override
  int get hashCode => Object.hashAll([
    Object.hashAll(topTools),
    Object.hashAll(bottomTools),
    toolLabels,
    longPressFastSpeed,
    rightLongPressAction,
    leftLongPressAction,
    rightDoubleTapAction,
    leftDoubleTapAction,
    horizontalSwipeSeekEnabled,
    verticalSwipeBrightnessVolumeEnabled,
    showLockButton,
    showRotationButton,
    showQualityVersionButton,
    showCrossServerSourceButton,
    showSeekForwardButton,
    showNextEpisodeButton,
    showPreviousEpisodeButton,
    showSeekBackwardButton,
    showScreenshotButton,
    showPipButton,
    showDanmakuButton,
    playbackFallbackEngine,
    episodePanelStyle,
    rangeWorkers,
    autoVersion,
    autoRoute,
    brightnessVolumeSensitivity,
    seekGestureSensitivity,
    Object.hashAll(externalSearchServerIds),
    externalSearchMaxServers,
    maxParallelDownloads,
    serverPrivacyMode,
    detailHeroImageStyle,
    detailHeroPreferTmdb,
    playerBadges,
    badgesFollowControls,
    rollingDurationDigits,
    interfaceScale,
    danmakuSkipMinutes,
    volumeGainDb,
    danmakuOrder,
    discLaunchTransition,
    resourceBadges,
    swipeEpisodes,
    prefetchEpisode,
    showCenterPlayButton,
    rewindSeconds,
    forwardSeconds,
    longPressSwipeSpeedEnabled,
    leftLongPressSlowSpeed,
    showClock,
    showNetworkSpeed,
    showBattery,
    ignoreSafeArea,
    showSeekThumbnail,
    chapterDisplayMode,
    matchFrameRate,
    foreignSubtitlesOnly,
    Object.hashAllUnordered(
      audioRouteDelays.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    normalizeMovies,
    boostDialogue,
    offlineLimitGb,
    forceHighestRefreshRate,
    hdrSubtitleBrightnessEnabled,
    hdrSubtitlePeakNits,
    mpvHdrToneMapping,
    mpvHdrTargetPeakNits,
    exoHdrMode,
    exoInterpolation,
    mpvSmoothMotionEnabled,
    videoAudioMode,
    danmakuHeatmapStyle,
    danmakuRenderer,
    rememberDanmakuSources,
    speedCarryMode,
    lastManualSpeed,
  ]);
}
