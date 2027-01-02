import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

enum BackupFormat {
  hillsV3('Hills V3'),
  yambyConfigs('Yamby configs'),
  yambyLegacyServers('Yamby 旧版'),
  capyEncrypted('CapyPlayer'),
  rodel('小幻影视 RPB');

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
    this.keyBits,
    this.salt = '',
    this.saltHex = false,
    this.iterations,
    this.ivMode = 'direct',
  });
  final int? keyBits, iterations;
  final String salt;
  final bool saltHex;
  final BackupCipher algorithm;
  final String key, iv, ivMode;
  final bool keyHex, ivHex, hashKey;

  Map<String, Object> toJson() => {
    'algorithm': keyBits == null
        ? algorithm.name
        : 'aes-$keyBits-${algorithm.name}',
    if (iterations != null) ...{
      'keyMode': 'pbkdf2-hmac-sha256',
      'salt': salt,
      'saltHex': saltHex,
      'iterations': iterations!,
    },
    'key': key,
    'iv': iv,
    'keyHex': keyHex,
    'ivHex': ivHex,
    'hashKey': hashKey,
    'ivMode': ivMode,
  };
  factory BackupRule.fromJson(Map json) {
    final match = RegExp(r'^(?:aes-(128|256)-)?(cbc|ecb|gcm)$')
        .firstMatch('${json['algorithm']}');
    final mode = json['keyMode'] ?? json['kdf'];
    final ivMode = json['ivMode'] ?? 'direct';
    final pbkdf = mode == 'pbkdf2-hmac-sha256';
    final count = json['iterations'];
    if (match == null ||
        json['key'] is! String ||
        !{null, 'raw', 'hex', 'sha256', 'pbkdf2-hmac-sha256'}.contains(mode) ||
        !{
          'direct',
          'raw',
          'hex',
          'key-head16',
          'first',
          'last',
          'sha256-head16',
          'sha256-tail16',
        }.contains(ivMode) ||
        pbkdf &&
            (count is! int ||
                count < 1 ||
                count > 600000 ||
                json['salt'] is! String ||
                (json['salt'] as String).isEmpty)) {
      throw const FormatException('规则格式无效');
    }
    return BackupRule(
      algorithm: BackupCipher.values.byName(match[2]!),
      keyBits: int.tryParse(match[1] ?? ''),
      key: json['key'],
      iv: json['iv'] ?? '',
      keyHex: mode == 'hex' || json['keyHex'] == true,
      hashKey: mode == 'sha256' || mode == null && json['hashKey'] == true,
      iterations: pbkdf ? count : null,
      salt: json['salt'] ?? '',
      saltHex: json['saltHex'] == true,
      ivHex: ivMode == 'hex' || json['ivHex'] == true,
      ivMode: switch (ivMode) {
        'sha256-head16' => 'first',
        'sha256-tail16' => 'last',
        'raw' || 'hex' => 'direct',
        _ => ivMode,
      },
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

  Future<List<int>> deriveKey() async {
    final raw = _bytes(key, keyHex);
    if (raw.isEmpty) throw const FormatException('请输入密钥');
    final count = iterations;
    if (count != null) {
      final nonce = _bytes(salt, saltHex);
      if (count < 1 || count > 600000 || nonce.isEmpty) {
        throw const FormatException('派生参数无效');
      }
      final derived = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: count,
        bits: keyBits ?? 256,
      ).deriveKey(secretKey: SecretKey(raw), nonce: nonce);
      return derived.extractBytes();
    }
    final secret = hashKey ? hash.sha256.convert(raw).bytes : raw;
    if (!{16, 32}.contains(secret.length) ||
        keyBits != null && secret.length * 8 != keyBits) {
      throw const FormatException('密钥长度不匹配');
    }
    return secret;
  }

  Future<Object?> decode(String encoded, {List<int>? derivedKey}) async {
    final secret = derivedKey ?? await deriveKey();
    final parts = encoded.trim().split(':');
    if (parts.length > 1 &&
        (algorithm != BackupCipher.gcm || parts.length != 2)) {
      throw const FormatException();
    }
    final data = base64.decode(parts.last);
    if (algorithm == BackupCipher.ecb) return _decodeEcb(data, secret);
    if (parts.length == 2) {
      return _gcm(data, secret, base64.decode(parts.first));
    }
    final raw = _bytes(iv, ivHex);
    final nonce = switch (ivMode) {
      'key-head16' => secret.sublist(0, 16),
      'first' || 'last' when raw.isNotEmpty =>
        hash.sha256
            .convert(raw)
            .bytes
            .sublist(ivMode == 'first' ? 0 : 16, ivMode == 'first' ? 16 : 32),
      _ => raw,
    };
    if (algorithm == BackupCipher.cbc) {
      if (nonce.isNotEmpty) return decodeCbc(data, secret, nonce);
      if (data.length <= 16) throw const FormatException();
      return decodeCbc(data.sublist(16), secret, data.sublist(0, 16));
    }
    if (nonce.isNotEmpty) return _gcm(data, secret, nonce);
    if (data.length <= 28) throw const FormatException();
    try {
      return await _gcm(data.sublist(12), secret, data.sublist(0, 12));
    } on SecretBoxAuthenticationError {
      if (data.length <= 32) rethrow;
      return _gcm(data.sublist(16), secret, data.sublist(0, 16));
    }
  }

  Future<Object?> _gcm(
    List<int> data,
    List<int> secret,
    List<int> nonce,
  ) async {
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
      !{16, 32}.contains(key.length) ||
      iv.length != 16) {
    throw const FormatException();
  }
  final cipher = _cbc(key, const _StrictPkcs7());
  final plain = await cipher.decrypt(
    SecretBox(data, nonce: iv, mac: Mac.empty),
    secretKey: SecretKey(key),
  );
  return jsonDecode(utf8.decode(plain));
}

AesCbc _cbc(List<int> key, PaddingAlgorithm padding) => key.length == 16
    ? AesCbc.with128bits(
        macAlgorithm: MacAlgorithm.empty,
        paddingAlgorithm: padding,
      )
    : AesCbc.with256bits(
        macAlgorithm: MacAlgorithm.empty,
        paddingAlgorithm: padding,
      );

Future<Object?> _decodeEcb(Uint8List data, List<int> key) async {
  if (data.isEmpty || data.length % 16 != 0) throw const FormatException();
  final cipher = _cbc(key, PaddingAlgorithm.zero);
  final zero = Uint8List(16);
  final secret = SecretKey(key);
  final plain = Uint8List(data.length);
  // 每块独立从零向量开始，整段解完后只校验一次填充。
  for (var i = 0; i < data.length; i += 16) {
    final block = await cipher.decrypt(
      SecretBox(
        Uint8List.sublistView(data, i, i + 16),
        nonce: zero,
        mac: Mac.empty,
      ),
      secretKey: secret,
    );
    plain.setRange(i, i + 16, block);
  }
  final padding = _strictPadding(plain, 16);
  if (padding < 1) throw const FormatException('填充无效');
  return jsonDecode(
    utf8.decode(Uint8List.sublistView(plain, 0, plain.length - padding)),
  );
}
