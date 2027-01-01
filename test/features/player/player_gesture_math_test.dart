import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart' show Axis;
import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/player_gesture_math.dart';
import 'package:cove_player/core/storage/app_preferences_models.dart';

void main() {
  test('四分区边界、关闭两侧后跨区暂停、关闭单侧时不接收双击', () {
    const ui = PlayerUiPreferences(leftDoubleTapAction: DoubleTapAction.off);
    expect(
      [
        24,
        25,
        50,
        75,
        76,
      ].map((x) => PlayerGestureMath.sideOf(x.toDouble(), 100)),
      [-1, 0, 0, 0, 1],
    );
    for (final side in [-1, 0, 1]) {
      expect(
        PlayerGestureMath.action(side, ui, sides: false, center: true),
        DoubleTapAction.toggle,
      );
      expect(
        PlayerGestureMath.action(side, ui, sides: false, center: false),
        DoubleTapAction.off,
      );
    }
    expect(
      PlayerGestureMath.action(-1, ui, sides: true, center: true),
      DoubleTapAction.off,
    );
    expect(
      PlayerGestureMath.action(1, ui, sides: true, center: true),
      DoubleTapAction.seek,
    );
    expect(
      PlayerGestureMath.action(0, ui, sides: true, center: true),
      DoubleTapAction.toggle,
    );
    const first = Offset(98, 150), next = Offset(102, 150);
    expect(PlayerGestureMath.matches(first, next, 400, sides: false), isTrue);
    expect(PlayerGestureMath.matches(first, next, 400, sides: true), isFalse);
    expect(
      PlayerGestureMath.matches(
        first,
        const Offset(302, 150),
        400,
        sides: false,
      ),
      isFalse,
    );
    expect(PlayerGestureMath.tapWait.inMilliseconds, 220);
  });

  test('Windows 仅鼠标双击切换全屏', () {
    expect(PlayerGestureMath.fullscreen(true, PointerDeviceKind.mouse), isTrue);
    expect(
      PlayerGestureMath.fullscreen(true, PointerDeviceKind.touch),
      isFalse,
    );
    expect(
      PlayerGestureMath.fullscreen(false, PointerDeviceKind.mouse),
      isFalse,
    );
  });

  test('严格锁轴与竖滑三区', () {
    expect(
      [
        0,
        99,
        100,
        150,
        200,
        201,
        300,
      ].map((x) => PlayerGestureMath.verticalZone(x.toDouble(), 300)),
      [-1, -1, 0, 0, 0, 1, 1],
    );
    for (final delta in [
      const Offset(7, 0),
      const Offset(100, -100),
      const Offset(25, 10),
      const Offset(-10, 25),
    ]) {
      expect(PlayerGestureMath.axis(delta), isNull);
    }
    expect(PlayerGestureMath.axis(const Offset(-26, 10)), Axis.horizontal);
    expect(PlayerGestureMath.axis(const Offset(10, -26)), Axis.vertical);
  });

  test('双指双击只触发一次，捏合、拖动和超时不触发', () {
    final tracker = TwoFingerTaps();
    bool tap(int ms, {bool pinch = false, bool drag = false}) {
      for (final id in [1, 2]) {
        tracker.down(
          PointerDownEvent(
            pointer: id,
            position: Offset(100.0 * id, 150),
            timeStamp: Duration(milliseconds: ms),
          ),
        );
      }
      if (pinch) tracker.cancelTap();
      if (drag) {
        tracker.move(
          const PointerMoveEvent(pointer: 1, position: Offset(145, 150)),
        );
      }
      expect(
        tracker.up(
          PointerUpEvent(
            pointer: 1,
            position: const Offset(100, 150),
            timeStamp: Duration(milliseconds: ms + 50),
          ),
        ),
        isFalse,
      );
      return tracker.up(
        PointerUpEvent(
          pointer: 2,
          position: const Offset(200, 150),
          timeStamp: Duration(milliseconds: ms + 60),
        ),
      );
    }

    expect(tap(0), isFalse);
    expect(tap(120), isTrue);
    expect(tap(250), isFalse);
    expect(tap(400, pinch: true), isFalse);
    expect(tap(550), isFalse);
    expect(tap(660, drag: true), isFalse);
    expect(tap(810), isFalse);
    expect(tap(1300), isFalse);
  });

  test('缩放复位、自动倍速封顶和双指弹幕偏好保存', () {
    expect(
      PlayerGestureMath.showZoomReset(1, controls: true, recent: true),
      isFalse,
    );
    expect(
      PlayerGestureMath.showZoomReset(.8, controls: true, recent: false),
      isTrue,
    );
    expect(
      PlayerGestureMath.showZoomReset(1.3, controls: false, recent: true),
      isTrue,
    );
    expect(
      PlayerGestureMath.showZoomReset(1.3, controls: false, recent: false),
      isFalse,
    );
    const ui = PlayerUiPreferences();
    expect(ui.twoFingerDanmaku, isTrue);
    expect(PlayerGestureMath.boost(ui, 1.5), 2);
    final auto = ui.copyWith(longPressAutoSpeed: true, twoFingerDanmaku: false);
    expect(PlayerGestureMath.boost(auto, 1.5), 3);
    expect(PlayerGestureMath.boost(auto, 2.5), 4);
    expect(PlayerUiPreferences.fromJson(auto.toJson()), auto);
  });
  test('倍率与迟滞', () {
    expect(
      PlayerGestureSensitivity.values.map(
        (s) => PlayerGestureMath.scaled(10, s),
      ),
      [7, 10, 14],
    );
    for (final n in [35, 36, 55, 56]) {
      expect(
        PlayerGestureMath.cancelSeek(n.toDouble(), cancelling: false),
        n >= 56,
      );
      expect(
        PlayerGestureMath.cancelSeek(n.toDouble(), cancelling: true),
        n >= 36,
      );
    }
  });
  test('旧配置与新偏好往返', () {
    final original = const PlayerUiPreferences().copyWith(
      seekGestureSensitivity: PlayerGestureSensitivity.high,
      externalSearchServerIds: ['b', 'a'],
      maxParallelDownloads: 1,
      detailHeroImageStyle: DetailHeroImageStyle.poster,
      serverPrivacyMode: true,
    );
    expect(PlayerUiPreferences.fromJson(original.toJson()), original);
    expect(
      PlayerUiPreferences.fromJson(
        original.toJson()..remove('seekGestureSensitivity'),
      )!.seekGestureSensitivity,
      PlayerGestureSensitivity.medium,
    );
  });
}
