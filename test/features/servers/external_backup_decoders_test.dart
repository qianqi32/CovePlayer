import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' show AESEngine, KeyParameter;
import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/servers/external_backup_crypto.dart';
import 'package:cove_player/features/servers/server_batch_importer.dart';
import 'package:cove_player/features/servers/server.dart';

final random = Random.secure();
Uint8List bytes(int n) =>
    Uint8List.fromList(List.generate(n, (_) => random.nextInt(256)));
String hex(List<int> data) =>
    data.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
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
              'https': true,
              'port': 443,
              'path': '/base',
              'username': 'test',
              'routes': jsonEncode([
                {'name': '备用', 'url': 'https://alt.invalid'},
              ]),
            },
          ],
        },
      }),
    );
    expect(result.single.draft!.url, 'https://one.invalid/base');
    expect(result.single.draft!.namedRoutes.single.name, '备用');
  });
  for (final cipher in BackupCipher.values) {
    test('识别并解密 ${cipher.name} 信封', () async {
      final key = bytes(cipher == BackupCipher.cbc ? 32 : 16);
      final iv = bytes(cipher == BackupCipher.gcm ? 12 : 16);
      final rule = BackupRule(
        algorithm: cipher,
        key: hex(key),
        keyHex: true,
        iv: hex(iv),
        ivHex: true,
      );
      final plain = encode([row]);
      final Map<String, Object> envelope;
      final BackupFormat kind;
      switch (cipher) {
        case BackupCipher.cbc:
          kind = BackupFormat.hillsV3;
          envelope = {
            'version': 3,
            'data': await cbc([row], key, iv),
          };
        case BackupCipher.gcm:
          kind = BackupFormat.capyEncrypted;
          final box = await AesGcm.with128bits().encrypt(
            plain,
            secretKey: SecretKey(key),
            nonce: iv,
          );
          envelope = {
            'encrypted_data': base64.encode([
              ...box.cipherText,
              ...box.mac.bytes,
            ]),
          };
        case BackupCipher.ecb:
          kind = BackupFormat.yambyEncrypted;
          final engine = AESEngine()..init(true, KeyParameter(key));
          final n = 16 - plain.length % 16;
          final padded = Uint8List.fromList([...plain, ...List.filled(n, n)]);
          final out = Uint8List(padded.length);
          for (int i = 0; i < out.length; i += 16) {
            engine.processBlock(padded, i, out, i);
          }
          envelope = {'from': 'Yamby', 'servers': base64.encode(out)};
      }
      final input = encode(envelope);
      await expectLater(
        ServerBatchImporter.decode(input),
        throwsA(
          isA<EncryptedBackupRequiredException>().having(
            (e) => e.formatKind,
            'kind',
            kind,
          ),
        ),
      );
      final result = await ServerBatchImporter.decode(
        input,
        rules: {kind: BackupRule.fromJson(rule.toJson())},
      );
      expect(result.single.draft!.username, 'demo');
    });
  }
}
