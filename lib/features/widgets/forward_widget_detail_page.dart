import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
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

  Widget rail(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 10, children: children),
  );
  Widget choice(String text, bool selected, VoidCallback tap) =>
      CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        color: selected
            ? CupertinoTheme.of(context).primaryColor
            : CupertinoColors.secondarySystemFill.resolveFrom(context),
        onPressed: tap,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            color: selected
                ? CupertinoTheme.of(context).primaryContrastingColor
                : CupertinoColors.label.resolveFrom(context),
          ),
        ),
      );
  Widget card(String title, String path, VoidCallback? tap) => CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: tap,
    child: SizedBox(
      width: 106,
      child: Column(
        children: [
          image(path, 106, 148),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: CupertinoColors.label.resolveFrom(context),
            ),
          ),
        ],
      ),
    ),
  );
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
      return CoveCupertinoPage(
        title: item.title,
        role: CoveCupertinoPageRole.standard,
        children: [
          if (item.backdrop.isNotEmpty)
            image(item.backdrop, double.infinity, 200),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                if (item.poster.isNotEmpty) ...[
                  image(item.poster, 110, 158),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        [
                          if (item.date.isNotEmpty) item.date,
                          if (item.rating != null) '★ ${item.rating}',
                          ...?detail?.tags,
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (item.overview.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(item.overview),
            ),
          if (snapshot.hasError)
            CupertinoButton(
              onPressed: () => setState(() => future = load(force: true)),
              child: const Text('详情加载失败，点击重试'),
            )
          else if (detail == null)
            const CupertinoActivityIndicator()
          else ...[
            if (season != null) ...[
              rail([
                for (final s in detail.seasons)
                  choice(
                    s.title,
                    season == s,
                    () => setState(() {
                      season = s;
                      episode = s.episodes.first;
                    }),
                  ),
              ]),
              const SizedBox(height: 10),
              rail([
                for (final e in season!.episodes)
                  choice(
                    e.item.title,
                    e == episode,
                    () => setState(() => episode = e),
                  ),
              ]),
              const SizedBox(height: 16),
            ],
            if (selected.sources.isNotEmpty || hasStream)
              CupertinoButton.filled(
                onPressed: () => playForward(
                  context,
                  prefs,
                  item,
                  season: season,
                  episode: episode,
                ),
                child: Text(selected.sources.length > 1 ? '选择线路播放' : '播放'),
              ),
            ForwardResourceCards(
              item,
              prefs,
              season: season?.number,
              episode: episode?.number,
              link: selected.link,
            ),
            if (detail.credits.isNotEmpty) ...[
              const CoveCupertinoSectionTitle('演职人员'),
              rail([
                for (final c in detail.credits)
                  card(c.name, c.profile, c.canOpen ? () => person(c) : null),
              ]),
            ],
            for (final group in [
              ('相关推荐', detail.recommendations),
              ('相关视频', detail.videos),
            ])
              if (group.$2.isNotEmpty) ...[
                CoveCupertinoSectionTitle(group.$1),
                rail([
                  for (final m in group.$2)
                    card(
                      m.title,
                      m.poster.isEmpty ? m.backdrop : m.poster,
                      () => openForwardItem(
                        context,
                        m,
                        prefs,
                        widget.session,
                        preferLink: group.$1 == '相关推荐',
                      ),
                    ),
                ]),
              ],
          ],
        ],
      );
    },
  );
}
