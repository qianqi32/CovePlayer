import 'dart:async';
import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/player/mpv_online_cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:cove_player/core/network/playback_preload_gate.dart';
import 'package:cove_player/features/player/playback_prewarm_controller.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/player/mpv_tls_relay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('网络切换后用新码率上限校验预热结果', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = AppPreferences();
    await prefs.setMobileMaxBitrateMbps(8);
    var wifi = true;
    final repo = MediaServerRepository(isWifiConnection: () async => wifi);
    addTearDown(repo.dispose);
    final settings = prefs.playbackPreferences();
    expect(await repo.networkBitrateMbps(settings), 120);
    wifi = false;
    expect(await repo.networkBitrateMbps(settings), 8);
  });
  test('MPV 更换会话参数后接管已落盘首段，账号和版本隔离', () async {
    final root = await Directory.systemTemp.createTemp('cove-head-');
    addTearDown(() => root.delete(recursive: true));
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
    const block = MpvOnlineCache.blockSize;
    var downloads = 0;
    var hits = 0;
    MpvTlsRelay relay(String scope, String session, String tag) => MpvTlsRelay(
      Uri.https('media.invalid', '/stream', {
        'PlaySessionId': session,
        'Tag': tag,
      }),
      {},
      cache: MpvOnlineCache(scope, 4 * block, onReuse: () => hits++),
      client: MockClient((request) async {
        final probe = request.headers['range'] == 'bytes=1-1';
        if (!probe) downloads++;
        return http.Response.bytes(
          Uint8List(probe ? 1 : block),
          206,
          headers: {
            'content-range': probe
                ? 'bytes 1-1/$block'
                : 'bytes 0-${block - 1}/$block',
            'etag': '"fixture"',
          },
        );
      }),
    );
    final warm = relay('one', 'a', 'v1');
    await warm.preloadHead(block);
    await warm.dispose();
    expect(downloads, 1);
    for (final (scope, tag) in [('one', 'v1'), ('two', 'v1'), ('one', 'v2')]) {
      final player = relay(scope, 'b', tag);
      await player.probeSize();
      await (await player.readBytes(0, 16)).drain<void>();
      await player.dispose();
      expect(hits, 1);
    }
    expect(downloads, 3);
  });
  final target = PlaybackTarget(
    itemId: 'movie',
    mediaSourceId: 'version',
    playSessionId: 'fixture',
    playMethod: 'DirectPlay',
    source: Uri.https('video.invalid', '/movie'),
    externalSubtitles: const [],
    resumePosition: Duration.zero,
  );
  const key = (user: 'alice', audio: 1, version: 'version');
  const other = (user: 'bob', audio: 1, version: 'version');
  const wait = Duration(milliseconds: 600);
  testWidgets('详情停留防抖、参数隔离、单次接管和过期', (tester) async {
    var now = DateTime.utc(2026);
    final c = PlaybackPrewarmController(now: () => now);
    var count = 0;
    void schedule(Record selection) => c.schedule(
      server: 'server',
      key: selection,
      negotiate: (_) async {
        count++;
        return target;
      },
    );
    schedule(key);
    await tester.pump(const Duration(milliseconds: 599));
    expect(count, 0);
    schedule(other);
    await tester.pump(wait);
    expect(count, 1);
    expect(c.take('server', key), isNull);
    schedule(key);
    await tester.pump(wait);
    expect(c.take('server', key), same(target));
    expect(c.take('server', key), isNull);
    schedule(key);
    await tester.pump(wait);
    now = now.add(const Duration(seconds: 45));
    expect(c.take('server', key), isNull);
  });
  testWidgets('取消后旧协商不回填，全局单飞且转码不预读', (tester) async {
    final a = PlaybackPrewarmController();
    final b = PlaybackPrewarmController();
    final request = Completer<PlaybackTarget>();
    var canceled = false;
    var runs = 0;
    a.schedule(
      server: 'one',
      key: key,
      negotiate: (abort) {
        abort.then((_) {
          canceled = true;
        });
        return request.future;
      },
    );
    b.schedule(
      server: 'two',
      key: key,
      negotiate: (_) async {
        runs++;
        return target;
      },
    );
    await tester.pump(wait);
    expect(runs, 0);
    a.cancel();
    request.complete(target);
    await tester.pump();
    expect(canceled, isTrue);
    expect(a.take('one', key), isNull);
    b.schedule(
      server: 'two',
      key: other,
      negotiate: (_) async => target.copyWith(playMethod: 'Transcode'),
      readHead: (_, _) async {
        runs++;
      },
    );
    await tester.pump(wait);
    expect(runs, 0);
    expect(b.take('two', other), isNull);
  });
  test('429 和 403 对同一服务器冷却 60 秒', () {
    final now = DateTime.utc(2026);
    for (final code in [429, 403]) {
      PlaybackPreloadGate.status('one', code, now);
      expect(PlaybackPreloadGate.cooling('two', now), isFalse);
      expect(
        PlaybackPreloadGate.cooling(
          'one',
          now.add(const Duration(seconds: 59)),
        ),
        isTrue,
      );
      expect(
        PlaybackPreloadGate.cooling(
          'one',
          now.add(const Duration(seconds: 60)),
        ),
        isFalse,
      );
    }
  });
  test('首段合并探测，四次请求恰好写入 4 MiB', () async {
    const block = 1024 * 1024;
    var calls = 0;
    var total = 0;
    final relay = MpvTlsRelay(
      target.source,
      {},
      client: MockClient((request) async {
        final start = calls++ * block;
        final end = start + block - 1;
        expect(request.headers['range'], 'bytes=$start-$end');
        return http.Response.bytes(
          Uint8List(block),
          206,
          headers: {'content-range': 'bytes $start-$end/${8 * block}'},
        );
      }),
    );
    addTearDown(relay.dispose);
    await relay.preloadHead(
      4 * block,
      write: (offset, data) async {
        expect(offset, total);
        total += data.length;
      },
    );
    expect(calls, 4);
    expect(total, 4 * block);
  });
  test('无视 Range 的整文件响应立即中止', () async {
    final relay = MpvTlsRelay(
      target.source,
      {},
      client: MockClient((_) async => http.Response('ignored', 200)),
    );
    addTearDown(relay.dispose);
    await expectLater(
      relay.preloadHead(4 * 1024 * 1024, write: (_, _) async => fail('禁止写盘')),
      throwsException,
    );
  });
}
