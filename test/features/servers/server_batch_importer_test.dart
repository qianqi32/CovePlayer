import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cove_player/features/servers/batch_server_import.dart';
import 'package:cove_player/features/servers/server_batch_importer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('群消息区分安全密码和用户密码并保留多线', () {
    final draft = parseBatchServers('''安全密码：ignore
用户密码：sample
用户：demo
到期时间：明年
群组：https://group.invalid
服务器地址：https://one.invalid
备用线路：https://two.invalid
端口：8096
路径：/emby
弹幕接口：https://comments.invalid''').single.draft!;
    expect(draft.username, 'demo');
    expect(draft.password, 'sample');
    expect(draft.url, 'https://one.invalid:8096/emby');
    expect(draft.routes, ['https://two.invalid:8096/emby']);
    expect(draft.danmuUrl, 'https://comments.invalid');
  });
  test('JSON、GZip、ZIP 仅读服务器与线路，忽略会话', () async {
    final data = utf8.encode(
      jsonEncode({
        'servers': [
          {
            'serverUrl': 'https://one.invalid',
            'userName': 'demo',
            'accessToken': 'unused',
            'lines': [
              {'address': 'https://two.invalid'},
            ],
          },
          {'base_url': 'https://three.invalid', 'account': 'guest'},
          {'host': 'four.invalid', 'port': 8096, 'username': 'four'},
        ],
      }),
    );
    final zip = Archive()
      ..addFile(ArchiveFile('servers.json', data.length, data));
    for (final content in [data, gzip.encode(data), ZipEncoder().encode(zip)]) {
      final rows = await ServerBatchImporter.decode(
        Uint8List.fromList(content),
      );
      expect(rows.length, 3);
      expect(rows.first.draft!.routes, ['https://two.invalid']);
      expect(rows.first.draft!.password, isEmpty);
    }
  });
  test('限制实际解压输出', () async {
    final compressed = Uint8List.fromList(
      gzip.encode(Uint8List(ServerBatchImporter.limit + 1)),
    );
    await expectLater(
      ServerBatchImporter.decode(compressed),
      throwsFormatException,
    );
  });
}
