import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/video_quality_selector.dart';

void main() {
  test('左右操作和控制按钮独立保存', () {
    const defaults = PlayerUiPreferences();
    expect(defaults.showSeekForwardButton, false);
    expect(defaults.showScreenshotButton, true);
    final changed = defaults.copyWith(
      showScreenshotButton: false,
      showSeekBackwardButton: true,
      showLockButton: false,
      leftDoubleTapAction: DoubleTapAction.toggle,
      rightDoubleTapAction: DoubleTapAction.off,
      leftLongPressAction: LongPressAction.off,
      rightLongPressAction: LongPressAction.slow,
      longPressFastSpeed: 3,
      longPressSlowSpeed: .25,
      seekForwardSeconds: 60,
    );
    expect(PlayerUiPreferences.fromJson(changed.toJson()), changed);
  });
  test('旧长按与双向按钮迁移', () {
    final old = PlayerUiPreferences.fromJson({
      'toolbarVersion': 4,
      'showSeekButtons': true,
      'rewindSeconds': 10,
      'forwardSeconds': 15,
      'leftLongPressSlowEnabled': true,
      'longPressSpeed': 2.5,
      'autoEngine': false,
    })!;
    expect(old.leftLongPressAction, LongPressAction.slow);
    expect(old.longPressFastSpeed, 2.5);
    expect(old.showSeekBackwardButton, true);
    expect(old.playbackFallbackEngine, PlaybackFallbackEngine.off);
  });
  test('同一集最多一次自动切换', () {
    final budget = EpisodeFallbackBudget();
    expect(budget.take('a'), true);
    expect(budget.take('a'), false);
    expect(budget.take('b'), true);
    expect(budget.take('a'), false);
  });
}
