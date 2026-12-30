part of 'media_detail_page.dart';

typedef _PlaybackSelection = ({
  String? mediaSourceId,
  int? audioStreamIndex,
  int? subtitleStreamIndex,
  int? secondarySubtitleStreamIndex,
  bool subtitleSelectionDisabled,
  int? savedMaxBitrateMbps,
});

extension _MediaDetailPrewarm on _MediaDetailPageState {
  _PlaybackSelection _selection(MediaDetail detail, MediaItem item) {
    final savedSelection = widget.preferences.playbackSelection(
      _server.id,
      _server.userId,
      item.id,
      seriesId: item.seriesId ?? detail.seriesId,
      seasonId: item.seasonId,
    );
    final savedSource = savedSelection.sourceDefault == true
        ? null
        : _sourceForFingerprint(detail.mediaVersions, savedSelection.source);
    final selectedSource =
        detail.mediaVersions
            .where((source) => source.id == _selectedMediaSourceId)
            .firstOrNull ??
        savedSource ??
        detail.mediaVersions.firstOrNull;
    final savedAudio = _trackForFingerprint(
      selectedSource?.audioTracks ?? const [],
      savedSelection.audio,
    );
    final savedSubtitle = _trackForFingerprint(
      selectedSource?.subtitleTracks ?? const [],
      _subtitleSelectionOverridden ? null : savedSelection.primarySubtitle,
    );
    final savedSecondarySubtitle = _trackForFingerprint(
      selectedSource?.subtitleTracks ?? const [],
      _subtitleSelectionOverridden ? null : savedSelection.secondarySubtitle,
    );
    final subtitleDisabled =
        _subtitleSelectionDisabled ||
        (!_subtitleSelectionOverridden &&
            savedSelection.subtitlesDisabled == true);
    return (
      mediaSourceId: _selectedMediaSourceId,
      audioStreamIndex:
          _audioSelectionOverridden && _selectedAudioStreamIndex == null
          ? null
          : _selectedAudioStreamIndex ??
                (savedSelection.audioDefault == true
                    ? null
                    : savedAudio?.index ??
                          selectedSource?.audioTracks
                              .where((track) => track.isDefault)
                              .firstOrNull
                              ?.index),
      subtitleStreamIndex: subtitleDisabled
          ? null
          : (!_subtitleSelectionOverridden &&
                savedSelection.primarySubtitleDefault == true)
          ? null
          : _selectedSubtitleStreamIndex ??
                savedSubtitle?.index ??
                selectedSource?.subtitleTracks
                    .where((track) => track.isDefault)
                    .firstOrNull
                    ?.index,
      secondarySubtitleStreamIndex:
          _secondarySubtitleSelectionOverridden &&
              _selectedSecondarySubtitleStreamIndex == null
          ? null
          : _selectedSecondarySubtitleStreamIndex ??
                (savedSelection.secondarySubtitleDisabled == true
                    ? null
                    : savedSecondarySubtitle?.index),
      subtitleSelectionDisabled: subtitleDisabled,
      savedMaxBitrateMbps: savedSelection.maxStreamingBitrateMbps,
    );
  }

  void _invalidateWarmSettings() {
    if (!mounted) return;
    if (widget.preferences.privatePlayback ||
        !widget.preferences.detailHeadPrefetchEnabled) {
      if (_prewarm.readingHead || widget.preferences.privatePlayback) {
        _prewarm.cancel();
      }
    }
    if (!_isStartingPlayback && !_isResolvingPlayback) _updateState(() {});
  }

  Record _warmKey(Server server, MediaItem item, _PlaybackSelection selection) {
    final prefs = widget.preferences;
    final remembered = prefs.playbackSelection(
      server.id,
      server.userId,
      item.id,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
    );
    return (
      server.id,
      server.userId,
      server.deviceId,
      server.url,
      server.streamUrlPrefix,
      item.id,
      selection,
      prefs.playerEngine,
      prefs.playbackVersionPreference,
      prefs.wifiMaxBitrateMbps,
      prefs.mobileMaxBitrateMbps,
      remembered.sourceDefault,
      remembered.source?.toJson().toString(),
      prefs.detailPrewarmEnabled,
      prefs.detailHeadPrefetchEnabled,
    );
  }

  void _schedulePrewarm(MediaDetail? detail) {
    final prefs = widget.preferences;
    final server = _server;
    if (kIsWeb ||
        !const {
          TargetPlatform.android,
          TargetPlatform.windows,
        }.contains(defaultTargetPlatform) ||
        detail == null ||
        prefs.privatePlayback ||
        (!prefs.detailPrewarmEnabled && !prefs.detailHeadPrefetchEnabled) ||
        !const {ServerKind.emby, ServerKind.jellyfin}.contains(server.kind)) {
      _prewarm.cancel();
      return;
    }
    final children = detail.playableChildren;
    final item = detail.isPlayable
        ? detail
        : MediaDetail.lastWatchedEpisodeFor(children) ??
              children.firstOrNull ??
              detail.playableItem;
    if (item == null ||
        item.isChannel ||
        item.isAudio ||
        !const {'Episode', 'Movie'}.contains(item.type)) {
      _prewarm.cancel();
      return;
    }
    final selection = _selection(detail, item);
    final runtime = resolveCurrentPlaybackRuntime(prefs.playerEngine).runtime;
    final remembered = prefs.playbackSelection(
      server.id,
      server.userId,
      item.id,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
    );
    final bitrate = selection.savedMaxBitrateMbps;
    _prewarm.schedule(
      server: server.id,
      key: _warmKey(server, item, selection),
      cacheTarget: prefs.detailPrewarmEnabled,
      negotiate: (abort) => _repository.playbackTarget(
        server,
        item.id,
        preferences: prefs.playbackPreferences(),
        runtime: runtime,
        preloadOnly: true,
        mediaSourceFingerprint:
            selection.mediaSourceId == null && remembered.sourceDefault != true
            ? remembered.source
            : null,
        mediaSourceId: selection.mediaSourceId,
        audioStreamIndex: selection.audioStreamIndex,
        subtitleStreamIndex: selection.subtitleStreamIndex,
        maxStreamingBitrateMbps: bitrate == 0 ? null : bitrate,
        startPosition: _resumePositionFor(item),
        abortTrigger: abort,
      ),
      readHead: (target, _) =>
          _prewarm.prefetch(server, target, runtime, prefs),
    );
  }
}
