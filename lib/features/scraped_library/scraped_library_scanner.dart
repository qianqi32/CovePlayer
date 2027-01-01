import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';
import 'scraped_directory.dart';
import 'scraped_filename_parser.dart';
import 'scraped_library_models.dart';
import 'scraped_library_store.dart';
import 'scraped_metadata.dart';
import 'scraped_nfo_parser.dart';
import 'scraped_source.dart';

class _Cancelled implements Exception {}

class ScrapedLibraryScanner extends ChangeNotifier {
  static final _jobs = <String, ScrapedLibraryScanner>{};
  static ScrapedLibraryScanner of(String id) =>
      _jobs.putIfAbsent(id, ScrapedLibraryScanner.new);
  static void forget(String id) => _jobs.remove(id)?.cancel();
  bool running = false, _cancelled = false;
  Completer<void>? _pause;
  bool get paused => _pause != null;
  String current = '', error = '';
  int completed = 0, total = 0, added = 0, conflicts = 0, unmatched = 0;
  void pause() {
    if (running && !_cancelled) _pause ??= Completer<void>();
    notifyListeners();
  }

  void resume() {
    _pause?.complete();
    _pause = null;
    notifyListeners();
  }

  void cancel() {
    _cancelled = true;
    resume();
  }

  Future<void> _checkpoint(String name) async {
    while (paused) {
      await _pause!.future;
    }
    if (_cancelled) throw _Cancelled();
    current = name;
    notifyListeners();
  }

  Future<void> start(
    ScrapedLibraryConfig config,
    AppPreferences preferences, {
    bool refresh = false,
  }) async {
    if (running) return;
    ScrapedMetadata? metadata;
    try {
      final store = await ScrapedLibraryStore.open();
      if (running) return;
      final latest = await store.library(config.id);
      if (latest == null) return;
      metadata = ScrapedMetadata.forLibrary(latest, preferences);
      await scan(store, metadata, refresh: refresh);
    } catch (e) {
      error = config.sourceKind == ScrapedSourceKind.local
          ? e.toString()
          : '扫描失败，请检查来源连接和元数据配置后重试';
      notifyListeners();
    } finally {
      metadata?.client.dispose();
    }
  }

  Future<void> scan(
    ScrapedLibraryStore store,
    ScrapedMetadata metadata, {
    bool refresh = false,
  }) async {
    if (running) return;
    final config = metadata.config;
    running = true;
    _cancelled = false;
    completed = total = added = conflicts = unmatched = 0;
    error = '';
    current = config.name;
    notifyListeners();
    ScrapedSource? source;
    try {
      final library = await store.library(config.id);
      if (library == null) throw StateError('媒体库已移除');
      if (library.connectionId != config.connectionId ||
          library.rootPath != config.rootPath) {
        throw StateError('媒体库来源已更改，请重新扫描');
      }
      source = await ScrapedSource.open(config);
      final directory = ScrapedDirectory(source, config, _checkpoint);
      await directory.collect();
      final items = directory.videos.values.toList();
      total = items.length;
      final old = {
        for (final f in await store.files(config.id)) f.sourcePath: f,
      };
      final works = {for (final w in await store.works(config.id)) w.id: w};
      final rules = {
        for (final r in await store.rules(config.id)) r.folderPath: r,
      };
      final updates = <ScrapedMediaFile>[];
      final changedWorks = <String, ScrapedWork>{};
      final nfos = <String, Future<Json>>{};
      final reader = source;
      Future<Json> read(ScrapedEntry? entry) async {
        if (entry == null) return {};
        return nfos.putIfAbsent(entry.path, () async {
          try {
            final bytes = await reader.read(entry.path, 2 * 1024 * 1024);
            return ScrapedNfoParser.parse(
              utf8.decode(bytes, allowMalformed: true),
            );
          } on _Cancelled {
            rethrow;
          } on Exception {
            // 辅助文件不可用时仍可用文件名匹配。
            return {};
          }
        });
      }

      var retained = 0;
      var index = 0;
      Future<void> worker() async {
        while (index < total) {
          final video = items[index++];
          await _checkpoint(video.name);
          final previous = old.remove(video.path);
          final media = video.media;
          final unchanged =
              previous != null &&
              previous.fileSize == media.size &&
              previous.modifiedAt?.millisecondsSinceEpoch ==
                  media.modified?.millisecondsSinceEpoch &&
              previous.metadataStamp == video.stamp;
          if (previous != null &&
              unchanged &&
              (previous.manual || !refresh) &&
              previous.matchStatus == MatchStatus.matched) {
            completed++;
            continue;
          }
          final previousWork = works[previous?.workId];
          final match =
              previous?.manual == true &&
                  previousWork != null &&
                  previousWork.tmdbId == null
              ? _retainManualMatch(video, previous!, previousWork)
              : await _matchVideo(
                  video,
                  metadata,
                  read,
                  rules[video.folder.path],
                  previous,
                  previousWork,
                );
          if (match == null) {
            // 让下次增量扫描重试，同时维持原作品的季集、海报和版本关系。
            updates.add(
              ScrapedMediaFile.fromJson({
                ...previous!.toJson(),
                'playPath': media.directory ? null : media.path,
                'playFolder': video.playFolder,
                'metadataStamp': null,
              }),
            );
            retained++;
            completed++;
            notifyListeners();
            continue;
          }
          final existing = works[match.work.id] ?? changedWorks[match.work.id];
          updates.add(match.file);
          changedWorks[match.work.id] = existing == null
              ? match.work
              : ScrapedWork.fromJson({
                  ...match.work.toJson(),
                  'addedAt': existing.addedAt.millisecondsSinceEpoch,
                });
          if (previous == null) added++;
          if (match.file.matchStatus == MatchStatus.conflict) conflicts++;
          if (match.file.matchStatus == MatchStatus.unmatched) unmatched++;
          completed++;
          notifyListeners();
        }
      }

      Future<void> guardedWorker() async {
        try {
          await worker();
        } catch (_) {
          cancel();
          rethrow;
        }
      }

      await Future.wait([guardedWorker(), guardedWorker()]);
      await _checkpoint('保存索引');
      await store.apply(
        library,
        works: changedWorks.values,
        files: updates,
        removed: old.keys,
        scanned: true,
      );
      current = '扫描完成';
      if (retained > 0) {
        error = '有 $retained 个文件更新元数据失败，已保留原匹配，下次扫描将重试';
      }
    } on _Cancelled {
      current = '已取消';
    } finally {
      source?.dispose();
      running = false;
      resume();
    }
  }

  // 无远端 ID 的人工归属只能从本地索引恢复，重扫仅更新文件属性。
  ScrapedMatch _retainManualMatch(
    ScrapedVideo video,
    ScrapedMediaFile previous,
    ScrapedWork work,
  ) => (
    work: work,
    file: ScrapedMediaFile.fromJson({
      ...previous.toJson(),
      'fileSize': video.media.size,
      'modifiedAt': video.media.modified?.millisecondsSinceEpoch,
      'metadataStamp': video.stamp,
      'playPath': video.media.directory ? null : video.media.path,
      'playFolder': video.playFolder,
    }),
  );

  Future<ScrapedMatch?> _matchVideo(
    ScrapedVideo video,
    ScrapedMetadata metadata,
    Future<Json> Function(ScrapedEntry?) read,
    ScrapedFolderRule? rule,
    ScrapedMediaFile? previous,
    ScrapedWork? previousWork,
  ) async {
    final config = metadata.config;
    final media = video.media;
    final parsed = ScrapedFilenameParser.parse(
      video.name,
      folder: video.folder.name,
      disc: video.disc != null,
    );
    final nfo = await read(video.sidecars['nfo']);
    final tv = await read(video.sidecars['tv']);
    final episodeNfo = nfo['tag'] == 'episodedetails';

    final manual = previous?.manual == true;
    final restoreId = manual ? previousWork?.tmdbId : rule?.tmdbId;
    final int? raw = rule == null
        ? nfo['episode'] ?? parsed.episode
        : parsed.episode ?? nfo['episode'];
    final kind = manual
        ? previousWork!.kind
        : rule?.workKind ??
              switch (config.contentType) {
                ScrapedContentType.series => ScrapedKind.series,
                ScrapedContentType.movie => ScrapedKind.movie,
                ScrapedContentType.auto =>
                  video.disc == null &&
                          (episodeNfo ||
                              raw != null ||
                              tv.isNotEmpty ||
                              parsed.season != null) &&
                          nfo['tag'] != 'movie'
                      ? ScrapedKind.series
                      : ScrapedKind.movie,
              };
    final info = <String, dynamic>{
      if (kind == ScrapedKind.series) ...tv,
      if (!episodeNfo) ...nfo,
      if (restoreId != null &&
          !metadata.client.isConfigured &&
          previousWork?.tmdbId == restoreId)
        ...previousWork!.toJson(),
      'localPosterPath': ?video.sidecars['poster']?.path,
      'localBackdropPath': ?video.sidecars['backdrop']?.path,
    };
    final file = ScrapedMediaFile(
      id: jsonEncode([config.id, video.path]),
      libraryId: config.id,
      folderPath: video.folder.path,
      sourcePath: video.path,
      fileName: video.name,
      fileSize: media.size,
      modifiedAt: media.modified,
      metadataStamp: video.stamp,
      isDiscFolder: video.disc != null,
      playPath: media.directory ? null : media.path,
      playFolder: video.playFolder,
      manual: manual,
      seasonNumber: manual
          ? previous!.seasonNumber
          : rule?.startSeason ?? nfo['season'] ?? parsed.season,
      episodeNumber: manual
          ? previous!.episodeNumber
          : rule != null && raw != null
          ? rule.mapEpisode(raw)
          : raw,
      episodeTitle: episodeNfo ? nfo['title'] : null,
      episodeOverview: episodeNfo ? nfo['overview'] : null,
      versionLabel: parsed.versionLabel,
      matchStatus: MatchStatus.unmatched,
    );

    try {
      return await metadata.match(
        file,
        kind,
        parsed.title,
        parsed.year,
        local: info,
        forcedId: restoreId,
        added: previousWork?.addedAt,
      );
    } catch (error) {
      if (error is _Cancelled ||
          error is TmdbApiException && error.statusCode == 401 ||
          error is Error && error is! TypeError) {
        rethrow;
      }
      if (previous != null &&
          previousWork != null &&
          previous.matchStatus == MatchStatus.matched &&
          (manual ||
              (previous.fileSize == media.size &&
                  previous.modifiedAt?.millisecondsSinceEpoch ==
                      media.modified?.millisecondsSinceEpoch &&
                  previousWork.kind == kind &&
                  (restoreId ?? info['tmdbId'] ?? previousWork.tmdbId) ==
                      previousWork.tmdbId))) {
        return null;
      }
      return _unmatched(file, kind, info, parsed, restoreId, previousWork);
    }
  }

  ScrapedMatch _unmatched(
    ScrapedMediaFile file,
    ScrapedKind kind,
    Json info,
    ScrapedFilenameParser parsed,
    int? restoreId,
    ScrapedWork? previousWork,
  ) {
    // 失败项单独建档，避免覆盖同一作品已匹配的其他版本。
    final now = DateTime.now();
    final work = ScrapedWork(
      id: jsonEncode([file.libraryId, kind.name, file.sourcePath]),
      libraryId: file.libraryId,
      kind: kind,
      tmdbId: restoreId ?? info['tmdbId'],
      title: info['title'] ?? parsed.title,
      year: info['year'] ?? parsed.year,
      localPosterPath: info['localPosterPath'],
      localBackdropPath: info['localBackdropPath'],
      matchStatus: MatchStatus.unmatched,
      addedAt: previousWork?.addedAt ?? now,
      updatedAt: now,
    );
    return (
      work: work,
      file: ScrapedMediaFile.fromJson({...file.toJson(), 'workId': work.id}),
    );
  }
}
