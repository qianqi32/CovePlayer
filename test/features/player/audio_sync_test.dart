import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/audio_route_delay_store.dart';
import 'package:cove_player/features/player/beat_calibration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('音频设备记忆独立，校验恢复及旧记录', () {
    final store = AudioRouteDelayStore()..route = 'bluetooth:A';
    final prefs = store.updated(const PlayerUiPreferences(), 150);
    final restored = PlayerUiPreferences.fromJson(prefs.toJson())!;
    expect(store.read(restored, 0), 150);
    store.route = 'speaker';
    expect(store.read(restored, 150), 0);
    final updated = store.updated(restored, -80);
    store.route = 'bluetooth:A';
    expect(store.read(updated, 0), 150);
    expect(
      PlayerUiPreferences.fromJson({
        ...prefs.toJson(),
        'audioRouteDelays': {'speaker': 4000},
      }),
      isNull,
    );
  });
  test('两种点击顺序与音频字幕补偿方向', () {
    expect(calibratedDelay(100, 500, 620, subtitle: false), 220);
    expect(calibratedDelay(100, 620, 500, subtitle: false), -20);
    expect(calibratedDelay(100, 500, 620, subtitle: true), -20);
    expect(calibratedDelay(1900, 500, 620, subtitle: false), 2000);
  });
}
