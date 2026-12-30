import 'dart:io';

import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/features/library/remote_media_connection.dart';
import 'package:cove_player/features/scraped_library/scraped_library_models.dart';
import 'package:cove_player/features/scraped_library/scraped_library_store.dart';
import 'package:cove_player/features/scraped_library/scraped_relink.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final web in [true, false]) {
    test(web ? 'WebDAV 换连接保留子目录与人工匹配' : 'SMB 换共享保留子目录与人工匹配', () async {
      final root = await Directory.systemTemp.createTemp('cove-relink-');
      final store = ScrapedLibraryStore(await MediaDatabase.open(root));
      addTearDown(() async {
        await store.db.close();
        await root.delete(recursive: true);
      });
      final old = web ? 'https://old.example/dav/' : '/share';
      final path = web ? '${old}video/' : '$old/video';
      final prefix = web ? path : '$path/';
      final config = ScrapedLibraryConfig(
        id: 'library',
        name: '例',
        sourceRoot: old,
        rootPath: path,
        connectionId: 'old',
        sourceKind: web ? ScrapedSourceKind.webdav : ScrapedSourceKind.smb,
      );
      final connection = RemoteMediaConnection(
        id: 'new',
        name: '新连接',
        endpoint: web ? 'https://new.example/media' : 'nas.example',
        protocol: web ? RemoteMediaProtocol.webDav : RemoteMediaProtocol.smb,
        rootPath: '/backup',
      );
      await store.save(config);
      await store.apply(
        config,
        works: [
          ScrapedWork(
            id: 'work',
            libraryId: config.id,
            title: '作品',
            kind: ScrapedKind.series,
            localPosterPath: '${prefix}poster.jpg',
            matchStatus: MatchStatus.matched,
            addedAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ],
        files: [
          ScrapedMediaFile(
            id: 'file',
            libraryId: config.id,
            folderPath: path,
            sourcePath: '${prefix}e.mkv',
            fileName: 'e.mkv',
            fileSize: 20,
            workId: 'work',
            manual: true,
            seasonNumber: 3,
            episodeNumber: 4,
            matchStatus: MatchStatus.matched,
          ),
        ],
        rule: ScrapedFolderRule(
          libraryId: config.id,
          folderPath: path,
          tmdbId: 32,
        ),
      );
      final current = (await store.library(config.id))!;
      await store.relink(current, connection);
      final newRoot = web
          ? 'https://new.example/media/video/'
          : '/backup/video';
      final newPrefix = web ? newRoot : '$newRoot/';
      final file = (await store.files(config.id)).single;
      expect(file.sourcePath, '${newPrefix}e.mkv');
      expect(file.manual, isTrue);
      expect(
        (file.seasonNumber, file.episodeNumber, file.workId),
        (3, 4, 'work'),
      );
      expect((await store.rules(config.id)).single.folderPath, newRoot);
      expect(
        (await store.works(config.id)).single.localPosterPath,
        '${newPrefix}poster.jpg',
      );
      await expectLater(store.relink(current, connection), throwsStateError);
      expect((await store.library(config.id))?.connectionId, connection.id);
    });
  }
}
