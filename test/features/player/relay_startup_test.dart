import 'dart:io';

import 'package:cove_player/player/mpv_tls_relay.dart';
import 'package:cove_player/player/playback_startup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final changed in [false, true]) {
    test('缓存直链断流只补读剩余字节，校验版本变化 $changed', () async {
      final ranges = <String>[];
      final relay = MpvTlsRelay(
        Uri.https('origin.invalid', '/file'),
        {},
        client: MockClient((request) async {
          final range = request.headers['range']!.substring(6);
          if (request.url.host == 'origin.invalid') {
            ranges.add(range);
            return http.Response(
              '',
              302,
              headers: {'location': 'https://edge.invalid/media'},
            );
          }
          return http.Response(
            range == '1-3' ? 'bcd' : 'a',
            206,
            headers: {
              'content-range': 'bytes $range/10',
              'etag': changed && range == '1-3' ? '"new"' : '"first"',
            },
          );
        }),
      );
      addTearDown(relay.dispose);
      await relay.probeSize();
      final bytes = await relay.readBytes(0, 4);
      if (changed) {
        await expectLater(bytes.drain<void>(), throwsStateError);
      } else {
        expect(
          (await bytes.toList()).expand((chunk) => chunk),
          'abcd'.codeUnits,
        );
      }
      expect(ranges, ['1-1', '1-3']);
    });
  }
  test('远程 MKV 使用 ASS 时也跳过起播尾部定位', () {
    const root = 'android/app/src/main/kotlin/com/coveplayer/app';
    final source = File('$root/Media3Libass.kt').readAsStringSync();
    expect(source, contains('ass?.mkvExtractor(remote)'));
    expect(
      source,
      contains(
        'if (remote) MatroskaExtractor.FLAG_DISABLE_SEEK_FOR_CUES else 0',
      ),
    );
    expect(
      File('$root/compat/ZlibMatroskaExtractor.kt').readAsStringSync(),
      contains(
        'AssMatroskaExtractor(subtitleParserFactory, assHandler, flags)',
      ),
    );
  });
  for (final policy in ['max-age=90', 'no-store', 'no-cache']) {
    test('重定向 $policy 跨域隔离、提前过期与拒绝回源', () async {
      var now = DateTime.utc(2026);
      var origin = 0;
      var reject = false;
      final trace = PlaybackStartup();
      final relay = MpvTlsRelay(
        Uri.https('origin.invalid', '/stream'),
        {'Authorization': 'fixture'},
        startup: trace,
        now: () => now,
        client: MockClient((request) async {
          if (request.url.host == 'origin.invalid') {
            origin++;
            return http.Response(
              '',
              302,
              headers: {
                'location': 'https://edge.invalid/file',
                'cache-control': policy,
              },
            );
          }
          expect(request.headers.containsKey('Authorization'), isFalse);
          if (reject) {
            reject = false;
            return http.Response('', 403);
          }
          return http.Response(
            'a',
            206,
            headers: {
              'content-range': 'bytes 1-1/10',
              'cache-control': 'max-age=600',
            },
          );
        }),
      );
      addTearDown(relay.dispose);
      await relay.probeSize();
      await relay.probeSize();
      expect(origin, 1);
      await (await relay.readBytes(1, 2)).drain<void>();
      expect(origin, policy.startsWith('max') ? 1 : 2);
      if (!policy.startsWith('max')) return;
      expect(trace.redirectCache, isTrue);
      now = now.add(const Duration(seconds: 60));
      await (await relay.readBytes(1, 2)).drain<void>();
      expect(origin, 2);
      reject = true;
      await (await relay.readBytes(1, 2)).drain<void>();
      expect(origin, 3);
    });
  }
  test('Media3 预读与播放共用作用域和规范化键', () {
    const root = 'android/app/src/main/kotlin/com/coveplayer/app';
    final source = File('$root/StreamingPolicy.kt').readAsStringSync();
    for (final key in [
      'api_key',
      'token',
      'playsessionid',
      'x-emby-token',
      'x-emby-device-id',
    ]) {
      expect(source, contains('"$key"'));
    }
    expect(source, isNot(contains('"tag"')));
    expect(source, isNot(contains('"mediasourceid"')));
    expect(
      File('$root/Media3Playback.kt').readAsStringSync(),
      contains(r'$scope${stableStreamUrl(url)}'),
    );
  });
}
