import 'dart:convert';

import 'package:cove_player/app/cove_localizations.dart';

import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:cove_player/features/servers/batch_server_import.dart';
import 'package:cove_player/features/servers/server_import_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Store extends SessionStore {
  List<Server> saved = [];
  @override
  Future<String?> readSpaceLock() async => null;
  @override
  Future<StoredServerSession> readSession() async =>
      StoredServerSession(servers: saved, activeServerId: null);
  @override
  Future<void> writeServers(List<Server> servers) async {
    saved = servers;
  }

  @override
  Future<void> writeActiveServerId(String id) async {}
  @override
  Future<void> writeServerPassword(String serverId, String password) async {}
}

void main() {
  late _Store store;
  late SessionController session;
  final requests = <http.Request>[];
  setUp(() async {
    requests.clear();
    store = _Store();
    final client = MockClient((r) async {
      requests.add(r);
      if (r.headers['X-Emby-Token'] == 'expired') return http.Response('', 401);
      const user = {'Id': 'user1', 'Name': 'demo'};
      return http.Response(
        jsonEncode(switch (r.url.path) {
          '/' || '/library/sections' => {
            'MediaContainer': {'machineIdentifier': 'test-machine'},
          },
          '/Users/user1' || '/Users/Me' => user,
          '/Users/AuthenticateByName' => {
            'User': user,
            'AccessToken': 'new-session',
          },
          '/System/Info/Public' => {'Id': 'instance', 'ServerName': 'Server'},
          _ => throw StateError('unexpected request'),
        }),
        200,
      );
    });
    session = SessionController(store, ServerAuthenticator(client: client));
    await session.restore();
  });
  tearDown(() => session.dispose());
  test('令牌认证、密码优先、同身份合并并保留其他服务器和私密标记', () async {
    const first = BatchServerDraft(
      line: 1,
      url: 'https://one.invalid',
      kind: ServerKind.jellyfin,
      username: 'demo',
      password: '',
      accessToken: 'sample',
      userId: 'user1',
      displayName: '示例',
      remark: '备注',
      isPrivate: true,
      namedRoutes: [
        ServerRoutePreference(name: '移动', url: 'https://alt.invalid'),
      ],
      libraryOrder: ['b', 'a'],
      hiddenLibraryIds: ['c'],
      iconUrl: 'https://one.invalid/icon',
    );
    const second = BatchServerDraft(
      line: 2,
      url: 'https://two.invalid',
      kind: ServerKind.emby,
      username: '',
      password: '',
      accessToken: 'sample',
    );
    final results = await session.importBatch([first, second]);
    expect(results.map((r) => r.error), everyElement(isNull));
    expect(requests.first.headers['X-Emby-Token'], 'sample');
    expect(
      requests.first.headers['X-Emby-Device-Id'],
      store.saved.first.deviceId,
    );
    expect(requests.any((r) => r.url.path == '/Users/Me'), true);
    final before = store.saved.first;
    expect(before.deviceId, isNotEmpty);
    expect(before.manualRoutes.single.name, '移动');
    expect(before.libraryOrder, ['b', 'a']);
    expect(before.hiddenLibraryIds, ['c']);
    expect(before.icon, first.iconUrl);
    final again = await session.importBatch([
      const BatchServerDraft(
        line: 1,
        url: 'https://one.invalid',
        kind: ServerKind.jellyfin,
        username: 'demo',
        password: 'dummy',
        accessToken: 'expired',
      ),
    ]);
    expect(again.single.isSuccess, true);
    expect(store.saved, hasLength(2));
    expect(store.saved.last.url, second.url);
    final after = store.saved.first;
    expect(after.deviceId, isNot(before.deviceId));
    expect(after.token, 'new-session');
    expect(
      [
        after.serverName,
        after.note,
        after.isPrivate,
        after.manualRoutes.single.name,
      ],
      ['示例', '备注', true, '移动'],
    );
  });
  test('Plex 同机同令牌合并并更新设备标识', () async {
    const draft = BatchServerDraft(
      line: 1,
      url: 'https://plex.invalid',
      kind: ServerKind.plex,
      username: '',
      password: '',
      accessToken: 'sample',
    );
    expect((await session.importBatch([draft])).single.error, isNull);
    final old = store.saved.single;
    expect((await session.importBatch([draft])).single.error, isNull);
    expect(store.saved.single.id, old.id);
    expect(store.saved.single.deviceId, isNot(old.deviceId));
  });
  test('失效令牌不入库', () async {
    final result = await session.importBatch([
      const BatchServerDraft(
        line: 1,
        url: 'https://one.invalid',
        kind: ServerKind.emby,
        username: 'demo',
        password: '',
        accessToken: 'expired',
      ),
    ]);
    expect(result.single.error, contains('令牌已失效'));
    expect(store.saved, isEmpty);
  });
  testWidgets('外部导入取消前后均不发请求、不写入', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [PrismLocalizationsDelegate()],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openServerImport(
                context,
                'coveplayer://import?host=demo.invalid&user=demo&token=sample&icon=https://img.invalid/a',
                session,
                AppPreferences(),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(store.saved, isEmpty);
  });
}
