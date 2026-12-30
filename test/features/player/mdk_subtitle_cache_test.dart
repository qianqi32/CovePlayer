import 'dart:async';
import 'dart:io';

import 'package:cove_player/player/mdk_subtitle_cache.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('同一会话并发字幕复用目录与同址请求，异址文件独立，释放时清理', () async {
    final root = await Directory.systemTemp.createTemp('mdk_cache_test_');
    addTearDown(() => root.delete(recursive: true));
    final ready = Completer<void>();
    var requests = 0;
    final cache = MdkSubtitleCache(
      temporaryDirectory: () async => root,
      client: MockClient((request) async {
        if (++requests == 2) ready.complete();
        await ready.future;
        return http.Response(request.url.path, 200);
      }),
    );
    PlayerSubtitle srt(String name) => PlayerSubtitle(
      url: Uri.https('media.invalid', name),
      label: name,
      codec: 'srt',
    );
    final paths = await Future.wait([
      for (final name in ['a', 'b', 'a']) cache.pathFor(srt(name)),
    ]);
    expect(requests, 2);
    expect(paths.first, paths.last);
    expect(paths[0], isNot(paths[1]));
    expect(File(paths[0]).readAsStringSync(), '/a');
    expect(File(paths[1]).readAsStringSync(), '/b');
    expect(root.listSync(), hasLength(1));
    await cache.dispose();
    expect(root.listSync(), isEmpty);
  });
}
