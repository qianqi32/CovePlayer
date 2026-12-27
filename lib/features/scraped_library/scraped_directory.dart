import 'dart:convert';

import '../library/local_media_policy.dart';
import 'scraped_library_models.dart';
import 'scraped_source.dart';

class ScrapedVideo {
  ScrapedVideo(
    this.folder,
    this.media,
    this.sidecars, {
    this.disc,
    this.playFolder,
  });
  final ScrapedEntry folder, media;
  final Map<String, ScrapedEntry> sidecars;
  final ScrapedEntry? disc;
  final String? playFolder;
  String get path => (disc ?? media).path;
  String get name => (disc ?? media).name;
  String get stamp => jsonEncode([
    media.path,
    for (final entry in sidecars.values)
      [entry.path, entry.size, entry.modified?.millisecondsSinceEpoch],
  ]);
}

class ScrapedDirectory {
  ScrapedDirectory(this.source, this.config, this.checkpoint);
  final ScrapedSource source;
  final ScrapedLibraryConfig config;
  final Future<void> Function(String) checkpoint;
  final _visited = <String>{};
  final videos = <String, ScrapedVideo>{};
  Future<void> collect() async {
    final root = ScrapedEntry(
      config.sourceRoot == null && config.sourceKind == ScrapedSourceKind.local
          ? ''
          : config.rootPath,
      config.rootName ?? config.rootPath.split(RegExp(r'[/\\]')).last,
      true,
    );
    await _visit(root, null, {});
  }

  Future<void> _visit(
    ScrapedEntry folder,
    ScrapedEntry? parent,
    Map<String, ScrapedEntry> inherited,
  ) async {
    if (!_visited.add(folder.path)) return;
    await checkpoint(folder.name);
    final entries = await source.list(folder.path);
    final dirs = {
      for (final e in entries)
        if (e.directory) e.name.toLowerCase(): e,
    };
    final files = {
      for (final e in entries)
        if (!e.directory) e.name.toLowerCase(): e,
    };
    final art = <String, ScrapedEntry>{
      if (config.preferLocalNfo) ...{
        'tv': ?files['tvshow.nfo'] ?? inherited['tv'],
        'poster':
            ?files['poster.jpg'] ??
            files['poster.png'] ??
            files['folder.jpg'] ??
            inherited['poster'],
        'backdrop':
            ?files['fanart.jpg'] ??
            files['backdrop.jpg'] ??
            inherited['backdrop'],
      },
    };
    Map<String, ScrapedEntry> sidecars(String stem) => {
      ...art,
      if (config.preferLocalNfo)
        'nfo': ?files['$stem.nfo'] ?? files['movie.nfo'],
    };
    for (final key in ['bdmv', 'video_ts']) {
      final disc = dirs[key];
      if (disc == null) continue;
      final content = await source.list(disc.path);
      if (key == 'bdmv' &&
          !content.any(
            (e) =>
                e.name.toLowerCase() ==
                (e.directory ? 'playlist' : 'index.bdmv'),
          )) {
        continue;
      }
      final stream = content
          .where((e) => e.directory && e.name.toLowerCase() == 'stream')
          .firstOrNull;
      final tracks =
          (stream == null ? content : await source.list(stream.path))
              .where(
                (e) =>
                    !e.directory &&
                    LocalMediaPolicy.videoExtensions.contains(
                      LocalMediaPolicy.extensionFor(e.name),
                    ),
              )
              .toList()
            ..sort((a, b) => b.size.compareTo(a.size));
      videos[folder.path] = ScrapedVideo(
        parent ?? folder,
        tracks.firstOrNull ?? folder,
        sidecars(folder.name.toLowerCase()),
        disc: folder,
        playFolder: stream?.path ?? disc.path,
      );
      return;
    }
    for (final item in entries) {
      if (item.directory) {
        if (config.recursive) await _visit(item, folder, art);
        continue;
      }
      if (!LocalMediaPolicy.videoExtensions.contains(
        LocalMediaPolicy.extensionFor(item.name),
      )) {
        continue;
      }
      videos[item.path] = ScrapedVideo(
        folder,
        item,
        sidecars(
          item.name.substring(0, item.name.lastIndexOf('.')).toLowerCase(),
        ),
      );
    }
  }
}
