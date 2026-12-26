import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/cupertino_custom_home_page.dart';
import 'package:cove_player/features/home/cupertino_home_content_controller.dart';
import 'package:cove_player/features/home/cupertino_home_page_coordinator.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const server = Server(
    id: 'test',
    kind: ServerKind.emby,
    url: 'https://example.invalid',
    token: 'test',
    userId: 'user',
    userName: 'user',
    deviceId: 'device',
    serverName: 'test',
  );
  final page = defaultCupertinoSourceHomePage(server);
  late SessionController session;
  late CupertinoHomeContentController controller;
  late List<Uri> requests;
  int busy = 0, peak = 0;
  bool limited = false;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    final auth = ServerAuthenticator();
    addTearDown(auth.dispose);
    session = SessionController(SessionStore(), auth);
    addTearDown(session.dispose);
    await session.restoreServers([server]);
    requests = [];
    peak = 0;
    limited = false;
    controller = CupertinoHomeContentController(
      session: session,
      tmdbToken: '',
      page: page,
      client: MockClient((request) async {
        requests.add(request.url);
        if (++busy > peak) peak = busy;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        busy--;
        if (limited) {
          return http.Response('{}', 429, headers: {'retry-after': '60'});
        }
        return http.Response(
          jsonEncode({
            'Items': [
              if (request.url.path.endsWith('/Views'))
                for (var i = 0; i < 12; i++)
                  {
                    'Id': '$i',
                    'Name': 'Library $i',
                    'Type': 'CollectionFolder',
                    'CollectionType': 'movies',
                  },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(controller.dispose);
    await controller.refresh();
  });
  test('display edits and session notifications retain snapshots', () async {
    final original = controller.snapshots['latest'];
    expect(original?.error, isNull);
    final before = requests.length;
    expect(before, greaterThan(0));
    controller.update(
      page: page.copyWith(
        components: [
          for (final c in page.components.reversed)
            c.copyWith(
              cardSize: CupertinoHomeCardSize.large,
              title: '新标题',
              showTitle: false,
              showRating: !c.showRating,
              showYear: false,
              showRank: true,
              hidden: c.id == 'latest',
              view: CupertinoHomeComponentView.poster,
            ),
        ],
      ),
    );
    controller.update(page: page);
    await session.select(server);
    await session.markOpened(server);
    await Future<void>.delayed(Duration.zero);
    expect(controller.snapshots['latest'], same(original));
    expect(requests, hasLength(before));
  });
  test(
    'library additions share discovery and respect the HTTP bound',
    () async {
      expect(
        requests.where((uri) => uri.path.endsWith('/Views')),
        hasLength(1),
      );
      requests.clear();
      controller.update(
        page: page.copyWith(
          components: [
            ...page.components,
            for (var i = 0; i <= 12; i++)
              CupertinoHomeComponentConfiguration(
                id: 'lib$i',
                source: CupertinoHomeComponentSource.latest,
                view: CupertinoHomeComponentView.poster,
                dataSource: CupertinoHomeDataSourceConfiguration.server(
                  CupertinoHomeComponentSource.latest,
                  serverId: server.id,
                  filterId: (i % 12).toString(),
                ),
              ),
          ],
        ),
      );
      await Future.wait([
        for (final e in controller.snapshots.entries.toList())
          if (e.value.isWaiting)
            controller.load(e.key, e.value.source, force: false),
      ]);
      expect(requests, hasLength(12));
      expect(peak, inInclusiveRange(1, 3));
      for (final uri in requests) {
        expect(uri.queryParameters['Limit'], '12');
        expect(uri.queryParameters['IncludeItemTypes'], 'Movie');
      }
    },
  );
  test('forced refresh respects the current server retry window', () async {
    limited = true;
    await controller.refresh(force: true);
    final before = requests.length;
    await controller.refresh(force: true);
    expect(requests, hasLength(before));
    final snapshot = controller.snapshots['latest']!;
    expect(
      (snapshot.refreshError ?? snapshot.error),
      isA<MediaServerException>().having((e) => e.statusCode, 'status', 429),
    );
  });
  test('home errors explain retry delay, login and connection issues', () {
    String message(Object e) => homeLoadFailureMessage(e, fallback: 'unknown');
    expect(
      message(
        const MediaServerException(
          '',
          statusCode: 429,
          retryAfter: Duration(milliseconds: 1500),
        ),
      ),
      contains('2 秒'),
    );
    expect(
      message(const MediaServerException('', statusCode: 401)),
      contains('登录'),
    );
    expect(
      message(const MediaServerException('', statusCode: 403)),
      contains('无权'),
    );
    expect(
      message(const MediaServerException('响应超时', isTransportFailure: true)),
      contains('超时'),
    );
    expect(message(StateError('服务器已删除')), contains('已删除'));
  });
}
