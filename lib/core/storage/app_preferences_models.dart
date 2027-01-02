import 'package:flutter/foundation.dart' show listEquals;

import '../domain/danmaku_models.dart';
import '../domain/player_setting_models.dart';
import '../domain/anime4k_policy.dart';
import '../domain/video_audio_processing.dart';
part 'player_ui_preferences.dart';
part 'player_ui_decode.dart';

enum ExoAssRenderMode { openGl, canvas }

enum EpisodePanelStyle { bottom, side }

enum PlaybackFallbackEngine { off, mpv, mdk }

enum PlayerEnginePreference { automatic, exoPlayer, mpv, mdk }

enum CalendarServerSource { continueWatching, recentHistory, favorites }

enum AppVisualStyle { material3, cupertino }

enum CupertinoGlassStyle { none, frosted, liquid }

enum CupertinoGlassIntensity { standard, extreme }

enum CupertinoDetailTransition { standard, cardExpand }

enum CupertinoBottomBarBehavior { alwaysVisible, collapse, hide }

enum AppBackgroundMode { defaultColor, backdropImage, dynamicColor }

enum CupertinoBackgroundStyle { defaultColor, artwork, dynamicColor }

/// Stable serialized names for seed-based color generation.
///
/// These values intentionally mirror Flutter's public dynamic scheme variants
/// without storing framework enum names directly in CovePlayer backups.
enum CoveColorStyle { vivid, tinted, soft, monochrome }

enum AppPaletteStyle {
  tonalSpot,
  fidelity,
  monochrome,
  neutral,
  vibrant,
  expressive,
  content,
  rainbow,
  fruitSalad,
}

/// Color-generation behavior exposed by the Material theme engine. Flutter
/// does not expose a spec-version switch, so the 2025 option
/// is implemented as a higher-contrast compatibility profile.
enum AppColorSpec { spec2021, spec2025 }

/// The application UI language. This is deliberately independent from media
/// audio and subtitle language preferences.
enum AppLocalePreference { system, chinese, english }

enum AppNavigationMode { automatic, bottomBar, sideRail }

/// The visual treatment used when the current layout resolves to a bottom bar.
///
/// This intentionally stays separate from [AppNavigationMode], which decides
/// whether the app uses a bottom bar or a side rail at all.
enum AppBottomNavigationStyle { standard, floating }

/// Controls app-owned motion while still respecting the platform reduce-motion
/// preference.
enum AppMotionPreference { system, standard, reduced }

/// Visual treatment for ordinary page pushes. This remains separate from
/// [AppMotionPreference], which controls motion intensity and accessibility.
enum AppPageTransition {
  system,
  fade,
  fadeUpwards,
  slideRight,
  slideLeft,
  slideUp,
  slideDown,
  slideRightFade,
  slideLeftFade,
  zoom,
  size,
  cupertino,
  none,
  circularReveal,
}

enum AppFontScale { small, standard, large, extraLarge }

enum DetailTitleStyle { platform, logoOnly, textAndLogo, textOnly }

enum PosterSize { small, standard, large }

enum ListDensity { compact, standard, comfortable }

enum ServerListSort { defaultOrder, lastOpened }

enum ServerListLayout { grid, list }

enum ImageQuality { dataSaver, standard, high }

enum CacheExpiry {
  days7(Duration(days: 7)),
  days30(Duration(days: 30)),
  days90(Duration(days: 90)),
  never(null);

  const CacheExpiry(this.duration);

  final Duration? duration;
}

/// Controls whether background offline downloads may use metered networks.
///
/// This is intentionally separate from streaming bitrate preferences: a
/// download can wait for Wi-Fi while foreground playback still follows its
/// own mobile-data bitrate cap.
enum OfflineDownloadNetworkPolicy { wifiOnly, anyNetwork }

/// Space that must remain free after a new offline download is admitted.
enum OfflineDownloadStorageReserve {
  mb128(128 * 1024 * 1024),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024),
  gb5(5 * 1024 * 1024 * 1024),
  unlimited(0);

  const OfflineDownloadStorageReserve(this.bytes);

  final int bytes;
}

/// Finite byte caps for the dedicated poster and backdrop cache.
enum ImageCacheLimit {
  mb128(128 * 1024 * 1024),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024);

  const ImageCacheLimit(this.maximumBytes);

  final int maximumBytes;
}

enum StartupSpeedProfile { fast, smart, stable }

enum BufferPreset { dataSaver, balanced, lessStalls }

enum BackgroundPlaybackBehavior { pause, continuePlayback }

enum PlayerChapterDisplayMode { full, markersOnly, hidden }

enum DanmakuHeatmapStyle { area, line, bars }

enum DanmakuRenderer { canvas, surfaceView }

enum SpeedCarryMode { currentItem, queue, always }

enum MpvHdrToneMapping { automatic, bt2390, spline, hable }

enum PlayerTool {
  pip('画中画'),
  danmaku('弹幕'),
  rotate('转屏'),
  speed('倍速'),
  next('下一集'),
  audio('音轨'),
  tracks('字幕'),
  sources('画质'),
  engine('内核'),
  info('播放信息'),
  timer('定时关闭'),
  skip('片头片尾'),
  queue('选集');

  const PlayerTool(this.label);
  final String label;
}

/// Maximum size of the cache used for ordinary ExoPlayer streaming.
///
/// This cache is intentionally separate from offline downloads. Disabling it
/// keeps the pre-existing network-only playback behavior.
enum StreamingCacheSize {
  wifi(0),
  off(0),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024);

  const StreamingCacheSize(this.bytes);

  final int bytes;

  int limitBytes({required bool onWifi, required bool windows}) {
    if (this != wifi) return bytes;
    if (!onWifi) return 0;
    return windows ? gb2.bytes : gb1.bytes;
  }
}

/// Decoder choice is a request to the active backend, not a claim that a
/// particular codec is available. The player diagnostics report the decoder
/// that was actually initialized.
enum MpvDolbyVisionMode {
  off,
  hardware,
  software;

  DecoderPreference get decoder => switch (this) {
    off => DecoderPreference.automatic,
    hardware => DecoderPreference.hardwareCopy,
    software => DecoderPreference.preferSoftware,
  };

  static MpvDolbyVisionMode parse(String? raw) => switch (raw) {
    'false' || 'off' => off,
    'software' => software,
    _ => hardware,
  };
}

enum ExoVideoDecodeMode {
  automatic(DecoderPreference.automatic),
  hardwareOnly(DecoderPreference.preferHardware),
  preferSoftware(DecoderPreference.preferSoftware);

  const ExoVideoDecodeMode(this.preference);
  final DecoderPreference preference;

  static ExoVideoDecodeMode from(DecoderPreference value) => switch (value) {
    DecoderPreference.preferSoftware => preferSoftware,
    DecoderPreference.preferHardware ||
    DecoderPreference.hardwareCopy => hardwareOnly,
    DecoderPreference.automatic => automatic,
  };
}

enum DecoderPreference {
  automatic,
  preferHardware,
  hardwareCopy,
  preferSoftware,
}

enum BufferTimeLimit {
  seconds10(10),
  seconds15(15),
  seconds30(30),
  seconds60(60),
  seconds90(90);

  const BufferTimeLimit(this.seconds);
  final int seconds;
}

enum BufferByteLimit {
  mib16(16 * 1024 * 1024),
  mib32(32 * 1024 * 1024),
  mib64(64 * 1024 * 1024),
  mib128(128 * 1024 * 1024),
  mib256(256 * 1024 * 1024);

  const BufferByteLimit(this.bytes);
  final int bytes;
}

enum AudioOutputMode { automatic, stereo }

enum MusicReplayGainMode { off, track, album }

enum MusicChannelMode { stereo, left, right }

enum MusicCacheSize {
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024);

  const MusicCacheSize(this.bytes);
  final int bytes;
}

class MusicSoundPreferences {
  const MusicSoundPreferences({
    this.equalizerEnabled = false,
    this.bandGains = const [0, 0, 0, 0, 0],
    this.bassBoost = 0,
    this.spatialAudioEnabled = false,
    this.channelMode = MusicChannelMode.stereo,
    this.balance = 0,
    this.preampDb = 0,
    this.skipSilence = false,
    this.loudness = false,
    this.compression = false,
    this.crossfeed = false,
    this.deesser = false,
  });

  final bool equalizerEnabled;
  final List<int> bandGains;
  final int bassBoost;
  final bool spatialAudioEnabled;
  final MusicChannelMode channelMode;
  final int balance;
  final int preampDb;
  final bool skipSilence;
  final bool loudness;
  final bool compression;
  final bool crossfeed;
  final bool deesser;

  @override
  bool operator ==(Object other) =>
      other is MusicSoundPreferences &&
      other.equalizerEnabled == equalizerEnabled &&
      other.bassBoost == bassBoost &&
      other.spatialAudioEnabled == spatialAudioEnabled &&
      other.channelMode == channelMode &&
      other.balance == balance &&
      other.preampDb == preampDb &&
      other.skipSilence == skipSilence &&
      other.loudness == loudness &&
      other.compression == compression &&
      other.crossfeed == crossfeed &&
      other.deesser == deesser &&
      other.bandGains.length == bandGains.length &&
      List.generate(
        bandGains.length,
        (index) => index,
      ).every((index) => other.bandGains[index] == bandGains[index]);

  @override
  int get hashCode => Object.hash(
    equalizerEnabled,
    bassBoost,
    spatialAudioEnabled,
    channelMode,
    balance,
    preampDb,
    skipSilence,
    loudness,
    compression,
    crossfeed,
    deesser,
    Object.hashAll(bandGains),
  );

  MusicSoundPreferences copyWith({
    bool? equalizerEnabled,
    List<int>? bandGains,
    int? bassBoost,
    bool? spatialAudioEnabled,
    MusicChannelMode? channelMode,
    int? balance,
    int? preampDb,
    bool? skipSilence,
    bool? loudness,
    bool? compression,
    bool? crossfeed,
    bool? deesser,
  }) => MusicSoundPreferences(
    equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
    bandGains: bandGains ?? this.bandGains,
    bassBoost: bassBoost ?? this.bassBoost,
    spatialAudioEnabled: spatialAudioEnabled ?? this.spatialAudioEnabled,
    channelMode: channelMode ?? this.channelMode,
    balance: balance ?? this.balance,
    preampDb: preampDb ?? this.preampDb,
    skipSilence: skipSilence ?? this.skipSilence,
    loudness: loudness ?? this.loudness,
    compression: compression ?? this.compression,
    crossfeed: crossfeed ?? this.crossfeed,
    deesser: deesser ?? this.deesser,
  );

  Map<String, Object> toJson() => {
    'equalizerEnabled': equalizerEnabled,
    'bandGains': bandGains,
    'bassBoost': bassBoost,
    'spatialAudioEnabled': spatialAudioEnabled,
    'channelMode': channelMode.name,
    'balance': balance,
    'preampDb': preampDb,
    'skipSilence': skipSilence,
    'loudness': loudness,
    'compression': compression,
    'crossfeed': crossfeed,
    'deesser': deesser,
  };

  static MusicSoundPreferences? fromJson(Object? value) {
    if (value is! Map) return null;
    final enabled = value['equalizerEnabled'];
    final gains = value['bandGains'];
    final bass = value['bassBoost'];
    final spatial = value['spatialAudioEnabled'];
    final mode = value['channelMode'];
    final balance = value['balance'];
    final preampDb = value['preampDb'];
    final skipSilence = value['skipSilence'];
    if (enabled is! bool ||
        gains is! List ||
        gains.length != 5 ||
        gains.any((gain) => gain is! int || gain < -12 || gain > 12) ||
        bass is! int ||
        bass < 0 ||
        bass > 1000 ||
        (spatial != null && spatial is! bool) ||
        (mode != null &&
            (mode is! String ||
                !MusicChannelMode.values.any((entry) => entry.name == mode))) ||
        (balance != null &&
            (balance is! int || balance < -100 || balance > 100)) ||
        (preampDb != null &&
            (preampDb is! int || preampDb < -12 || preampDb > 12)) ||
        const [
          'loudness',
          'compression',
          'crossfeed',
          'deesser',
        ].any((key) => value[key] != null && value[key] is! bool) ||
        (skipSilence != null && skipSilence is! bool)) {
      return null;
    }
    return MusicSoundPreferences(
      equalizerEnabled: enabled,
      bandGains: List<int>.unmodifiable(gains.cast<int>()),
      bassBoost: bass,
      spatialAudioEnabled: spatial as bool? ?? false,
      channelMode: MusicChannelMode.values.firstWhere(
        (entry) => entry.name == mode,
        orElse: () => MusicChannelMode.stereo,
      ),
      balance: balance as int? ?? 0,
      preampDb: preampDb as int? ?? 0,
      skipSilence: skipSilence as bool? ?? false,
      loudness: value['loudness'] as bool? ?? false,
      compression: value['compression'] as bool? ?? false,
      crossfeed: value['crossfeed'] as bool? ?? false,
      deesser: value['deesser'] as bool? ?? false,
    );
  }
}

enum SeekMode { precise, fast }

enum TrackLanguagePreference { system, chinese, english, japanese, korean }

enum SubtitleChineseConversionPreference { off, simplified, traditional }

enum SubtitleAssOverride { no, yes, scale, force, strip }

bool matchesTrackLanguage(
  TrackLanguagePreference preference, {
  required String label,
  String? language,
}) {
  final value = '$language $label'.toLowerCase();
  final codes = switch (preference) {
    TrackLanguagePreference.chinese => [
      'zh',
      'chi',
      'zho',
      '中文',
      '国语',
      '普通话',
      '粤语',
    ],
    TrackLanguagePreference.english => ['en', 'eng', 'english', '英语'],
    TrackLanguagePreference.japanese => ['ja', 'jpn', 'japanese', '日语'],
    TrackLanguagePreference.korean => ['ko', 'kor', 'korean', '韩语'],
    TrackLanguagePreference.system => const <String>[],
  };
  return codes.any((code) {
    if (code.length > 3) return value.contains(code);
    return RegExp('(^|[^a-z])${RegExp.escape(code)}([^a-z]|\$)')
        .hasMatch(value);
  });
}

enum SegmentSkipPolicy { off, showButton, automatic }

enum PlayerDefaultOrientation {
  landscape,
  sensorLandscape,
  portrait,
  sensorPortrait,
  sensor,
  video,
}

enum DanmakuMatchPolicy { automatic, ask, manualOnly }

class PlaybackPreferences {
  const PlaybackPreferences({
    required this.autoPlayNext,
    required this.introSkipPolicy,
    required this.outroSkipPolicy,
    required this.defaultSpeed,
    required this.longPressSpeedEnabled,
    required this.longPressSpeed,
    required this.defaultResizeMode,
    required this.seekStepSeconds,
    required this.seekMode,
    required this.controlOverlayDurationSeconds,
    required this.anime4kMode,
    this.mpvCustomConfiguration = '',
    this.mpvGpuNextEnabled = false,
    this.mpvFastDecodeEnabled = false,
    this.mpvDolbyVisionFixEnabled = true,
    this.mpvStretchImageSubtitlesEnabled = false,
    required this.audioLanguage,
    required this.subtitleLanguage,
    this.subtitleChineseConversion = SubtitleChineseConversionPreference.off,
    required this.subtitleScale,
    this.secondarySubtitleScale = 1,
    this.secondarySubtitleLanguage = TrackLanguagePreference.system,
    this.secondarySubtitlePosition = 0,
    this.primaryAssOverride = SubtitleAssOverride.no,
    this.secondaryAssOverride = SubtitleAssOverride.strip,
    required this.subtitleBottomPadding,
    this.subtitleTopPadding = .05,
    this.subtitleBackgroundColor = 0xFF000000,
    this.subtitleBackgroundOpacity = 0,
    this.subtitleDelayMilliseconds = 0,
    this.subtitleColor = 0xFFFFFFFF,
    this.subtitleOpacity = 1.0,
    this.subtitleOutlineSize = 2.5,
    this.subtitleShadowOffset = 1.0,
    this.subtitleFontPath,
    this.subtitleFontFamily,
    required this.wifiMaxBitrateMbps,
    required this.mobileMaxBitrateMbps,
    BufferPreset? bufferPreset,
    BufferPreset? mpvBufferPreset,
    BufferPreset? exoBufferPreset,
    this.exoStartupBufferSeconds = 0,
    this.exoHlsPrefetchEnabled = false,
    required this.defaultOrientation,
    required this.centerDoubleTapEnabled,
    required this.sideDoubleTapSeekEnabled,
    required this.horizontalSeekGestureEnabled,
    required this.brightnessGestureEnabled,
    required this.volumeGestureEnabled,
    this.danmakuEnabled = true,
    this.danmakuFontSize = 18,
    this.danmakuArea = .82,
    this.danmakuVerticalPosition = 0,
    this.danmakuDuration = 8,
    this.danmakuShowTop = true,
    this.danmakuShowBottom = true,
    this.danmakuShowScroll = true,
    this.danmakuMaxRows = 0,
    this.danmakuScrollMaxRows = 0,
    this.danmakuTopMaxRows = 0,
    this.danmakuBottomMaxRows = 0,
    this.danmakuHeatmapEnabled = false,
    this.danmakuConvertToSimplified = false,
    this.danmakuMatchPolicy = DanmakuMatchPolicy.automatic,
    DecoderPreference? decoderPreference,
    DecoderPreference? mpvDecoderPreference,
    DecoderPreference? exoVideoDecoderPreference,
    DecoderPreference? exoAudioDecoderPreference,
    BufferTimeLimit? bufferTimeLimit,
    BufferByteLimit? bufferByteLimit,
    BufferTimeLimit? mpvBufferTimeLimit,
    BufferByteLimit? mpvBufferByteLimit,
    BufferTimeLimit? exoBufferTimeLimit,
    BufferByteLimit? exoBufferByteLimit,
    this.audioOutputMode = AudioOutputMode.automatic,
    this.danmakuOpacity = .96,
    this.danmakuBold = false,
    this.danmakuStrokeWidth = 1.5,
    this.danmakuShadow = 0,
    this.danmakuOnBlackBars = true,
    this.danmakuLineHeight = 1.6,
    this.danmakuAvoidOverlap = true,
    this.danmakuMergeDuplicates = false,
    this.danmakuFilterRules = const [],
    this.danmakuTimeOffsetMilliseconds = 0,
    this.playbackVersionPreference = PlaybackVersionPreference.automatic,
    this.livePlaybackPreference = LivePlaybackPreference.automatic,
    this.exoAssRenderMode = ExoAssRenderMode.openGl,
    this.exoAssMaxRenderPixels = 0,
    this.exoLibassEnabled = true,
    this.backgroundPlaybackBehavior = BackgroundPlaybackBehavior.pause,
    this.mediaSessionEnabled = true,
    this.mpvPreloadNextEpisode = true,
    this.mpvStreamingCacheSize = StreamingCacheSize.wifi,
    this.exoPreloadNextEpisode = true,
    this.exoStreamingCacheSize = StreamingCacheSize.wifi,
    this.exoClearCacheAfterPlayback = false,
  }) : mpvBufferPreset =
           mpvBufferPreset ?? bufferPreset ?? BufferPreset.balanced,
       exoBufferPreset =
           exoBufferPreset ?? bufferPreset ?? BufferPreset.balanced,
       mpvDecoderPreference =
           mpvDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       exoVideoDecoderPreference =
           exoVideoDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       exoAudioDecoderPreference =
           exoAudioDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       mpvBufferTimeLimit =
           mpvBufferTimeLimit ?? bufferTimeLimit ?? BufferTimeLimit.seconds60,
       mpvBufferByteLimit =
           mpvBufferByteLimit ?? bufferByteLimit ?? BufferByteLimit.mib128,
       exoBufferTimeLimit =
           exoBufferTimeLimit ?? bufferTimeLimit ?? BufferTimeLimit.seconds60,
       exoBufferByteLimit =
           exoBufferByteLimit ?? bufferByteLimit ?? BufferByteLimit.mib128;

  final bool autoPlayNext;
  final SegmentSkipPolicy introSkipPolicy;
  final SegmentSkipPolicy outroSkipPolicy;
  final double defaultSpeed;
  final bool longPressSpeedEnabled;
  final double longPressSpeed;
  final String defaultResizeMode;
  final int seekStepSeconds;
  final SeekMode seekMode;
  final int controlOverlayDurationSeconds;
  final Anime4kMode anime4kMode;
  final String mpvCustomConfiguration;
  final bool mpvGpuNextEnabled;
  final bool mpvFastDecodeEnabled;
  final bool mpvDolbyVisionFixEnabled;
  final bool mpvStretchImageSubtitlesEnabled;
  final TrackLanguagePreference audioLanguage;
  final TrackLanguagePreference subtitleLanguage;
  final SubtitleChineseConversionPreference subtitleChineseConversion;
  final double subtitleScale;
  final double secondarySubtitleScale;
  final TrackLanguagePreference secondarySubtitleLanguage;
  final int secondarySubtitlePosition;
  final SubtitleAssOverride primaryAssOverride;
  final SubtitleAssOverride secondaryAssOverride;
  final double subtitleBottomPadding;
  final double subtitleTopPadding;
  final int subtitleBackgroundColor;
  final double subtitleBackgroundOpacity;
  final int subtitleDelayMilliseconds;
  final int subtitleColor;
  final double subtitleOpacity;
  final double subtitleOutlineSize;
  final double subtitleShadowOffset;
  final String? subtitleFontPath;
  final String? subtitleFontFamily;
  final int wifiMaxBitrateMbps;
  final int mobileMaxBitrateMbps;
  final BufferPreset mpvBufferPreset;
  final BufferPreset exoBufferPreset;
  final int exoStartupBufferSeconds;
  final bool exoHlsPrefetchEnabled;
  BufferPreset get bufferPreset => exoBufferPreset;
  final PlayerDefaultOrientation defaultOrientation;
  final bool centerDoubleTapEnabled;
  final bool sideDoubleTapSeekEnabled;
  final bool horizontalSeekGestureEnabled;
  final bool brightnessGestureEnabled;
  final bool volumeGestureEnabled;
  final bool danmakuEnabled;
  final double danmakuFontSize;
  final double danmakuArea;
  final double danmakuVerticalPosition;
  final double danmakuDuration;
  final bool danmakuShowTop;
  final bool danmakuShowBottom;
  final bool danmakuShowScroll;
  final int danmakuMaxRows;
  final int danmakuScrollMaxRows;
  final int danmakuTopMaxRows;
  final int danmakuBottomMaxRows;
  final bool danmakuHeatmapEnabled;
  final bool danmakuConvertToSimplified;
  final DanmakuMatchPolicy danmakuMatchPolicy;
  final DecoderPreference mpvDecoderPreference;
  final DecoderPreference exoVideoDecoderPreference;
  final DecoderPreference exoAudioDecoderPreference;
  DecoderPreference get decoderPreference => exoVideoDecoderPreference;
  final BufferTimeLimit mpvBufferTimeLimit;
  final BufferByteLimit mpvBufferByteLimit;
  final BufferTimeLimit exoBufferTimeLimit;
  final BufferByteLimit exoBufferByteLimit;
  BufferTimeLimit get bufferTimeLimit => exoBufferTimeLimit;
  BufferByteLimit get bufferByteLimit => exoBufferByteLimit;
  final AudioOutputMode audioOutputMode;
  final double danmakuOpacity;
  final bool danmakuBold;
  final double danmakuStrokeWidth;
  final double danmakuShadow;
  final bool danmakuOnBlackBars;
  final double danmakuLineHeight;
  final bool danmakuAvoidOverlap;
  final bool danmakuMergeDuplicates;
  final List<DanmakuFilterRule> danmakuFilterRules;
  final int danmakuTimeOffsetMilliseconds;
  final PlaybackVersionPreference playbackVersionPreference;
  final LivePlaybackPreference livePlaybackPreference;
  final ExoAssRenderMode exoAssRenderMode;
  final int exoAssMaxRenderPixels;
  final bool exoLibassEnabled;
  final BackgroundPlaybackBehavior backgroundPlaybackBehavior;
  final bool mediaSessionEnabled;
  final bool mpvPreloadNextEpisode;
  final StreamingCacheSize mpvStreamingCacheSize;
  final bool exoPreloadNextEpisode;
  final StreamingCacheSize exoStreamingCacheSize;
  final bool exoClearCacheAfterPlayback;
}
