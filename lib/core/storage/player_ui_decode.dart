part of 'app_preferences_models.dart';

PlayerUiPreferences _decodePlayerUi(Map value, int rewind, int forward) {
  T choice<T extends Enum>(List<T> options, String key, T fallback) =>
      options.where((v) => v.name == value[key]).firstOrNull ?? fallback;
  bool readBool(String key, bool fallback) =>
      value[key] is bool ? value[key] as bool : fallback;
  final (top, bottom) = PlayerUiPreferences._toolbar(value);
  return PlayerUiPreferences(
    topTools: top,
    bottomTools: bottom,
    toolLabels: readBool('toolLabels', false),
    rangeWorkers: switch (value['rangeWorkers']) {
      int n when n >= 2 && n <= 4 => n,
      _ => 0,
    },
    autoVersion: readBool('autoVersion', true),
    autoRoute: readBool('autoRoute', false),
    brightnessVolumeSensitivity: choice(
      PlayerGestureSensitivity.values,
      'brightnessVolumeSensitivity',
      PlayerGestureSensitivity.medium,
    ),
    seekGestureSensitivity: choice(
      PlayerGestureSensitivity.values,
      'seekGestureSensitivity',
      PlayerGestureSensitivity.medium,
    ),
    externalSearchServerIds: List.unmodifiable(
      (value['externalSearchServerIds'] is List
              ? value['externalSearchServerIds'] as List
              : const [])
          .whereType<String>()
          .where((id) => id.trim().isNotEmpty)
          .toSet(),
    ),
    externalSearchMaxServers:
        const [
          0,
          2,
          3,
          5,
          8,
        ].where((v) => v == value['externalSearchMaxServers']).firstOrNull ??
        0,
    maxParallelDownloads:
        const [
          1,
          2,
          3,
        ].where((v) => v == value['maxParallelDownloads']).firstOrNull ??
        3,
    serverPrivacyMode: readBool('serverPrivacyMode', false),
    detailHeroImageStyle: choice(
      DetailHeroImageStyle.values,
      'detailHeroImageStyle',
      DetailHeroImageStyle.backdrop,
    ),
    detailHeroPreferTmdb: readBool('detailHeroPreferTmdb', false),
    playerBadges: readBool('playerBadges', true),
    badgesFollowControls: readBool('badgesFollowControls', false),
    rollingDurationDigits: readBool('rollingDurationDigits', true),
    interfaceScale:
        value['interfaceScale'] is int &&
            PlayerUiPreferences.interfaceScaleOptions.contains(
              value['interfaceScale'],
            )
        ? value['interfaceScale'] as int
        : 100,
    danmakuSkipMinutes:
        value['danmakuSkipMinutes'] is int &&
            PlayerUiPreferences.danmakuSkipMinutesOptions.contains(
              value['danmakuSkipMinutes'],
            )
        ? value['danmakuSkipMinutes'] as int
        : 0,
    volumeGainDb: value['volumeGainDb'] is int
        ? (value['volumeGainDb'] as int).clamp(0, 12)
        : 0,
    danmakuOrder:
        PlayerUiPreferences.danmakuOrderOptions.contains(value['danmakuOrder'])
        ? value['danmakuOrder'] as String
        : 'local,server,api',
    discLaunchTransition: readBool('discLaunchTransition', true),
    resourceBadges: readBool('resourceBadges', true),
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
    twoFingerDanmaku: readBool('twoFingerDanmaku', true),
    longPressAutoSpeed: readBool('longPressAutoSpeed', false),
    swipeEpisodes: readBool('swipeEpisodes', false),
    prefetchEpisode: readBool('prefetchEpisode', false),
    showCenterPlayButton: readBool('showCenterPlayButton', true),
    rewindSeconds: rewind,
    forwardSeconds: forward,
    longPressSwipeSpeedEnabled: readBool('longPressSwipeSpeedEnabled', true),
    leftLongPressSlowSpeed: switch (value['leftLongPressSlowSpeed']) {
      final num speed when speed == .25 || speed == .5 || speed == .75 =>
        speed.toDouble(),
      _ => .5,
    },
    showClock: readBool('showClock', true),
    showNetworkSpeed: readBool('showNetworkSpeed', true),
    showBattery: readBool('showBattery', true),
    alwaysShowStatusBar: readBool('alwaysShowStatusBar', false),
    ignoreSafeArea: readBool('ignoreSafeArea', false),
    showSeekThumbnail: readBool('showSeekThumbnail', true),
    chapterDisplayMode: choice(
      PlayerChapterDisplayMode.values,
      'chapterDisplayMode',
      PlayerChapterDisplayMode.full,
    ),
    matchFrameRate: readBool('matchFrameRate', false),
    foreignSubtitlesOnly: readBool('foreignSubtitlesOnly', false),
    audioRouteDelays: Map<String, int>.unmodifiable(
      value['audioRouteDelays'] as Map? ?? const {},
    ),
    normalizeMovies: readBool('normalizeMovies', false),
    boostDialogue: readBool('boostDialogue', false),
    offlineLimitGb:
        const [
          5,
          10,
          20,
          50,
          100,
        ].where((n) => n == value['offlineLimitGb']).firstOrNull ??
        0,
    forceHighestRefreshRate: readBool('forceHighestRefreshRate', false),
    hdrSubtitleBrightnessEnabled: readBool(
      'hdrSubtitleBrightnessEnabled',
      false,
    ),
    hdrSubtitlePeakNits: switch (value['hdrSubtitlePeakNits']) {
      final int nits when const {203, 300, 400, 600, 1000}.contains(nits) =>
        nits,
      _ => 400,
    },
    mpvHdrToneMapping: choice(
      MpvHdrToneMapping.values,
      'mpvHdrToneMapping',
      MpvHdrToneMapping.automatic,
    ),
    exoHdrMode: choice(ExoHdrMode.values, 'exoHdrMode', ExoHdrMode.original),
    exoP5Rpu: readBool('exoP5Rpu', true),
    exoInterpolation: readBool('exoInterpolation', false),
    mpvSmoothMotionEnabled: readBool('mpvSmoothMotionEnabled', false),
    mpvHdrTargetPeakNits: switch (value['mpvHdrTargetPeakNits']) {
      final int nits when const {0, 203, 300, 400, 600, 1000}.contains(nits) =>
        nits,
      _ => 0,
    },
    videoAudioMode: choice(
      VideoAudioMode.values,
      'videoAudioMode',
      VideoAudioMode.original,
    ),
    danmakuHeatmapStyle: choice(
      DanmakuHeatmapStyle.values,
      'danmakuHeatmapStyle',
      DanmakuHeatmapStyle.area,
    ),
    danmakuRenderer: choice(
      DanmakuRenderer.values,
      'danmakuRenderer',
      DanmakuRenderer.canvas,
    ),
    rememberDanmakuSources: readBool('rememberDanmakuSources', true),
    speedCarryMode: choice(
      SpeedCarryMode.values,
      'speedCarryMode',
      SpeedCarryMode.queue,
    ),
    lastManualSpeed: switch (value['lastManualSpeed']) {
      final num speed when speed >= .25 && speed <= 8 => speed.toDouble(),
      _ => null,
    },
  );
}
