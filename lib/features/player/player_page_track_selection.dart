part of 'player_page.dart';

extension _PlayerPageTrackSelection on _PlayerPageState {
  void _selectTrack(String type, _Track? track, {bool revealControls = true}) {
    if (revealControls &&
        _refreshingStream &&
        (type == 'audio' ||
            type == 'subtitle' ||
            type == 'secondarySubtitle')) {
      if (mounted && !_isLeaving) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    if (type == 'secondarySubtitle' &&
        track != null &&
        _subtitleTracksForPicker.any(
          (primary) => primary.selected && primary.hasSameIdentity(track),
        )) {
      if (revealControls && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('副字幕不能与当前主字幕使用同一轨道'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (type == 'subtitle' &&
        revealControls &&
        _subtitleOperationInProgress &&
        _aiTranslationSession?.active == false) {
      showCoveFeedback(context, '正在准备 AI 字幕，请稍后选择轨道');
      return;
    }
    if (_usesMdk &&
        (_isLeaving ||
            _refreshingStream ||
            _switchingItem ||
            _switchingEngine ||
            _mdkController?.textureId.value == null)) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    if (track != null && !track.selectable) {
      if (mounted) showCoveFeedback(context, context.l10n.text('外挂音轨无法打开'));
      return;
    }
    if (type == 'subtitle') {
      if (revealControls &&
          !_usesNativeVideo &&
          _automaticPrimaryPendingSelection != null &&
          track != null &&
          track.id == null) {
        if (mounted) {
          showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
        }
        return;
      }
      if (revealControls) {
        _cancelPendingAutomaticSubtitleSelection();
        _automaticPrimaryRestoring = false;
      }
      _nextAutomaticSubtitleGeneration(false);
      _automaticSubtitleAttempts.removeWhere(
        (value) => value.contains('|primary|'),
      );
      if (track == null || !_isAutomaticSubtitleTrack(track)) {
        _automaticSubtitleOriginalPrimary = track;
      }
    } else if (type == 'secondarySubtitle') {
      _nextAutomaticSubtitleGeneration(true);
      _automaticSubtitleAttempts.removeWhere(
        (value) => value.contains('|secondary|'),
      );
      if (track == null || !_isAutomaticSubtitleTrack(track)) {
        _automaticSubtitleOriginalSecondary = track;
      }
    }
    if (revealControls && (type == 'subtitle' || type == 'secondarySubtitle')) {
      _cancelWholeSubtitleTranslation();
    }
    if (type == 'subtitle' && revealControls && _aiTranslationSession != null) {
      _stopAiTranslation();
    }
    if (type == 'secondarySubtitle' && !_usesMpv) {
      if (revealControls) _appliedSecondarySubtitleLanguage = true;
      unawaited(
        _selectNonMpvSecondarySubtitle(track, remember: revealControls),
      );
      if (revealControls) _revealControls();
      return;
    }
    final playbackRun = _playbackRuns.run;
    final subtitleChoiceRun = type == 'subtitle' ? ++_subtitleChoiceRun : null;
    final audioChoiceRun = type == 'audio' ? ++_audioChoiceRun : null;
    final previousAudioStreamIndex = _preferredAudioStreamIndex;
    final previousSubtitleStreamIndex = _preferredSubtitleStreamIndex;
    final previousSubtitleSelectionDisabled = _subtitleSelectionDisabled;
    final currentBurnedSubtitle = _target.burnedSubtitleStreamIndex(
      _preferredSubtitleStreamIndex,
      _subtitleMode,
      subtitlesDisabled: _subtitleSelectionDisabled,
    );
    MediaStream? selectedStream;
    if (type == 'audio') {
      selectedStream = _matchingStream(_target.audioStreams, track);
    } else if (type == 'subtitle') {
      selectedStream = _matchingStream(_target.subtitleStreams, track);
    } else if (type == 'secondarySubtitle') {
      selectedStream = _matchingStream(_target.subtitleStreams, track);
    }
    final trackIsNative = track == null
        ? true
        : _usesNativeVideo
        ? track.id != null
        : track.groupIndex != null && track.trackIndex != null;
    if (type == 'secondarySubtitle' &&
        selectedStream != null &&
        !trackIsNative) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('当前播放地址无法将该字幕作为副字幕'));
      }
      return;
    }
    if (type == 'audio') {
      _preferredAudioStreamIndex = selectedStream?.index;
    } else if (type == 'subtitle') {
      _preferredSubtitleStreamIndex = selectedStream?.index;
      _subtitleSelectionDisabled = track == null;
      if (revealControls) _appliedSubtitleLanguage = true;
    } else if (type == 'secondarySubtitle') {
      _preferredSecondarySubtitleStreamIndex = selectedStream?.index;
      if (revealControls) {
        _secondarySubtitleSelectionDisabled = track == null;
        _appliedSecondarySubtitleLanguage = true;
      }
    }
    final targetNeedsServerRendering =
        type == 'subtitle' &&
        selectedStream != null &&
        _target.subtitleNeedsServerRendering(selectedStream, _subtitleMode);
    final mustRenegotiate =
        _isServerPlayback &&
        (type == 'audio' || type == 'subtitle') &&
        ((!trackIsNative && selectedStream != null) ||
            targetNeedsServerRendering ||
            (type == 'subtitle' && currentBurnedSubtitle != null));
    if (mustRenegotiate) {
      // 转码后轨道列表仍可能包含只有服务器索引的条目，避免自动选择再次发出相同请求。
      final negotiated = _negotiatedTracks;
      final index = track == null ? -1 : selectedStream?.index;
      if (!revealControls &&
          negotiated != null &&
          negotiated.run == playbackRun &&
          index != null &&
          index == (type == 'audio' ? negotiated.audio : negotiated.subtitle)) {
        return;
      }
      unawaited(
        _renegotiateTrackSelection(
          type: type,
          track: track,
          selectedStream: selectedStream,
          previousAudioStreamIndex: previousAudioStreamIndex,
          previousSubtitleStreamIndex: previousSubtitleStreamIndex,
          previousSubtitleSelectionDisabled: previousSubtitleSelectionDisabled,
          rememberSelection: revealControls,
        ),
      );
      if (revealControls) _revealControls();
      return;
    } else if (_usesNativeVideo) {
      final delivery =
          _usesMdk &&
              _mdkController?.usesFlutterSubtitleOverlay == true &&
              type == 'subtitle' &&
              track?.id != null &&
              !track!.id!.startsWith('external-')
          ? _target.subtitleDeliveryUrls[selectedStream?.index]
          : null;
      final selection = _control('selectTrack', {
        'type': type == 'secondarySubtitle' ? 'secondarySubtitle' : type,
        'id': track?.id,
        if (delivery != null &&
            isTextSubtitleCodec(delivery.codec) &&
            delivery.codec?.trim().toLowerCase() != 'smi')
          'subtitle': PlayerSubtitle(
            url: delivery.url,
            label: delivery.label,
            codec: delivery.codec,
          ),
      });
      if (_usesMdk) {
        unawaited(
          selection
              .then((_) {
                if (!mounted ||
                    _isLeaving ||
                    playbackRun != _playbackRuns.run ||
                    (audioChoiceRun != null &&
                        audioChoiceRun != _audioChoiceRun) ||
                    (subtitleChoiceRun != null &&
                        subtitleChoiceRun != _subtitleChoiceRun) ||
                    !revealControls) {
                  return;
                }
                if (track == null ||
                    selectedStream != null ||
                    _isLocalPlayback) {
                  _rememberTrackSelection(type, selectedStream, track: track);
                }
                if (type == 'subtitle') {
                  _rememberLocalSubtitleSelection(track);
                }
              })
              .catchError((Object error) {
                if (!mounted ||
                    _isLeaving ||
                    _refreshingStream ||
                    _switchingItem ||
                    _switchingEngine ||
                    playbackRun != _playbackRuns.run ||
                    (audioChoiceRun != null &&
                        audioChoiceRun != _audioChoiceRun) ||
                    (subtitleChoiceRun != null &&
                        subtitleChoiceRun != _subtitleChoiceRun)) {
                  return;
                }
                if (type == 'audio' || type == 'subtitle') {
                  _refreshView(() {
                    if (type == 'audio') {
                      _preferredAudioStreamIndex = previousAudioStreamIndex;
                    } else {
                      _preferredSubtitleStreamIndex =
                          previousSubtitleStreamIndex;
                      _subtitleSelectionDisabled =
                          previousSubtitleSelectionDisabled;
                    }
                  });
                }
                RuntimeDiagnosticLog.instance.record(
                  level: RuntimeDiagnosticLevel.warning,
                  category: RuntimeDiagnosticCategory.playback,
                  event: 'mdk_track_selection_failed',
                  fields: {
                    'track_type': type,
                    'error': PlaybackDiagnostic.redact(
                      error.toString(),
                      sensitiveValues: _diagnosticSensitiveValues,
                    ),
                  },
                );
                showCoveFeedback(
                  context,
                  context.l10n.text('切换轨道失败，请重试'),
                  severity: CoveFeedbackSeverity.error,
                );
              }),
        );
      } else {
        unawaited(
          selection.then<void>(
            (_) {
              if (!mounted ||
                  _isLeaving ||
                  playbackRun != _playbackRuns.run ||
                  !revealControls ||
                  (audioChoiceRun != null &&
                      audioChoiceRun != _audioChoiceRun) ||
                  (subtitleChoiceRun != null &&
                      subtitleChoiceRun != _subtitleChoiceRun)) {
                return;
              }
              if (track == null || selectedStream != null || _isLocalPlayback) {
                _rememberTrackSelection(type, selectedStream, track: track);
              }
              if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
            },
            onError: (Object error) {
              if (mounted && !_isLeaving && playbackRun == _playbackRuns.run) {
                showCoveFeedback(
                  context,
                  context.l10n.text('切换轨道失败，请重试'),
                  severity: CoveFeedbackSeverity.error,
                );
              }
            },
          ),
        );
      }
    } else if (type == 'subtitle' &&
        track != null &&
        track.groupIndex == null) {
      // Media3 did not expose this server-declared subtitle as a local text
      // track. Re-negotiate with its stream index so the server can deliver it.
      unawaited(_refreshPlaybackTarget());
    } else {
      unawaited(
        _selectMedia3Track(
          type: type,
          track: track,
          selectedStream: selectedStream,
          playbackRun: playbackRun,
          audioChoiceRun: audioChoiceRun,
          subtitleChoiceRun: subtitleChoiceRun,
          previousAudioStreamIndex: previousAudioStreamIndex,
          previousSubtitleStreamIndex: previousSubtitleStreamIndex,
          previousSubtitleSelectionDisabled: previousSubtitleSelectionDisabled,
          remember: revealControls,
        ),
      );
    }
    if (revealControls) _revealControls();
  }

  Future<void> _selectMedia3Track({
    required String type,
    required _Track? track,
    required MediaStream? selectedStream,
    required int playbackRun,
    required int? audioChoiceRun,
    required int? subtitleChoiceRun,
    required int? previousAudioStreamIndex,
    required int? previousSubtitleStreamIndex,
    required bool previousSubtitleSelectionDisabled,
    required bool remember,
  }) async {
    try {
      await _control('selectTrack', {
        'type': type,
        'groupIndex': track?.groupIndex ?? -1,
        'trackIndex': track?.trackIndex ?? -1,
        if (type == 'subtitle' && track?.id != null) 'id': track!.id,
      });
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          audioChoiceRun != null && audioChoiceRun != _audioChoiceRun ||
          subtitleChoiceRun != null &&
              subtitleChoiceRun != _subtitleChoiceRun ||
          !remember) {
        return;
      }
      if (track == null || selectedStream != null || _isLocalPlayback) {
        _rememberTrackSelection(type, selectedStream, track: track);
      }
      if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
    } on Object catch (error) {
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          audioChoiceRun != null && audioChoiceRun != _audioChoiceRun ||
          subtitleChoiceRun != null &&
              subtitleChoiceRun != _subtitleChoiceRun) {
        return;
      }
      _refreshView(() {
        if (type == 'audio') {
          _preferredAudioStreamIndex = previousAudioStreamIndex;
        }
        if (type == 'subtitle') {
          _preferredSubtitleStreamIndex = previousSubtitleStreamIndex;
          _subtitleSelectionDisabled = previousSubtitleSelectionDisabled;
        }
      });
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'media3_track_selection_failed',
        fields: {'track_type': type, 'error_type': error.runtimeType},
      );
      showCoveFeedback(
        context,
        context.l10n.text('切换轨道失败，请重试'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _renegotiateTrackSelection({
    required String type,
    required _Track? track,
    required MediaStream? selectedStream,
    required int? previousAudioStreamIndex,
    required int? previousSubtitleStreamIndex,
    required bool previousSubtitleSelectionDisabled,
    required bool rememberSelection,
  }) async {
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    final itemId = _target.itemId;
    final succeeded = await _refreshPlaybackTarget(
      retryReason: type == 'audio' ? '切换音轨' : '切换字幕',
      preserveCurrentOnFailure: true,
    );
    if (!mounted ||
        _isLeaving ||
        _activeServer.id != serverId ||
        _activeServer.userId != userId ||
        _target.itemId != itemId) {
      return;
    }
    if (!succeeded) {
      if (_playbackRuns.run != playbackRun) return;
      _refreshView(() {
        if (type == 'audio') {
          _preferredAudioStreamIndex = previousAudioStreamIndex;
        } else if (type == 'subtitle') {
          _preferredSubtitleStreamIndex = previousSubtitleStreamIndex;
          _subtitleSelectionDisabled = previousSubtitleSelectionDisabled;
        }
      });
      return;
    }
    if (!rememberSelection || _playbackRuns.run != playbackRun + 1) return;
    if (track == null || selectedStream != null || _isLocalPlayback) {
      _rememberTrackSelection(type, selectedStream, track: track);
    }
    if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
  }

  void _rememberTrackSelection(
    String type,
    MediaStream? stream, {
    _Track? track,
  }) {
    final item = _currentItem;
    if (item == null || (!_isServerPlayback && !_isLocalPlayback)) return;
    final fingerprint = stream != null
        ? _trackFingerprint(stream)
        : track != null
        ? _localTrackFingerprint(type, track)
        : null;
    if (track != null && fingerprint == null) return;
    final preference = type == 'audio'
        ? fingerprint == null
              ? const PlaybackSelectionPreference(audioDefault: true)
              : PlaybackSelectionPreference(audio: fingerprint)
        : type == 'secondarySubtitle'
        ? fingerprint == null
              ? const PlaybackSelectionPreference(
                  secondarySubtitleDisabled: true,
                )
              : PlaybackSelectionPreference(secondarySubtitle: fingerprint)
        : fingerprint == null
        ? const PlaybackSelectionPreference(subtitlesDisabled: true)
        : PlaybackSelectionPreference(primarySubtitle: fingerprint);
    unawaited(_rememberPlaybackSelection(item, preference));
  }

  void _rememberLocalSubtitleSelection(_Track? track) {
    final session = widget.localSession;
    final item = _currentItem;
    if (session == null ||
        item == null ||
        session.source is! MediaSubtitlePreferenceSource) {
      return;
    }
    unawaited(
      (session.source as MediaSubtitlePreferenceSource)
          .rememberExternalSubtitle(
            MediaResourceRef(
              sourceId: session.source.descriptor.id,
              resourceId: item.id,
            ),
            label: track?.label,
          ),
    );
  }

  Future<void> _rememberPlaybackSelection(
    MediaItem item,
    PlaybackSelectionPreference preference,
  ) async {
    if (_privatePlayback || preference.isEmpty) return;
    if (_isLocalPlayback) {
      final session = widget.localSession;
      if (session == null) return;
      final currentResource =
          _queueIndex >= 0 && _queueIndex < session.queue.items.length
          ? session.queue.items[_queueIndex]
          : session.resource;
      await widget.preferences.rememberScopedPlaybackSelection(
        serverId: 'local:${session.source.descriptor.id}',
        userId: 'local',
        itemId: item.id,
        seriesId: localDirectorySelectionScope(currentResource, _source.url),
        preference: preference,
      );
      return;
    }
    final server = _activeServer;
    await widget.preferences.rememberScopedPlaybackSelection(
      serverId: server.id,
      userId: server.userId,
      itemId: item.id,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
      preference: preference,
    );
  }

  bool get _hasPrevious => _queueIndex > 0;
  int get _nextQueueIndex {
    final start = _queueIndex + 1;
    if (start >= _queue.length ||
        _queueIndex < 0 ||
        _queue[_queueIndex].type != 'Episode') {
      return start;
    }
    final current = _queue[_queueIndex].numbering;
    for (var i = start; i < _queue.length; i++) {
      final item = _queue[i];
      if (item.type != 'Episode' ||
          item.seriesId != _queue[_queueIndex].seriesId) {
        return i;
      }
      final next = item.numbering;
      if (next.extra || (!current.special && next.special)) continue;
      if (next.season == current.season &&
          current.end != null &&
          next.episode != null &&
          next.episode! <= current.end!) {
        continue;
      }
      return i;
    }
    return _queue.length;
  }

  bool get _hasNext => _nextQueueIndex < _queue.length;
}
