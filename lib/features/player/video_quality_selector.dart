import '../library/playback_media_source.dart';
import 'player_setting_models.dart';
export 'player_setting_models.dart' show PreferredVideoQuality;

class EpisodeFallbackBudget {
  final _used = <String>{};
  bool take(String id) => _used.add(id);
}

abstract final class VideoQualitySelector {
  static List<PlaybackMediaSource> order(
    Iterable<PlaybackMediaSource> sources,
    PreferredVideoQuality quality, {
    String? rememberedId,
    bool rememberVideoQuality = true,
  }) {
    num rank(PlaybackMediaSource source) {
      final height = source.height ?? 0;
      final width = source.width ?? 0;
      final resolution = width >= 3800 && width < 5000
          ? 2160
          : width >= 1900 && width < 2050
          ? 1080
          : height;
      final metric = switch (quality) {
        PreferredVideoQuality.none => 1,
        PreferredVideoQuality.prefer4k ||
        PreferredVideoQuality.prefer1080p => resolution,
        PreferredVideoQuality.preferHighBitrate ||
        PreferredVideoQuality.preferLowBitrate =>
          source.bitrate ?? source.videoBitrate,
        PreferredVideoQuality.preferHighFps ||
        PreferredVideoQuality.preferLowFps => source.videoFrameRate,
        PreferredVideoQuality.preferLargeFile ||
        PreferredVideoQuality.preferSmallFile => source.sizeBytes,
      };
      if (metric == null || !metric.isFinite || metric <= 0) {
        return double.infinity;
      }
      return switch (quality) {
        PreferredVideoQuality.prefer4k => (metric - 2160).abs(),
        PreferredVideoQuality.prefer1080p => (metric - 1080).abs(),
        PreferredVideoQuality.preferHighBitrate ||
        PreferredVideoQuality.preferLargeFile ||
        PreferredVideoQuality.preferHighFps => -metric,
        _ => metric,
      };
    }

    final list = sources.indexed
        .map(
          (pair) => (
            index: pair.$1,
            source: pair.$2,
            score: rememberVideoQuality && pair.$2.id == rememberedId
                ? double.negativeInfinity
                : rank(pair.$2),
          ),
        )
        .toList();
    list.sort((a, b) {
      final score = a.score.compareTo(b.score);
      return score == 0 ? a.index.compareTo(b.index) : score;
    });
    return list.map((entry) => entry.source).toList(growable: false);
  }
}
