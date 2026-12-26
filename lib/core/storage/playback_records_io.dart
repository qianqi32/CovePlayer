import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'app_data_directory.dart';
import 'media_database.dart';

Future<MediaDatabase> _database() async => MediaDatabase.open(
  await AppDataDirectory.shared.applicationSupportDirectory(),
);

Future<Map<String, dynamic>?> read(String key) async {
  final db = await _database();
  final current = await db.records(key);
  if (current != null) return current;
  final root = await AppDataDirectory.shared.applicationSupportDirectory();
  final name = md5.convert(utf8.encode(key));
  final dir = Directory('${root.path}/playback_records/$name');
  if (!await File('${dir.path}/ready').exists()) return null;
  final rows = <String, dynamic>{};
  await for (final file in dir.list(followLinks: false)) {
    if (file is File && file.path.endsWith('.json')) {
      rows.addAll(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    }
  }
  await db.save(key, rows, migrate: true);
  return db.records(key);
}

Future<void> write(
  String key,
  Map<String, dynamic> rows, {
  String? changed,
}) async {
  await (await _database()).save(key, rows, changed: changed);
}
