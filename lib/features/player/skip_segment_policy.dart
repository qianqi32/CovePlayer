import '../../core/storage/app_preferences.dart';
import 'playback_target.dart';

extension SkipSegmentPolicy on MediaSegment {
  bool hasPostCredits(Duration totalDuration) =>
      type == 'Outro' &&
      isValid &&
      totalDuration > Duration.zero &&
      totalDuration - end >= const Duration(seconds: 20);
  SegmentSkipPolicy effectivePolicy(
    SegmentSkipPolicy policy,
    Duration duration,
  ) => policy == SegmentSkipPolicy.automatic && hasPostCredits(duration)
      ? SegmentSkipPolicy.showButton
      : policy;
  String prompt(Duration duration) =>
      hasPostCredits(duration) ? '跳过片尾 · 含彩蛋' : label;
  int get skipTargetMilliseconds => (end.inMicroseconds + 999) ~/ 1000;
}
