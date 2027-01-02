import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/servers/external_backup_crypto.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_batch_importer.dart';

final random = Random.secure();
Uint8List bytes(int n) =>
    Uint8List.fromList(List.generate(n, (_) => random.nextInt(256)));
Uint8List encode(Object value) => utf8.encode(jsonEncode(value));
Future<String> cbc(Object value, Uint8List key, List<int> iv) async {
  final box = await AesCbc.with256bits(macAlgorithm: MacAlgorithm.empty)
      .encrypt(encode(value), secretKey: SecretKey(key), nonce: iv);
  return base64.encode(box.cipherText);
}

void main() {
  const row = {
    'url': 'https://demo.invalid',
    'username': 'demo',
    'type': 'jellyfin',
    'user_id': 'abc',
    'access_token': 'sample',
    'linplayer': {
      'name': '示例',
      'remark': '备注',
      'icon_url': 'https://demo.invalid/icon',
      'password': 'dummy',
      'lines': [
        {'name': '线路', 'url': 'https://alt.invalid'},
      ],
    },
  };

  test('互通备份读取扩展字段并隔离损坏记录，严格拒绝首个错误的填充字节', () async {
    final key = bytes(32);
    final iv = key.sublist(0, 16);
    final valid = await cbc(row, key, iv);
    final input = encode({
      'configs': ['broken', valid],
      '_key': base64.encode(key),
    });
    final results = await ServerBatchImporter.decode(input);
    expect(results.first.isValid, false);
    final d = results.last.draft!;
    expect(
      [
        d.kind,
        d.userId,
        d.accessToken,
        d.displayName,
        d.remark,
        d.password,
        d.namedRoutes.single.name,
      ],
      [ServerKind.jellyfin, 'abc', 'sample', '示例', '备注', 'dummy', '线路'],
    );
    final invalidIv = Uint8List.fromList(iv)..[2] ^= 1;
    final encrypted = await cbc({}, key, iv);
    await expectLater(
      decodeCbc(base64.decode(encrypted), key, invalidIv),
      throwsA(isA<SecretBoxPaddingError>()),
    );
  });

  test('WWPlayer 明文备份提取当前线路与凭据', () async {
    final result = await ServerBatchImporter.decode(
      encode({
        'magic': 'WWPLAYER_WEBDAV_CONFIG_V2',
        'config': {
          'servers': [
            {
              'serverType': 'emby',
              'name': '影院',
              'remark': '备注',
              'username': 'demo',
              'password': 'dummy',
              'activeLineId': 'l2',
              'lines': [
                {'id': 'l1', 'name': '线路1', 'url': 'https://one.invalid'},
                {'id': 'l2', 'name': '线路2', 'url': 'https://two.invalid'},
              ],
            },
          ],
        },
      }),
    );
    final draft = result.single.draft!;
    expect(draft.url, 'https://two.invalid');
    expect(draft.displayName, '影院');
    expect(draft.remark, '备注');
    expect(draft.namedRoutes.single.name, '线路1');
  });

  test('双表按身份合并，保留不同用户、选择线路、授权及隐私元数据', () async {
    final backup = {
      'data': [
        for (final name in ['a', 'b'])
          {
            'serverUrl': 'https://demo.invalid/',
            'username': name,
            'isJellyFin': true,
            'authenticateJson': jsonEncode({
              'AccessToken': 'sample',
              'User': {'Id': name},
            }),
            'hideLibraryList': ['l1'],
            'libraryOrderIndexList': ['l2', 'l1'],
            'selectedServerRoutingId': 2,
            'serverRoutingList': [
              for (final id in [1, 2])
                {'id': id, 'url': 'https://r$id.invalid', 'name': '线路$id'},
            ],
          },
      ],
      'serversData': {
        'servers': [
          for (final name in ['b', 'a'])
            {
              'serverUrl': 'https://DEMO.invalid',
              'username': name,
              'remark': name,
              'isPrivate': true,
              'displayName': '影院',
            },
        ],
      },
    };
    final rows = await ServerBatchImporter.decode(encode(backup));
    expect(rows, hasLength(2));
    final d = rows.first.draft!;
    expect(
      [
        d.username,
        d.remark,
        d.userId,
        d.isPrivate,
        d.displayName,
        d.kind,
        d.accessToken,
      ],
      ['a', 'a', 'a', true, '影院', ServerKind.jellyfin, 'sample'],
    );
    expect(d.namedRoutes.first.name, '线路2');
    expect(d.hiddenLibraryIds, ['l1']);
    expect(d.libraryOrder, ['l2', 'l1']);
  });

  test('拆分主机与字符串化线路', () async {
    final result = await ServerBatchImporter.decode(
      encode({
        'tables': {
          'media_server_resources': [
            {
              'host': 'one.invalid',
              'https': 1,
              'port': 443,
              'path': '/base',
              'username': 'test',
              'server_logo_image_url': 'https://one.invalid/logo',
              'backup_routes': jsonEncode([
                {'name': '备用', 'url': 'https://alt.invalid'},
              ]),
            },
          ],
        },
      }),
    );
    final draft = result.single.draft!;
    expect(draft.url, 'https://one.invalid/base');
    expect(draft.iconUrl, 'https://one.invalid/logo');
    expect(draft.namedRoutes.single.name, '备用');
  });

  test('Yamby 明文 configs 与 savedServer 合并并隔离不同用户', () async {
    final backup = {
      'from': 'Yamby',
      'configs': [
        {
          'url': 'https://demo.invalid',
          'authorization': {
            'user_name': 'demo',
            'access_token': 'sample',
            'user_id': '001',
          },
        },
      ],
      'prefsNew': {
        'emby_setting': {
          'savedServer': jsonEncode([
            for (final name in ['demo', 'other'])
              jsonEncode({
                'BaseUrl': 'https://DEMO.invalid/',
                'UserName': name,
                'ServerName': '示例',
                'AccessToken': 'old',
                'isJellyFin': true,
              }),
          ]),
        },
      },
    };
    final rows = await ServerBatchImporter.decode(encode(backup));
    expect(rows, hasLength(2));
    final draft = rows.first.draft!;
    expect(
      [
        draft.username,
        draft.userId,
        draft.accessToken,
        draft.displayName,
        draft.kind,
      ],
      ['demo', '001', 'sample', '示例', ServerKind.jellyfin],
    );
  });

  test('第三方加密备份直接抛出不支持异常', () async {
    final cases = <(BackupFormat, Map<String, Object>)>[
      (BackupFormat.hillsV3, {'version': 3, 'data': 'YWJjZA=='}),
      (BackupFormat.capyEncrypted, {'encrypted_data': 'YWJj:ZGVm'}),
      (
        BackupFormat.yambyConfigs,
        {
          'from': 'Yamby',
          'configs': ['YWJjZA=='],
        },
      ),
      (
        BackupFormat.yambyLegacyServers,
        {'from': 'Yamby', 'servers': 'YWJjZA=='},
      ),
    ];
    for (final (kind, envelope) in cases) {
      await expectLater(
        ServerBatchImporter.decode(encode(envelope)),
        throwsA(
          isA<EncryptedBackupRequiredException>().having(
            (e) => e.formatKind,
            'kind',
            kind,
          ),
        ),
      );
    }
  });
}
