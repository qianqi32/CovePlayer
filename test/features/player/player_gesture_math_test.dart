import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/player_gesture_math.dart';
import 'package:cove_player/core/storage/app_preferences_models.dart';

void main() {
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
