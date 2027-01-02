import 'dart:convert';

import 'batch_server_import.dart';
import 'external_backup_crypto.dart';
import 'server.dart';
import 'server_import_link.dart';

part 'external_backup_yamby.dart';
part 'external_backup_players.dart';

Object? _json(Object? v) {
  if (v is! String || !RegExp(r'^\s*[\[{]').hasMatch(v)) return v;
  return jsonDecode(v);
}

Future<void> decodeExternalBackup(
  Object? value,
  List<BatchServerParseResult> results,
  Map<BackupFormat, BackupRule> rules,
) async {
  if (value is Map && value['magic'] == 'WWPLAYER_WEBDAV_CONFIG_V2') {
    _wwServers(value, results);
    return;
  }
  if (value is List &&
      value.any(
        (row) =>
            row is Map &&
            row.containsKey('DetailJson') &&
            row.containsKey('Type'),
      )) {
    _rodelServers(value, results);
    return;
  }
  if (value is Map) {
    if (value['configs'] is List && value['_key'] is String) {
      final key = base64.decode(value['_key']);
      if (key.length != 32 || (value['configs'] as List).length > 100) {
        throw const FormatException('无效的互通配置');
      }
      for (final entry in value['configs']) {
        if (results.length >= 100) throw const FormatException('备份条目过多');
        try {
          final decoded = await decodeCbc(
            base64.decode(entry),
            key,
            key.sublist(0, 16),
          );
          if (decoded is! Map) throw const FormatException();
          final draft = _draft(decoded, results.length + 1);
          if (draft == null) throw const FormatException();
          results.add(BatchServerParseResult(draft: draft));
        } catch (_) {
          results.add(const BatchServerParseResult(error: '互通配置损坏，已跳过'));
        }
      }
      return;
    }
    final root = Map<String, dynamic>.from(value);
    BackupFormat? kind;
    List<String> keys = [];
    if (root['encrypted_data'] is String) {
      kind = BackupFormat.capyEncrypted;
      keys = ['encrypted_data'];
    } else if (root['version'].toString() == '3' &&
        (root.containsKey('data') || root.containsKey('serversData'))) {
      kind = BackupFormat.hillsV3;
      keys = ['data', 'serversData'];
    } else if (root['from'] == 'Yamby' ||
        root.containsKey('prefsNew') ||
        root['configs'] is List &&
            (root['configs'] as List).any((v) => v is Map)) {
      final rows = await _decodeYamby(root, rules, results);
      _collect(rows, 0, results);
      return;
    }
    for (final key in keys) {
      final encoded = _json(root[key]);
      if (encoded is! String || encoded.isEmpty) {
        root[key] = encoded;
        continue;
      }
      final rule = rules[kind];
      if (rule == null) throw EncryptedBackupRequiredException(kind!);
      try {
        root[key] = await rule.decode(encoded);
      } catch (_) {
        throw EncryptedBackupRequiredException(kind!);
      }
    }
    value = kind == BackupFormat.capyEncrypted ? root['encrypted_data'] : root;
  }
  _collect(value, 0, results);
}

void _collect(Object? node, int depth, List<BatchServerParseResult> results) {
  if (depth > 10 || results.length >= 100) {
    throw const FormatException('配置层级或条目过多');
  }
  if (node is List) {
    for (final child in node) {
      _collect(child, depth + 1, results);
    }
    return;
  }
  if (node is! Map) return;
  final secondary = _json(node['serversData']);
  final primary = _json(node['data']);
  if (primary is List && secondary is Map && secondary['servers'] is List) {
    _collect(_merge(primary, secondary['servers']), depth + 1, results);
    return;
  }
  final server = _draft(node, results.length + 1);
  if (server != null) {
    results.add(BatchServerParseResult(draft: server));
    return;
  }
  for (final entry in node.entries) {
    final child = entry.key == 'serversData'
        ? secondary
        : entry.key == 'data'
        ? primary
        : entry.value;
    if (child is List || child is Map) _collect(child, depth + 1, results);
  }
}

Map<String, dynamic> _fields(Map m) => {
  for (final e in m.entries)
    e.key.toString().toLowerCase().replaceAll('_', ''): e.value,
};
String _text(Map m, String keys) {
  for (final k in keys.split(' ')) {
    final v = m[k];
    if ((v is String || v is num) && v.toString().isNotEmpty) {
      return v.toString();
    }
  }
  return '';
}

String? _url(Map m) {
  var raw = _text(
    m,
    'serverurl baseurl address url host hostname serveraddress server href uri routingurl serverroutingurl',
  );
  if (raw.isEmpty) return null;
  if (!raw.contains('://')) {
    final secure =
        [
          'https',
          'ssl',
          'usessl',
        ].any((k) => {true, 1, '1', 'true'}.contains(m[k])) ||
        m['protocol'] == 'https';
    raw = '${secure ? "https" : "http"}://$raw';
  }
  final path = _text(m, 'path basepath');
  final url = serverImportUrl(
    raw,
    port: m['port']?.toString(),
    path: path.isEmpty ? null : path,
  );
  return url == null ? null : ImportRoutes.normalize(url);
}

List<Map> _merge(List data, List metadata) {
  if (data.length > 100 || metadata.length > 100) {
    throw const FormatException('条目过多');
  }
  final extra = metadata.whereType<Map>().map(_fields).toList();
  final rows = <Map>[];
  for (final m in data.whereType<Map>().map(_fields)) {
    final url = _url(m);
    final user = _text(m, 'username user');
    var index = extra.indexWhere(
      (x) =>
          url != null &&
          user.isNotEmpty &&
          _url(x) == url &&
          _text(x, 'username user') == user,
    );
    if (index < 0 && m['orderindex'] != null) {
      index = extra.indexWhere(
        (x) =>
            x['orderindex'] == m['orderindex'] &&
            (_url(x) == null || url == null || _url(x) == url) &&
            (_text(x, 'username user').isEmpty ||
                user.isEmpty ||
                _text(x, 'username user') == user),
      );
    }
    final other = index < 0 ? {} : extra.removeAt(index);
    rows.add({
      ...other,
      for (final e in m.entries)
        if (e.value != null && e.value != '') e.key: e.value,
      'isprivate': _flag(m['isprivate']) || _flag(other['isprivate']),
    });
  }
  return [...rows, ...extra];
}

bool _flag(Object? v) => v == true || v == 1 || v == '1' || v == 'true';
List<String> _ids(Object? raw) {
  final list = _json(raw);
  if (list is! List) return [];
  return [
    for (final e in list)
      if (e is Map)
        _text(_fields(e), 'id libraryid itemid')
      else if (e is String || e is int)
        e.toString(),
  ];
}

ServerKind _kind(Map m) {
  if (_flag(m['isjellyfin'])) return ServerKind.jellyfin;
  final name = _text(m, 'type servertype kind protocol').toLowerCase();
  return ServerKind.values.where((k) => k.name == name).firstOrNull ??
      ServerKind.emby;
}

List<ServerRoutePreference> _lines(Map m) {
  final rows = <ServerRoutePreference>[];
  final selected = m['selectedserverroutingid']?.toString();
  for (final key in [
    'serverroutinglist',
    'routes',
    'backuproutes',
    'lines',
    'addresses',
    'urls',
    'serverurls',
    'connections',
    'domains',
  ]) {
    final list = _json(m[key]);
    if (list is! List) continue;
    for (final item in list) {
      final fields = item is Map ? _fields(item) : {'url': item};
      final url = _url({
        ...fields,
        if (item is String && !item.contains('://')) ...{
          'port': m['port'],
          'path': m['path'],
          'https': m['https'],
          'ssl': m['ssl'],
        },
      });
      if (url == null) continue;
      final route = ServerRoutePreference(
        url: url,
        name: _text(
          fields,
          'name title label servername routingname serverroutingname linename',
        ),
      );
      if (selected != null &&
          _text(fields, 'id routingid serverroutingid') == selected) {
        rows.insert(0, route);
      } else {
        rows.add(route);
      }
    }
  }
  return rows;
}

BatchServerDraft? _draft(Map node, int line) {
  final m = _credentials(node);
  final auth = _json(m['authenticatejson']);
  final login = auth is Map ? _fields(auth) : {};
  final account = login['user'] is Map ? _fields(login['user']) : {};
  final username = _text(m, 'username user account loginname');
  final explicit = _text(m, 'accesstoken token');
  final token = explicit.isEmpty ? _text(login, 'accesstoken token') : explicit;
  if (username.isEmpty && token.isEmpty) return null;
  final lines = _lines(m);
  final primary = _url(m);
  if (primary == null &&
      _text(
        m,
        'serverurl baseurl address url host hostname serveraddress server href uri',
      ).isNotEmpty) {
    throw const FormatException('主线路无效');
  }
  final url = primary ?? lines.firstOrNull?.url;
  if (url == null) return null;
  final routes = ImportRoutes(url);
  for (final route in lines) {
    routes.add(route.url, route.name);
  }
  final userId = _text(m, 'userid');
  return BatchServerDraft(
    line: line,
    url: url,
    kind: _kind(m),
    username: username.isEmpty ? _text(account, 'name') : username,
    password: _text(m, 'password passwd pwd pass'),
    accessToken: token,
    userId: userId.isEmpty ? _text(account, 'id') : userId,
    displayName: _text(m, 'displayname name servername'),
    remark: _text(m, 'remark note'),
    iconUrl: importIcon(_text(m, 'iconurl icon serverlogoimageurl')),
    isPrivate: _flag(m['isprivate']),
    hiddenLibraryIds: _ids(m['hidelibrarylist'] ?? m['hiddenlibraryids']),
    libraryOrder: _ids(m['libraryorderindexlist'] ?? m['libraryorder']),
    routes: routes.urls,
    namedRoutes: routes.named,
  );
}

Map<String, dynamic> _credentials(Map node) {
  final fields = _fields(node);
  final auth = _json(fields['authorization']);
  if (auth is Map) {
    final nested = _fields(auth);
    for (final k in ['username', 'userid', 'accesstoken']) {
      if (_text(fields, k).isEmpty && nested[k] != null) fields[k] = nested[k];
    }
  }
  final ext = fields['linplayer'];
  if (ext is Map) fields.addAll(_fields(ext));
  return fields;
}
