import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' show AESEngine, KeyParameter;

enum BackupFormat {
  hillsV3('Hills V3'),
  yambyEncrypted('Yamby'),
  capyEncrypted('CapyPlayer');

  const BackupFormat(this.label);
  final String label;
}

class EncryptedBackupRequiredException implements Exception {
  const EncryptedBackupRequiredException(this.formatKind);
  final BackupFormat formatKind;
  String get formatLabel => formatKind.label;
}

enum BackupCipher { cbc, gcm, ecb }

class BackupRule {
  const BackupRule({
    required this.algorithm,
    required this.key,
    this.iv = '',
    this.keyHex = false,
    this.ivHex = false,
    this.hashKey = false,
    this.ivMode = 'direct',
  });
  final BackupCipher algorithm;
  final String key, iv, ivMode;
  final bool keyHex, ivHex, hashKey;

  Map<String, Object> toJson() => {
    'algorithm': algorithm.name,
    'key': key,
    'iv': iv,
    'keyHex': keyHex,
    'ivHex': ivHex,
    'hashKey': hashKey,
    'ivMode': ivMode,
  };
  factory BackupRule.fromJson(Map json) {
    final alg = BackupCipher.values
        .where((a) => a.name == json['algorithm'])
        .firstOrNull;
    final mode = json['ivMode'] ?? 'direct';
    if (alg == null ||
        json['key'] is! String ||
        !{'direct', 'first', 'last'}.contains(mode)) {
      throw const FormatException('规则格式无效');
    }
    return BackupRule(
      algorithm: alg,
      key: json['key'],
      iv: json['iv'] ?? '',
      keyHex: json['keyHex'] == true,
      ivHex: json['ivHex'] == true,
      hashKey: json['hashKey'] == true,
      ivMode: mode,
    );
  }

  Uint8List _bytes(String text, bool hex) {
    if (!hex) return utf8.encode(text);
    final raw = text.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^(?:[\da-fA-F]{2})*$').hasMatch(raw)) {
      throw const FormatException('请检查 Hex 格式');
    }
    return Uint8List.fromList([
      for (int i = 0; i < raw.length; i += 2)
        int.parse(raw.substring(i, i + 2), radix: 16),
    ]);
  }

  Future<Object?> decode(String encoded) async {
    final rawKey = _bytes(key, keyHex);
    if (rawKey.isEmpty) throw const FormatException('请输入密钥');
    final secret = hashKey
        ? Uint8List.fromList(hash.sha256.convert(rawKey).bytes)
        : rawKey;
    if (!{16, 32}.contains(secret.length) ||
        (algorithm == BackupCipher.cbc && secret.length != 32)) {
      throw const FormatException('密钥长度不匹配');
    }
    var data = base64.decode(encoded.trim());
    if (algorithm == BackupCipher.ecb) {
      if (data.isEmpty || data.length % 16 != 0) throw const FormatException();
      final engine = AESEngine()..init(false, KeyParameter(secret));
      final plain = Uint8List(data.length);
      for (int i = 0; i < data.length; i += 16) {
        engine.processBlock(data, i, plain, i);
      }
      final padding = _strictPadding(plain, 16);
      if (padding < 1) throw const FormatException('填充无效');
      return jsonDecode(utf8.decode(plain.sublist(0, plain.length - padding)));
    }
    List<int> nonce = _bytes(iv, ivHex);
    if (nonce.isEmpty) {
      final length = algorithm == BackupCipher.cbc ? 16 : 12;
      if (data.length <= length) throw const FormatException();
      nonce = data.sublist(0, length);
      data = data.sublist(length);
    } else if (ivMode != 'direct') {
      final digest = hash.sha256.convert(nonce).bytes;
      nonce = ivMode == 'first' ? digest.sublist(0, 16) : digest.sublist(16);
    }
    if (algorithm == BackupCipher.cbc) return decodeCbc(data, secret, nonce);
    if (data.length <= 16 || !{12, 16}.contains(nonce.length)) {
      throw const FormatException();
    }
    final cipher = secret.length == 16
        ? AesGcm.with128bits(nonceLength: nonce.length)
        : AesGcm.with256bits(nonceLength: nonce.length);
    final end = data.length - 16;
    final plain = await cipher.decrypt(
      SecretBox(
        data.sublist(0, end),
        nonce: nonce,
        mac: Mac(data.sublist(end)),
      ),
      secretKey: SecretKey(secret),
    );
    return jsonDecode(utf8.decode(plain));
  }
}

int _strictPadding(Uint8List data, int block) {
  if (data.isEmpty || data.length % block != 0) return -1;
  final n = data.last;
  if (n < 1 || n > block) return -1;
  for (var i = data.length - n; i < data.length; i++) {
    if (data[i] != n) return -1;
  }
  return n;
}

class _StrictPkcs7 extends PaddingAlgorithm {
  const _StrictPkcs7();
  @override
  int getBlockPadding(int blockLength, Uint8List bytes) =>
      _strictPadding(bytes, blockLength);
  @override
  void setBlockPadding(int blockLength, Uint8List bytes, int start) =>
      PaddingAlgorithm.pkcs7.setBlockPadding(blockLength, bytes, start);
}

Future<Object?> decodeCbc(List<int> data, List<int> key, List<int> iv) async {
  if (data.isEmpty ||
      data.length % 16 != 0 ||
      key.length != 32 ||
      iv.length != 16) {
    throw const FormatException();
  }
  final cipher = AesCbc.with256bits(
    macAlgorithm: MacAlgorithm.empty,
    paddingAlgorithm: const _StrictPkcs7(),
  );
  final plain = await cipher.decrypt(
    SecretBox(data, nonce: iv, mac: Mac.empty),
    secretKey: SecretKey(key),
  );
  return jsonDecode(utf8.decode(plain));
}
