import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/storage/app_data_directory.dart';
import '../../core/storage/media_database.dart';
import 'scraped_library_models.dart';

class ScrapedLibraryStore {
  ScrapedLibraryStore(this.db);
  final MediaDatabase db;
  Future<int> workCount() async =>
      (await db
              .customSelect('SELECT COUNT(*) AS total FROM scraped_works')
              .getSingle())
          .read<int>('total');
  static final revision = ValueNotifier(0);
  static Future<ScrapedLibraryStore> open() async => ScrapedLibraryStore(
    await MediaDatabase.open(
      await AppDataDirectory.shared.applicationSupportDirectory(),
    ),
  );
  Future<List<T>> _read<T>(
    String sql,
    List<String> values,
    T Function(Json) decode,
  ) async {
    final rows = await db
        .customSelect(sql, variables: values.map((v) => Variable(v)).toList())
        .get();
    return [
      for (final row in rows)
        decode(jsonDecode(row.read<String>('payload')) as Json),
    ];
  }

  Future<List<ScrapedLibraryConfig>> libraries() => _read(
    'SELECT payload FROM scraped_libraries ORDER BY rowid',
    [],
    ScrapedLibraryConfig.fromJson,
  );
  Future<ScrapedLibraryConfig?> library(String id) async => (await _read(
    'SELECT payload FROM scraped_libraries WHERE id=?',
    [id],
    ScrapedLibraryConfig.fromJson,
  )).firstOrNull;
  Future<List<ScrapedWork>> works(String id) => _read(
    'SELECT payload FROM scraped_works WHERE library_id=?',
    [id],
    ScrapedWork.fromJson,
  );
  Future<List<ScrapedWork>> search(String term) => _read(
    "SELECT payload FROM scraped_works WHERE instr(lower(json_extract(payload,'\$.title')), lower(?))>0 OR instr(lower(json_extract(payload,'\$.originalTitle')),lower(?))>0",
    [term, term],
    ScrapedWork.fromJson,
  );
  Future<List<ScrapedMediaFile>> files(String id, {String? workId}) => _read(
    'SELECT payload FROM scraped_files WHERE library_id=? ${workId == null ? '' : 'AND work_id=?'} ORDER BY source_path',
    [id, ?workId],
    ScrapedMediaFile.fromJson,
  );
  Future<List<ScrapedFolderRule>> rules(String id) => _read(
    'SELECT payload FROM scraped_folder_rules WHERE library_id=?',
    [id],
    ScrapedFolderRule.fromJson,
  );
  Future<void> restoreDefinition(
    ScrapedLibraryConfig config,
    List<ScrapedFolderRule> rules,
  ) async {
    await db.transaction(() async {
      final current = await library(config.id);
      if (current != null && current.sourceKind != config.sourceKind) {
        throw const FormatException('媒体库来源冲突');
      }
      await db.customStatement(
        'INSERT INTO scraped_libraries VALUES (?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
        [config.id, jsonEncode(config)],
      );
      await db.customStatement(
        'DELETE FROM scraped_folder_rules WHERE library_id=?',
        [config.id],
      );
      for (final rule in rules) {
        await db.customStatement(
          'INSERT INTO scraped_folder_rules VALUES (?,?,?)',
          [config.id, rule.folderPath, jsonEncode(rule)],
        );
      }
    });
    revision.value++;
  }

  Future<ScrapedLibraryConfig> editSettings(
    ScrapedLibraryConfig original,
    ScrapedLibraryConfig edited,
  ) async {
    final saved = await db.transaction(() async {
      final latest = await library(original.id);
      if (latest == null) throw StateError('媒体库已移除');
      final before = original.toJson();
      final merged = latest.toJson();
      for (final entry in edited.toJson().entries) {
        if (before[entry.key] != entry.value) merged[entry.key] = entry.value;
      }
      final result = ScrapedLibraryConfig.fromJson(merged);
      await db.customStatement(
        'UPDATE scraped_libraries SET payload=? WHERE id=?',
        [jsonEncode(result), original.id],
      );
      return result;
    });
    revision.value++;
    return saved;
  }

  Future<void> save(ScrapedLibraryConfig config) async {
    await db.customStatement(
      'INSERT INTO scraped_libraries VALUES (?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
      [config.id, jsonEncode(config)],
    );
    revision.value++;
  }

  // 完整遍历成功后一次提交增量；取消、权限丢失和目录读取失败均不会清理旧索引。
  Future<void> apply(
    ScrapedLibraryConfig config, {
    required Iterable<ScrapedWork> works,
    required Iterable<ScrapedMediaFile> files,
    Iterable<String> removed = const [],
    ScrapedFolderRule? rule,
    bool scanned = false,
  }) async {
    final id = config.id;
    await db.transaction(() async {
      final current = await library(id);
      if (current == null) throw StateError('媒体库已移除');
      if (jsonEncode(current) != jsonEncode(config)) {
        throw StateError('媒体库已发生变化，请刷新后重试');
      }
      await db.batch((batch) {
        if (rule != null) {
          if (rule.libraryId != id) throw ArgumentError('规则不属于该媒体库');
          batch.customStatement(
            'INSERT OR REPLACE INTO scraped_folder_rules VALUES (?,?,?)',
            [id, rule.folderPath, jsonEncode(rule)],
          );
        }
        for (final path in removed) {
          batch.customStatement(
            'DELETE FROM scraped_files WHERE library_id=? AND source_path=?',
            [id, path],
          );
        }
        for (final work in works) {
          if (work.libraryId != id) throw ArgumentError('作品不属于该媒体库');
          batch.customStatement(
            'INSERT INTO scraped_works VALUES (?,?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload WHERE library_id=excluded.library_id',
            [work.id, id, jsonEncode(work)],
          );
        }
        for (final file in files) {
          if (file.libraryId != id) throw ArgumentError('文件不属于该媒体库');
          batch.customStatement(
            'INSERT INTO scraped_files VALUES (?,?,?,?,?) ON CONFLICT(library_id,source_path) DO UPDATE SET id=excluded.id,work_id=excluded.work_id,payload=excluded.payload',
            [file.id, id, file.workId, file.sourcePath, jsonEncode(file)],
          );
        }
      });
      await db.customStatement(
        'DELETE FROM scraped_works WHERE library_id=? AND NOT EXISTS (SELECT 1 FROM scraped_files WHERE work_id=scraped_works.id)',
        [id],
      );
      final counts = await db
          .customSelect(
            "SELECT json_extract(payload,'\$.matchStatus') AS status,count(*) AS total FROM scraped_works WHERE library_id=? GROUP BY status",
            variables: [Variable(id)],
          )
          .get();
      final totals = {
        for (final row in counts)
          row.read<String>('status'): row.read<int>('total'),
      };
      final updated = {
        ...current.toJson(),
        'itemCount': totals.values.fold<int>(0, (a, b) => a + b),
        'unmatchedCount': totals['unmatched'] ?? 0,
        'conflictCount': totals['conflict'] ?? 0,
        if (scanned) 'lastScannedAt': DateTime.now().millisecondsSinceEpoch,
      };
      await db.customStatement(
        'UPDATE scraped_libraries SET payload=? WHERE id=?',
        [jsonEncode(updated), id],
      );
    });
    revision.value++;
  }

  Future<void> remove(String id) async {
    await db.transaction(() async {
      for (final table in [
        'scraped_files',
        'scraped_works',
        'scraped_folder_rules',
      ]) {
        await db.customStatement('DELETE FROM $table WHERE library_id=?', [id]);
      }
      await db.customStatement('DELETE FROM scraped_libraries WHERE id=?', [
        id,
      ]);
    });
    revision.value++;
  }
}
