part of 'media_server_repository.dart';

extension _CatalogQueries on MediaServerRepository {
  Future<List<MediaItem>> _favoritePages(
    Server server,
    Map<String, String> query, {
    Future<void>? abortTrigger,
  }) async {
    if (!server.kind.hasFavorites) return const [];
    const pageSize = 100;
    const maximumPages = 1000;
    final items = <MediaItem>[];
    final seen = <String>{};
    var startIndex = 0;
    var cancelled = false;
    abortTrigger?.then<void>((_) => cancelled = true, onError: (_, _) {});
    for (var index = 0; index < maximumPages; index++) {
      final response = await _getUserItems(server, {
        ...query,
        'Recursive': 'true',
        'Filters': 'IsFavorite',
        'StartIndex': '$startIndex',
        'Limit': '$pageSize',
      }, abortTrigger: abortTrigger);
      if (cancelled) throw http.RequestAbortedException();
      final page = _catalogPage(server, response);
      final previousLength = items.length;
      items.addAll(page.items.where((item) => seen.add(item.id)));
      startIndex += page.items.length;
      final total = response['TotalRecordCount'];
      if (items.length == previousLength ||
          (total is int && total > 0 && startIndex >= total) ||
          (total == null && page.items.length < pageSize)) {
        break;
      }
    }
    return List.unmodifiable(items);
  }

  Future<List<MediaItem>> _homeItems(
    Server server,
    Map<String, String> sort, {
    String includeItemTypes = 'Movie,Series,Episode',
    Future<void>? abortTrigger,
  }) async => (await _homeItemsPage(
    server,
    sort,
    includeItemTypes: includeItemTypes,
    abortTrigger: abortTrigger,
  )).items;

  Future<MediaItemPage> _homeItemsPage(
    Server server,
    Map<String, String> sort, {
    String includeItemTypes = 'Movie,Series,Episode',
    int startIndex = 0,
    int limit = 20,
    Future<void>? abortTrigger,
  }) async {
    final response = await _getUserItems(server, {
      ...sort,
      'Recursive': 'true',
      'IncludeItemTypes': includeItemTypes,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,CriticRating,OfficialRating,RecursiveItemCount,Genres,UserData,ImageTags,BackdropImageTags,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
    }, abortTrigger: abortTrigger);
    return _catalogPage(server, response);
  }

  Future<List<OtherPlaybackSource>> _searchOtherPlaybackSourcesOnServer(
    Server server, {
    required MediaItem reference,
    required List<String> terms,
    String? seriesTmdbId,
    required bool requireSeriesTmdbMatch,
    Future<void>? abortTrigger,
  }) async {
    if (reference.type == 'Episode') {
      return _searchMatchingEpisode(
        server,
        reference: reference,
        terms: terms,
        seriesTmdbId: seriesTmdbId,
        requireSeriesTmdbMatch: requireSeriesTmdbMatch,
        abortTrigger: abortTrigger,
      );
    }

    for (final term in terms) {
      final response = await _getUserItems(server, {
        'SearchTerm': term,
        'Recursive': 'true',
        'IncludeItemTypes': reference.type,
        'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,MediaSources,ProviderIds,DateCreated',
        'SortBy': 'SortName',
        'SortOrder': 'Ascending',
        'Limit': '50',
      }, abortTrigger: abortTrigger);
      final matches = <OtherPlaybackSource>[];
      for (final json in _itemJsonValues(response)) {
        final item = _mediaItem(server, json);
        if (!item.isPlayable || !_sameStandaloneItem(reference, item, terms)) {
          continue;
        }
        final match = await _otherPlaybackSource(server, item, json);
        if (match.mediaSources.isNotEmpty) matches.add(match);
      }
      if (matches.isNotEmpty) return matches;
    }
    return const [];
  }

  Future<List<OtherPlaybackSource>> _searchMatchingEpisode(
    Server server, {
    required MediaItem reference,
    required List<String> terms,
    String? seriesTmdbId,
    required bool requireSeriesTmdbMatch,
    required Future<void>? abortTrigger,
  }) async {
    final season = reference.numbering.season;
    final number = reference.numbering.episode;
    if (season == null || number == null) return const [];
    final mapped = seriesTmdbId == null
        ? null
        : await EpisodeMapping(server, seriesTmdbId).target(season, number);
    if (mapped != null) {
      final detail = await _detailJson(server, mapped);
      final item = _mediaItem(server, detail.json);
      if (item.id != mapped ||
          item.type != 'Episode' ||
          !item.isPlayable ||
          item.seriesId == null) {
        return const [];
      }
      final parent = await _detailJson(server, item.seriesId!);
      if (_mediaItem(server, parent.json).tmdbId != seriesTmdbId ||
          compareIds(reference.providerIds, item.providerIds) ==
              IdentityAgreement.conflict) {
        return const [];
      }
      final source = await _otherPlaybackSource(server, item, detail.json);
      return source.mediaSources.isEmpty ? const [] : [source];
    }
    for (final term in terms) {
      final seriesResponse = await _getUserItems(server, {
        'SearchTerm': term,
        'Recursive': 'true',
        'IncludeItemTypes': 'Series',
        'Fields': 'PrimaryImageAspectRatio,ProductionYear,RecursiveItemCount,UserData,ImageTags,ProviderIds',
        'Limit': '20',
      }, abortTrigger: abortTrigger);
      final candidates = _itemJsonValues(seriesResponse)
          .map((json) => (json: json, item: _mediaItem(server, json)))
          .where(
            (candidate) =>
                (requireSeriesTmdbMatch ||
                    (seriesTmdbId != null && candidate.item.tmdbId != null))
                ? candidate.item.tmdbId == seriesTmdbId
                : _sameTitle(candidate.item.name, term),
          )
          .toList();
      if (candidates.length != 1) continue;
      final series = candidates.single;
      if (compareIds(reference.seriesProviderIds, series.item.providerIds) ==
          IdentityAgreement.conflict) {
        continue;
      }

      final episodeResponse = await _catalog(server, abortTrigger).episodes(
        series.item.id,
        season: requireSeriesTmdbMatch ? '$season' : null,
      );
      final episodeCount =
          series.item.recursiveItemCount ??
          (episodeResponse['TotalRecordCount'] as num?)?.toInt();
      final matches = <OtherPlaybackSource>[];
      for (final json in _itemJsonValues(episodeResponse)) {
        final item = _mediaItem(server, json);
        if (item.type != 'Episode' ||
            item.isMissing ||
            item.isVirtual ||
            compareIds(reference.providerIds, item.providerIds) ==
                IdentityAgreement.conflict ||
            item.numbering.extra ||
            (item.numbering.special && season != 0) ||
            (compareIds(reference.providerIds, item.providerIds) !=
                    IdentityAgreement.same &&
                (item.numbering.season != season ||
                    item.numbering.episode != number ||
                    item.numbering.end != reference.numbering.end))) {
          continue;
        }
        final match = await _otherPlaybackSource(
          server,
          item,
          json,
          episodeCount: episodeCount,
        );
        if (match.mediaSources.isNotEmpty) matches.add(match);
      }
      if (matches.isNotEmpty) return matches;
    }
    return const [];
  }

  List<Map<String, dynamic>> _itemJsonValues(_Row response) {
    final values = response['Items'];
    if (values is! List) return const [];
    return values
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList(growable: false);
  }

  MediaItem _mediaItem(Server server, Map<String, dynamic> json) =>
      MediaItem.fromJson(
        json,
        imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
      );

  Future<OtherPlaybackSource> _otherPlaybackSource(
    Server server,
    MediaItem item,
    Map<String, dynamic> json, {
    int? episodeCount,
  }) async {
    var sources = PlaybackMediaSource.fromJsonList(json['MediaSources']);
    if (sources.isEmpty) {
      final detail = await _detailJson(server, item.id);
      sources = PlaybackMediaSource.fromJsonList(detail.json['MediaSources']);
    }
    if (sources.isEmpty) {
      final playbackInfo = await _optionalPlaybackInfoJson(server, item.id);
      sources = PlaybackMediaSource.fromJsonList(playbackInfo?['MediaSources']);
    }
    sources = sources.where(_isConcretePlaybackSource).toList(growable: false);
    return OtherPlaybackSource(
      server: server,
      item: item,
      mediaSources: sources,
      episodeCount: episodeCount,
      addedAt: DateTime.tryParse(json['DateCreated'] as String? ?? ''),
    );
  }

  bool _isConcretePlaybackSource(PlaybackMediaSource source) =>
      source.bitrate != null ||
      source.sizeBytes != null ||
      source.width != null ||
      source.height != null ||
      source.videoCodec != null ||
      source.container != null ||
      source.supportsDirectPlay ||
      source.supportsDirectStream ||
      source.supportsTranscoding;

  bool _sameStandaloneItem(
    MediaItem reference,
    MediaItem candidate,
    List<String> terms,
  ) {
    if (reference.type != candidate.type) return false;
    final agreement = compareIds(reference.providerIds, candidate.providerIds);
    if (agreement != IdentityAgreement.insufficient) {
      return agreement == IdentityAgreement.same;
    }
    if (reference.year != null &&
        candidate.year != null &&
        reference.year != candidate.year) {
      return false;
    }
    return terms.any((term) => _sameTitle(candidate.name, term));
  }

  bool _sameTitle(String left, String right) =>
      _normalizedTitle(left) == _normalizedTitle(right);

  String _normalizedTitle(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s\-_.:,;·•/\\()\[\]{}]+'), '');
}
