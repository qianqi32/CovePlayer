part of 'mpv_video.dart';

extension _MpvTracks on _MpvVideoState {
  Future<void> _loadPreferredExternalSubtitleAfterReady() async {
    final subtitles = widget.source.externalSubtitles;
    final selectedSubtitle = subtitles
        .where((subtitle) => subtitle.selectedByDefault)
        .firstOrNull;
    if (selectedSubtitle == null) return;
    final selectionRevision = _initialSubtitleSelectionRevision;
    try {
      await _primaryMediaReady.future.timeout(const Duration(seconds: 15));
      if (_disposed) return;
      await widget.controller.addSubtitle(
        selectedSubtitle,
        select: true,
        expectedRevision: selectionRevision,
      );
    } on TimeoutException {
      return;
    } catch (error) {
      // A broken preferred subtitle must not stop the primary media.
      await widget.controller._recordSubtitleState(
        'mpv_subtitle_load_failed',
        level: RuntimeDiagnosticLevel.warning,
        error: error,
      );
    } finally {
      if (!_disposed) {
        widget.controller._preferredExternalSubtitlePending = false;
        _emitTracks();
      }
    }
  }

  Future<void> _loadExternalAudioTracksAfterReady() async {
    final tracks = _externalAudioTracks;
    if (tracks.isEmpty) return;
    try {
      await _primaryMediaReady.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      return;
    }
    if (_disposed) return;

    final selectedTrack = tracks
        .where((track) => track.selectedByDefault)
        .firstOrNull;
    final orderedTracks = <PlayerAudioTrack>[
      for (final track in tracks)
        if (!identical(track, selectedTrack)) track,
      ?selectedTrack,
    ];
    final previous = _player.state.track.audio;
    var loadedCount = 0;
    for (final track in orderedTracks) {
      if (_disposed) return;
      try {
        await _player.setAudioTrack(
          AudioTrack.uri(
            track.url.toString(),
            title: track.label,
            language: track.language,
          ),
        );
        widget.controller._markExternalAudioLoaded(_player, track.url);
        loadedCount++;
        if (!identical(track, selectedTrack)) {
          try {
            await _player.setAudioTrack(previous);
          } catch (_) {
            // Keep the sidecar loaded when the original track cannot be
            // restored; this does not change primary media availability.
          }
        }
      } catch (error) {
        if (!_reportedExternalAudioFailureKeys.add(track.url.toString())) {
          continue;
        }
        widget.onExternalAudioFailure?.call(
          PlayerAudioTrackFailure(
            label: track.label,
            codec: track.codec,
            language: track.language,
            message: _externalAudioFailureMessage(error),
            sourceKey: track.url.toString(),
          ),
        );
      }
    }
    if (_disposed || loadedCount == 0) return;
    if (selectedTrack == null) {
      try {
        await _player.setAudioTrack(previous);
      } catch (_) {
        // Keep the successfully opened media playable.
      }
    }
    _emitTracks();
  }

  void _emitTracks() {
    // 主媒体就绪前，待加载的外挂字幕也会出现在列表中，此时 sub-add 会失败。
    if (_disposed || !_primaryMediaReady.isCompleted) return;
    final generation = ++_trackEmissionGeneration;
    unawaited(_emitTracksWithNativeSelection(generation));
  }

  Future<void> _emitTracksWithNativeSelection(int generation) async {
    final native = _player.platform;
    String? subtitleId;
    if (native is NativePlayer) {
      try {
        subtitleId = (await native.getProperty('sid')).trim();
      } on Object {
        subtitleId = null;
      }
    }
    if (_disposed || generation != _trackEmissionGeneration) return;
    final state = _player.state;
    final selectedSubtitleId = subtitleId?.isNotEmpty == true
        ? subtitleId!
        : state.track.subtitle.id;
    final audioTracks = state.tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => PlaybackVideoTrack(
            id: track.id,
            label: _trackLabel(track.title, track.language, track.id),
            language: track.language,
            selected: state.track.audio.id == track.id,
          ),
        )
        .toList();
    final subtitleTracks = state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => PlaybackVideoTrack(
            id: track.id,
            label: _trackLabel(track.title, track.language, track.id),
            language: track.language,
            selected: selectedSubtitleId == track.id,
          ),
        )
        .toList();
    final deferredSubtitleTracks = widget.controller._deferredSubtitleTracks(
      subtitleTracks.map((track) => track.id).toSet(),
      selectedSubtitleId,
    );
    final visibleAudioTracks = audioTracks.isEmpty
        ? _restoreCachedSelection(_lastAudioTracks, state.track.audio.id)
        : audioTracks;
    final visibleSubtitleTracks = [
      ...(subtitleTracks.isEmpty
          ? _restoreCachedSelection(_lastSubtitleTracks, selectedSubtitleId)
          : subtitleTracks),
      ...deferredSubtitleTracks,
    ];
    if (audioTracks.isNotEmpty) _lastAudioTracks = audioTracks;
    if (subtitleTracks.isNotEmpty) _lastSubtitleTracks = subtitleTracks;
    widget.onTracks(
      PlaybackVideoTracks(
        audio: visibleAudioTracks,
        subtitles: visibleSubtitleTracks,
        secondarySubtitleId: widget.controller._secondarySubtitleId,
      ),
    );
    unawaited(_syncSecondarySubtitleVisibility());
    unawaited(widget.controller._recordSubtitleState('mpv_subtitle_tracks'));
  }

  List<PlaybackVideoTrack> _restoreCachedSelection(
    List<PlaybackVideoTrack> tracks,
    String selectedId,
  ) {
    if (tracks.isEmpty || selectedId == 'auto') return tracks;
    return tracks
        .map(
          (track) => track.copyWith(
            selected: selectedId != 'no' && track.id == selectedId,
          ),
        )
        .toList(growable: false);
  }

  String _trackLabel(String? title, String? language, String id) {
    if (title != null && title.isNotEmpty) return title;
    if (language != null && language.isNotEmpty) return language;
    return '轨道 $id';
  }
}
