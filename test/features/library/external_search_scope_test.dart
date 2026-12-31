import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/library/external_search_scope.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/servers/server.dart';

void main() {
  Server server(String id) => Server(
    id: id,
    kind: ServerKind.emby,
    url: 'https://example.org',
    token: 'fixture',
    userId: '',
    userName: '',
    deviceId: '',
  );
  test('保留当前服，按白名单排序并限制外服', () {
    final list = ['a', 'b', 'c', 'd'].map(server);
    const scope = PlayerUiPreferences(
      externalSearchServerIds: ['d', 'b', 'c'],
      externalSearchMaxServers: 2,
    );
    expect(
      externalSearchScope(list, scope, current: server('a')).map((s) => s.id),
      ['a', 'd', 'b'],
    );
    expect(
      externalSearchScope(list, const PlayerUiPreferences()),
      hasLength(4),
    );
    expect(scope.retainedSearchServers({'c', 'd'}), ['d', 'c']);
  });
}
