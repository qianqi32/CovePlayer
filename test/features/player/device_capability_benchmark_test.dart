import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/device_capability_benchmark.dart';
import 'package:cove_player/core/storage/app_preferences.dart';

void main() {
  const good = DeviceCapabilityReport({
    'environment': 'a',
    'dv': ['dv8'],
    'blocked': [],
    'model': true,
    'ok': true,
    'p95': 10000,
  });
  test('有可用模型及耗时记录时建议 Exo', () {
    expect(good.profile(7), '建议转 P8.1');
    expect(recommendPlaybackConfig(good).rife, isTrue);
    expect(good.stale('a'), isFalse);
    expect(good.stale('b'), isTrue);
  });
  test('硬解失败、缺少模型或低内存时降级', () {
    final limited = DeviceCapabilityReport({
      ...good.data,
      'blocked': [8],
      'model': false,
      'reduced': true,
    });
    expect(limited.motion, '未导入模型');
    expect(recommendPlaybackConfig(limited).dv, MpvDolbyVisionMode.software);
    expect(recommendPlaybackConfig(limited).anime, Anime4kMode.off);
    expect(
      recommendPlaybackConfig(
        DeviceCapabilityReport({...good.data, 'model': false}),
      ).rife,
      isFalse,
    );
  });
}
