import 'dart:convert';

import 'package:cove_player/core/config/cove_app_config.dart';
import 'package:cove_player/core/storage/cove_secure_storage.dart';
import 'package:cove_player/core/storage/pending_playback.dart';
import 'package:cove_player/core/wetrakr/wetrakr_service.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/wetrakr_playback_reporter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Pending extends PendingPlayback {
  _Pending() : super('test');
  final rows = <String, dynamic>{};
  @override
  Future<void> load() async {}
  @override
  Future<void> clear() async {
    rows.clear();
  }

  @override
  int get length => rows.length;
  @override
  Iterable<MapEntry<String, dynamic>> get entries => rows.entries.toList();
  @override
  Future<void> update(String key, Map<String, dynamic>? row) async {
    if (row == null) {
      rows.remove(key);
    } else {
      rows[key] = row;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WeTrakrService service;
  late List<http.Request> calls;
  late http.Response Function(http.Request) respond;
  const token = {'access_token': 'access', 'refresh_token': 'refresh'};
  const movie = MediaItem(
    id: 'm',
    name: '电影',
    isFolder: false,
    type: 'Movie',
    year: 2025,
    providerIds: {'Tmdb': '7'},
  );
  const episode = MediaItem(
    id: 'e',
    name: '第五集',
    isFolder: false,
    type: 'Episode',
    seriesName: '剧集',
    parentIndexNumber: 2,
    indexNumber: 5,
  );
  http.Response json(Map value, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(value)),
    status,
    headers: {'retry-after': '0'},
  );
  Map body(http.Request request) => jsonDecode(utf8.decode(request.bodyBytes));
  var private = false;
  setUp(() {
    private = false;
    FlutterSecureStorage.setMockInitialValues({});
    calls = [];
    respond = (_) => json(token);
    service = WeTrakrService(
      const CoveAppConfig(wetrakrClientId: 'example'),
      isPrivate: () => private,
      pending: _Pending(),
      client: MockClient((r) async {
        calls.add(r);
        expect(r.headers['wetrakr-api-key'], 'example');
        expect(r.headers['wetrakr-api-version'], '1');
        expect(r.body, isNot(contains('client_secret')));
        return respond(r);
      }),
    );
  });
  tearDown(() => service.dispose());
  Future<void> login() async {
    final flow = WeTrakrPkce();
    await service.exchange(
      flow,
      'coveplayer://oauth/wetrakr?state=' + flow.state + '&code=abc',
    );
  }

  test('隐私模式仅阻断上报', () async {
    await service.setSync(true);
    await login();
    private = true;
    expect(service.syncEnabled, isTrue);
    expect(service.playbackSyncEnabled, isFalse);
  });
  test('按剧集和季合并已看与撤销', () async {
    await login();
    final record = weTrakrMedia(episode)!;
    for (final watched in [true, false]) {
      await service.history(
        [
          record,
          {
            ...record,
            'episode': {'season': 2, 'number': 6},
          },
          {
            ...record,
            'episode': {'season': 3, 'number': 1},
          },
        ],
        watched,
        incognito: false,
      );
      final show = body(calls.last)['shows'].single;
      expect(show.containsKey('episode'), isFalse);
      final seasons = show['seasons'];
      expect(seasons.length, 2);
      expect(seasons[0]['number'], 2);
      final episodes = seasons[0]['episodes'];
      expect(episodes.length, 2);
      expect(episodes.first['number'], 5);
      if (watched) {
        expect(episodes.last['status'], 'watched');
        expect(episodes.last['allow_rewatch'], false);
        expect(episodes.last['tracked_at'], endsWith('Z'));
      } else {
        expect(episodes.last, {'number': 6});
      }
    }
  });
  test('设备码 pending 后授权成功', () async {
    respond = (r) => switch (calls.length) {
      1 => json({
        'device_code': 'device',
        'user_code': 'CODE',
        'expires_in': 600,
        'interval': 2,
      }),
      2 => json({'error': 'authorization_pending'}, 400),
      _ => json(token),
    };
    final code = await service.deviceCode();
    expect(code.userCode, 'CODE');
    expect(await service.poll(code), isFalse);
    expect(await service.poll(code), isTrue);
    expect(service.connected, isTrue);
    expect(body(calls.last)['code'], 'device');
  });
  for (final error in ['expired_token', 'access_denied']) {
    test('设备码终止 ' + error, () async {
      respond = (_) => json({'error': error}, 400);
      await expectLater(
        service.poll(
          DeviceCode({'device_code': 'x', 'user_code': 'y', 'expires_in': 20}),
        ),
        throwsA(isA<WeTrakrError>()),
      );
      expect(calls.length, 1);
      expect(service.connected, isFalse);
    });
  }
  test('PKCE 校验回调并使用 verifier', () async {
    final flow = WeTrakrPkce();
    expect(
      flow.authorize('id').queryParameters['code_challenge_method'],
      'S256',
    );
    await expectLater(
      service.exchange(flow, 'coveplayer://oauth/wetrakr?state=wrong&code=x'),
      throwsA(isA<WeTrakrError>()),
    );
    expect(calls, isEmpty);
    await service.exchange(
      flow,
      'coveplayer://oauth/wetrakr?state=' + flow.state + '&code=x',
    );
    expect(body(calls.single)['code_verifier'], flow.verifier);
  });
  test('401 只刷新一次，重试前轮换凭据', () async {
    await login();
    respond = (r) => switch (calls.length) {
      2 => json({}, 401),
      3 => json({'access_token': 'new', 'new_refresh_token': 'rotated'}),
      _ => json({'username': 'Alice'}),
    };
    expect(await service.accountName(), 'Alice');
    expect(calls[2].url.path, '/oauth/token/refresh');
    expect(calls.last.headers['authorization'], 'Bearer new');
    expect(
      jsonDecode(
        (await coveSecureStorage.read(key: 'wetrakr_account'))!,
      )['refresh_token'],
      'rotated',
    );
  });
  test('429 退避重试一次', () async {
    await login();
    respond = (_) => json({}, 429);
    await expectLater(service.playing(), throwsA(isA<WeTrakrError>()));
    expect(calls.length, 3);
  });
  test('电影和剧集上报、跳转、暂停、停止及无痕拦截', () async {
    await login();
    calls.clear();
    for (final incognito in [true, false]) {
      final reporter = WeTrakrPlaybackReporter(
        service,
        (_) async => (tmdbId: 99, imdbId: null, tvdbId: null),
        incognito: incognito,
      );
      for (final item in [movie, episode]) {
        const length = Duration(seconds: 100);
        reporter.update(item, true, Duration.zero, length);
        reporter.update(
          item,
          true,
          const Duration(seconds: 20),
          length,
          seek: true,
        );
        reporter.update(item, false, const Duration(seconds: 25), length);
        reporter.stop(completed: true);
      }
      await reporter.pending;
      if (incognito) {
        await service.history([weTrakrMedia(movie)!], true, incognito: true);
        expect(calls, isEmpty);
      }
    }
    expect(calls.map((r) => r.url.pathSegments.last), [
      'start',
      'start',
      'pause',
      'stop',
      'start',
      'start',
      'pause',
      'stop',
    ]);
    expect(body(calls.first)['movie']['ids']['tmdb'], 7);
    expect(body(calls.last)['episode'], {'season': 2, 'number': 5});
    expect(body(calls.last)['show']['ids']['tmdb'], 99);
    expect(body(calls.last)['progress'], 100);
  });
  test('离线保存，重连重试，批量历史，远端登出失败仍清空本地', () async {
    await login();
    respond = (_) => throw http.ClientException('offline');
    await service.scrobble('stop', weTrakrMedia(movie)!, 61, incognito: false);
    expect(service.pendingCount, 1);
    respond = (_) => json({});
    await service.retryPending();
    expect(service.pendingCount, 0);
    expect(calls.last.url.path, '/scrobble/stop');
    await service.history(
      [weTrakrMedia(movie)!, weTrakrMedia(episode)!],
      true,
      incognito: false,
    );
    expect(body(calls.last)['movies'][0]['allow_rewatch'], false);
    expect(
      body(calls.last)['shows'][0]['seasons'][0]['episodes'][0]['status'],
      'watched',
    );
    respond = (_) => json({}, 503);
    await service.history([weTrakrMedia(movie)!], false, incognito: false);
    expect(calls.last.url.path, '/sync/tracking/remove/last');
    await service.disconnect();
    expect(service.connected, isFalse);
    expect(service.pendingCount, 0);
    expect(await coveSecureStorage.read(key: 'wetrakr_account'), isNull);
  });
}
