import '../../core/storage/app_preferences.dart';

const musicSoundPresets = <String, MusicSoundPreferences>{
  '原声': MusicSoundPreferences(),
  '人声清晰': MusicSoundPreferences(
    equalizerEnabled: true,
    bandGains: [-2, -1, 2, 2, 0],
    deesser: true,
    preampDb: -2,
  ),
  '耳机聆听': MusicSoundPreferences(crossfeed: true),
  '低音增强': MusicSoundPreferences(
    equalizerEnabled: true,
    bassBoost: 300,
    preampDb: -4,
  ),
  '夜间模式': MusicSoundPreferences(compression: true, loudness: true),
};

String musicPresetName(MusicSoundPreferences sound) {
  for (final entry in musicSoundPresets.entries) {
    if (entry.value == sound) return entry.key;
  }
  return '自定义';
}
