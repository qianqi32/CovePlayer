import 'dart:convert';

import '../library/remote_media_connection.dart';
import 'scraped_library_models.dart';
import 'scraped_library_store.dart';

String _movePath(String path, String from, String to) {
  if (path == from) return to;
  final prefix = from.endsWith('/') ? from : '$from/';
  if (!path.startsWith(prefix)) throw StateError('索引路径超出媒体库范围');
  final relative = path.substring(prefix.length);
  if (relative.startsWith('/') || relative.split('/').contains('..')) {
    throw StateError('索引路径无效');
  }
  return to.endsWith('/') ? '$to$relative' : '$to/$relative';
}

ScrapedLibraryConfig relinkTarget(
  ScrapedLibraryConfig current,
  RemoteMediaConnection connection,
) {
  final root = switch ((current.sourceKind, connection.protocol)) {
    (ScrapedSourceKind.smb, RemoteMediaProtocol.smb) =>
      connection.normalizedSmbRoot,
    (ScrapedSourceKind.webdav, RemoteMediaProtocol.webDav) =>
      connection.webDavRoot.toString(),
    _ => throw StateError('请选择相同协议的连接'),
  };
  final old = current.sourceRoot;
  if (old == null || old.isEmpty) throw StateError('请从资源页重新添加同名文件夹');
  return ScrapedLibraryConfig.fromJson({
    ...current.toJson(),
    'sourceRoot': root,
    'rootPath': _movePath(current.rootPath, old, root),
    'connectionId': connection.id,
  });
}

extension ScrapedRelink on ScrapedLibraryStore {
  Future<void> relink(
    ScrapedLibraryConfig previous,
    RemoteMediaConnection connection,
  ) async {
    final next = relinkTarget(previous, connection);
    final id = previous.id;
    String move(String path) =>
        _movePath(path, previous.rootPath, next.rootPath);
    await db.transaction(() async {
      if (jsonEncode(await library(id)) != jsonEncode(previous)) {
        throw StateError('媒体库已发生变化，请刷新后重试');
      }
      if (next.rootPath != previous.rootPath) {
        final entries = await files(id);
        final titles = await works(id);
        final mappings = await rules(id);
        // 根路径可能互相嵌套，事务中先移出旧键，再按新键写回，保留原文件和作品 ID。
        await db.customStatement(
          'DELETE FROM scraped_files WHERE library_id=?',
          [id],
        );
        await db.customStatement(
          'DELETE FROM scraped_folder_rules WHERE library_id=?',
          [id],
        );
        await db.batch((batch) {
          for (final file in entries) {
            final data = file.toJson();
            for (final key in [
              'sourcePath',
              'folderPath',
              'playPath',
              'playFolder',
            ]) {
              if (data[key] case final String path) data[key] = move(path);
            }
            data['metadataStamp'] = null;
            batch.customStatement(
              'INSERT INTO scraped_files VALUES (?,?,?,?,?)',
              [file.id, id, file.workId, data['sourcePath'], jsonEncode(data)],
            );
          }
          for (final work in titles) {
            final data = work.toJson();
            for (final key in ['localPosterPath', 'localBackdropPath']) {
              if (data[key] case final String path) data[key] = move(path);
            }
            batch.customStatement(
              'UPDATE scraped_works SET payload=? WHERE library_id=? AND id=?',
              [jsonEncode(data), id, work.id],
            );
          }
          for (final rule in mappings) {
            final path = move(rule.folderPath);
            batch.customStatement(
              'INSERT INTO scraped_folder_rules VALUES (?,?,?)',
              [
                id,
                path,
                jsonEncode({...rule.toJson(), 'folderPath': path}),
              ],
            );
          }
        });
      }
      await db.customStatement(
        'UPDATE scraped_libraries SET payload=? WHERE id=?',
        [jsonEncode(next), id],
      );
    });
    ScrapedLibraryStore.revision.value++;
  }
}
