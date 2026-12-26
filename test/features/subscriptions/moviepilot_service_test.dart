import 'dart:convert';

import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:cove_player/features/subscriptions/moviepilot_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const series = TmdbDiscoveryItem(
    id: 42,
    isMovie: false,
    title: '测试剧集',
    date: '2025-02-15',
    overview: '',
  );
  const base = 'https://example.org/mp/';
  test('损坏的 MoviePilot 配置按未配置处理', () async {
    for (final value in ['{', '[]', '{"mode":42}']) {
      FlutterSecureStorage.setMockInitialValues({'moviepilot_config': value});
      expect(await MoviePilotService.read(), isNull);
    }
  });
  test('MoviePilot API Token 列表、分季判重和 POST 参数', () async {
    final calls = <http.Request>[];
    final service = MoviePilotService(
      baseUrl: base,
      mode: MoviePilotAuthMode.apiToken,
      secret: 'example',
      client: MockClient((r) async {
        calls.add(r);
        expect(r.url.queryParameters, {'token': 'example'});
        expect(r.headers['X-API-KEY'], 'example');
        expect(r.followRedirects, isFalse);
        if (r.method == 'GET') {
          return http.Response('[{"tmdbid":"42","season":2}]', 200);
        }
        return http.Response('{"success":true}', 200);
      }),
    );
    addTearDown(service.close);
    final list = await service.subscriptions();
    expect(MoviePilotService.matches(list.single, series, 1), isFalse);
    expect(MoviePilotService.matches(list.single, series, 2), isTrue);
    await service.subscribe(series, 3);
    expect(calls.first.url.path, '/mp/api/v1/subscribe/list');
    expect(calls.last.url.path, '/mp/api/v1/subscribe/');
    expect(calls.last.method, 'POST');
    expect(jsonDecode(utf8.decode(calls.last.bodyBytes)), {
      'name': '测试剧集',
      'tmdbid': 42,
      'year': '2025',
      'type': '电视剧',
      'season': 3,
    });
  });
  test('账号认证使用表单，复用会话令牌并拒绝业务失败', () async {
    var login = 0;
    final service = MoviePilotService(
      baseUrl: base,
      mode: MoviePilotAuthMode.usernamePassword,
      username: 'name',
      secret: 'example',
      client: MockClient((r) async {
        expect(r.headers['X-API-KEY'], isNull);
        expect(r.url.hasQuery, isFalse);
        if (r.url.path.endsWith('login/access-token')) {
          login++;
          expect(r.bodyFields, {'username': 'name', 'password': 'example'});
          return http.Response('{"access_token":"session"}', 200);
        }
        expect(r.headers['Authorization'], 'Bearer session');
        expect(r.url.path, '/mp/api/v1/subscribe/');
        return http.Response(
          r.method == 'GET' ? '[]' : '{"success":false}',
          200,
        );
      }),
    );
    addTearDown(service.close);
    expect(await service.subscriptions(), isEmpty);
    await expectLater(service.subscribe(series, 1), throwsFormatException);
    expect(login, 1);
  });
}
