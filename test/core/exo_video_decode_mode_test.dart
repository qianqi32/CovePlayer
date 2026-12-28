import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Media3 三档解码沿用原视频偏好，独立于音频和 MPV', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = AppPreferences();
    expect(prefs.exoVideoDecodeMode, ExoVideoDecodeMode.automatic);
    for (final mode in ExoVideoDecodeMode.values) {
      await prefs.setExoVideoDecodeMode(mode);
      final restored = AppPreferences();
      await restored.restore();
      expect(restored.exoVideoDecodeMode, mode);
      expect(restored.exoAudioDecoderPreference, DecoderPreference.automatic);
      expect(restored.mpvDecoderPreference, DecoderPreference.automatic);
      restored.dispose();
    }
    prefs.dispose();
  });
}
