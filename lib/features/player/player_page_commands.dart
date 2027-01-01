part of 'player_page.dart';

extension _PlayerPageCommands on _PlayerPageState {
  Future<void> _control(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    if (method == 'setSpeed') {
      return _playerCommands.execute(
        PlayerCommand.setSpeed,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'setVolume') {
      return _playerCommands.execute(
        PlayerCommand.setVolume,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'frameStep') {
      return _playerCommands.execute(
        PlayerCommand.frameStep,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'selectTrack') {
      return _playerCommands.execute(
        PlayerCommand.selectTrack,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'addSubtitle') {
      return _playerCommands.execute(
        PlayerCommand.addSubtitle,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'addAudioTrack') {
      return _playerCommands.execute(
        PlayerCommand.addExternalAudio,
        arguments: arguments ?? const {},
      );
    }
    if (!_usesNativeVideo) {
      return Media3Video.control.invokeMethod<void>(
        method,
        method == 'stop'
            ? {
                ...?arguments,
                'sessionId': _media3SessionId,
                'keepPreparedSource': _switchingItem && !_isLeaving,
              }
            : arguments,
      );
    }
    if (_usesMdk) {
      if (method == 'setSeekMode') {
        _mdkController?.setSeekMode(
          SeekMode.values.byName(arguments!['mode'] as String),
        );
        return;
      }
      final playbackRun = _playbackRuns.run;
      final controller = _nativeController;
      if (method == 'play') {
        await _nativeBridge.requestFocus();
        if (_isLeaving || playbackRun != _playbackRuns.run || !_usesMdk) return;
        return controller.play();
      }
      if (method == 'pause' && arguments?['automatic'] != true) {
        try {
          await _nativeBridge.pauseRequested();
        } finally {
          if (playbackRun == _playbackRuns.run && _usesMdk) {
            await controller.pause();
          }
        }
        return;
      }
      if (method == 'enterPip') return _nativeBridge.enterPip();
      if (method == 'stop') {
        try {
          await _nativeBridge.detach();
        } on Object catch (error) {
          _recordPlaybackDiagnostic(
            error.toString(),
            category: 'system_media_session',
          );
          if (mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('系统媒体会话释放失败'),
              severity: CoveFeedbackSeverity.error,
            );
          }
        } finally {
          if (playbackRun == _playbackRuns.run && _usesMdk) {
            await controller.stop();
          }
        }
        return;
      }
    }
    return switch (method) {
      'play' => _nativeController.play(),
      'pause' => _nativeController.pause(),
      'stop' => _nativeController.stop(),
      'seekTo' => _nativeController.seek(
        Duration(milliseconds: (arguments?['positionMs'] as num).round()),
      ),
      'seekBy' => _nativeController.seek(
        _position +
            Duration(milliseconds: (arguments?['offsetMs'] as num).round()),
      ),
      'setSpeed' => _nativeController.setRate(arguments?['speed'] as double),
      'frameStep' => _nativeController.frameStep(
        backward: arguments?['backward'] == true,
      ),
      _ => Future.value(),
    };
  }

  Future<void> _stepFrame({required bool backward}) async {
    if (!_playerCapabilities.supportsFrameStep || _isLeaving) return;
    try {
      await _control('frameStep', {'backward': backward});
    } on Object {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('逐帧控制失败'));
      }
    }
    _revealControls();
  }

  void _togglePlayback() {
    if (!_acceptsPlaybackEvents) {
      if (_isLocalPlayback && _usesNativeVideo) {
        unawaited(_switchTo(_queueIndex, startPosition: _position));
      } else {
        unawaited(_refreshPlaybackTarget(retryReason: '播放失败'));
      }
      _revealControls();
      return;
    }
    _control(_playing ? 'pause' : 'play');
    _revealControls();
  }

  void _onWindowsSystemMediaCommand(String command) {
    if (!_isWindows || _isLeaving) return;
    switch (command) {
      case 'playPause':
        _togglePlayback();
        return;
      case 'play':
        if (!_playing) _togglePlayback();
        return;
      case 'pause':
        if (_playing) _togglePlayback();
        return;
      case 'rewind':
        unawaited(
          _seekBy(-widget.preferences.playerUiPreferences.rewindSeconds * 1000),
        );
        return;
      case 'fastForward':
        unawaited(
          _seekBy(widget.preferences.playerUiPreferences.forwardSeconds * 1000),
        );
        return;
      case 'previous':
        if (_position > const Duration(seconds: 3)) {
          unawaited(_commitSeek(0));
        } else if (_hasPrevious) {
          unawaited(_playPrevious());
        }
        return;
      case 'next':
        if (_hasNext) unawaited(_playNext());
        return;
      case 'stop':
        unawaited(_leavePlayer());
        return;
    }
  }

  Duration _segmentInferenceDuration(PlaybackTarget target) {
    final negotiated = target.mediaDuration;
    if (negotiated != null && negotiated > Duration.zero) return negotiated;
    final itemDuration = _metadataDuration(_currentItem);
    return itemDuration > Duration.zero ? itemDuration : _duration;
  }

  List<MediaSegment> get _effectiveMediaSegments {
    final itemId = _target.itemId;
    final duration = _segmentInferenceDuration(_target);
    final manual = _manualMarkerItemId == itemId
        ? <MediaSegment>[
            if (_manualIntroEnd != null &&
                (duration <= Duration.zero || _manualIntroEnd! < duration))
              MediaSegment(
                type: 'Intro',
                start: _manualIntroStart ?? Duration.zero,
                end: _manualIntroEnd!,
              ),
            if (_manualOutroStart != null)
              MediaSegment(
                type: 'Outro',
                start: _manualOutroStart!,
                end: duration,
              ),
          ]
        : <MediaSegment>[];
    final ordered = <MediaSegment>[];
    for (final group in [
      manual,
      _target.mediaSegments.where((e) => !e.inferred),
      if (widget.preferences.crowdSegments) _crowdSegments,
      _target.mediaSegments.where((e) => e.inferred),
    ]) {
      final covered = ordered.map((e) => e.type).toSet();
      ordered.addAll(
        group.where((e) => e.isValid && !covered.contains(e.type)),
      );
    }
    ordered.sort((a, b) => a.start.compareTo(b.start));
    return mergeMediaSegmentsWithChapterFallback(
      ordered,
      _target.chapters,
      duration: duration,
    );
  }

  String? get _seasonMarkerKey {
    final item = _currentItem;
    if (item == null || item.type != 'Episode' || !_isServerPlayback) {
      return null;
    }
    final season = item.seasonId;
    if (season?.isNotEmpty != true &&
        (item.seriesId?.isNotEmpty != true || item.parentIndexNumber == null)) {
      return null;
    }
    final scope = jsonEncode([
      _activeServer.userId,
      item.seriesId,
      season?.isNotEmpty == true ? season : item.parentIndexNumber,
    ]);
    return 'season-${base64Url.encode(utf8.encode(scope))}';
  }

  Future<void> _seasonMarkers(bool clear) async {
    final key = _seasonMarkerKey;
    if (key == null) return;
    final server = _activeServer.id;
    try {
      if (clear) {
        await widget.preferences.clearManualSkipMarkers(server, key);
      } else {
        await widget.preferences.setManualSkipMarker(
          server,
          key,
          introStartMs: _manualIntroStart?.inMilliseconds,
          introEndMs: _manualIntroEnd?.inMilliseconds,
          outroStartMs: _manualOutroStart?.inMilliseconds,
        );
      }
      if (!mounted || key != _seasonMarkerKey || server != _activeServer.id) {
        return;
      }
      await _loadManualMarkers();
      if (mounted) {
        showCoveFeedback(
          context,
          clear ? '已移除本季规则，保留单集标记' : '已按相同时间点应用到本季，单集标记优先',
        );
      }
    } on Object {
      if (mounted) showCoveFeedback(context, '本季标记保存失败，请重试');
    }
  }

  Future<void> _loadManualMarkers() async {
    final generation = ++_manualMarkerGeneration;
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final key = _seasonMarkerKey;
    final single = await widget.preferences.manualSkipMarkers(serverId, itemId);
    final season = key == null
        ? null
        : await widget.preferences.manualSkipMarkers(serverId, key);
    final markers = (
      introStartMs: single.introEndMs != null
          ? single.introStartMs
          : season?.introStartMs,
      introEndMs: single.introEndMs ?? season?.introEndMs,
      outroStartMs: single.outroStartMs ?? season?.outroStartMs,
    );
    if (!mounted ||
        _target.itemId != itemId ||
        _activeServer.id != serverId ||
        generation != _manualMarkerGeneration) {
      return;
    }
    _refreshView(() {
      _manualMarkerItemId = itemId;
      _hasSeasonMarkers =
          season?.introEndMs != null || season?.outroStartMs != null;
      _manualIntroStart = markers.introStartMs == null
          ? null
          : Duration(milliseconds: markers.introStartMs!);
      _manualIntroEnd = markers.introEndMs == null
          ? null
          : Duration(milliseconds: markers.introEndMs!);
      _manualOutroStart = markers.outroStartMs == null
          ? null
          : Duration(milliseconds: markers.outroStartMs!);
    });
    _autoSkipSegmentAtPosition();
  }

  Future<void> _markManualIntroStart() async {
    final position = _position;
    if (position < Duration.zero || position >= _duration) return;
    _refreshView(() => _manualIntroDraftStart = position);
    showCoveFeedback(context, context.l10n.text('片头起点已标记，请在结束处标记片头结束'));
  }

  Future<void> _cancelManualIntroDraft() async {
    if (_manualIntroDraftStart == null) return;
    _refreshView(() => _manualIntroDraftStart = null);
    _autoSkipSegmentAtPosition();
  }

  Future<void> _markManualIntro() async {
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final position = _position;
    if (position <= Duration.zero || position >= _duration) return;
    final start =
        _manualIntroDraftStart ??
        (_manualMarkerItemId == itemId ? _manualIntroStart : null) ??
        Duration.zero;
    if (position <= start) {
      showCoveFeedback(
        context,
        context.l10n.text('片头结束必须晚于起点'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final generation = ++_manualMarkerGeneration;
    try {
      await widget.preferences.setManualSkipMarker(
        serverId,
        itemId,
        introStartMs: start.inMilliseconds,
        introEndMs: position.inMilliseconds,
      );
    } on Object {
      if (mounted && _target.itemId == itemId && _activeServer.id == serverId) {
        showCoveFeedback(
          context,
          context.l10n.text('片头标记保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted ||
        _target.itemId != itemId ||
        _activeServer.id != serverId ||
        generation != _manualMarkerGeneration) {
      return;
    }
    _refreshView(() => _manualIntroDraftStart = null);
    await _loadManualMarkers();
  }

  Future<void> _markManualOutro() async {
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final position = _position;
    if (position <= Duration.zero || position >= _duration) return;
    ++_manualMarkerGeneration;
    await widget.preferences.setManualSkipMarker(
      serverId,
      itemId,
      outroStartMs: position.inMilliseconds,
    );
    if (!mounted || _target.itemId != itemId || _activeServer.id != serverId) {
      return;
    }
    await _loadManualMarkers();
  }

  Future<void> _clearManualMarker({required bool intro}) async {
    ++_manualMarkerGeneration;
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    try {
      await widget.preferences.clearManualSkipMarker(
        serverId,
        itemId,
        intro: intro,
      );
    } on Object {
      if (mounted && _target.itemId == itemId && _activeServer.id == serverId) {
        showCoveFeedback(
          context,
          context.l10n.text('跳过标记清除失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted || _target.itemId != itemId || _activeServer.id != serverId) {
      return;
    }
    if (intro) _refreshView(() => _manualIntroDraftStart = null);
    await _loadManualMarkers();
  }

  MediaSegment? get _activeSkippableSegment => _effectiveMediaSegments.where((
    segment,
  ) {
    if (!segment.isSkippable ||
        (segment.type == 'Intro' && _manualIntroDraftStart != null) ||
        (segment.end - segment.start < const Duration(seconds: 3) &&
            !segment.hasPostCredits(_duration)) ||
        !segment.contains(_position)) {
      return false;
    }
    return switch (segment.type) {
      'Intro' => _preferences.introSkipPolicy == SegmentSkipPolicy.showButton,
      'Outro' =>
        segment.effectivePolicy(_preferences.outroSkipPolicy, _duration) ==
            SegmentSkipPolicy.showButton,
      _ => false,
    };
  }).firstOrNull;

  String _segmentId(MediaSegment segment) =>
      '${_target.itemId}:${segment.type}:${segment.start.inMilliseconds}:${segment.end.inMilliseconds}';

  void _autoSkipSegmentAtPosition() {
    if (_seekPreview != null || _gestureSeekStart != null) return;
    for (final segment in _effectiveMediaSegments) {
      if (_position < segment.start) {
        _skippedSegmentIds.remove(_segmentId(segment));
      }
    }
    final preferences = _preferences;
    final segment = _effectiveMediaSegments.where((segment) {
      if (segment.type == 'Intro' && _manualIntroDraftStart != null) {
        return false;
      }
      final enabled = switch (segment.type) {
        'Intro' => preferences.introSkipPolicy == SegmentSkipPolicy.automatic,
        'Outro' =>
          segment.effectivePolicy(preferences.outroSkipPolicy, _duration) ==
              SegmentSkipPolicy.automatic,
        _ => false,
      };
      return enabled &&
          segment.end - segment.start >= const Duration(seconds: 1) &&
          segment.contains(_position) &&
          segment.end > _position;
    }).firstOrNull;
    if (segment != null && !_skippedSegmentIds.contains(_segmentId(segment))) {
      _skipSegment(segment, revealControls: false);
    }
  }

  Future<void> _skipSegment(
    MediaSegment segment, {
    bool revealControls = true,
  }) async {
    final endMilliseconds = segment.skipTargetMilliseconds;
    await _seekToPosition(endMilliseconds.toDouble(), skipped: segment);
    if (mounted && !_isLeaving && revealControls) _revealControls();
  }

  void _clearSkipUndo() {
    _skipUndoTimer?.cancel();
    _skipUndoTimer = null;
    _skipUndo = null;
    _completionDuringSkip = false;
  }

  void _startSkipUndo(MediaSegment segment, Duration position) {
    final run = _playbackRuns.run;
    final label = '已${segment.label} · 撤销';
    _skippedSegmentIds.add(_segmentId(segment));
    _skipUndo = (
      run: run,
      position: position,
      label: label,
      seconds: _PlayerPageState._undoSeconds,
    );
    _skipUndoTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isLeaving || run != _playbackRuns.run) {
        _clearSkipUndo();
        return;
      }
      final seconds = _PlayerPageState._undoSeconds - timer.tick;
      if (seconds > 0) {
        _refreshView(() {
          _skipUndo = (
            run: run,
            position: position,
            label: label,
            seconds: seconds,
          );
        });
        return;
      }
      // 片尾可能直接跳到文件末尾，留足撤销时间后再处理完播。
      final completed = _completionDuringSkip;
      _refreshView(_clearSkipUndo);
      if (completed) {
        if (_usesNativeVideo) {
          _onNativeCompleted(run);
        } else {
          _onCompleted();
        }
      }
    });
  }

  Future<void> _undoSkip() async {
    final undo = _skipUndo;
    if (undo == null || undo.run != _playbackRuns.run || _isLeaving) return;
    await _seekToPosition(
      undo.position.inMilliseconds.toDouble(),
      undoSkip: true,
    );
  }

  Future<void> _leavePlayer() => _leaveTask ??= _leavePlayerNow();

  Future<void> _leavePlayerNow() async {
    if (_isLeaving) return;
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _clearSkipUndo();
    _cancelNextEpisode();
    _cancelTransientPlayerInteractions();
    _sleepTimer.cancel();
    _cancelEmbyDanmakuLoad();
    _isLeaving = true;
    _cancelWholeSubtitleTranslation();
    _playbackRuns.invalidatePendingReplacements();
    if (_isLocalPlayback || _source.offlineOnly) await _recordLocalProgress();
    await _endCurrentPlayback(_position);
    if (!_privatePlayback) {
      await _traktPlaybackReporter
          .flushStop(
            item: _currentItem,
            position: _position,
            duration: _duration,
          )
          .timeout(const Duration(seconds: 5), onTimeout: () {});
    }
    if (_usesMpv && _dynamicBlackBarCropEnabled) {
      await _mpvController.setDynamicBlackBarCrop(false);
    }
    _clearWindowsTaskbarPlaybackState();
    await _setWindowsFullscreen(false);
    if (_isWindows) {
      if (_dimSecondaryDisplays) {
        _dimSecondaryDisplays = false;
        await WindowsPlayerWindow.setDimSecondaryDisplays(false);
      }
      await _restoreWindowsPlayerWindow();
    }
    if (mounted) {
      Navigator.of(context).pop();
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _toggleOrientationLock() {
    final locked = !_orientationLocked;
    _refreshView(() => _orientationLocked = locked);
    unawaited(_orientationController.setLandscapeLocked(locked));
    _revealControls();
  }

  void _setPlayerOrientation(PlayerScreenOrientation orientation) {
    if (!_isAndroid || _isLeaving) return;
    if (_orientationLocked && mounted) {
      _refreshView(() => _orientationLocked = false);
    }
    unawaited(_orientationController.setScreenOrientation(orientation));
    _revealControls();
  }

  void _handleOrientationAction(PlayerScreenOrientation? orientation) {
    if (orientation == null) {
      _toggleOrientationLock();
      return;
    }
    _setPlayerOrientation(orientation);
  }

  Map<String, Object?> _reportableMediaStream(MediaStream stream) => {
    'index': stream.index,
    'label': stream.label,
    'language': stream.language,
  };
}
