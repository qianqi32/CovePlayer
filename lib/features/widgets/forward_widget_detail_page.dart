import '../library/cupertino_artwork_viewer.dart';
import '../library/cupertino_detail_components.dart';
import '../library/cupertino_episode_browser.dart';
import '../library/media_detail_page.dart';

import 'package:flutter/cupertino.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_motion.dart';
import '../../core/storage/app_preferences.dart';
import '../home/cupertino_home_components.dart';
import '../home/cupertino_public_detail.dart';
import '../home/cupertino_search_page.dart' show CupertinoPublicPersonDetail;
import '../home/forward_widgets.dart';
import '../library/tmdb_api.dart';
import '../servers/session_controller.dart';
import 'forward_widget_playback.dart';
import 'forward_widget_protocol.dart';
import 'forward_widget_resources.dart';

Future<void> openForwardItem(
  BuildContext context,
  ForwardMediaItem item,
  AppPreferences prefs,
  SessionController session, {
  bool preferLink = false,
}) async {
  if (item.sources.isNotEmpty && !(preferLink && item.link.isNotEmpty)) {
    return playForward(context, prefs, item);
  }
  final discovery = ForwardDiscovery(item);
  if (item.link.isNotEmpty && (preferLink || item.type == 'link')) {
    await Navigator.of(context).push(
      covePageRoute<void>(
        preferences: prefs,
        builder: (_) => ForwardWidgetDetailPage(item, prefs, session),
      ),
    );
  } else if (item.type == 'url') {
    showCoveFeedback(context, '组件未提供有效的 HTTP 播放地址');
  } else {
    await Navigator.of(context).push(
      covePageRoute<void>(
        preferences: prefs,
        builder: (_) => CupertinoPublicDetail(
          item: discovery,
          preferences: prefs,
          session: session,
          tmdbToken: prefs.tmdbReadAccessToken,
        ),
      ),
    );
  }
}

class ForwardWidgetDetailPage extends StatefulWidget {
  const ForwardWidgetDetailPage(
    this.item,
    this.prefs,
    this.session, {
    super.key,
  });
  final ForwardMediaItem item;
  final AppPreferences prefs;
  final SessionController session;
  @override
  State<ForwardWidgetDetailPage> createState() => _PageState();
}

class _PageState extends State<ForwardWidgetDetailPage> {
  final controller = CupertinoDetailScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  late final prefs = widget.prefs;
  late var future = load();
  ForwardSeason? season;
  ForwardEpisode? episode;
  bool hasStream = false;
  Future<ForwardDetail> load({bool force = false}) async {
    final client = TmdbClient(
      token: prefs.tmdbReadAccessToken,
      preferences: prefs,
    );
    final store = ForwardWidgets.instance;
    final item = widget.item;
    try {
      final data = await store.execute(
        item.widgetId,
        'loadDetail',
        {'link': item.link},
        client,
        force: force,
      );
      hasStream = store.modules('stream').any((m) => m.id == item.widgetId);
      final detail = ForwardDetail(item, data, stream: hasStream);
      season = detail.initialSeason;
      episode = detail.initialEpisode;
      return detail;
    } finally {
      client.dispose();
    }
  }

  Widget image(String path, double width, double height) {
    final url = tmdbImageUrl(path, preferences: prefs);
    final fallback = ColoredBox(
      color: CupertinoColors.secondarySystemFill.resolveFrom(context),
      child: const Center(child: Icon(CupertinoIcons.film)),
    );
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: url == null || widgetVideoUri(url) == null
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }

  int groupIndex = 0;
  Widget _episodeCard(
    ForwardEpisode entry,
    double width,
    VoidCallback onPressed, {
    bool compact = false,
  }) {
    final media = entry.item;
    return cupertinoEpisodeCard(
      context,
      number: entry.number,
      name: media.title,
      metadata: media.date,
      overview: media.overview,
      image: image(
        media.backdrop.isEmpty ? media.poster : media.backdrop,
        double.infinity,
        double.infinity,
      ),
      selected: entry == episode,
      width: width,
      onPressed: onPressed,
      compact: compact,
    );
  }

  Widget _episodes(ForwardDetail detail, ForwardSeason current) {
    final entries = current.episodes;
    return CupertinoEpisodeBrowser(
      title: current.title,
      seasons: {for (final s in detail.seasons) s.id: s.title},
      selectedSeasonId: current.id,
      onSelectSeason: (id) => setState(() {
        season = detail.seasons.firstWhere((s) => s.id == id);
        episode = season!.episodes.first;
        groupIndex = 0;
      }),
      episodeCount: entries.length,
      selectedEpisodeIndex: entries.indexOf(episode!),
      groupIndex: groupIndex,
      onGroupChanged: (value) => setState(() => groupIndex = value),
      itemBuilder: (_, index, width) => _episodeCard(
        entries[index],
        width,
        () => setState(() => episode = entries[index]),
      ),
      onViewAll: () async {
        final result = await Navigator.of(context).push(
          covePageRoute<ForwardEpisode>(
            preferences: prefs,
            builder: (context) => CupertinoSeasonEpisodesPage(
              title: current.title,
              collectionBuilder: (context, grid) => LayoutBuilder(
                builder: (context, constraints) => grid
                    ? Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in entries)
                            CupertinoButton(
                              onPressed: () => Navigator.pop(context, entry),
                              child: Text(entry.number.toString()),
                            ),
                        ],
                      )
                    : Column(
                        children: [
                          for (final entry in entries)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _episodeCard(
                                entry,
                                constraints.maxWidth,
                                () => Navigator.pop(context, entry),
                                compact: true,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        );
        if (mounted && result != null && season == current) {
          setState(() => episode = result);
        }
      },
    );
  }

  void person(ForwardCredit c) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: prefs,
        builder: (_) => CupertinoPublicPersonDetail(
          person: TmdbPersonSearchItem(
            id: c.tmdbId!,
            name: c.name,
            profilePath: c.profile,
            knownFor: const [],
          ),
          preferences: prefs,
          tmdbToken: prefs.tmdbReadAccessToken,
          creditRole: c.character,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      final detail = snapshot.data;
      final item = detail?.item ?? widget.item;
      final selected = episode?.item ?? item;
      final paths = {item.backdrop, item.poster}.where((path) {
        final url = tmdbImageUrl(path, preferences: prefs);
        return url != null && widgetVideoUri(url) != null;
      }).toList();
      final path = item.backdrop.isEmpty ? item.poster : item.backdrop;
      final url = tmdbImageUrl(path, preferences: prefs);
      final artwork = url == null || widgetVideoUri(url) == null
          ? null
          : NetworkImage(url);
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) => CupertinoDetailShell(
          navigationThumbnail: paths.isEmpty ? null : image(paths.last, 22, 30),
          controller: controller,
          title: item.title,
          hasImage: artwork != null,
          pastArtwork: controller.titleProgress >= .5,
          image: artwork,
          artwork: artwork == null
              ? null
              : Image(
                  image: artwork,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
          onMenu: (context) => showCupertinoModalPopup<void>(
            context: context,
            builder: (context) => CupertinoActionSheet(
              actions: [
                CupertinoActionSheetAction(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() => future = load(force: true));
                  },
                  child: const Text('刷新详情'),
                ),
              ],
            ),
          ),
          identity: (context) => cupertinoMediaIdentity(
            context,
            controller: controller,
            displayTitle: item.title,
            year: item.date.split('-').first,
            genres: detail?.tags ?? const [],
          ),
          body: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...cupertinoDetailSummary(
                overview: item.overview,
                rating: item.rating,
              ),
              const SizedBox(height: 24),
              if (snapshot.hasError)
                CupertinoButton(
                  onPressed: () => setState(() => future = load(force: true)),
                  child: const Text('详情加载失败，点击重试'),
                )
              else if (detail == null)
                const CupertinoActivityIndicator()
              else ...[
                if (season case final current?) ...[
                  _episodes(detail, current),
                  const SizedBox(height: 24),
                ],
                const CoveCupertinoSectionTitle('资源'),
                if (selected.sources.isNotEmpty)
                  forwardResourceRail(
                    context,
                    [
                      for (final source in selected.sources)
                        ForwardResource(item.widgetId, selected.title, source),
                    ],
                    (line) => playForward(
                      context,
                      prefs,
                      item,
                      season: season,
                      episode: episode,
                      line: line,
                    ),
                  )
                else if (hasStream)
                  cupertinoDetailPlayButton(
                    context,
                    label: '播放',
                    loading: false,
                    onPressed: () => playForward(
                      context,
                      prefs,
                      item,
                      season: season,
                      episode: episode,
                    ),
                  ),
                ForwardResourceCards(
                  item,
                  prefs,
                  season: season?.number,
                  episode: episode?.number,
                  link: selected.link,
                  empty: selected.sources.isEmpty && !hasStream
                      ? CupertinoResourceEmpty(
                          connected: widget.session.servers.isNotEmpty,
                        )
                      : const SizedBox.shrink(),
                ),
                if (detail.credits.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  CupertinoDetailRail(
                    title: '演职人员',
                    height: CupertinoDetailRail.peopleHeight(context),
                    count: detail.credits.length,
                    builder: (context, index) {
                      final credit = detail.credits[index];
                      return cupertinoCredit(
                        context,
                        name: credit.name,
                        subtitle: credit.character.isEmpty
                            ? credit.role
                            : credit.character,
                        image: image(credit.profile, 78, 78),
                        onPressed: credit.canOpen ? () => person(credit) : null,
                      );
                    },
                  ),
                ],
                if (paths.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  cupertinoArtworkRail(
                    paths.length,
                    (_, index) => image(paths[index], double.infinity, 120),
                    onTap: (index) => openArtworkViewer(context, [
                      for (final (i, path) in paths.indexed)
                        ArtworkViewerEntry(
                          uri: Uri.parse(
                            tmdbImageUrl(
                              path,
                              size: 'original',
                              preferences: prefs,
                            )!,
                          ),
                          previewUri: Uri.parse(
                            tmdbImageUrl(path, preferences: prefs)!,
                          ),
                          suggestedFileName: '${item.title}-artwork-${i + 1}',
                        ),
                    ], index),
                  ),
                ],
                for (final group in [
                  ('类似作品', detail.recommendations),
                  ('相关视频', detail.videos),
                ])
                  if (group.$2.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    CupertinoDetailRail(
                      title: group.$1,
                      count: group.$2.length,
                      builder: (context, index) {
                        final media = group.$2[index];
                        return cupertinoRelatedPoster(
                          context,
                          title: media.title,
                          image: image(
                            media.poster.isEmpty
                                ? media.backdrop
                                : media.poster,
                            double.infinity,
                            double.infinity,
                          ),
                          onTap: () => openForwardItem(
                            context,
                            media,
                            prefs,
                            widget.session,
                            preferLink: group.$1 == '类似作品',
                          ),
                        );
                      },
                    ),
                  ],
              ],
            ],
          ),
        ),
      );
    },
  );
}
