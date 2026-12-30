part of 'player_page.dart';

extension _PlayerPageTrackDefaults on _PlayerPageState {
  int? _defaultStreamIndex(List<MediaStream> streams) => streams
      .where((stream) => stream.isDefault)
      .map((stream) => stream.index)
      .firstOrNull;

  int? _streamIndexForFingerprint(
    Iterable<MediaStream> streams,
    PlaybackTrackFingerprint? fingerprint,
  ) {
    if (fingerprint == null || fingerprint.isEmpty) return null;
    MediaStream? result;
    var score = 0;
    for (final stream in streams) {
      final candidateScore = fingerprint.matchScore(_trackFingerprint(stream));
      if (candidateScore > score) {
        result = stream;
        score = candidateScore;
      }
    }
    return result?.index;
  }

  PlaybackTrackFingerprint _trackFingerprint(MediaStream stream) =>
      PlaybackTrackFingerprint(
        type: stream.type.toLowerCase() == 'audio' ? 'audio' : 'subtitle',
        label: stream.label,
        language: stream.language,
        codec: stream.codec,
        channelLayout: stream.channelLayout,
        isExternal: stream.isExternal,
        isForced: stream.isForced,
      );

  List<_Track> get _subtitleTracksForPicker {
    final tracks = _mergeServerTracks(
      _subtitleTracks,
      _target.subtitleStreams,
      selectedStreamIndex: _subtitleSelectionDisabled
          ? null
          : _preferredSubtitleStreamIndex,
      secondaryStreamIndex: _preferredSecondarySubtitleStreamIndex,
      selectionDisabled: _subtitleSelectionDisabled,
    ).toList();
    if (_isAndroid && !_usesMpv) {
      for (final entry in _source.externalSubtitles.indexed) {
        final subtitle = entry.$2;
        if (!subtitle.isVobSubSidecar) continue;
        final id = 'external-${entry.$1}';
        if (tracks.any((track) => track.id == id)) continue;
        tracks.add(
          _Track(
            id: id,
            label: subtitle.label,
            selected: false,
            secondarySelected:
                _nonMpvSecondaryTrack?.id == id &&
                _nonMpvSecondaryTrack?.label == subtitle.label,
            secondaryOnly: true,
          ),
        );
      }
    }
    return List.unmodifiable(tracks);
  }

  List<_Track> get _audioTracksForPicker {
    final tracks = _mergeServerTracks(
      _audioTracks,
      _target.audioStreams,
      selectedStreamIndex: _preferredAudioStreamIndex,
    ).toList();
    if (!_playerCapabilities.supportsExternalAudio) {
      return tracks;
    }
    final failureKeys = <String>{};
    for (final failure in _externalAudioFailures) {
      if (!failureKeys.add(playerAudioTrackFailureIdentity(failure))) continue;
      tracks.add(
        _Track(
          label: failure.label,
          language: failure.language,
          selected: false,
          selectable: false,
          failureMessage: failure.message,
        ),
      );
    }
    return tracks;
  }

  List<_Track> _mergeServerTracks(
    List<_Track> nativeTracks,
    List<MediaStream> streams, {
    int? selectedStreamIndex,
    int? secondaryStreamIndex,
    bool selectionDisabled = false,
  }) {
    final result = <_Track>[];
    final claimedStreamIndexes = <int>{};
    for (final track in nativeTracks) {
      final stream = _matchingStream(
        streams,
        track,
        excludedIndexes: claimedStreamIndexes,
      );
      final streamIndex = stream?.index;
      if (streamIndex != null) claimedStreamIndexes.add(streamIndex);
      result.add(
        _Track(
          groupIndex: track.groupIndex,
          trackIndex: track.trackIndex,
          id: track.id,
          streamIndex: streamIndex,
          label: track.label,
          language: track.language,
          selected: track.selected,
          secondarySelected: _usesMpv
              ? track.secondarySelected
              : _nonMpvSecondaryTrack != null &&
                    (streamIndex != null
                        ? streamIndex == _preferredSecondarySubtitleStreamIndex
                        : track.id == _nonMpvSecondaryTrack!.id &&
                              track.label == _nonMpvSecondaryTrack!.label),
          selectable: track.selectable,
          failureMessage: track.failureMessage,
        ),
      );
    }
    for (final stream in streams) {
      final streamIndex = stream.index;
      if (streamIndex != null && claimedStreamIndexes.contains(streamIndex)) {
        continue;
      }
      result.add(
        _Track(
          streamIndex: streamIndex,
          label: stream.label,
          language: stream.language,
          selected:
              !selectionDisabled &&
              (streamIndex == selectedStreamIndex ||
                  (selectedStreamIndex == null && stream.isDefault)),
          secondarySelected: _usesMpv
              ? streamIndex == secondaryStreamIndex
              : _nonMpvSecondaryTrack != null &&
                    streamIndex != null &&
                    streamIndex == secondaryStreamIndex,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  void _applyLanguagePreferences() {
    if (_usesMdk && _mdkController?.textureId.value == null) return;
    _applyInitialTrackSelection();
    if (!_appliedAudioLanguage && _audioTracks.isNotEmpty) {
      _appliedAudioLanguage = true;
      final audio = _firstMatchingTrack(
        _audioTracks,
        _preferences.audioLanguage,
      );
      if (audio != null) _selectTrack('audio', audio, revealControls: false);
    }
    if (!_appliedSubtitleLanguage && _subtitleTracks.isNotEmpty) {
      var language = _preferences.subtitleLanguage;
      if (widget.preferences.playerUiPreferences.foreignSubtitlesOnly) {
        final audio = _audioTracks.where((track) => track.selected).firstOrNull;
        if (audio == null) return;
        final choice = foreignSubtitleLanguage(
          preferred: language,
          locale: Localizations.localeOf(context).languageCode,
          audio: audio.language,
          label: audio.label,
        );
        if (choice == TrackLanguagePreference.system) {
          _appliedSubtitleLanguage = true;
          _selectTrack('subtitle', null, revealControls: false);
          return;
        }
        language = choice ?? language;
      }
      _appliedSubtitleLanguage = true;
      final subtitle = _firstMatchingTrack(_subtitleTracks, language);
      if (subtitle != null && (!_usesMdk || subtitle.id != null)) {
        _selectTrack('subtitle', subtitle, revealControls: false);
      }
    }
    _applyPreferredSecondarySubtitle();
  }

  void _applyInitialTrackSelection() {
    if (!_appliedInitialAudioSelection && _audioTracks.isNotEmpty) {
      _appliedInitialAudioSelection = true;
      if (_isLocalPlayback && _localSavedSelection != null) {
        final localSelection = _localSavedSelection!;
        if (localSelection.audioDefault != true &&
            localSelection.audio != null) {
          final audio = _bestTrackForFingerprint(
            _audioTracks,
            'audio',
            localSelection.audio!,
          );
          if (audio != null) {
            _appliedAudioLanguage = true;
            _selectTrack('audio', audio, revealControls: false);
          }
        }
      } else {
        final audioIndex = _preferredAudioStreamIndex;
        if (audioIndex != null) {
          final audio = _trackForStreamIndex(
            _audioTracks,
            _target.audioStreams,
            audioIndex,
          );
          if (audio != null) {
            _appliedAudioLanguage = true;
            _selectTrack('audio', audio, revealControls: false);
          }
        }
      }
    }
    if (!_appliedInitialSubtitleSelection && _subtitleTracks.isNotEmpty) {
      _appliedInitialSubtitleSelection = true;
      if (_isLocalPlayback && _localSavedSelection != null) {
        final localSelection = _localSavedSelection!;
        if (localSelection.subtitlesDisabled == true) {
          _appliedSubtitleLanguage = true;
          _selectTrack('subtitle', null, revealControls: false);
        } else if (localSelection.primarySubtitleDefault != true &&
            localSelection.primarySubtitle != null) {
          final subtitle = _bestTrackForFingerprint(
            _subtitleTracks,
            'subtitle',
            localSelection.primarySubtitle!,
          );
          if (subtitle != null && (!_usesMdk || subtitle.id != null)) {
            _appliedSubtitleLanguage = true;
            _selectTrack('subtitle', subtitle, revealControls: false);
          }
        }
      } else {
        final subtitleIndex = _preferredSubtitleStreamIndex;
        if (_usesMdk &&
            _source.externalSubtitles.any((entry) => entry.selectedByDefault)) {
          _appliedSubtitleLanguage = true;
        }
        if (subtitleIndex != null) {
          final subtitle = _trackForStreamIndex(
            _subtitleTracks,
            _target.subtitleStreams,
            subtitleIndex,
          );
          if (subtitle != null &&
              (!_usesMdk ||
                  (subtitle.id != null &&
                      !_source.externalSubtitles.any(
                        (entry) => entry.selectedByDefault,
                      )))) {
            _appliedSubtitleLanguage = true;
            _selectTrack('subtitle', subtitle, revealControls: false);
          }
        } else if (_subtitleSelectionDisabled) {
          _appliedSubtitleLanguage = true;
          _selectTrack('subtitle', null, revealControls: false);
        }
      }
    }
  }

  _Track? _bestTrackForFingerprint(
    List<_Track> tracks,
    String type,
    PlaybackTrackFingerprint fingerprint,
  ) {
    _Track? best;
    var bestScore = 0;
    for (final track in tracks) {
      final candidate = _localTrackFingerprint(type, track);
      if (candidate == null) continue;
      final score = fingerprint.matchScore(candidate);
      if (score > bestScore) {
        bestScore = score;
        best = track;
      }
    }
    return best;
  }

  PlaybackTrackFingerprint? _localTrackFingerprint(String type, _Track track) {
    final label = track.label.trim();
    final language = normalizePlaybackLanguageCode(track.language);
    if (label.isEmpty && language == null) return null;
    return PlaybackTrackFingerprint(
      type: type == 'audio' ? 'audio' : 'subtitle',
      label: label.isEmpty ? null : label,
      language: language,
    );
  }

  void _applyPreferredSecondarySubtitle({bool forcePreference = false}) {
    final candidates = _usesMpv ? _subtitleTracks : _subtitleTracksForPicker;
    final availableTracks = candidates
        .where((track) {
          if (track.selected || !track.selectable) return false;
          return _preferredSubtitleStreamIndex == null ||
              track.streamIndex != _preferredSubtitleStreamIndex;
        })
        .toList(growable: false);
    if (!_supportsSecondarySubtitle ||
        availableTracks.isEmpty ||
        _appliedSecondarySubtitleLanguage) {
      return;
    }
    _appliedSecondarySubtitleLanguage = true;
    if (!forcePreference && _secondarySubtitleSelectionDisabled) return;
    final secondaryIndex = forcePreference
        ? null
        : _preferredSecondarySubtitleStreamIndex;
    final remembered = secondaryIndex == null
        ? null
        : _trackForStreamIndex(
            availableTracks,
            _target.subtitleStreams,
            secondaryIndex,
          );
    if (remembered != null) {
      _selectTrack('secondarySubtitle', remembered, revealControls: false);
      return;
    }
    final language = _preferences.secondarySubtitleLanguage;
    if (language == TrackLanguagePreference.system) {
      if (forcePreference) {
        _selectTrack('secondarySubtitle', null, revealControls: false);
      }
      return;
    }
    final secondary = availableTracks.where((track) {
      return (track.id != null || !_usesMpv) &&
          matchesTrackLanguage(
            language,
            label: track.label,
            language: track.language,
          );
    }).firstOrNull;
    if (secondary != null) {
      _selectTrack('secondarySubtitle', secondary, revealControls: false);
    }
  }

  MediaStream? _selectedMediaStream(
    List<_Track> tracks,
    List<MediaStream> streams,
  ) {
    final selected = tracks.where((track) => track.selected).firstOrNull;
    return _matchingStream(streams, selected);
  }

  MediaStream? _preferredMediaStream(
    List<_Track> tracks,
    List<MediaStream> streams,
    int? preferredIndex,
  ) =>
      streams.where((stream) => stream.index == preferredIndex).firstOrNull ??
      _selectedMediaStream(tracks, streams);

  MediaStream? _matchingStream(
    List<MediaStream> streams,
    _Track? track, {
    Set<int>? excludedIndexes,
  }) {
    if (track == null || streams.isEmpty) return null;
    final pool = excludedIndexes == null || excludedIndexes.isEmpty
        ? streams
        : streams
              .where(
                (stream) =>
                    stream.index == null ||
                    !excludedIndexes.contains(stream.index),
              )
              .toList(growable: false);
    if (pool.isEmpty) return null;
    if (track.streamIndex != null) {
      final indexed = pool
          .where((stream) => stream.index == track.streamIndex)
          .firstOrNull;
      if (indexed != null) return indexed;
    }
    final trackLabel = track.label.trim().toLowerCase();
    final trackLanguage = normalizePlaybackLanguageCode(track.language);
    final trackTokens = playbackTrackLabelTokens(track.label);
    final trackScript = playbackTrackScriptVariant(
      label: track.label,
      language: track.language,
    );

    MediaStream? best;
    var bestScore = 0;
    for (final stream in pool) {
      var score = 0;
      final streamLanguage = normalizePlaybackLanguageCode(stream.language);
      if (trackLanguage != null && streamLanguage != null) {
        if (trackLanguage == streamLanguage) {
          score += 24;
        } else {
          continue;
        }
      }
      final streamLabel = stream.label.trim().toLowerCase();
      if (trackLabel.isNotEmpty && streamLabel == trackLabel) {
        score += 40;
      } else if (trackLabel.isNotEmpty &&
          streamLabel.isNotEmpty &&
          (streamLabel.contains(trackLabel) ||
              trackLabel.contains(streamLabel))) {
        score += 20;
      } else if (trackTokens.isNotEmpty) {
        final shared = trackTokens
            .intersection(playbackTrackLabelTokens(stream.label))
            .length;
        if (shared > 0) score += shared * 8;
      }
      final streamScript = playbackTrackScriptVariant(
        label: stream.label,
        language: stream.language,
      );
      if (trackScript.script != null && streamScript.script != null) {
        score += trackScript.script == streamScript.script ? 12 : -6;
      }
      if (score > bestScore) {
        bestScore = score;
        best = stream;
      }
    }
    return best;
  }

  MediaStream? _matchingMediaStream(
    List<MediaStream> streams,
    MediaStream? stream,
  ) {
    if (stream == null) return null;
    return streams.where((entry) => entry.label == stream.label).firstOrNull ??
        streams
            .where(
              (entry) =>
                  stream.language != null && entry.language == stream.language,
            )
            .firstOrNull;
  }

  _Track? _trackForStreamIndex(
    List<_Track> tracks,
    List<MediaStream> streams,
    int streamIndex,
  ) {
    final stream = streams
        .where((entry) => entry.index == streamIndex)
        .firstOrNull;
    if (stream == null) return null;
    return tracks
            .where((track) => track.streamIndex == streamIndex)
            .firstOrNull ??
        tracks.where((track) => track.label == stream.label).firstOrNull;
  }

  _Track? _firstMatchingTrack(
    List<_Track> tracks,
    TrackLanguagePreference preference,
  ) {
    if (preference == TrackLanguagePreference.system) return null;
    return tracks.where((track) {
      return matchesTrackLanguage(
        preference,
        label: track.label,
        language: track.language,
      );
    }).firstOrNull;
  }
}
