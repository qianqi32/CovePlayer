import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as hash;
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
          kind = BackupFormat.yambyLegacyServers;
          final engine = AesCbc.with128bits(
            macAlgorithm: MacAlgorithm.empty,
            paddingAlgorithm: PaddingAlgorithm.zero,
          );
          final n = 16 - plain.length % 16;
          final padded = Uint8List.fromList([...plain, ...List.filled(n, n)]);
          final out = Uint8List(padded.length);
          for (int i = 0; i < out.length; i += 16) {
            final block = await engine.encrypt(
              padded.sublist(i, i + 16),
              secretKey: SecretKey(key),
              nonce: Uint8List(16),
            );
            out.setRange(i, i + 16, block.cipherText);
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

  test('Hills 密钥摘要和 IV 后半段解密两张表', () async {
    final rule = BackupRule.fromJson({
      'algorithm': 'aes-256-cbc',
      'key': 'demo-test-key',
      'keyMode': 'sha256',
      'iv': 'demo-test-iv',
      'ivMode': 'sha256-tail16',
    });
    final key = Uint8List.fromList(
      hash.sha256.convert(utf8.encode(rule.key)).bytes,
    );
    final iv = hash.sha256.convert(utf8.encode(rule.iv)).bytes.sublist(16);
    final rows = await ServerBatchImporter.decode(
      encode({
        'version': 3,
        'data': await cbc(
          [
            {'serverUrl': row['url'], 'username': 'demo'},
          ],
          key,
          iv,
        ),
        'serversData': await cbc(
          {
            'servers': [
              {'serverUrl': row['url'], 'username': 'demo', 'remark': '双表'},
            ],
          },
          key,
          iv,
        ),
      }),
      rules: {BackupFormat.hillsV3: rule},
    );
    expect(rows.single.draft!.remark, '双表');
  });
  test('CapyPlayer 派生、16 字节 nonce 两种封装与线路、图标', () async {
    final salt = bytes(16);
    final params = {
      'algorithm': 'aes-256-gcm',
      'key': 'demo-test-key',
      'keyMode': 'pbkdf2-hmac-sha256',
      'salt': hex(salt),
      'saltHex': true,
      'iterations': 13,
    };
    for (final count in [0, 600001]) {
      expect(
        () => BackupRule.fromJson({...params, 'iterations': count}),
        throwsFormatException,
      );
    }
    final rule = BackupRule.fromJson(params);
    final secret = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 13,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(rule.key)), nonce: salt);
    final nonce = bytes(16);
    final box = await AesGcm.with256bits(nonceLength: 16).encrypt(
      encode({
        'tables': {
          'media_server_resources': [
            {
              'host': 'demo.invalid',
              'https': 1,
              'username': 'demo',
              'user_id': '001',
              'server_logo_image_url': 'https://demo.invalid/logo',
              'backup_routes': jsonEncode([
                {
                  'name': '备用',
                  'host': 'alt.invalid',
                  'port': 8443,
                  'path': 'base',
                  'ssl': '1',
                },
              ]),
            },
          ],
        },
      }),
      secretKey: secret,
      nonce: nonce,
    );
    final body = [...box.cipherText, ...box.mac.bytes];
    for (final text in [
      '${base64.encode(nonce)}:${base64.encode(body)}',
      base64.encode([...nonce, ...body]),
    ]) {
      final rows = await ServerBatchImporter.decode(
        encode({'encrypted_data': text}),
        rules: {BackupFormat.capyEncrypted: BackupRule.fromJson(rule.toJson())},
      );
      final draft = rows.single.draft!;
      expect(draft.url, 'https://demo.invalid');
      expect(draft.iconUrl, 'https://demo.invalid/logo');
      expect(draft.namedRoutes.single.url, 'https://alt.invalid:8443/base');
      expect(draft.namedRoutes.single.name, '备用');
    }
    body.last ^= 1;
    await expectLater(
      rule.decode(base64.encode([...nonce, ...body])),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
  test('Yamby configs 优先，嵌套授权与 savedServer 合并并隔离不同用户', () async {
    final key = bytes(32);
    final config = {
      'url': 'https://demo.invalid',
      'authorization': {
        'user_name': 'demo',
        'access_token': 'sample',
        'user_id': '001',
      },
    };
    final encrypted = await cbc(config, key, key.sublist(0, 16));
    final common = await ServerBatchImporter.decode(
      encode({
        'configs': [encrypted],
        '_key': base64.encode(key),
      }),
    );
    expect(common.single.draft!.username, 'demo');
    final backup = {
      'from': 'Yamby',
      'configs': [encrypted],
      'servers': 'unused',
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
    const kind = BackupFormat.yambyConfigs;
    await expectLater(
      ServerBatchImporter.decode(encode(backup)),
      throwsA(
        isA<EncryptedBackupRequiredException>().having(
          (e) => e.formatKind,
          'kind',
          kind,
        ),
      ),
    );
    final rule = BackupRule.fromJson({
      'algorithm': 'aes-256-cbc',
      'keyMode': 'hex',
      'key': hex(key),
      'ivMode': 'key-head16',
    });
    for (final configs in [
      [encrypted],
      [config],
    ]) {
      final rows = await ServerBatchImporter.decode(
        encode({...backup, 'configs': configs}),
        rules: {kind: rule},
      );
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
    }
  });
}
