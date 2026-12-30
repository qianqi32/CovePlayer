import 'package:cove_player/player/player_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('起播诊断跨来源副本保持单次计时，缺失响应不伪造耗时', () async {
    final trace = PlaybackStartup()..beginEngine();
    final source = PlayerSource(
      url: Uri.parse('https://video.invalid/private'),
      startup: trace,
    );
    expect(source.copyWith().startup, same(trace));
    await trace.negotiate(() async => true);
    trace.opening();
    final fields = trace.finish();
    expect(
      fields.keys,
      unorderedEquals([
        't_negotiate',
        't_engine_init',
        't_http_response',
        't_first_frame',
        't_total',
        'detail_prewarm',
        'redirect_cache',
        'head_cache',
      ]),
    );
    expect(fields['t_http_response'], 'n/a');
    expect(
      fields['t_total'],
      greaterThanOrEqualTo(fields['t_engine_init'] as int),
    );
    expect(fields.toString(), isNot(contains('private')));
  });
}
