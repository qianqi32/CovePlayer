import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/player/mpv_buffer_policy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('起播偏好支持冷启动与备份恢复，拒绝非法策略', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final p = AppPreferences();
    expect(p.startupSpeedProfile, StartupSpeedProfile.smart);
    expect(p.detailPrewarmEnabled, isTrue);
    expect(p.detailHeadPrefetchEnabled, isFalse);
    expect(p.nextPreloadWifiOnly, isTrue);
    await p.setStartupSpeedProfile(StartupSpeedProfile.fast);
    await p.setDetailPrewarmEnabled(false);
    await p.setDetailHeadPrefetchEnabled(true);
    await p.setNextPreloadWifiOnly(false);
    final backup = p.toBackupJson();
    final restored = AppPreferences();
    await restored.restoreBackupJson(backup);
    final startup = AppPreferences();
    await startup.restore();
    for (final value in [restored, startup]) {
      expect(value.startupSpeedProfile, StartupSpeedProfile.fast);
      expect(value.detailPrewarmEnabled, isFalse);
      expect(value.detailHeadPrefetchEnabled, isTrue);
      expect(value.nextPreloadWifiOnly, isFalse);
    }
    await expectLater(
      p.restoreBackupJson({...backup, 'startupSpeedProfile': 'unknown'}),
      throwsA(isA<FormatException>()),
    );
    expect(p.startupSpeedProfile, StartupSpeedProfile.fast);
  });
  test('仅常规 SDR 流允许缩短探测，稳定模式始终使用完整探测', () {
    for (final profile in StartupSpeedProfile.values) {
      final stable = profile == StartupSpeedProfile.stable;
      for (final simple in [true, false]) {
        final result = MpvBufferPolicy.startupOptions(
          profile,
          simpleStream: simple,
        );
        expect(result['cache-pause-initial'], stable ? 'yes' : 'no');
        final fast = profile == StartupSpeedProfile.fast;
        expect(
          result['demuxer-lavf-probesize'],
          stable || !simple ? null : (fast ? '1500000' : '3000000'),
        );
        expect(
          result['demuxer-lavf-analyzeduration'],
          stable || !simple ? null : (fast ? '1.5' : '3'),
        );
        expect(
          result.containsKey('demuxer-lavf-analyzeduration'),
          !stable && simple,
        );
      }
    }
  });
  test('Media3 三档阈值和内存上限保留手动优先', () {
    const base = 'android/app/src/main/kotlin/com/coveplayer/app';
    final policy = File('$base/StreamingPolicy.kt').readAsStringSync();
    for (final pair in [
      '500 to 1500',
      '800 to 2000',
      '1200 to 3000',
      '2000 to 4000',
      '2500 to 5000',
    ]) {
      expect(policy, contains(pair));
    }
    expect(policy, contains('memory.availMem'));
    expect(
      File('$base/Media3Playback.kt').readAsStringSync(),
      contains(
        'if (requestedStartupMs == 0) bufferForPlaybackMs else requestedStartupMs',
      ),
    );
  });
}
