import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart' show Axis;

import '../../core/storage/app_preferences_models.dart';

abstract final class PlayerGestureMath {
  static const tapWait = Duration(milliseconds: 220);

  static int sideOf(double x, double width) => x < width * .25
      ? -1
      : x > width * .75
      ? 1
      : 0;

  static DoubleTapAction action(
    int side,
    PlayerUiPreferences ui, {
    required bool sides,
    required bool center,
  }) {
    if (!sides || side == 0) {
      return center ? DoubleTapAction.toggle : DoubleTapAction.off;
    }
    return side < 0 ? ui.leftDoubleTapAction : ui.rightDoubleTapAction;
  }

  static bool fullscreen(bool windows, PointerDeviceKind kind) =>
      windows && kind == PointerDeviceKind.mouse;

  static bool matches(
    Offset first,
    Offset next,
    double width, {
    required bool sides,
  }) =>
      (first - next).distance <= kDoubleTapSlop &&
      (!sides || sideOf(first.dx, width) == sideOf(next.dx, width));

  static Axis? axis(Offset delta) {
    final x = delta.dx.abs(), y = delta.dy.abs();
    if (x >= 8 && x > 2.5 * y) return Axis.horizontal;
    if (y >= 8 && y > 2.5 * x) return Axis.vertical;
    return null;
  }

  static int verticalZone(double x, double width) => x < width / 3
      ? -1
      : x > width * 2 / 3
      ? 1
      : 0;

  static double boost(PlayerUiPreferences ui, double speed) =>
      ui.longPressAutoSpeed
      ? (speed * 2).clamp(.25, 4.0).toDouble()
      : ui.longPressFastSpeed;

  static bool showZoomReset(
    double zoom, {
    required bool controls,
    required bool recent,
  }) => zoom != 1 && (controls || recent);

  static double scaled(double delta, PlayerGestureSensitivity sensitivity) =>
      delta *
      switch (sensitivity) {
        PlayerGestureSensitivity.low => .7,
        PlayerGestureSensitivity.medium => 1.0,
        PlayerGestureSensitivity.high => 1.4,
      };
  static bool cancelSeek(double rise, {required bool cancelling}) =>
      cancelling ? rise >= 36 : rise >= 56;
}

class TwoFingerTaps {
  final _down = <int, Offset>{};
  Duration? _started, _lastUp;
  Offset? _center, _previous;
  bool _invalid = false;

  void reset() {
    _down.clear();
    _center = _previous = null;
    _started = _lastUp = null;
    _invalid = false;
  }

  void cancelTap() {
    _invalid = true;
    _lastUp = null;
  }

  void down(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (_down.isEmpty) {
      _started = event.timeStamp;
      _invalid = false;
      _center = null;
    }
    _down[event.pointer] = event.localPosition;
    if (_down.length > 2 || _center != null) cancelTap();
    if (_down.length == 2) {
      _center = (_down.values.first + _down.values.last) / 2;
    }
  }

  void move(PointerEvent event) {
    final origin = _down[event.pointer];
    if (origin != null &&
        (event.localPosition - origin).distance > kTouchSlop) {
      cancelTap();
    }
  }

  bool up(PointerUpEvent event) {
    move(event);
    if (_down.remove(event.pointer) == null || _down.isNotEmpty) return false;
    final center = _center;
    if (_invalid ||
        center == null ||
        event.timeStamp - _started! > PlayerGestureMath.tapWait) {
      _lastUp = null;
      return false;
    }
    if (_lastUp != null &&
        _started! - _lastUp! <= kDoubleTapTimeout &&
        (center - _previous!).distance <= kDoubleTapSlop) {
      reset();
      return true;
    }
    _lastUp = event.timeStamp;
    _previous = center;
    return false;
  }
}
