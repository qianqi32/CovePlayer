import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/skip_segment_policy.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/playback_target.dart';

void main() {
  test('彩蛋边界、手动确认及跳转位置', () {
    const segment = MediaSegment(
      type: 'Outro',
      start: Duration(seconds: 10),
      end: Duration(seconds: 40),
    );
    const total = Duration(minutes: 1);
    expect(
      segment.hasPostCredits(total - const Duration(milliseconds: 1)),
      isFalse,
    );
    expect(segment.hasPostCredits(total), isTrue);
    expect(
      segment.effectivePolicy(SegmentSkipPolicy.automatic, total),
      SegmentSkipPolicy.showButton,
    );
    expect(
      segment.effectivePolicy(SegmentSkipPolicy.off, total),
      SegmentSkipPolicy.off,
    );
    expect(segment.skipTargetMilliseconds, 40000);
    expect(
      const MediaSegment(
        type: 'Outro',
        start: Duration.zero,
        end: Duration.zero,
      ).hasPostCredits(total),
      isFalse,
    );
  });
}
