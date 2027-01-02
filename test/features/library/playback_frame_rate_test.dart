import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizeVideoFrameRate normalizes 1000x scaled values and rejects invalid ones', () {
    expect(normalizeVideoFrameRate(24.0), 24.0);
    expect(normalizeVideoFrameRate(23.976), 23.976);
    expect(normalizeVideoFrameRate(24000), 24.0);
    expect(normalizeVideoFrameRate(23976), 23.976);
    expect(normalizeVideoFrameRate(29970), 29.97);
    expect(normalizeVideoFrameRate(59940), 59.94);
    expect(normalizeVideoFrameRate(60000), 60.0);
    expect(normalizeVideoFrameRate(0), isNull);
    expect(normalizeVideoFrameRate(-24), isNull);
    expect(normalizeVideoFrameRate(double.nan), isNull);
    expect(normalizeVideoFrameRate(999999), isNull);
    expect(normalizeVideoFrameRate(500), isNull);
  });

  test('PlaybackMediaSource.fromJson normalizes 24000 frame rate', () {
    final source = PlaybackMediaSource.fromJson({
      'Id': 's1',
      'Name': '4K',
      'Container': 'mkv',
      'MediaStreams': [
        {
          'Type': 'Video',
          'Index': 0,
          'Codec': 'hevc',
          'Width': 3840,
          'Height': 2160,
          'AverageFrameRate': 24000,
        },
      ],
    }, index: 0);
    expect(source.videoFrameRate, 24.0);
    expect(source.versionLabel().detail, contains('24 FPS'));
    expect(source.versionLabel().detail, isNot(contains('24000')));
  });
}
