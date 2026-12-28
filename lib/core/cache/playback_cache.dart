import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';

import '../storage/app_data_directory.dart';
import '../storage/media_database.dart';

/// 仅管理应用生成的文件，用户导入的原件与下载目录不在清理范围内。
enum PlaybackFileCache {
  thumbnails('视频缩略图', 'cove_video_thumbnails'),
  subtitles('字幕转码', 'cove_subtitles'),
  apkUpdates('应用更新安装包', 'apk-updates'),
  danmaku('弹幕', 'danmaku/v1');

  const PlaybackFileCache(this.label, this.folder);
  final String label;
  final String folder;

  Stream<File> files() async* {
    final base = this == danmaku
        ? (await AppDataDirectory.shared.root()).cacheDirectory
        : await getTemporaryDirectory();
    final dir = Directory('${base.path}/$folder');
    if (!await dir.exists()) return;
    await for (final file in dir.list(followLinks: false)) {
      if (this == apkUpdates && file.path.endsWith('.part')) continue;
      if (file is File) yield file;
    }
  }

  Future<int> usage() async {
    var bytes = 0;
    await for (final file in files()) {
      bytes += await file.length();
    }
    return bytes;
  }

  Future<void> clear() async {
    await for (final file in files()) {
      try {
        await file.delete();
      } on FileSystemException {
        // 清理期间缓存可能已被其他任务移除。
        continue;
      }
    }
  }
}

class TranslationCache {
  static Future<MediaDatabase> _open() async {
    return MediaDatabase.open(
      await AppDataDirectory.shared.applicationSupportDirectory(),
    );
  }

  static Future<Map<String, String>> read(String track) async {
    final db = await _open();
    final rows = await db
        .customSelect(
          'SELECT cue, translation FROM translation_cache WHERE track = ?',
          variables: [Variable(track)],
        )
        .get();
    return {
      for (final row in rows)
        row.read<String>('cue'): row.read<String>('translation'),
    };
  }

  static Future<void> save(String track, Map<String, String> values) async {
    final db = await _open();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.batch((batch) {
      for (final entry in values.entries) {
        batch.customStatement(
          'INSERT OR REPLACE INTO translation_cache VALUES (?, ?, ?, ?)',
          [track, entry.key, entry.value, now],
        );
      }
    });
  }

  static Future<int> usage() async {
    final db = await _open();
    final row = await db
        .customSelect(
          'SELECT coalesce(sum(length(cast(translation AS BLOB))),0) AS bytes FROM translation_cache',
        )
        .getSingle();
    return row.read<int>('bytes');
  }

  static Future<void> clear() async =>
      (await _open()).customStatement('DELETE FROM translation_cache');
}
