import '../../core/storage/app_preferences_models.dart';

abstract final class PlayerGestureMath {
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
