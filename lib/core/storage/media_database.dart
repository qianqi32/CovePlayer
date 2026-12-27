import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../../features/scraped_library/scraped_schema.dart';

/// 每个应用数据目录一个连接，便携版和安装版互相隔离。
class MediaDatabase extends GeneratedDatabase {
  MediaDatabase._(File file) : super(NativeDatabase.createInBackground(file));

  static final _instances = <String, MediaDatabase>{};
  static Future<MediaDatabase> open(Directory root) async {
    await root.create(recursive: true);
    final file = File('${root.absolute.path}/cove_media.sqlite');
    return _instances.putIfAbsent(file.path, () => MediaDatabase._(file));
  }

  @override
  int get schemaVersion => 4;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      // 空集合也必须有迁移标记，否则清空后会重新导入旧记录。
      await customStatement(
        'CREATE TABLE IF NOT EXISTS collections (scope TEXT PRIMARY KEY)',
      );
      await customStatement('''CREATE TABLE IF NOT EXISTS records (
      scope TEXT NOT NULL, id TEXT NOT NULL, payload TEXT NOT NULL,
      PRIMARY KEY (scope, id)) WITHOUT ROWID''');
      await customStatement('''CREATE TABLE IF NOT EXISTS snapshots (
      server TEXT NOT NULL, account TEXT NOT NULL, resource TEXT NOT NULL,
      saved INTEGER NOT NULL, payload TEXT NOT NULL,
      PRIMARY KEY (server, account, resource)) WITHOUT ROWID''');
      await customStatement(
        'CREATE INDEX IF NOT EXISTS snapshots_saved ON snapshots(saved)',
      );
      await _createWatchTables();
      await _createTranslationCache();
      await createScrapedSchema(customStatement);
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) await _createWatchTables();
      if (from < 3) await _createTranslationCache();
      if (from < 4) await createScrapedSchema(customStatement);
    },
  );

  Future<void> _createTranslationCache() => customStatement('''
    CREATE TABLE IF NOT EXISTS translation_cache (
      track TEXT, cue TEXT, translation TEXT NOT NULL, saved INTEGER NOT NULL,
      PRIMARY KEY(track, cue)) WITHOUT ROWID''');

  Future<void> _createWatchTables() async {
    await customStatement(
      '''CREATE TABLE IF NOT EXISTS watch_stats_media (
      id TEXT PRIMARY KEY, title TEXT, kind TEXT, resource_id TEXT, snapshot TEXT, updated_at INTEGER)''',
    );
    await customStatement('''CREATE TABLE IF NOT EXISTS watch_stats_sessions (
      id TEXT PRIMARY KEY, media_id TEXT, started_at INTEGER, updated_at INTEGER,
      position_ms INTEGER, duration_ms INTEGER, sequence INTEGER)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS watch_stats_time (
      session_id TEXT, day TEXT, hour INTEGER, effective_ms INTEGER, last_at INTEGER,
      position_ms INTEGER, PRIMARY KEY(session_id,day,hour))''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_watch_stats_day ON watch_stats_time(day,hour)',
    );
  }

  Future<bool> initialized(String scope) async =>
      (await customSelect(
        'SELECT 1 FROM collections WHERE scope = ?',
        variables: [Variable(scope)],
      ).getSingleOrNull()) !=
      null;

  Future<Map<String, dynamic>?> records(String scope) async {
    if (!await initialized(scope)) return null;
    final rows = await customSelect(
      'SELECT id, payload FROM records WHERE scope = ?',
      variables: [Variable(scope)],
    ).get();
    return {
      for (final row in rows)
        row.read<String>('id'): jsonDecode(row.read<String>('payload')),
    };
  }

  Future<void> save(
    String scope,
    Map<String, dynamic> rows, {
    String? changed,
    bool migrate = false,
  }) => transaction(() async {
    final exists = await initialized(scope);
    if (migrate && exists) return;
    if (!exists) {
      await customStatement('INSERT INTO collections VALUES (?)', [scope]);
    }
    if (changed != null && exists) {
      if (rows.containsKey(changed)) {
        await put(scope, changed, rows[changed]);
      } else {
        await remove(scope, changed);
      }
      return;
    }
    await customStatement('DELETE FROM records WHERE scope = ?', [scope]);
    if (rows.isNotEmpty) {
      await batch((b) {
        for (final entry in rows.entries) {
          b.customStatement('INSERT INTO records VALUES (?, ?, ?)', [
            scope,
            entry.key,
            jsonEncode(entry.value),
          ]);
        }
      });
    }
  });

  Future<void> put(String scope, String id, Object? data) => customStatement(
    'INSERT OR REPLACE INTO records VALUES (?, ?, ?)',
    [scope, id, jsonEncode(data)],
  );

  Future<void> remove(String scope, String id) => customStatement(
    'DELETE FROM records WHERE scope = ? AND id = ?',
    [scope, id],
  );

  Future<Map<String, dynamic>?> snapshot(
    String server,
    String account,
    String resource,
    Duration? age,
  ) async {
    final row = await customSelect(
      'SELECT saved, payload FROM snapshots WHERE server=? AND account=? AND resource=?',
      variables: [Variable(server), Variable(account), Variable(resource)],
    ).getSingleOrNull();
    if (row == null) return null;
    if (age != null &&
        row.read<int>('saved') <
            DateTime.now().subtract(age).millisecondsSinceEpoch) {
      await customStatement(
        'DELETE FROM snapshots WHERE server=? AND account=? AND resource=? AND saved=?',
        [server, account, resource, row.read<int>('saved')],
      );
      return null;
    }
    return jsonDecode(row.read<String>('payload')) as Map<String, dynamic>;
  }

  Future<void> expire(Duration age) => customStatement(
    'DELETE FROM snapshots WHERE saved < ?',
    [DateTime.now().subtract(age).millisecondsSinceEpoch],
  );

  Future<void> writeSnapshot(
    String server,
    String account,
    String resource,
    DateTime saved,
    Map<String, dynamic> data, {
    bool migrate = false,
  }) => customStatement(
    'INSERT OR ${migrate ? "IGNORE" : "REPLACE"} INTO snapshots VALUES (?, ?, ?, ?, ?)',
    [server, account, resource, saved.millisecondsSinceEpoch, jsonEncode(data)],
  );
}
