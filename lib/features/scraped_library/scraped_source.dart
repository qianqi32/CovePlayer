import 'dart:io';
import 'dart:typed_data';

import '../library/android_document_tree_source.dart';
import '../library/local_media_source.dart';
import '../library/local_media_state_store.dart';
import '../library/media_source.dart';
import '../library/remote_media_connection.dart';
import '../library/smb_media_source_io.dart';
import '../library/webdav_media_source.dart';
import 'scraped_library_models.dart';

class ScrapedEntry {
  const ScrapedEntry(
    this.path,
    this.name,
    this.directory, [
    this.size = 0,
    this.modified,
  ]);
  final String path, name;
  final bool directory;
  final int size;
  final DateTime? modified;
}

class ScrapedSource {
  ScrapedSource(this.media);
  final MediaSource media;
  static Future<ScrapedSource> open(ScrapedLibraryConfig config) async {
    if (config.sourceRoot == '') throw StateError('请从资源页重新添加同名文件夹以关联媒体库');
    if (config.sourceKind == ScrapedSourceKind.local) {
      final root = config.sourceRoot ?? config.rootPath;
      final store = LocalMediaStateStore();
      if (root.startsWith('content://')) {
        final indexed = root == AndroidDocumentTreeSource.mediaStoreRoot;
        return ScrapedSource(
          AndroidDocumentTreeSource(
            treeUri: root,
            sourceId: indexed ? 'android-videos' : 'local-session',
            stateStore: store,
            mediaStoreView: indexed ? AndroidVideoView.tree : null,
          ),
        );
      }
      return ScrapedSource(
        LocalMediaSource(
          root: Directory(root),
          sourceId: 'local-session',
          stateStore: store,
        ),
      );
    }
    final connection = (await RemoteMediaConnectionStore().read())
        .where((c) => c.id == config.connectionId)
        .firstOrNull;
    if (connection == null) throw StateError('找不到媒体库连接，请检查资源设置');
    return ScrapedSource(
      config.sourceKind == ScrapedSourceKind.smb
          ? SmbMediaSource(connection: connection)
          : WebDavMediaSource(connection: connection),
    );
  }

  void dispose() {
    if (media case final DisposableMediaSource source) source.dispose();
  }

  static DateTime? _date(int? stamp) =>
      stamp == null ? null : DateTime.fromMillisecondsSinceEpoch(stamp);
  static DateTime? _httpDate(String? value) {
    if (value == null) return null;
    try {
      return HttpDate.parse(value).toLocal();
    } on HttpException {
      return null;
    }
  }

  static String _local(LocalMediaSource source, String path) {
    if (path.contains('\\') ||
        path.startsWith('/') ||
        path.split('/').contains('..')) {
      throw const FormatException('无效文件路径');
    }
    return '${source.rootPath}/$path';
  }

  Future<List<ScrapedEntry>> list(String folder) async {
    switch (media) {
      case LocalMediaSource source:
        final entries = <ScrapedEntry>[];
        await for (final item in Directory(
          _local(source, folder),
        ).list(followLinks: false)) {
          if (item is Link) continue;
          final stat = await item.stat();
          if (stat.type == FileSystemEntityType.notFound) {
            throw const FileSystemException('文件不可访问');
          }
          final name = item.path
              .split(Platform.pathSeparator)
              .last
              .split('/')
              .last;
          entries.add(
            ScrapedEntry(
              folder.isEmpty ? name : '$folder/$name',
              name,
              item is Directory,
              stat.size,
              stat.modified,
            ),
          );
        }
        return entries;
      case SmbMediaSource source:
        return [
          for (final e in await source.listFiles(folder))
            if (e.path != folder)
              ScrapedEntry(
                e.path,
                e.name,
                e.isDirectory,
                e.size,
                _date(e.lastModified),
              ),
        ];
      case WebDavMediaSource source:
        final parent = Uri.parse(folder);
        return [
          for (final e in await source.listFiles(folder))
            if (e.uri != parent &&
                e.uri.path.startsWith(parent.path) &&
                e.uri.path != parent.path)
              ScrapedEntry(
                e.uri.toString(),
                e.name,
                e.isDirectory,
                e.size ?? 0,
                _httpDate(e.lastModified),
              ),
        ];
      case AndroidDocumentTreeSource source:
        return [
          for (final e in await source.listFiles(
            folder.isEmpty ? null : folder,
          ))
            ScrapedEntry(
              e['uri'],
              e['name'],
              e['isDirectory'] == true,
              e['size'] ?? 0,
              _date(e['lastModified']),
            ),
        ];
      default:
        throw UnsupportedError('该媒体源暂不支持扫描');
    }
  }

  Future<Uint8List> _readLocal(
    LocalMediaSource source,
    String path,
    int limit,
  ) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in File(
      _local(source, path),
    ).openRead(0, limit + 1)) {
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  Future<Uint8List> read(String path, int limit) async {
    final List<int>? data = switch (media) {
      LocalMediaSource source => await _readLocal(source, path, limit),
      WebDavMediaSource source => await source.readFile(path, limit),
      SmbMediaSource source => await source.readFile(path, limit),
      AndroidDocumentTreeSource source => await source.readFile(path, limit),
      _ => null,
    };
    if (data == null || data.length > limit) {
      throw const FileSystemException('辅助文件不可读或过大');
    }
    return data is Uint8List ? data : Uint8List.fromList(data);
  }
}
