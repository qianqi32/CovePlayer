part of 'external_backup_decoders.dart';

void _wwServers(Map root, List<BatchServerParseResult> results) {
  final config = root['config'];
  final servers = config is Map ? config['servers'] : null;
  if (servers is! List) throw const FormatException('缺少服务器列表');
  _playerRows(servers, results, (row) {
    final lines = row['lines'];
    if (lines is! List || lines.isEmpty) throw const FormatException();
    final active = row['activeLineId'];
    final ordered = lines.whereType<Map>().toList();
    if (ordered.isEmpty) throw const FormatException();
    final index = ordered.indexWhere(
      (v) => active != null && v['id'] == active,
    );
    // 不把当前线路的凭据移交给另一台未选中的主机。
    if (index < 0 && active != null && active.toString().isNotEmpty) {
      throw const FormatException();
    }
    final primary = ordered.removeAt(index < 0 ? 0 : index);
    final url = serverImportUrl(primary['url']?.toString() ?? '');
    final type = row['serverType']?.toString().toLowerCase() ?? 'emby';
    if (url == null || !ServerKind.values.any((kind) => kind.name == type)) {
      throw const FormatException();
    }
    return {
      'url': url,
      'lines': ordered,
      'type': type,
      for (final field in [
        'name',
        'remark',
        'username',
        'userId',
        'accessToken',
        'password',
      ])
        field: row[field],
    };
  });
}

void _rodelServers(List entries, List<BatchServerParseResult> results) {
  final connectors = entries.whereType<Map>().where((e) => e['Type'] == 3);
  _playerRows(connectors, results, (row) {
    final raw = _json(row['DetailJson']);
    if (raw is! Map) throw const FormatException();
    final detail = _fields(raw);
    final url = _url({
      'host': detail['host'],
      'port': detail['port'],
      'path': detail['path'],
    });
    if (url == null) throw const FormatException();
    final lines = _json(detail['backuplinesjson']);
    return {
      'url': url,
      'type': 'emby',
      for (final field in [
        'name',
        'username',
        'userid',
        'password',
        'accesstoken',
      ])
        field: detail[field],
      if (lines is List) 'lines': [for (final line in lines) _json(line)],
      'hiddenlibraryids': detail['hiddencollections'],
      'libraryorder': detail['collectionorder'],
    };
  });
}

void _playerRows(
  Iterable rows,
  List<BatchServerParseResult> results,
  Map Function(Map) convert,
) {
  for (final row in rows) {
    if (results.length >= 100) throw const FormatException('备份条目过多');
    try {
      if (row is! Map) throw const FormatException();
      final draft = _draft(convert(row), results.length + 1);
      if (draft == null) throw const FormatException();
      results.add(BatchServerParseResult(draft: draft));
    } on FormatException {
      results.add(
        BatchServerParseResult(error: '第 ${results.length + 1} 条服务器或线路无效，已跳过'),
      );
    }
  }
}

Future<List> decodeRodelConfig(String text, BackupRule? rule) async {
  final raw = text.trim();
  if (raw.startsWith('[')) return jsonDecode(raw) as List;
  const requiredRule = EncryptedBackupRequiredException(BackupFormat.rodel);
  if (rule == null || rule.algorithm != BackupCipher.cbc) throw requiredRule;
  try {
    final key = await rule.deriveKey();
    if (key.length != 16) throw const FormatException();
    final rows = await rule.decode(
      raw.startsWith('"') ? jsonDecode(raw) : raw,
      derivedKey: key,
    );
    if (rows is List) return rows;
  } on Object {
    throw requiredRule;
  }
  throw requiredRule;
}
