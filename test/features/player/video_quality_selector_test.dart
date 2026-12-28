import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/player/video_quality_selector.dart';

void main() {
  const low = PlaybackMediaSource(
    id: 'low',
    label: 'a',
    height: 1080,
    bitrate: 100,
    videoFrameRate: 24,
    sizeBytes: 100,
  );
  const high = PlaybackMediaSource(
    id: 'high',
    label: 'b',
    height: 2160,
    bitrate: 200,
    videoFrameRate: 60,
    sizeBytes: 500,
  );
  const missing = PlaybackMediaSource(id: 'unknown', label: 'c');
  for (final q in PreferredVideoQuality.values) {
    test(q.name, () {
      final selected = VideoQualitySelector.order([missing, low, high], q);
      expect(
        selected.first,
        [missing, high, low, high, high, high, low, low, low][q.index],
      );
      expect(
        VideoQualitySelector.order([low, high], q, rememberedId: 'low').first,
        low,
      );
      expect(
        VideoQualitySelector.order(
          [low, high],
          q,
          rememberedId: 'high',
          rememberVideoQuality: false,
        ),
        VideoQualitySelector.order([low, high], q),
      );
    });
  }
  test('无数据保持原顺序', () {
    const second = PlaybackMediaSource(id: 'a', label: 'd');
    expect(
      VideoQualitySelector.order([
        missing,
        second,
      ], PreferredVideoQuality.preferLowFps),
      [missing, second],
    );
  });
}
