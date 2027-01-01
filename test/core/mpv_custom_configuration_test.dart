import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/domain/mpv_custom_configuration.dart';

void main() {
  test('MPV classifies app, unsafe and ordinary options', () {
    final result = MpvCustomConfiguration.parse(
      'include=x\nlog-file=y\nscripts-append=z\nhttp-header-fields=secret\nwid=1\nvolume=12\nscale=lanczos\ndither=fruit',
    );
    expect(result.options.map((o) => o.name), ['scale', 'dither']);
    expect(result.rejectedLines.where((s) => s.contains('安全')), hasLength(4));
    expect(
      result.rejectedLines.where((s) => s.contains('播放器管理')),
      hasLength(2),
    );
    expect(result.summary, isNot(contains('secret')));
  });
}
