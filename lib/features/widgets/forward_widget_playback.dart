import 'package:flutter/cupertino.dart';

import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../home/forward_widgets.dart';
import '../library/android_local_playback_source.dart';
import '../library/local_media_player_page.dart';
import '../library/media_source.dart';
import '../library/tmdb_api.dart';
import '../player/cove_disc_launch_transition.dart';
import 'forward_widget_protocol.dart';

Future<List<ForwardResource>> widgetResources(
  ForwardMediaItem item,
  AppPreferences prefs, {
  int? season,
  int? episode,
  String? link,
  bool ownOnly = false,
  bool force = false,
}) async {
  final store = ForwardWidgets.instance;
  await store.ready;
  if (!ownOnly && !store.aggregate) return [];
  final client = TmdbClient(
    token: prefs.tmdbReadAccessToken,
    preferences: prefs,
  );
  var failures = 0;
  final modules = store
      .modules('stream')
      .where(
        (m) => m.id == item.widgetId
            ? ownOnly ||
                  episode == null &&
                      (item.link.isNotEmpty || item.hasProviderId)
            : !ownOnly && item.hasProviderId,
      )
      .toList();
  try {
    final groups = await Future.wait(
      modules.map((m) async {
        final params = item.params(
          own: item.widgetId == m.id,
          season: season,
          episode: episode,
          episodeLink: link,
        );
        try {
          final raw = await store.execute(
            m.id,
            m.module['functionName'],
            params,
            client,
            module: m.module,
            force: force,
          );
          return ForwardResource.parse(raw, m.id, m.title);
        } on Exception {
          failures++;
          return <ForwardResource>[];
        }
      }),
    );
    if (failures > 0 && failures == modules.length) {
      throw const FormatException('组件资源加载失败');
    }
    return groups.expand((g) => g).toList();
  } finally {
    client.dispose();
  }
}

class ForwardPlaybackSource extends AndroidLocalPlaybackSource {
  ForwardPlaybackSource(
    this.item,
    this.prefs,
    this.season,
    this.selected,
    int index,
  ) : super([
        if (season == null)
          {'uri': item.videoUrl?.toString() ?? '', 'title': item.title}
        else
          for (final e in season.episodes)
            {
              'uri': e.item.videoUrl?.toString() ?? '',
              'title': '${item.title} · ${e.item.title}',
            },
      ], startIndex: index);
  final ForwardMediaItem item;
  final AppPreferences prefs;
  final ForwardSeason? season;
  final ForwardPlaySource? selected;
  @override
  Future<MediaQueue> queueFor(MediaResourceRef ref) async => MediaQueue(
    items: [
      for (int i = 0; i < (season?.episodes.length ?? 1); i++) resourceAt(i),
    ],
    currentIndex: int.parse(ref.resourceId),
  );
  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef ref) async {
    final index = int.parse(ref.resourceId);
    final episode = season?.episodes[index];
    final target = episode?.item ?? item;
    final sources = target.sources;
    var source = index == startIndex ? selected : null;
    source ??=
        sources.where((s) => s.isDefault).firstOrNull ?? sources.firstOrNull;
    if (source == null) {
      final resources = await widgetResources(
        item,
        prefs,
        season: season?.number,
        episode: episode?.number,
        link: target.link,
        ownOnly: true,
      );
      source = resources.firstOrNull?.source;
    }
    if (source == null) throw const MediaSourceException('该组件没有可播放的线路');
    return MediaPlayback(
      resource: ref,
      uri: source.uri,
      method: MediaPlaybackMethod.direct,
      headers: index != startIndex || selected == null
          ? {...target.headers, ...source.headers}
          : source.headers,
    );
  }
}

Future<void> playForward(
  BuildContext context,
  AppPreferences prefs,
  ForwardMediaItem item, {
  ForwardSeason? season,
  ForwardEpisode? episode,
  ForwardPlaySource? line,
}) async {
  final sources = (episode?.item ?? item).sources;
  if (line == null && sources.length > 1) {
    final choice = await showCoveChoiceDialog<int>(
      context,
      title: '选择播放线路',
      presentation: CoveChoicePresentation.adaptiveSheet,
      value: sources
          .indexWhere((s) => s.isDefault)
          .clamp(0, sources.length - 1),
      choices: [
        for (final (i, s) in sources.indexed)
          CoveChoiceOption(value: i, label: s.title),
      ],
    );
    if (choice == null || !context.mounted) return;
    line = sources[choice];
  }
  final index = episode == null ? 0 : season!.episodes.indexOf(episode);
  final source = ForwardPlaybackSource(item, prefs, season, line, index);
  final art = tmdbImageUrl(
    item.poster.isEmpty ? item.backdrop : item.poster,
    preferences: prefs,
  );
  await Navigator.of(context, rootNavigator: true).push(
    CovePlayerRoute<void>(
      settings: const RouteSettings(name: AppRoutes.player),
      preference: CoveMotionScope.preferenceOf(context),
      discLaunch: CoveDiscLaunchConfig.forVideo(
        prefs,
        audio: false,
        artwork: art == null ? null : widgetVideoUri(art),
      ),
      builder: (_) => LocalMediaPlayerPage(
        source: source,
        resource: source.initial,
        preferences: prefs,
        explicitQueue: season != null,
        failureMessage: '组件播放资源不可用',
      ),
    ),
  );
}
