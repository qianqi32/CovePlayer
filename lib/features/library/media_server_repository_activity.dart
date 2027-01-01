part of 'media_server_repository.dart';

extension _MediaServerActivity on MediaServerRepository {
  Future<List<MediaItem>> _activityItems(
    Server server,
    TraktService service,
    String feed, {
    required Future<void>? abortTrigger,
    Set<String>? types,
  }) async {
    await service.load();
    final revision = service.accountRevision;
    final rows = await service.activity(feed);
    final result = <String, MediaItem>{};
    final series = <String, Future<MediaItem?>>{};
    Future<MediaItem?> resolve(Map<String, dynamic> row) async {
      if (_disposeAbort.isCompleted || revision != service.accountRevision) {
        throw http.RequestAbortedException();
      }
      final episode = row['episode'] as Map?;
      final movie = row['movie'] as Map?;
      final media = movie ?? row['show'] as Map?;
      final type = movie != null
          ? 'Movie'
          : episode != null
          ? 'Episode'
          : 'Series';
      if (media == null || (types != null && !types.contains(type))) {
        return null;
      }
      final ids = media['ids'] as Map?;
      final title = media['title'] as String?;
      if (ids == null || ids.isEmpty || title == null || title.isEmpty) {
        return null;
      }
      final providers = <String, String>{
        for (final key in ['tmdb', 'imdb', 'tvdb'])
          if (ids[key] != null && ids[key].toString().isNotEmpty)
            key: ids[key].toString(),
      };
      if (providers.isEmpty) return null;
      final parentType = movie != null ? 'Movie' : 'Series';
      final key = '$parentType:$providers';
      final parent = await series.putIfAbsent(key, () async {
        if (server.kind == ServerKind.emby) {
          final direct = await searchByProvider(
            server,
            providers.entries.first,
            parentType,
            abortTrigger: abortTrigger,
          );
          if (direct.isNotEmpty) {
            return direct.length == 1 &&
                    direct.single.type == parentType &&
                    compareIds(providers, direct.single.providerIds) ==
                        IdentityAgreement.same
                ? direct.single
                : null;
          }
        }
        final matches = await search(
          server,
          title,
          includeItemTypes: parentType,
          abortTrigger: abortTrigger,
        );
        final exact = matches.where(
          (item) =>
              item.type == parentType &&
              compareIds(providers, item.providerIds) == IdentityAgreement.same,
        );
        return exact.length == 1 ? exact.single : null;
      });
      if (parent == null) return null;
      var item = parent;
      if (episode != null) {
        final season = episode['season'];
        final number = episode['number'];
        if (season is! int || number is! int) return null;
        final mapped = parent.tmdbId == null
            ? null
            : await EpisodeMapping(
                server,
                parent.tmdbId!,
              ).target(season, number);
        final response = await _catalog(
          server,
          abortTrigger,
        ).episodes(parent.id, season: mapped == null ? '$season' : null);
        final episodes = _catalogPage(server, response).items.where(
          (candidate) =>
              candidate.type == 'Episode' &&
              candidate.isPlayable &&
              candidate.hasUnambiguousEpisodeNumber &&
              (mapped != null
                  ? candidate.id == mapped
                  : candidate.parentIndexNumber == season &&
                        candidate.indexNumber == number),
        );
        if (episodes.length != 1) return null;
        item = episodes.single.withSeriesIds(parent.providerIds);
        if (compareIds(episode['ids'] as Map? ?? const {}, item.providerIds) ==
                IdentityAgreement.conflict ||
            (item.indexNumberEnd ?? number) != number) {
          return null;
        }
      }
      if (feed == 'playback') {
        final progress = row['progress'];
        final ticks = item.runtimeTicks ?? 0;
        if (!item.isPlayable ||
            progress is! num ||
            progress <= 0 ||
            progress >= 100 ||
            ticks <= 0) {
          return null;
        }
        final paused = DateTime.tryParse(row['paused_at'] as String? ?? '');
        final minutes = (episode ?? movie)?['runtime'];
        if (!incomingWins(item, paused) ||
            (minutes is num &&
                minutes > 0 &&
                !compatibleRuntime(ticks, (minutes * 600000000).round()))) {
          return item.hasResume ? item : null;
        }
        item = item.withActivityProgress(
          (ticks * progress / 100).round(),
          paused,
        );
      }
      return item;
    }

    // 限制每台服务器的并发请求，同时保留外部服务给出的顺序。
    for (var start = 0; start < rows.length; start += 4) {
      final batch = await Future.wait(rows.skip(start).take(4).map(resolve));
      for (final item in batch.whereType<MediaItem>()) {
        final old = result[item.id];
        if (old == null || incomingWins(old, item.lastPlayedAt)) {
          result[item.id] = item;
        }
      }
    }
    if (revision != service.accountRevision) {
      throw http.RequestAbortedException();
    }
    return result.values.toList();
  }
}
