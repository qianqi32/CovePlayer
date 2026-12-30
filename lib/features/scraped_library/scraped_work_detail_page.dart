import 'dart:typed_data';

import 'package:flutter/material.dart' as m;

import '../../app/cove_fluent.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_motion.dart';
import '../../app/router.dart';
import '../library/android_document_tree_source.dart';
import '../library/local_media_player_page.dart';
import '../library/media_source.dart';
import '../player/cove_disc_launch_transition.dart';
import 'scraped_source.dart';
import 'scraped_ui.dart';

class ScrapedArtwork extends StatefulWidget {
  const ScrapedArtwork(this.work, {this.wide = false, super.key});
  final ScrapedWork work;
  final bool wide;
  @override
  State<ScrapedArtwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<ScrapedArtwork> {
  late var local = load();
  @override
  void didUpdateWidget(ScrapedArtwork old) {
    super.didUpdateWidget(old);
    if (old.wide != widget.wide ||
        old.work.localPosterPath != widget.work.localPosterPath ||
        old.work.localBackdropPath != widget.work.localBackdropPath ||
        old.work.id != widget.work.id ||
        old.work.updatedAt != widget.work.updatedAt) {
      local = load();
    }
  }

  Future<Uint8List?> load() async {
    final w = widget.work;
    final path = widget.wide ? w.localBackdropPath : w.localPosterPath;
    if (path == null) return null;
    final library = await (await ScrapedLibraryStore.open()).library(
      w.libraryId,
    );
    if (library == null) return null;
    final source = await ScrapedSource.open(library);
    try {
      return await source.read(path, 12 * 1024 * 1024);
    } finally {
      source.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.work;
    final url = widget.wide ? w.backdropUrl : w.posterUrl;
    final fallback = ColoredBox(
      color: CupertinoColors.secondarySystemFill.resolveFrom(context),
      child: const Center(child: Icon(CupertinoIcons.film, size: 32)),
    );
    final width = widget.wide ? 1080 : 400;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: FutureBuilder(
        key: ValueKey(w.id),
        future: local,
        builder: (context, s) {
          if (s.data != null) {
            return Image.memory(
              s.data!,
              fit: BoxFit.cover,
              cacheWidth: width,
              errorBuilder: (_, _, _) => fallback,
            );
          }
          if (url == null || s.connectionState != ConnectionState.done) {
            return fallback;
          }
          return Image.network(
            url,
            fit: BoxFit.cover,
            cacheWidth: width,
            errorBuilder: (_, _, _) => fallback,
          );
        },
      ),
    );
  }
}

class ScrapedWorkDetailPage extends StatefulWidget {
  const ScrapedWorkDetailPage(this.work, this.prefs, {super.key});
  final ScrapedWork work;
  final AppPreferences prefs;
  @override
  State<ScrapedWorkDetailPage> createState() => _DetailState();
}

class _DetailState extends State<ScrapedWorkDetailPage> {
  late final w = widget.work;
  late var data = load();
  int? season, episode;
  String? selected, error;
  bool playing = false;
  Future<List<ScrapedMediaFile>> load() async {
    final store = await ScrapedLibraryStore.open();
    final files = await store.files(w.libraryId, workId: w.id);
    files.sort((a, b) {
      final order = (a.seasonNumber ?? 0).compareTo(b.seasonNumber ?? 0);
      return order != 0
          ? order
          : (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0);
    });
    return files;
  }

  Future<void> play(ScrapedMediaFile file, List<ScrapedMediaFile> queue) async {
    setState(() {
      playing = true;
      error = null;
    });
    ScrapedSource? source;
    try {
      final config = await (await ScrapedLibraryStore.open()).library(
        w.libraryId,
      );
      if (config == null) throw StateError('找不到媒体库');
      if (file.isDiscFolder && file.playPath == null) {
        throw StateError('原盘内未找到可播放的视频文件');
      }
      source = await ScrapedSource.open(config);
      final media = source.media;
      final resources = <MediaResource>[];
      final folders = <String>{};
      for (final item in queue) {
        final parent = item.playFolder ?? item.folderPath;
        if (media is AndroidDocumentTreeSource && folders.add(parent)) {
          await media.listFiles(parent.isEmpty ? null : parent);
        }
        final ref = MediaResourceRef(
          sourceId: media.descriptor.id,
          resourceId: item.playPath ?? item.sourcePath,
        );
        if (item == file) {
          resources.add((await media.detail(ref)).resource);
        } else {
          resources.add(
            MediaResource(
              ref: ref,
              title: item.fileName,
              kind: MediaResourceKind.video,
            ),
          );
        }
      }
      if (!mounted) return;
      final index = queue.indexOf(file);
      final resource = resources[index];
      final route = CovePlayerRoute<void>(
        settings: const RouteSettings(name: AppRoutes.player),
        preference: CoveMotionScope.preferenceOf(context),
        discLaunch: CoveDiscLaunchConfig.forVideo(
          widget.prefs,
          audio: false,
          artwork: Uri.tryParse(w.posterUrl ?? w.backdropUrl ?? ''),
        ),
        builder: (_) => LocalMediaPlayerPage(
          source: media,
          resource: resource,
          preferences: widget.prefs,
          queue: MediaQueue(items: resources, currentIndex: index),
        ),
      );
      await Navigator.of(context, rootNavigator: true).push(route);
      await route.completed;
    } on Object {
      error = '无法打开媒体，请检查文件或来源连接后重试';
    } finally {
      source?.dispose();
      if (mounted) setState(() => playing = false);
    }
  }

  Widget rail(Iterable<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 8, children: children.toList()),
  );
  Widget chip(String label, bool active, VoidCallback tap) => isWindowsDesktop
      ? CoveDesktopPill(selected: active, onPressed: tap, child: Text(label))
      : CupertinoButton(
          color: active
              ? CupertinoTheme.of(context).primaryColor
              : CupertinoColors.secondarySystemFill.resolveFrom(context),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          onPressed: tap,
          child: Text(
            label,
            style: TextStyle(
              color: active
                  ? CupertinoTheme.of(context).primaryContrastingColor
                  : CupertinoColors.label.resolveFrom(context),
              fontSize: 14,
            ),
          ),
        );
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (context, snapshot) {
      final files = snapshot.data ?? [];
      final seasons = files.map((f) => f.seasonNumber).nonNulls.toSet();
      final current = season ?? seasons.firstOrNull;
      final inSeason = files.where((f) => f.seasonNumber == current);
      final episodes = inSeason.map((f) => f.episodeNumber).nonNulls.toSet();
      final number = episode ?? episodes.firstOrNull;
      final versions = inSeason.where((f) => f.episodeNumber == number);
      final file =
          versions.where((f) => f.id == selected).firstOrNull ??
          versions.firstOrNull;
      final playSelected = file == null || playing
          ? null
          : () => play(
              file,
              episodes.isEmpty
                  ? [file]
                  : [
                      for (final n in episodes)
                        n == number
                            ? file
                            : inSeason.firstWhere((f) => f.episodeNumber == n),
                    ],
            );
      final controls = <Widget>[
        if (snapshot.hasError || error != null) ...[
          Text('${error ?? snapshot.error}'),
          m.TextButton(
            onPressed: snapshot.hasError
                ? () => setState(() => data = load())
                : playSelected,
            child: const Text('重试'),
          ),
        ],
        if (seasons.isNotEmpty)
          rail(
            seasons.map(
              (s) => chip(
                '第 $s 季',
                s == current,
                () => setState(() {
                  season = s;
                  episode = null;
                  selected = null;
                }),
              ),
            ),
          ),
        if (episodes.isNotEmpty) ...[
          const SizedBox(height: 10),
          rail(
            episodes.map(
              (e) => chip(
                '第 $e 集',
                e == number,
                () => setState(() {
                  episode = e;
                  selected = null;
                }),
              ),
            ),
          ),
        ],
        if (file != null) ...[
          if (file.episodeTitle != null) LibraryNotice(file.episodeTitle!),
          if (file.episodeOverview != null) Text(file.episodeOverview!),
          const SizedBox(height: 12),
          rail(
            versions.map(
              (f) => chip(
                f.versionLabel?.isNotEmpty == true
                    ? f.versionLabel!
                    : f.fileName,
                f == file,
                () => setState(() => selected = f.id),
              ),
            ),
          ),
          LibraryNotice(file.fileName),
          if (!isWindowsDesktop)
            CupertinoButton.filled(
              onPressed: playSelected,
              child: const Text('播放'),
            ),
        ],
      ];
      if (isWindowsDesktop) return _desktopDetail(controls, playSelected);
      return CoveCupertinoPage(
        title: w.title,
        role: CoveCupertinoPageRole.standard,
        children: [
          if (w.localBackdropPath != null || w.backdropUrl != null)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ScrapedArtwork(w, wide: true),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(width: 104, height: 156, child: ScrapedArtwork(w)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    LibraryNotice(
                      [
                        if (w.year != null) '${w.year}',
                        if (w.rating != null)
                          '★ ${w.rating!.toStringAsFixed(1)}',
                        ...w.genres,
                      ].join(' · '),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (w.overview != null) LibraryNotice(w.overview!),
          ...controls,
        ],
      );
    },
  );

  Widget _desktopDetail(List<Widget> controls, VoidCallback? playSelected) {
    final theme = m.Theme.of(context);
    return CoveDesktopPage(
      title: w.title,
      actions: const [],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(child: ScrapedArtwork(w, wide: true)),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          m.Colors.black.withValues(alpha: .9),
                          m.Colors.black54,
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      if (MediaQuery.sizeOf(context).width >= 580) ...[
                        SizedBox(
                          width: 162,
                          height: 243,
                          child: ScrapedArtwork(w),
                        ),
                        const SizedBox(width: 24),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.title,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: m.Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              [
                                if (w.year != null) '${w.year}',
                                if (w.rating case final rating?)
                                  '★ ${rating.toStringAsFixed(1)}',
                                ...w.genres,
                              ].join(' · '),
                              style: const TextStyle(color: m.Colors.white70),
                            ),
                            const SizedBox(height: 24),
                            m.FilledButton.icon(
                              onPressed: playSelected,
                              icon: const Icon(m.Icons.play_arrow_rounded),
                              label: Text(playing ? '正在打开' : '开始播放'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          ...controls,
          if (w.overview case final overview?)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(
                overview,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
              ),
            ),
        ],
      ),
    );
  }
}
