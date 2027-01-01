import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/music_sound_presets.dart';
import 'package:cove_player/player/mpv_music_filters.dart';

void main() {
  test('旧播放设置默认关闭 Smooth，开启后可完整还原', () {
    final old = const PlayerUiPreferences().toJson()
      ..remove('mpvSmoothMotionEnabled');
    final restored = PlayerUiPreferences.fromJson(old)!;
    expect(restored.mpvSmoothMotionEnabled, isFalse);
    final next = restored.copyWith(mpvSmoothMotionEnabled: true);
    expect(PlayerUiPreferences.fromJson(next.toJson()), next);
  });
  test('场景匹配、旧快照和 MPV 滤镜顺序', () {
    for (final preset in musicSoundPresets.entries) {
      final restored = MusicSoundPreferences.fromJson(preset.value.toJson())!;
      expect(musicPresetName(restored), preset.key);
    }
    final old = const MusicSoundPreferences().toJson()
      ..removeWhere(
        (k, _) =>
            ['compression', 'loudness', 'deesser', 'crossfeed'].contains(k),
      );
    expect(musicSoundFilters(MusicSoundPreferences.fromJson(old)!), isEmpty);
    final mixed = musicSoundPresets['夜间模式']!.copyWith(
      crossfeed: true,
      deesser: true,
    );
    expect(musicPresetName(mixed), '自定义');
    expect(musicSoundFilters(mixed).map((f) => f.split('=').first), [
      'deesser',
      'crossfeed',
      'acompressor',
      'loudnorm',
    ]);
  });
}
