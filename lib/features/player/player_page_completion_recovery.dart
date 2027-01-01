part of 'player_page.dart';

extension _PlayerPageCompletionRecovery on _PlayerPageState {
  Future<void> _applyGain(int db) async {
    final request = ++_gainRequest;
    final run = _playbackRuns.run;
    final value = VolumeGain.clamp(db);
    var applied = false;
    try {
      applied = _usesMpv
          ? await _mpvController.setVolumeGain(value)
          : await Media3Video.control.invokeMethod<bool>('setVolumeGain', {
                  'sessionId': _media3SessionId,
                  'db': value,
                }) ==
                true;
    } on Object {
      applied = false;
    }
    if (!mounted || run != _playbackRuns.run || request != _gainRequest) return;
    if (applied) {
      _gainDb = value;
    } else {
      showCoveFeedback(context, '当前内核或音频输出不支持音量增强');
    }
    _trackPanelRevision.value++;
  }

  void _onMpvCoreCapabilities(
    int playbackRun,
    MpvCoreCapabilities capabilities,
  ) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _mpvCoreCapabilities = capabilities;
    if (_isWindows && _gainRequest == 0) {
      _gainDb = widget.preferences.playerUiPreferences.volumeGainDb;
    }
    if (_gainDb > 0) unawaited(_applyGain(_gainDb));
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_core_capabilities',
      fields: capabilities.toDiagnosticFields(),
    );
    if (capabilities.supports(MpvCoreCapability.secondarySubtitle)) {
      _applyPreferredSecondarySubtitle();
    }
    if (mounted) _refreshView(() {});
  }

  void _onMpvExternalAudioFailure(
    int playbackRun,
    PlayerAudioTrackFailure failure,
  ) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    final failureKey = playerAudioTrackFailureIdentity(failure);
    if (_externalAudioFailures.any(
      (current) => playerAudioTrackFailureIdentity(current) == failureKey,
    )) {
      return;
    }
    _refreshView(() {
      _externalAudioFailures = [..._externalAudioFailures, failure];
    });
  }

  void _onNativeCompleted(int playbackRun) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    if (_pendingNativeCompletion?.run == playbackRun) return;
    if (_skipUndo?.run == playbackRun) {
      _completionDuringSkip = true;
      return;
    }
    if (_previousPlaybackSource != null && !_primaryFirstFrameRendered) {
      final replacement = _playbackRuns.beginReplacement();
      unawaited(
        _finishNativeError(
          playbackRun,
          replacement,
          '媒体在显示首帧前结束',
          MpvNetworkPolicy.prematureStreamEnd(playMethod: _target.playMethod),
        ),
      );
      return;
    }
    final completion = _finishNativeCompletion(playbackRun);
    _pendingNativeCompletion = (run: playbackRun, future: completion);
    unawaited(
      completion.whenComplete(() {
        if (identical(_pendingNativeCompletion?.future, completion)) {
          _pendingNativeCompletion = null;
        }
      }),
    );
  }

  Future<void> _finishNativeCompletion(int playbackRun) async {
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
    await _ignoreReportError(_reportStopped(_position));
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _onCompleted();
  }

  void _onPlaybackUnexpectedEnd(int playbackRun, PlaybackUnexpectedEnd end) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return;

    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_premature_end',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'position_ms': end.position.inMilliseconds,
        'duration_ms': end.duration.inMilliseconds,
        'remaining_ms': end.remaining.inMilliseconds,
      },
    );
    if (end.transportInterrupted && (_isServerPlayback || _isLocalPlayback)) {
      if (_playbackRuns.streamRecovery.available) {
        _playbackRuns.streamRecovery.record(end.position);
        if (_isLocalPlayback) _playbackRuns.resetLocalRecovery();
        _position = end.position;
        unawaited(_refreshPlaybackTarget(retryReason: '媒体流读取中断'));
        return;
      }
    } else if (_tryAutomaticPrematureEndRecovery(end.position)) {
      return;
    }
    final replacement = _playbackRuns.beginReplacement();
    final failure = MpvNetworkPolicy.prematureStreamEnd(
      playMethod: _target.playMethod,
    );
    unawaited(
      _finishNativeError(
        playbackRun,
        replacement,
        '$_engineLabel 媒体流在播放完成前结束',
        failure,
      ),
    );
  }

  bool _tryAutomaticPrematureEndRecovery(Duration position) {
    if (!_playbackRuns.streamRecovery.available) return false;
    final reason = '$_engineLabel 媒体流提前结束';
    var started = false;
    if (_isServerPlayback && _fallbackRemoteDirectSource()) {
      started = true;
    } else if (_isServerPlayback && !_refreshedCurrentStream) {
      unawaited(_refreshPlaybackTarget(retryReason: reason));
      started = true;
    } else if (_tryNextMediaSourceFallback(reason)) {
      started = true;
    }
    if (!started) return false;
    _playbackRuns.streamRecovery.record(position);
    return true;
  }

  void _recordPrematureEndRecoveryProgress(Duration position) {
    if (_playbackRuns.streamRecovery.progress(position)) {
      _refreshedCurrentStream = false;
    }
  }
}
