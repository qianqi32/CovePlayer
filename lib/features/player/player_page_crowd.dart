part of 'player_page.dart';

extension _PlayerPageCrowd on _PlayerPageState {
  Future<void> _lookupCrowd(int generation, Server server) async {
    final item = _currentItem;
    if (!mounted ||
        _isLeaving ||
        generation != _playbackMetadataGeneration ||
        item == null ||
        item.id != _target.itemId ||
        !widget.preferences.crowdSegments ||
        server.isPrivate ||
        _target.mediaSegments.any((e) => e.isValid && !e.inferred)) {
      return;
    }
    try {
      final episode = item.type == 'Episode';
      if (!episode && item.type != 'Movie') return;
      final season = item.parentIndexNumber ?? item.numbering.season;
      final number = item.indexNumber ?? item.numbering.episode;
      if (episode &&
          (season == null || number == null || item.seriesId == null)) {
        return;
      }
      final identity = episode
          ? await _repository.detail(server, item.seriesId!)
          : item;
      if (!mounted ||
          generation != _playbackMetadataGeneration ||
          !widget.preferences.crowdSegments) {
        return;
      }
      final rows = await CrowdSegments.lookup(
        tmdb: identity.tmdbId,
        imdb: identity.imdbId,
        season: episode ? season : null,
        episode: episode ? number : null,
      );
      if (!mounted ||
          generation != _playbackMetadataGeneration ||
          _isLeaving ||
          rows.isEmpty) {
        return;
      }
      _refreshView(() => _crowdSegments = rows);
      _autoSkipSegmentAtPosition();
    } on Object {
      return;
    }
  }
}
