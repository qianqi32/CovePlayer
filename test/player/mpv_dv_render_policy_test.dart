import 'package:cove_player/player/mpv_dv_render_policy.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final p in [5, 7, 8]) {
    test('P$p hardware, fallback and cache', () {
      final cache = MpvDvCache()..restore('a', null);
      DvPlan plan(Set<String> profiles, {bool vk = true}) => resolveMpvDvPlan(
        dvProfile: p,
        mode: MpvDolbyVisionMode.hardware,
        profiles: profiles,
        history: cache.state(p),
        vulkan: vk,
      );
      expect(plan({}).hwdec, 'no');
      final supported = {'dv$p'};
      expect(plan(supported).hwdec, 'mediacodec-copy');
      expect(plan(supported, vk: false).gpuApi, 'opengl');
      if (p == 7) expect(plan({'dv8'}).hwdec, 'mediacodec-copy');
      cache.record(p, true);
      expect(cache.state(p), DvHardwareState.verified);
      cache.record(p, false);
      cache.record(p, false);
      expect(plan(supported).hwdec, 'no');
      cache.restore('b', cache.encode());
      expect(cache.state(p), DvHardwareState.unknown);
    });
  }
  test('SDR restores defaults', () {
    final s = resolveMpvDvPlan(
      dvProfile: null,
      mode: MpvDolbyVisionMode.hardware,
      profiles: {},
      history: DvHardwareState.verified,
      defaultHwdec: 'auto-copy',
    );
    expect(
      [s.vo, s.gpuApi, s.hdrComputePeak, s.hwdec],
      ['gpu', 'auto', 'auto', 'auto-copy'],
    );
  });
}
