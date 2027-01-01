import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../core/storage/app_preferences.dart';
import '../features/home/bangumi_calendar_client.dart';
import '../features/servers/session_controller.dart';
import '../features/servers/server.dart';
import '../features/library/media_server_repository.dart';
import '../features/library/media_detail_page.dart';
import '../features/library/media_item.dart';
import '../core/mcp/mcp_models.dart';
import '../core/mcp/mcp_playback_bridge.dart';

import '../core/mcp/mcp_tool_handlers.dart';

class AppMcpTools implements McpTools {
  AppMcpTools(this.session, this.preferences, this.navigator);
  final SessionController session;
  @override
  final AppPreferences preferences;
  final GlobalKey<NavigatorState> navigator;
  late final repository = MediaServerRepository(
    activityPreferences: preferences,
  );
  bool _opening = false;
  @override
  void dispose() => repository.dispose();
  String _id(Server s) => McpPlaybackBridge.serverId(s.id);
  String _name(Server s) => mcpText(s.serverName ?? s.kind.name);
  Json _item(Server server, MediaItem item) {
    final duration = item.runtimeTicks ?? 0, position = item.resumeTicks ?? 0;
    return {
      'serverId': _id(server),
      'serverName': _name(server),
      'itemId': item.id,
      'title': mcpText(item.name),
      'type': mcpText(item.type),
      'year': item.year,
      'rating': item.rating,
      'overview': mcpText(item.overview),
      'seriesName': mcpText(item.seriesName),
      'seasonNumber': item.parentIndexNumber,
      'episodeNumber': item.indexNumber,
      'positionSeconds': position / 1e7,
      'durationSeconds': duration / 1e7,
      'progressPercent': duration == 0
          ? 0
          : (100 * position / duration).clamp(0, 100),
      'lastPlayedAt': item.lastPlayedAt?.toUtc().toIso8601String(),
    };
  }

  @override
  Future<Object> call(String name, Json args) async {
    final servers = session.servers
        .where(
          (s) =>
              !s.isPrivate &&
              (args['serverId'] == null || _id(s) == args['serverId']),
        )
        .toList();
    if (args['serverId'] != null && servers.isEmpty) throw StateError('server');
    final value = await _run(name, args, servers);
    final encoded = jsonEncode(value);
    if (servers.any((s) => s.token.isNotEmpty && encoded.contains(s.token))) {
      throw StateError('redacted');
    }
    return value;
  }

  Future<Object> _run(String name, Json a, List<Server> servers) async {
    switch (name) {
      case 'list_servers':
        return [
          for (final s in servers)
            {
              'serverId': _id(s),
              'name': _name(s),
              'kind': s.kind.name,
              'connected':
                  session.isServerReachable(s) && !session.loginExpired(s),
            },
        ];
      case 'get_watch_calendar':
        return _calendar(a['days'] ?? 7);
      case 'get_playback_state':
      case 'control_playback':
      case 'select_track':
        return McpPlaybackBridge.run(name, a);
      case 'search_media':
      case 'get_continue_watching':
        final search = name == 'search_media';
        final type = switch (a['mediaType']) {
          'series' => 'Series',
          'movie' => 'Movie',
          'episode' => 'Episode',
          _ => 'Movie,Series,Episode',
        };
        final int limit = a['limit'] ?? (search ? 20 : 15);
        final groups = await Future.wait(
          servers.map((s) async {
            final items = search
                ? await repository.search(s, a['query'], includeItemTypes: type)
                : await repository.resumeItems(s);
            return items
                .where((i) => validMcpItemId(i.id))
                .take(limit)
                .map((i) => _item(s, i));
          }),
        );
        final items = groups.expand((g) => g).toList();
        if (!search) {
          items.sort(
            (x, y) =>
                (y['lastPlayedAt'] ?? '').compareTo(x['lastPlayedAt'] ?? ''),
          );
        }
        return items.take(limit).toList();
    }
    return _media(name, a, servers.single);
  }

  Future<Object> _media(String name, Json a, Server s) async {
    final String id = a['itemId'];
    final detail = await repository.detail(s, id);
    if (detail.id != id) throw StateError('id');
    if (name == 'update_watch_status') {
      if (a['played'] != null) await repository.setPlayed(s, id, a['played']);
      if (a['favorite'] != null) {
        await repository.setFavorite(s, id, a['favorite']);
      }
      return {'updated': true};
    }
    if (name == 'play_media') return _play(s, detail, a);
    final episodes = detail.isSeries || detail.isSeason
        ? await repository.playableEpisodesFor(s, detail)
        : detail.playableChildren;
    return {
      ..._item(s, detail),
      'episodes': [
        for (final e
            in episodes
                .where(
                  (e) =>
                      (a['seasonNumber'] == null ||
                          a['seasonNumber'] == e.parentIndexNumber) &&
                      validMcpItemId(e.id),
                )
                .take(100))
          _item(s, e),
      ],
      'versions': [
        for (final v in detail.mediaVersions.take(20))
          {
            'resolution': '${v.width ?? 0}x${v.height ?? 0}',
            'codec': mcpText(v.videoCodec),
            'audioTracks': [
              for (final t in v.audioTracks)
                {
                  'index': t.index,
                  'language': mcpText(t.language),
                  'codec': mcpText(t.codec),
                },
            ],
            'subtitleTracks': [
              for (final t in v.subtitleTracks)
                {
                  'index': t.index,
                  'language': mcpText(t.language),
                  'codec': mcpText(t.codec),
                },
            ],
          },
      ],
    };
  }

  Future<Json> _play(Server s, MediaDetail detail, Json args) async {
    if (_opening) throw StateError('busy');
    _opening = true;
    try {
      var item = detail.playableItem ?? detail;
      if (!validMcpItemId(item.id) || !item.isPlayable) {
        throw StateError('not playable');
      }
      final num? position = args['positionSeconds'];
      if (position != null) {
        item = item.withActivityProgress(
          (position * 1e7).round(),
          DateTime.now(),
        );
      }
      if (McpPlaybackBridge.command != null) {
        await McpPlaybackBridge.run('control_playback', {'action': 'stop'});
      }
      final ready = Completer<bool>();
      final context = navigator.currentState!.overlay!.context;
      if (!context.mounted) throw StateError('not ready');
      void finish(bool ok) {
        if (!ready.isCompleted) ready.complete(ok);
      }

      unawaited(
        startServerMediaPlayback(
          context,
          repository: repository,
          preferences: preferences,
          targetServer: s,
          item: item,
          session: session,
          resumeFromList: true,
          fromBeginning: args['fromStart'] == true || position == 0,
          onError: (_) => finish(false),
          onNegotiated: (_) => finish(true),
        ).then((_) => finish(false), onError: (Object _) => finish(false)),
      );
      if (!await ready.future.timeout(const Duration(seconds: 45))) {
        throw StateError('play');
      }
      return {'accepted': true};
    } finally {
      _opening = false;
    }
  }

  Future<List<Json>> _calendar(int days) async {
    final client = BangumiCalendarClient();
    try {
      final schedule = await client.schedule();
      final now = DateTime.now();
      return [
        for (var i = 0; i < days; i++)
          for (final item
              in schedule[DateTime(now.year, now.month, now.day + i).weekday] ??
                  const <BangumiScheduleItem>[])
            {
              'date': DateTime(
                now.year,
                now.month,
                now.day + i,
              ).toIso8601String().split('T').first,
              'title': mcpText(item.title),
            },
      ];
    } finally {
      client.close();
    }
  }
}
