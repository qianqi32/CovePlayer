import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/player/mpv_log_rotation.dart';

void main() {
  test('rotate by modification time and budget, redact and clear', () async {
    final dir = await Directory.systemTemp.createTemp('cove-mpv-');
    addTearDown(() => dir.delete(recursive: true));
    final log = MpvLogRotation(dir);
    for (var i = 0; i < 12; i++) {
      final file = await File('${dir.path}/mpv-$i.log')
          .writeAsString('item $i');
      await file.setLastModified(DateTime.utc(2025, 1, i + 1));
    }
    await log.rotate();
    expect(await log.files(), hasLength(10));
    expect((await log.files()).last.path, endsWith('mpv-2.log'));
    final oversized = await File('${dir.path}/mpv-2.log')
        .open(mode: FileMode.append);
    await oversized.truncate(MpvLogRotation.maxBytes + 1);
    await oversized.close();
    await log.rotate();
    expect(await File('${dir.path}/mpv-2.log').exists(), isFalse);
    await log.append('https://secret.invalid/test Cookie: a=secret; b=secret');
    expect(await log.read(), isNot(contains('secret')));
    await log.clear();
    expect(await log.files(), isEmpty);
  });
}
