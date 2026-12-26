import 'dart:convert';
import 'dart:io';

import '../domain/server.dart';
import '../storage/media_database.dart';
import '../storage/app_data_directory.dart';

class MediaSnapshotStore {
  MediaSnapshotStore({
    Future<Directory> Function()? applicationSupportDirectory,
  }) : _applicationSupportDirectory =
           applicationSupportDirectory ??
           AppDataDirectory.shared.applicationSupportDirectory;

  static const _schemaVersion = 1;
  static final _opening = <String, Future<MediaDatabase>>{};
  static bool _cacheEnabled = true;
  static Duration? _maximumAge = const Duration(days: 30);

  static void configure({
    required bool enabled,
    required Duration? maximumAge,
  }) {
    _cacheEnabled = enabled;
    _maximumAge = maximumAge;
  }

  final Future<Directory> Function() _applicationSupportDirectory;

  Future<MediaDatabase> _database() async {
    final root = await _applicationSupportDirectory();
    final path = root.absolute.path;
    return _opening.putIfAbsent(
      path,
      () => _migrate(root).catchError((Object error) {
        _opening.remove(path);
        throw error;
      }),
    );
  }

  Future<MediaDatabase> _migrate(Directory root) async {
    final db = await MediaDatabase.open(root);
    const marker = 'browse-snapshots/v1';
    if (!await db.initialized(marker)) {
      final files = await _legacyFiles().toList();
      if (files.isNotEmpty) {
        files.sort((a, b) {
          if (a.path.endsWith('.json') != b.path.endsWith('.json')) {
            return a.path.endsWith('.json') ? -1 : 1;
          }
          return b.path.compareTo(a.path);
        });
        for (final file in files) {
          try {
            final row = jsonDecode(await file.readAsString());
            if (row is! Map ||
                row['schemaVersion'] != _schemaVersion ||
                row['serverId'] is! String ||
                row['userId'] is! String ||
                row['resourceKey'] is! String ||
                row['payload'] is! Map<String, dynamic>) {
              continue;
            }
            final saved = DateTime.tryParse(row['savedAt'].toString());
            if (saved == null) continue;
            await db.writeSnapshot(
              row['serverId'],
              row['userId'],
              row['resourceKey'],
              saved,
              row['payload'],
              migrate: true,
            );
          } on FormatException {
            // 损坏的缓存仍可从服务器重新获取。
            continue;
          }
        }
      }
      await db.save(marker, {}, migrate: true);
    }
    final age = _maximumAge;
    if (age != null) await db.expire(age);
    return db;
  }

  Future<Map<String, dynamic>?> read(Server server, String resourceKey) async {
    if (!_cacheEnabled) return null;
    return (await _database()).snapshot(
      server.id,
      server.userId,
      resourceKey,
      _maximumAge,
    );
  }

  Future<void> write(
    Server server,
    String resourceKey,
    Map<String, dynamic> payload,
  ) async {
    if (!_cacheEnabled) return;
    await (await _database()).writeSnapshot(
      server.id,
      server.userId,
      resourceKey,
      DateTime.now(),
      payload,
    );
  }

  Future<void> remove(Server server, String resourceKey) async {
    await (await _database()).customStatement(
      'DELETE FROM snapshots WHERE server=? AND account=? AND resource=?',
      [server.id, server.userId, resourceKey],
    );
  }

  Future<int> cacheSizeBytes() async {
    final db = await _database();
    final age = _maximumAge;
    if (age != null) await db.expire(age);
    final row = await db
        .customSelect(
          'SELECT COALESCE(SUM(length(CAST(payload AS BLOB))), 0) AS bytes FROM snapshots',
        )
        .getSingle();
    var bytes = row.read<int>('bytes');
    await for (final file in _legacyFiles()) {
      bytes += await file.length();
    }
    return bytes;
  }

  Stream<File> _legacyFiles() async* {
    final root = await _applicationSupportDirectory();
    final directory = Directory('${root.path}/browse-snapshots/v1');
    if (!await directory.exists()) return;
    await for (final entry in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entry is File &&
          (entry.path.endsWith('.json') || entry.path.endsWith('.bak'))) {
        yield entry;
      }
    }
  }

  Future<void> clear() async {
    await (await _database()).customStatement('DELETE FROM snapshots');
    await for (final file in _legacyFiles()) {
      await file.delete();
    }
  }
}
