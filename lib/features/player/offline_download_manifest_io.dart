import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../../core/network/cove_http_client.dart';
import '../../core/storage/app_data_directory.dart';
import '../../core/storage/media_database.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../library/media_image_request.dart';
import '../library/playback_media_source.dart';
import '../servers/server.dart';
import 'playback_target.dart';
import 'offline_download_manifest_models.dart';

class OfflineDownloadManifestStore {
  OfflineDownloadManifestStore({
    Future<Directory> Function()? applicationSupportDirectory,
  }) : _directory =
           (applicationSupportDirectory ??
           AppDataDirectory.shared.applicationSupportDirectory)();

  static final shared = OfflineDownloadManifestStore();

  static const _schemaVersion = 1;
  static const _fileName = 'offline_download_manifest_v1.json';
  static const _maximumBytes = 32 * 1024 * 1024;

  final Future<Directory> _directory;
  Future<void> _pendingWrite = Future.value();

  Future<OfflineDownloadManifestSnapshot> read() async {
    await _pendingWrite;
    try {
      return OfflineDownloadManifestSnapshot(entries: await _readEntries());
    } on Object {
      return const OfflineDownloadManifestSnapshot(
        entries: {},
        isCorrupted: true,
      );
    }
  }

  Future<void> put(OfflineDownloadManifestEntry entry) => _serialize(() async {
    final db = await _database();
    await db.put(_fileName, entry.downloadId, entry.toJson());
  });

  Future<void> remove(String downloadId) => _serialize(() async {
    final db = await _database();
    final directory = await _subtitleDirectory(downloadId);
    if (await directory.exists()) await directory.delete(recursive: true);
    await db.remove(_fileName, downloadId);
    for (final role in MediaImageRole.values) {
      final file = await _artFile(downloadId, role);
      if (await file.exists()) await file.delete();
    }
  });

  Future<File> _artFile(String id, MediaImageRole role) async {
    final key = base64Url.encode(utf8.encode(id));
    return File('${(await _directory).path}/offline_art/$key-${role.name}');
  }

  Future<Directory> _subtitleDirectory(String id) async => Directory(
    '${(await _directory).path}/offline_subtitles/${base64Url.encode(utf8.encode(id))}',
  );

  Future<void> pinSubtitles(
    OfflineDownloadManifestEntry entry,
    Server server,
    PlaybackMediaSource version,
    Map<String, String> headers,
  ) async {
    final tracks = const PlaybackResolver().downloadSubtitles(
      server,
      entry.item.id,
      version,
    );
    final directory = await _subtitleDirectory(entry.downloadId);
    var index = 0;
    for (final track in tracks) {
      final client = CoveNetworkSecurity.createClient();
      try {
        final request = http.Request('GET', track.url)
          ..followRedirects = false
          ..headers.addAll(headers);
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) throw HttpException('字幕请求失败');
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 8),
        )) {
          if (bytes.length + chunk.length > 16 * 1024 * 1024) {
            throw const FormatException('字幕过大');
          }
          bytes.add(chunk);
        }
        if (bytes.isEmpty) throw const FormatException('字幕为空');
        final label = base64Url.encode(
          utf8.encode(String.fromCharCodes(track.label.runes.take(40))),
        );
        await directory.create(recursive: true);
        final file = File('${directory.path}/${index++}.$label.${track.codec}');
        final temp = await File('${file.path}.part')
            .writeAsBytes(bytes.takeBytes());
        await temp.rename(file.path);
      } on Object catch (error) {
        debugPrint('未能保存外挂字幕 (${error.runtimeType})');
      } finally {
        client.close();
      }
    }
  }

  Future<List<ExternalSubtitle>> subtitles(String id) async {
    final directory = await _subtitleDirectory(id);
    if (!await directory.exists()) return [];
    final tracks = <ExternalSubtitle>[];
    await for (final file in directory.list(followLinks: false)) {
      if (file is! File) continue;
      final parts = file.uri.pathSegments.last.split('.');
      if (parts.length != 3) continue;
      try {
        tracks.add(
          ExternalSubtitle(
            url: file.uri,
            label: utf8.decode(base64Url.decode(parts[1])),
            codec: parts.last,
          ),
        );
      } on FormatException {
        debugPrint('离线字幕标签损坏');
      }
    }
    return tracks;
  }

  Future<void> pinArtwork(
    OfflineDownloadManifestEntry entry,
    Server server,
  ) async {
    final item = entry.item;
    final cache = CoveImageCacheManager.instance;
    for (final role in [
      if (item.type == 'Episode') MediaImageRole.episode,
      MediaImageRole.poster,
      MediaImageRole.detailHero,
      if (item.logoImageTag != null) MediaImageRole.logo,
    ]) {
      try {
        for (final quality in ImageQuality.values) {
          final request = role == MediaImageRole.logo
              ? MediaImageRequest.logo(server, item, quality: quality)
              : MediaImageRequest.bestAvailable(
                  server,
                  item,
                  landscape: role == MediaImageRole.detailHero,
                  role: role,
                  quality: quality,
                );
          final hit = await cache.getFileFromCache(request.cacheKey);
          if (hit == null) continue;
          final file = await _artFile(entry.downloadId, role);
          await file.parent.create(recursive: true);
          await hit.file.copy(file.path);
          break;
        }
      } on FileSystemException {
        // 缓存可能在读取时被清理，离线详情仍可显示文本。
        continue;
      }
    }
  }

  Future<List<Uint8List>> artwork(String id, {bool coverOnly = false}) async {
    final images = <Uint8List>[];
    final roles = coverOnly
        ? [
            MediaImageRole.episode,
            MediaImageRole.detailHero,
            MediaImageRole.poster,
          ]
        : MediaImageRole.values;
    for (final role in roles) {
      try {
        final file = await _artFile(id, role);
        if (await file.exists()) {
          images.add(await file.readAsBytes());
          if (coverOnly) break;
        }
      } on FileSystemException {
        continue;
      }
    }
    return images;
  }

  Future<void> _serialize(Future<void> Function() operation) {
    final result = _pendingWrite.then((_) => operation());
    _pendingWrite = result.catchError((Object _) {});
    return result;
  }

  Future<Map<String, OfflineDownloadManifestEntry>> _readEntries() async {
    final rows = await (await _database()).records(_fileName);
    return rows!.map(
      (id, value) => MapEntry(
        id,
        OfflineDownloadManifestEntry.fromJson(value as Map<String, dynamic>),
      ),
    );
  }

  Future<MediaDatabase> _database() async {
    final db = await MediaDatabase.open(await _directory);
    if (!await db.initialized(_fileName)) {
      final legacy = await _legacyEntries();
      await db.save(
        _fileName,
        legacy.map((id, entry) => MapEntry(id, entry.toJson())),
        migrate: true,
      );
    }
    return db;
  }

  Future<Map<String, OfflineDownloadManifestEntry>> _legacyEntries() async {
    final file = await _file();
    if (!await file.exists()) return {};
    if (await file.length() > _maximumBytes) {
      throw const FormatException('Offline download manifest is too large.');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map || decoded['schemaVersion'] != _schemaVersion) {
      throw const FormatException('Unsupported offline download manifest.');
    }
    final rawEntries = decoded['entries'];
    if (rawEntries is! List) {
      throw const FormatException('Invalid offline download manifest.');
    }
    final entries = <String, OfflineDownloadManifestEntry>{};
    for (final raw in rawEntries) {
      if (raw is! Map) {
        throw const FormatException('Invalid offline download manifest.');
      }
      final entry = OfflineDownloadManifestEntry.fromJson(
        Map<String, dynamic>.from(raw),
      );
      if (entries.containsKey(entry.downloadId)) {
        throw const FormatException(
          'Duplicate offline download manifest entry.',
        );
      }
      entries[entry.downloadId] = entry;
    }
    return entries;
  }

  Future<File> _file() async {
    final directory = await _directory;
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }
}
