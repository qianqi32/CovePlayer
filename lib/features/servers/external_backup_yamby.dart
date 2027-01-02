part of 'external_backup_decoders.dart';

Future<List<Map>> _decodeYamby(Map root) async {
  final rows = <(String, String), Map<String, dynamic>>{};
  final others = <Map>[];
  var count = 0;
  void add(Object? value, [int depth = 0]) {
    if (depth > 10) throw const FormatException("配置层级过多");
    final item = _json(value);
    if (item is List) {
      for (final entry in item) {
        add(entry, depth + 1);
      }
      return;
    }
    if (item is! Map) return;
    if (item.isEmpty) return;
    if (++count > 300) throw const FormatException('备份条目过多');
    final fields = _credentials(item);
    final url = _url(fields);
    final user = _text(fields, 'username user').trim();
    if (url == null || user.isEmpty) {
      others.add(fields);
      return;
    }
    final target = rows.putIfAbsent((url, user), () => {});
    for (final e in fields.entries) {
      if (target[e.key] == null || target[e.key] == '') target[e.key] = e.value;
    }
  }

  final configs = root['configs'];
  if (configs is List) {
    if (configs.length > 100) throw const FormatException('备份条目过多');
    for (final entry in configs) {
      final item = _json(entry);
      if (item is String && item.isNotEmpty && root['from'] == 'Yamby') {
        throw const EncryptedBackupRequiredException(BackupFormat.yambyConfigs);
      }
      add(item);
    }
  }
  final servers = _json(root['servers']);
  if (servers is String && servers.isNotEmpty && count == 0) {
    throw const EncryptedBackupRequiredException(
      BackupFormat.yambyLegacyServers,
    );
  }
  add(servers);
  final prefs = _json(root['prefsNew']);
  final settings = prefs is Map ? _json(prefs['emby_setting']) : null;
  if (settings is Map) add(settings['savedServer']);
  return [...rows.values, ...others];
}
