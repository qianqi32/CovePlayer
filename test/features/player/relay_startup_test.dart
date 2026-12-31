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
  test('普通和 ASS 提取器均保留远程 MKV 尾部 Cues 定位', () {
    const root = 'android/app/src/main/kotlin/com/coveplayer/app';
    final policy = File('$root/StreamingPolicy.kt').readAsStringSync();
    final ass = File('$root/Media3Libass.kt').readAsStringSync();
    final zlib = File('$root/compat/ZlibMatroskaExtractor.kt')
        .readAsStringSync();
    for (final source in [policy, ass, zlib]) {
      expect(source, isNot(contains('FLAG_DISABLE_SEEK_FOR_CUES')));
    }
    expect(policy, contains('setMatroskaExtractorFlags(0)'));
    expect(ass, contains('ass?.mkvExtractor()'));
    expect(
      ass,
      contains(
        'ZlibMatroskaExtractor(subtitleParserFactory, handler, flags = 0)',
      ),
    );
    expect(
      zlib,
      contains(
        'AssMatroskaExtractor(subtitleParserFactory, assHandler, flags)',
      ),
    );
  });
  for (final (gateway, cdn, lifetime, status) in [
    ('max-age=90', 'max-age=600', 60, 403),
    ('max-age=90', 'max-age=600', 60, 410),
    ('no-store, max-age=0', 'max-age=600', 60, 401),
    ('no-cache, max-age=600', 'max-age=600', 60, 403),
    ('max-age=600', 'no-cache, max-age=0', 60, 404),
    ('max-age=600', 'no-store, max-age=600', 60, 410),
    ('max-age=50', 'no-store', 20, 403),
  ]) {
    test('网关 $gateway，CDN $cdn 短时复用、提前刷新与 $status 回源', () async {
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
                'cache-control': gateway,
              },
            );
          }
          expect(request.headers.containsKey('Authorization'), isFalse);
          if (reject) {
            reject = false;
            return http.Response('', status);
          }
          return http.Response(
            'a',
            206,
            headers: {'content-range': 'bytes 1-1/10', 'cache-control': cdn},
          );
        }),
      );
      addTearDown(relay.dispose);
      await relay.probeSize();
      await relay.probeSize();
      expect(origin, 1);
      await (await relay.readBytes(1, 2)).drain<void>();
      if (gateway.contains('no-') || cdn.contains('no-')) {
        expect(origin, 2);
        await (await relay.readBytes(1, 2)).drain<void>();
        expect(origin, 3);
        return;
      }
      expect(origin, 1);
      expect(trace.redirectCache, isTrue);
      now = now.add(Duration(seconds: lifetime - 1));
      await (await relay.readBytes(1, 2)).drain<void>();
      expect(origin, 1);
      now = now.add(const Duration(seconds: 1));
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
