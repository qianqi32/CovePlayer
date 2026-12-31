import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/subtitle_style_presets.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('五套样式应用、匹配和自定义', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = AppPreferences();
    expect(SubtitleStylePreset.values.length, 5);
    for (final preset in SubtitleStylePreset.values) {
      await preset.apply(prefs);
      expect(SubtitleStylePreset.match(prefs), preset);
    }
    for (final change in <Future<void> Function()>[
      () => prefs.setSubtitleColor(0xffeeeeee),
      () => prefs.setSubtitleOpacity(.6),
      () => prefs.setSubtitleOutlineSize(2),
      () => prefs.setSubtitleShadowOffset(2),
      () => prefs.setSubtitleBackgroundColor(0xff010101),
      () => prefs.setSubtitleBackgroundOpacity(.4),
      () => prefs.setSubtitleScale(1.2),
    ]) {
      await prefs.resetSubtitleStyle();
      expect(SubtitleStylePreset.match(prefs), SubtitleStylePreset.classic);
      await change();
      expect(SubtitleStylePreset.match(prefs), isNull);
    }
  });
}
