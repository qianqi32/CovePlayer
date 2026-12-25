import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'app_data_directory.dart';

Future<Directory> _directory(String key) async {
  final root = await AppDataDirectory.shared.applicationSupportDirectory();
  final name = md5.convert(utf8.encode(key));
  return Directory('${root.path}/playback_records/$name');
}

int _bucket(String id, int shards) =>
    md5.convert(utf8.encode(id)).bytes.first % shards;

Future<Map<String, dynamic>?> read(String key, int shards) async {
  final dir = await _directory(key);
  if (!await File('${dir.path}/ready').exists()) return null;
  final rows = <String, dynamic>{};
  await for (final file in dir.list(followLinks: false)) {
    if (file is File && file.path.endsWith('.json')) {
      rows.addAll(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    }
  }
  return rows;
}

Future<void> write(
  String key,
  Map<String, dynamic> rows,
  int shards, {
  String? changed,
}) async {
  final dir = await _directory(key);
  await dir.create(recursive: true);
  final marker = File('${dir.path}/ready');
  final initialized = await marker.exists();
  final bucket = changed == null || !initialized
      ? null
      : _bucket(changed, shards);
  final parts = <int, Map<String, dynamic>>{};
  for (final entry in rows.entries) {
    final index = shards == 1 ? 0 : _bucket(entry.key, shards);
    if (bucket == null || bucket == index) {
      (parts[index] ??= {})[entry.key] = entry.value;
    }
  }
  for (var i = 0; i < shards; i++) {
    if (bucket != null && bucket != i) continue;
    final file = File('${dir.path}/$i.json');
    if (!parts.containsKey(i)) {
      if (await file.exists()) await file.delete();
      continue;
    }
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(parts[i]), flush: true);
    await temporary.rename(file.path);
  }
  if (!initialized) await marker.create();
}
