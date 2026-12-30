import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/player/mpv_core_capabilities.dart';
import 'package:cove_player/player/mpv_network_policy.dart';
import 'package:cove_player/player/volume_gain.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('HTTP 断流重连不覆盖已有选项，本地文件和禁用时不设置', () {
    final network = Uri.parse('https://example.org/movie');
    const existing = 'foo=2,reconnect_delay_max=8,reconnect=0';
    final merged = MpvNetworkPolicy.reconnectOptions(
      network,
      existing,
      enabled: true,
    );
    expect(
      merged,
      'foo=2,reconnect_delay_max=8,reconnect=0,multiple_requests=1,reconnect_streamed=1',
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(network, merged!, enabled: true),
      isNull,
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(network, '', enabled: false),
      'multiple_requests=1',
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(
        Uri.file('/movie.mkv'),
        '',
        enabled: true,
      ),
      isNull,
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(
        Uri.parse('http://example.org/movie'),
        '',
        enabled: true,
      ),
      'multiple_requests=1,reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
    );
  });
  test('旧杜比视界开关迁移和三档重连偏好持久化', () async {
    for (final flag in [false, true]) {
      FlutterSecureStorage.setMockInitialValues({
        'mpv_dolby_vision_fix_enabled': flag.toString(),
      });
      final prefs = AppPreferences();
      await prefs.restore();
      expect(
        prefs.mpvDolbyVisionMode,
        flag ? MpvDolbyVisionMode.hardware : MpvDolbyVisionMode.off,
      );
      expect(prefs.mpvReconnectEnabled, isTrue);
      await prefs.setMpvDolbyVisionMode(MpvDolbyVisionMode.software);
      await prefs.setMpvReconnectEnabled(false);
      final restored = AppPreferences();
      await restored.restore();
      expect(
        restored.mpvDolbyVisionMode.decoder,
        DecoderPreference.preferSoftware,
      );
      expect(restored.mpvReconnectEnabled, isFalse);
      expect(
        MpvDolbyVisionMode.hardware.decoder,
        DecoderPreference.hardwareCopy,
      );
      prefs.dispose();
      restored.dispose();
    }
  });
  test('MPV 音量增强仅在能力探测通过后启用，限制为 0 至 12 dB', () {
    expect(
      VolumeGain.mpvCommand(const MpvCoreCapabilities.unknown(), 6),
      isNull,
    );
    const core = MpvCoreCapabilities(
      available: {MpvCoreCapability.volumeGain},
      probed: true,
    );
    for (final entry in {-1: 0, 0: 0, 6: 6, 12: 12, 20: 12}.entries) {
      expect(VolumeGain.mpvCommand(core, entry.key), [
        'set',
        'volume-gain',
        entry.value.toString(),
      ]);
    }
  });
}
