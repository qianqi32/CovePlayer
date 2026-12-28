part of 'player_page.dart';

extension _PlayerPageMediaAdjustments on _PlayerPageState {
  void _setSpeed(double speed) {
    final parsed = parsePlayerSpeed(speed.toString());
    if (parsed == null) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('请输入 0.25 至 8.0 之间的数字'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    _endLongPressSpeed();
    final generation = ++_speedChangeGeneration;
    _updatePlayerState(() => _speed = parsed);
    if (_isWindows) {
      _showWindowsPlayerOsd(
        '${context.l10n.text('倍速')} ${_speedLabel(parsed)}',
        duration: const Duration(milliseconds: 1400),
      );
    }
    unawaited(_applyManualSpeed(parsed, generation));
    _revealControls();
  }

  Future<void> _applyManualSpeed(double speed, int generation) async {
    if (!await _dispatchSpeed(speed)) {
      if (mounted && generation == _speedChangeGeneration && _speed == speed) {
        _updatePlayerState(() => _speed = _lastAppliedManualSpeed);
      }
      return;
    }
    _lastAppliedManualSpeed = speed;
    if (!mounted || generation != _speedChangeGeneration || _speed != speed) {
      return;
    }
    final ui = widget.preferences.playerUiPreferences;
    if (ui.speedCarryMode == SpeedCarryMode.always) {
      try {
        await widget.preferences.setPlayerUiPreferences(
          ui.copyWith(lastManualSpeed: speed),
        );
      } on Object {
        if (mounted && !_isLeaving && generation == _speedChangeGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('倍速记忆保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
  }

  void _setPlayerVolume(double value) {
    if (!_isWindows || !_playerCapabilities.supportsVolume || _isLeaving) {
      return;
    }
    final volume = value.clamp(0.0, 100.0).toDouble();
    _updatePlayerState(() {
      _volume = volume;
      if (volume > 0) _lastAudibleVolume = volume;
    });
    unawaited(_dispatchPlayerVolume(volume));
    _revealControls();
  }

  void _togglePlayerMute() {
    _setPlayerVolume(_volume <= 0 ? _lastAudibleVolume : 0);
  }

  Future<void> _dispatchPlayerVolume(double volume) async {
    try {
      await _control('setVolume', {'volume': volume});
    } on Object {
      if (mounted && !_isLeaving) {
        showCoveFeedback(
          context,
          context.l10n.text('音量设置失败'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  Future<bool> _dispatchSpeed(double speed) async {
    final request = ++_speedRequestGeneration;
    final operation = _speedDispatchTail.then((_) async {
      if (_isLeaving || request != _speedRequestGeneration) return false;
      try {
        await _control('setSpeed', {'speed': speed});
        return true;
      } on Object {
        if (mounted && !_isLeaving && request == _speedRequestGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('播放速度设置失败'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
        return false;
      }
    });
    _speedDispatchTail = operation.then<void>((_) {});
    return operation;
  }

  Future<void> _selectPlaybackMediaSource(PlaybackMediaSource source) async {
    if (_isLocalPlayback || source.id == _target.mediaSourceId) return;
    final run = _playbackRuns.run;
    final position = await _versionPosition(source.runtimeTicks);
    if (!mounted || run != _playbackRuns.run || position == null) return;
    final succeeded = await _refreshPlaybackTarget(
      fromBeginning: position == Duration.zero,
      mediaSourceIdOverride: source.id,
      retryReason: '切换媒体源',
      preserveCurrentOnFailure: true,
    );
    if (!succeeded || !mounted) return;
    _mediaSourceLocked = true;
    _attemptedMediaSourceIds
      ..clear()
      ..add(_target.mediaSourceId);
    _preferredSourceFingerprint = _target.mediaSourceFingerprint;
  }

  Future<void> _selectPlaybackBitrate(int? maxMbps) async {
    if (_isLocalPlayback || maxMbps == _sessionMaxStreamingBitrateMbps) {
      return;
    }
    final succeeded = await _refreshPlaybackTarget(
      maxStreamingBitrateMbps: maxMbps,
      useNetworkBitrateLimit: maxMbps == null,
      retryReason: '切换码率上限',
      preserveCurrentOnFailure: true,
    );
    if (succeeded && _currentItem != null) {
      await _rememberPlaybackSelection(
        _currentItem!,
        PlaybackSelectionPreference(maxStreamingBitrateMbps: maxMbps ?? 0),
      );
    }
  }

  Future<void> _selectSubtitleMode(PlaybackSubtitleMode mode) async {
    if (_isLocalPlayback || mode == _subtitleMode) return;
    if (mode == PlaybackSubtitleMode.burn && _target.subtitleStreams.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前媒体没有可烧录的字幕'));
      return;
    }
    await _refreshPlaybackTarget(
      subtitleMode: mode,
      retryReason: '切换字幕烧录',
      preserveCurrentOnFailure: true,
    );
  }
}
