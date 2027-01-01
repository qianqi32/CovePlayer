import '../../core/storage/app_preferences.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import 'device_profile.dart';
import 'playback_target.dart';
import 'player_setting_models.dart';

/// 同一媒体重新协商时保留用户选择。只有新目标被接管后才替换当前选项。
class PlaybackSessionOptions {
  const PlaybackSessionOptions({
    required this.maxBitrateMbps,
    this.routeUrl,
    this.subtitleMode = PlaybackSubtitleMode.automatic,
  });

  final int? maxBitrateMbps;
  final String? routeUrl;
  final PlaybackSubtitleMode subtitleMode;

  PlaybackSessionOptions forEpisode({bool switchingServer = false}) =>
      PlaybackSessionOptions(
        maxBitrateMbps: maxBitrateMbps,
        routeUrl: switchingServer ? null : routeUrl,
      );

  PlaybackSessionOptions allowOriginal(PlaybackBitrateLimitException error) =>
      PlaybackSessionOptions(
        maxBitrateMbps: (error.sourceBitrate / 1000000).ceil() + 1,
        routeUrl: routeUrl,
        subtitleMode: subtitleMode,
      );

  Future<PlaybackTarget> negotiate(
    MediaServerRepository repository,
    Server server,
    String itemId, {
    required PlaybackPreferences preferences,
    required PlaybackRuntime runtime,
    String? mediaSourceId,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    Duration? startPosition,
    bool preloadOnly = false,
    bool allowRecentPlayback = true,
    bool probeStreamPrefix = false,
    bool enableDirectPlay = true,
    bool forceTranscode = false,
    Uri? failedRedirect,
    Set<String> excludedVideoCodecs = const {},
    Set<String> excludedAudioCodecs = const {},
    Future<void>? abortTrigger,
  }) => repository.playbackTarget(
    server,
    itemId,
    preferences: preferences,
    runtime: runtime,
    routeUrl: routeUrl,
    maxStreamingBitrateMbps: maxBitrateMbps,
    subtitleMode: subtitleMode,
    mediaSourceId: mediaSourceId,
    mediaSourceFingerprint: mediaSourceFingerprint,
    audioStreamIndex: audioStreamIndex,
    subtitleStreamIndex: subtitleStreamIndex,
    startPosition: startPosition,
    preloadOnly: preloadOnly,
    allowRecentPlayback: allowRecentPlayback,
    probeStreamPrefix: probeStreamPrefix,
    enableDirectPlay: enableDirectPlay,
    forceTranscode: forceTranscode,
    failedRedirect: failedRedirect,
    excludedVideoCodecs: excludedVideoCodecs,
    excludedAudioCodecs: excludedAudioCodecs,
    abortTrigger: abortTrigger,
  );
}
