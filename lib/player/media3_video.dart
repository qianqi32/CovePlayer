import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/storage/app_preferences.dart';
import '../core/network/cove_http_client.dart';
import 'android_player_surface.dart';
import 'platform_channel_contract.dart';
import 'player_engine.dart';
import 'subtitle_playback_policy.dart';

class Media3VideoController implements PlayerCommandExecutor {
  const Media3VideoController();

  @override
  PlayerCapabilities get capabilities => Media3Video.capabilities;

  @override
  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  }) async {
    switch (command) {
      case PlayerCommand.setSpeed:
        await Media3Video.control.invokeMethod<void>('setSpeed', arguments);
      case PlayerCommand.setVolume:
        throw UnsupportedError(
          'Media3 player volume is controlled by Android.',
        );
      case PlayerCommand.selectTrack:
        await Media3Video.control.invokeMethod<void>('selectTrack', arguments);
      case PlayerCommand.addSubtitle:
        final accepted = await Media3Video.control.invokeMethod<bool>(
          'addSubtitle',
          arguments,
        );
        if (accepted != true) {
          throw StateError('The Media3 subtitle was not accepted.');
        }
      case PlayerCommand.frameStep:
        throw UnsupportedError('Media3 does not support frame stepping.');
      case PlayerCommand.addExternalAudio:
        throw UnsupportedError('Media3 does not support external audio.');
    }
  }
}

class Media3Video extends StatefulWidget {
  const Media3Video({
    super.key,
    required this.source,
    required this.startPosition,
    required this.itemId,
    required this.streamingCacheScopeKey,
    required this.sessionId,
    this.sourceMimeType,
    required this.engine,
    required this.reportContext,
    required this.bufferPreset,
    this.startupSpeedProfile = StartupSpeedProfile.smart,
    required this.startupBufferSeconds,
    required this.hlsPrefetchEnabled,
    required this.videoDecoderPreference,
    required this.audioDecoderPreference,
    required this.mediaSessionEnabled,
    this.normalizeMovies = false,
    this.boostDialogue = false,
    this.exoAssRenderMode = ExoAssRenderMode.openGl,
    this.exoAssMaxRenderPixels = 0,
    required this.exoLibassEnabled,
    this.exoHdrMode = ExoHdrMode.original,
    this.mirror = false,
    this.exoP5Rpu = true,
    this.clpi,
    this.exoInterpolation = false,
    required this.streamingCacheSizeBytes,
    required this.clearCacheAfterPlayback,
    required this.bufferTimeLimit,
    required this.bufferByteLimit,
    required this.audioOutputMode,
    required this.musicSoundPreferences,
    required this.isMusic,
    this.isLive = false,
    required this.subtitleScale,
    required this.subtitleBold,
    required this.subtitleBottomPadding,
    required this.subtitleTopPadding,
    required this.subtitleBackgroundColor,
    required this.subtitleBackgroundOpacity,
    required this.subtitleDelayMilliseconds,
    required this.subtitleColor,
    required this.subtitleOpacity,
    required this.subtitleOutlineSize,
    required this.subtitleShadowOffset,
    this.subtitleFontPath,
    required this.ignoreInvalidCertificates,
    required this.initialSpeed,
    required this.initialResizeMode,
    required this.initialSeekMode,
    this.initialAudioStreamIndex,
    this.initialSubtitleStreamIndex,
    this.initialSubtitleDisabled = false,
  });

  static const control = MethodChannel(CovePlatformChannels.media3Control);
  static const events = EventChannel(CovePlatformChannels.media3Events);
  static const capabilities = PlayerCapabilities.media3();
  static const commands = Media3VideoController();
  static int _streamingCacheClearGeneration = 0;

  static int get streamingCacheClearGeneration =>
      _streamingCacheClearGeneration;

  static Future<void> clearStreamingCache() async {
    await control.invokeMethod<void>('clearStreamingCache');
    _streamingCacheClearGeneration += 1;
  }

  static Future<String> preloadNext({
    String? sessionId,
    int? attemptId,
    required Uri url,
    String? sourceMimeType,
    required Map<String, String> headers,
    required String cacheScopeKey,
    required int maximumBytes,
    Duration startPosition = Duration.zero,
    required bool ignoreInvalidCertificates,
  }) async {
    return await control.invokeMethod<String>('preload', {
          'sessionId': sessionId,
          'attemptId': attemptId,
          'url': url.toString(),
          'sourceMimeType': sourceMimeType,
          'headers': headers,
          'cacheScopeKey': cacheScopeKey,
          'maximumBytes': maximumBytes,
          'startPositionMs': startPosition.inMilliseconds,
          'ignoreInvalidCertificates': ignoreInvalidCertificates,
          'mediaProxyRoute': CoveNetworkSecurity.routeFor(
            CoveNetworkService.mediaServer,
          ).toJson(),
        }) ??
        'unavailable';
  }

  static Future<void> cancelPreload(String sessionId, {int? attemptId}) =>
      control.invokeMethod<void>('cancelPreload', {
        'sessionId': sessionId,
        'attemptId': attemptId,
      });

  final PlayerSource source;
  final Duration startPosition;
  final String itemId;
  final String? streamingCacheScopeKey;
  final String sessionId;
  final String? sourceMimeType;
  final PlayerEnginePreference engine;
  final Map<String, dynamic>? reportContext;
  final BufferPreset bufferPreset;
  final StartupSpeedProfile startupSpeedProfile;
  final int startupBufferSeconds;
  final bool hlsPrefetchEnabled;
  final DecoderPreference videoDecoderPreference;
  final DecoderPreference audioDecoderPreference;
  final bool mediaSessionEnabled;
  final bool normalizeMovies;
  final bool boostDialogue;
  final ExoAssRenderMode exoAssRenderMode;
  final int exoAssMaxRenderPixels;
  final bool exoLibassEnabled;
  final ExoHdrMode exoHdrMode;
  final bool mirror;
  final bool exoP5Rpu;
  final Map<String, Object>? clpi;
  final bool exoInterpolation;
  final int streamingCacheSizeBytes;
  final bool clearCacheAfterPlayback;
  final BufferTimeLimit bufferTimeLimit;
  final BufferByteLimit bufferByteLimit;
  final AudioOutputMode audioOutputMode;
  final MusicSoundPreferences musicSoundPreferences;
  final bool isMusic;
  final bool isLive;
  final double subtitleScale;
  final bool subtitleBold;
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
  final bool ignoreInvalidCertificates;
  final double initialSpeed;
  final String initialResizeMode;
  final String initialSeekMode;
  final int? initialAudioStreamIndex;
  final int? initialSubtitleStreamIndex;
  final bool initialSubtitleDisabled;

  @override
  State<Media3Video> createState() => _Media3VideoState();
}

class _Media3VideoState extends State<Media3Video> {
  @override
  Widget build(BuildContext context) {
    return AndroidPlayerSurface(
      viewType: CovePlatformChannels.media3ViewType,
      creationParams: {
        'url': widget.source.url.toString(),
        'itemId': widget.itemId,
        'sessionId': widget.sessionId,
        'sourceMimeType': widget.sourceMimeType,
        'reportContext': widget.reportContext,
        'title': widget.source.title,
        'subtitle': widget.source.subtitle,
        'artworkUri': widget.source.artworkUri?.toString(),
        'headers': widget.source.headers,
        'mediaHeaders': widget.source.requestHeaders,
        'offlineCacheKey': widget.source.offlineCacheKey,
        'streamingCacheScopeKey': widget.streamingCacheScopeKey,
        'offlineOnly': widget.source.offlineOnly,
        'externalSubtitles': widget.source.externalSubtitles
            .where((subtitle) => !subtitle.isVobSubSidecar)
            .map(
              (subtitle) => {
                'url': subtitle.url.toString(),
                'label': subtitle.label,
                'codec': subtitle.codec,
                'selectedByDefault': subtitle.selectedByDefault,
              },
            )
            .toList(),
        'subtitlePolicy': {
          ...SubtitlePlaybackPolicy.platformParametersFor(
            widget.subtitleFontPath,
          ),
          'exoAssRenderMode': widget.exoAssRenderMode.name,
          'exoAssMaxRenderPixels': widget.exoAssMaxRenderPixels,
        },
        'startPositionMs': widget.startPosition.inMilliseconds,
        'engine': widget.engine.name,
        'bufferPreset': widget.bufferPreset.name,
        'startupSpeedProfile': widget.startupSpeedProfile.name,
        'startupBufferSeconds': widget.startupBufferSeconds,
        'hlsPrefetchEnabled': widget.hlsPrefetchEnabled,
        'videoDecoderPreference': ExoVideoDecodeMode.from(
          widget.videoDecoderPreference,
        ).name,
        'audioDecoderPreference': widget.audioDecoderPreference.name,
        'mediaSessionEnabled': widget.mediaSessionEnabled,
        'normalizeMovies': widget.normalizeMovies,
        'boostDialogue': widget.boostDialogue,
        'exoLibassEnabled': widget.exoLibassEnabled,
        'videoProcessing': {
          'hdrMode': widget.exoHdrMode.name,
          'mirror': widget.mirror,
          'p5Rpu': widget.exoP5Rpu,
          if (widget.clpi != null) 'clpi': widget.clpi,
          'interpolate': widget.exoInterpolation,
        },
        'streamingCacheSizeBytes': widget.streamingCacheSizeBytes,
        'clearCacheAfterPlayback': widget.clearCacheAfterPlayback,
        'bufferTimeLimitSeconds': widget.bufferTimeLimit.seconds,
        'bufferByteLimit': widget.bufferByteLimit.bytes,
        'audioOutputMode': widget.audioOutputMode.name,
        'musicSoundEnabled': widget.musicSoundPreferences.equalizerEnabled,
        'isMusic': widget.isMusic,
        'isLive': widget.isLive,
        'musicBandGains': widget.musicSoundPreferences.bandGains,
        'musicBassBoost': widget.musicSoundPreferences.bassBoost,
        'musicSpatialAudio': widget.musicSoundPreferences.spatialAudioEnabled,
        'musicChannelMode': widget.musicSoundPreferences.channelMode.name,
        'musicBalance': widget.musicSoundPreferences.balance,
        'musicPreampDb': widget.musicSoundPreferences.preampDb,
        'musicSkipSilence': widget.musicSoundPreferences.skipSilence,
        'mediaProxyRoute': CoveNetworkSecurity.routeFor(
          CoveNetworkService.mediaServer,
        ).toJson(),
        'subtitleScale': widget.subtitleScale,
        'subtitleBold': widget.subtitleBold,
        'subtitleBottomPadding': widget.subtitleBottomPadding,
        'subtitleTopPadding': widget.subtitleTopPadding,
        'subtitleBackgroundColor': widget.subtitleBackgroundColor,
        'subtitleBackgroundOpacity': widget.subtitleBackgroundOpacity,
        'subtitleDelayMilliseconds': widget.subtitleDelayMilliseconds,
        'subtitleColor': widget.subtitleColor,
        'subtitleOpacity': widget.subtitleOpacity,
        'subtitleOutlineSize': widget.subtitleOutlineSize,
        'subtitleShadowOffset': widget.subtitleShadowOffset,
        'initialSpeed': widget.initialSpeed,
        'initialResizeMode': widget.initialResizeMode,
        'initialSeekMode': widget.initialSeekMode,
        'initialAudioStreamIndex': widget.initialAudioStreamIndex,
        'initialSubtitleStreamIndex': widget.initialSubtitleStreamIndex,
        'initialSubtitleDisabled': widget.initialSubtitleDisabled,
        'ignoreInvalidCertificates': widget.ignoreInvalidCertificates,
      },
    );
  }
}
