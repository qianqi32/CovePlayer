import 'dart:convert';
import 'dart:typed_data';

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
  final cipher = key.length == 16
      ? AesCbc.with128bits(
          macAlgorithm: MacAlgorithm.empty,
          paddingAlgorithm: const _StrictPkcs7(),
        )
      : AesCbc.with256bits(
          macAlgorithm: MacAlgorithm.empty,
          paddingAlgorithm: const _StrictPkcs7(),
        );
  final plain = await cipher.decrypt(
    SecretBox(data, nonce: iv, mac: Mac.empty),
    secretKey: SecretKey(key),
  );
  return jsonDecode(utf8.decode(plain));
}
