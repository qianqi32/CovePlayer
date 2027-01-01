part of 'webdav_backup_service.dart';

extension WebDavBackupCodec on WebDavBackupService {
  Future<String> encryptBackup(String backup, String passphrase) async {
    if (passphrase.isEmpty) {
      throw const WebDavBackupException('请先配置 WebDAV 密码，无法加密备份');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => random.nextInt(256));
    final key = await Pbkdf2.hmacSha256(
      iterations: WebDavBackupService._kdfIterations,
      bits: 256,
    ).deriveKeyFromPassword(password: passphrase, nonce: salt);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(backup),
      secretKey: key,
      nonce: nonce,
      aad: _backupAad,
    );
    return jsonEncode({
      'format': WebDavBackupService.encryptedBackupFormat,
      'version': WebDavBackupService._encryptedBackupVersion,
      'kdf': WebDavBackupService._kdfName,
      'iterations': WebDavBackupService._kdfIterations,
      'salt': base64Encode(salt),
      'cipher': WebDavBackupService._cipherName,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  bool isEncryptedBackup(Map<String, dynamic> backup) =>
      backup['format'] == WebDavBackupService.encryptedBackupFormat;

  Future<Map<String, dynamic>> decodeBackup(
    Map<String, dynamic> backup, {
    required String passphrase,
  }) async {
    if (!isEncryptedBackup(backup)) {
      throw const WebDavBackupException('仅支持加密的 WebDAV 备份');
    }
    if (passphrase.isEmpty) {
      throw const WebDavBackupException('请输入备份口令');
    }
    try {
      final parts = _encryptedParts(backup);
      final key = await Pbkdf2.hmacSha256(
        iterations: WebDavBackupService._kdfIterations,
        bits: 256,
      ).deriveKeyFromPassword(password: passphrase, nonce: parts.salt);
      final box = SecretBox(
        parts.ciphertext,
        nonce: parts.nonce,
        mac: Mac(parts.mac),
      );
      final cipher = AesGcm.with256bits();
      late final List<int> plain;
      try {
        plain = await cipher.decrypt(box, secretKey: key, aad: _backupAad);
      } on SecretBoxAuthenticationError {
        plain = await cipher.decrypt(
          box,
          secretKey: key,
          aad: _legacyBackupAad,
        );
      }
      return _normalizeBackupDocument(
        WebDavBackupService._jsonObject(jsonDecode(utf8.decode(plain))),
      );
    } on SecretBoxAuthenticationError {
      throw const WebDavBackupAuthenticationException('备份密码不匹配或文件已损坏');
    } on FormatException {
      throw const WebDavBackupException('加密备份文件格式不受支持');
    }
  }

  List<int> get _backupAad => utf8.encode(
    '${WebDavBackupService.encryptedBackupFormat}:'
    '${WebDavBackupService._encryptedBackupVersion}:'
    '${WebDavBackupService._kdfName}:${WebDavBackupService._kdfIterations}:'
    '${WebDavBackupService._cipherName}',
  );

  // 旧版插值只展开了类名，兼容读取时固定旧字节，避免受混淆影响。
  List<int> get _legacyBackupAad => utf8.encode(
    'WebDavBackupService.encryptedBackupFormat:WebDavBackupService._encryptedBackupVersion:'
    'WebDavBackupService._kdfName:WebDavBackupService._kdfIterations:WebDavBackupService._cipherName',
  );

  ({List<int> salt, List<int> nonce, List<int> ciphertext, List<int> mac})
  _encryptedParts(Map<String, dynamic> backup) {
    if (!isEncryptedBackup(backup) ||
        !WebDavBackupService._hasOnlyKeys(backup, const {
          'format',
          'version',
          'kdf',
          'iterations',
          'salt',
          'cipher',
          'nonce',
          'ciphertext',
          'mac',
        }) ||
        backup['version'] != WebDavBackupService._encryptedBackupVersion ||
        backup['kdf'] != WebDavBackupService._kdfName ||
        backup['iterations'] != WebDavBackupService._kdfIterations ||
        backup['cipher'] != WebDavBackupService._cipherName) {
      throw const FormatException();
    }
    List<int> field(String key) {
      final value = backup[key];
      if (value is! String) throw const FormatException();
      return base64Decode(value);
    }

    final salt = field('salt');
    final nonce = field('nonce');
    final ciphertext = field('ciphertext');
    final mac = field('mac');
    if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
      throw const FormatException();
    }
    return (salt: salt, nonce: nonce, ciphertext: ciphertext, mac: mac);
  }

  /// Builds a portable preference-only document without server sessions.
  ///
  /// This has a dedicated envelope rather than reusing the WebDAV schema, so
  /// a local import cannot accidentally be interpreted as a session backup.
  /// Portable configuration export remains preference-only and unencrypted;
  /// encrypted WebDAV session backups use a separate format.
}
