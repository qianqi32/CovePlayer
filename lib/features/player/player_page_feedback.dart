part of 'player_page.dart';

extension _PlayerPageFeedback on _PlayerPageState {
  void _showPlaybackError(String message, {String? category}) {
    _clearSkipUndo();
    final recoveryDenied =
        category == 'authentication' || category == 'forbidden';
    final canRetryWithMpv =
        !recoveryDenied &&
        _supportsInSessionEngineSwitch &&
        widget.engine == PlayerEnginePreference.automatic &&
        !_usesNativeVideo &&
        (category == null || category == 'decoder' || category == 'unknown');
    final canRenegotiate =
        !recoveryDenied &&
        _isServerPlayback &&
        !canRetryWithMpv &&
        const {
          'decoder',
          'network',
          'server_busy',
          'server_unavailable',
          'transcode',
          'stream_expired',
          'stream_ended',
          'first_frame_timeout',
          'negotiation',
          'unknown',
        }.contains(category);
    CoveFeedbackAction? action;
    if (_pendingDecoder != null && !recoveryDenied) {
      final previous = _requestDvCorrection
          ? widget.preferences.mpvDolbyVisionMode.decoder
          : _usesMpv
          ? _preferences.mpvDecoderPreference
          : _preferences.exoVideoDecoderPreference;
      _pendingDecoder = null;
      action = CoveFeedbackAction(
        label: context.l10n.text('恢复原解码模式'),
        onPressed: () =>
            unawaited(_switchPlaybackEngine(_engine, decoder: previous)),
      );
    } else if (canRetryWithMpv) {
      action = CoveFeedbackAction(
        label: context.l10n.text('改用 MPV 重试'),
        onPressed: () => unawaited(_switchToMpv(reason: 'manual')),
      );
    } else if (canRenegotiate && category == 'decoder') {
      action = CoveFeedbackAction(
        label: context.l10n.text('请求服务器转码'),
        onPressed: () {
          _rememberFailedPlaybackCodecs();
          unawaited(
            _refreshPlaybackTarget(forceTranscode: true, retryReason: '设备解码失败'),
          );
        },
      );
    } else if (canRenegotiate) {
      action = CoveFeedbackAction(
        label: context.l10n.text('重新加载'),
        onPressed: () {
          if (category != 'decoder') _remoteDirectFallbackAttempted = false;
          unawaited(_refreshPlaybackTarget());
        },
      );
    } else if (!recoveryDenied &&
        _isLocalPlayback &&
        (category == null ||
            const {
              'decoder',
              'network',
              'server_busy',
              'server_unavailable',
              'stream_expired',
              'stream_ended',
              'first_frame_timeout',
              'queue',
              'unknown',
            }.contains(category))) {
      action = CoveFeedbackAction(
        label: context.l10n.text('重试播放'),
        onPressed: () =>
            unawaited(_switchTo(_queueIndex, startPosition: _position)),
      );
    } else {
      action = null;
    }
    _dismissPlaybackErrorFeedback();
    final textMessage = context.l10n.text(message);
    final retryAction = action;
    if (retryAction != null) {
      _updatePlayerState(() {
        _playbackRetry = (
          message: textMessage,
          action: retryAction,
          decoderFailure: category == 'decoder',
        );
      });
      return;
    }
    if (_isWindows) {
      _refreshView(() {});
      _showWindowsPlayerOsd(
        textMessage,
        severity: CoveFeedbackSeverity.error,
        duration: const Duration(seconds: 6),
      );
      return;
    }
    _refreshView(() {});
    _playbackErrorFeedback = showCoveFeedback(
      context,
      textMessage,
      severity: CoveFeedbackSeverity.error,
      scaffoldMessenger: _playbackFeedbackMessengerKey.currentState,
    );
  }

  void _dismissPlaybackErrorFeedback() {
    _playbackRetry = null;
    final feedback = _playbackErrorFeedback;
    _playbackErrorFeedback = null;
    feedback?.dismiss();
  }

  PlaybackDiagnostic _recordPlaybackDiagnostic(
    String message, {
    String? category,
    String? failureStage,
  }) {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: _engineLabel,
      playMethod: _target.playMethod,
      message: message,
      category: category,
      failureStage: failureStage,
      sensitiveValues: _diagnosticSensitiveValues,
    );
    _sessionDiagnostics.recordDiagnostic(diagnostic);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.error,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_error',
      fields: {
        'engine': diagnostic.engine,
        'play_method': diagnostic.playMethod,
        'category': diagnostic.category,
        'failure_stage': diagnostic.failureStage,
        'error': diagnostic.message,
      },
    );
    return diagnostic;
  }

  Iterable<String> get _diagnosticSensitiveValues sync* {
    yield _source.title;
    if (_source.subtitle != null) yield _source.subtitle!;
    yield _source.url.toString();
    yield _target.source.toString();
    yield _activeServer.url;
    yield _activeServer.token;
    yield _target.itemId;
    yield _target.mediaSourceId;
    yield _target.playSessionId;
    yield _target.liveStreamId;
    yield* _source.headers.values;
    yield* _source.requestHeaders.values;
    yield* _target.headers.values;
    yield* _target.mediaHeaders.values;
  }

  void _togglePlaybackStatistics() {
    final visible = !_showPlaybackStatistics;
    _playbackStatisticsTimer?.cancel();
    if (visible) {
      _playbackStatisticsRefresh.value++;
      _playbackStatisticsTimer = Timer.periodic(const Duration(seconds: 1), (
        _,
      ) {
        if (mounted && _showPlaybackStatistics) {
          _playbackStatisticsRefresh.value++;
        }
      });
    } else {
      _playbackStatisticsTimer = null;
    }
    _refreshView(() {
      _showPlaybackStatistics = visible;
    });
    _restoreRemoteFocus();
  }

  List<MapEntry<String, String>> _playbackSelectionFields(
    CoveLocalizations text,
  ) {
    final version = _target.mediaSources
        .where((source) => source.id == _target.mediaSourceId)
        .firstOrNull;
    final audio = _audioTracks.where((track) => track.selected).firstOrNull;
    final primary = _subtitleTracks
        .where((track) => track.selected)
        .firstOrNull;
    final secondary = _usesMpv
        ? _subtitleTracks.where((track) => track.secondarySelected).firstOrNull
        : _nonMpvSecondaryTrack;
    final report = Uri.tryParse(_target.reportServerUrl);
    final route = _activeServer.manualRoutes.where((entry) {
      final uri = Uri.tryParse(entry.url);
      return uri != null &&
          report != null &&
          uri.host.isNotEmpty &&
          uri.scheme == report.scheme &&
          uri.host == report.host &&
          uri.port == report.port &&
          (uri.path == report.path || '${uri.path}/emby' == report.path);
    }).firstOrNull;
    final routeLabel = route?.name.trim();
    return [
      if (version != null)
        MapEntry(text.text('播放版本'), PlaybackDiagnostic.redact(version.label)),
      if (audio != null)
        MapEntry(text.text('音轨'), PlaybackDiagnostic.redact(audio.label)),
      if (primary != null)
        MapEntry(text.text('主字幕'), PlaybackDiagnostic.redact(primary.label)),
      if (secondary != null)
        MapEntry(text.text('副字幕'), PlaybackDiagnostic.redact(secondary.label)),
      if (_isServerPlayback && report != null && report.host.isNotEmpty)
        MapEntry(
          text.text('服务器线路'),
          routeLabel != null && routeLabel.isNotEmpty
              ? PlaybackDiagnostic.redact(routeLabel)
              : report.host,
        ),
    ];
  }

  Future<void> _showPlaybackInformation({BuildContext? host}) async {
    final refresh = ValueNotifier<int>(0);
    final timer = Timer.periodic(const Duration(seconds: 1), (_) {
      refresh.value++;
    });
    try {
      await _withPlayerControlPanel(
        () => _showPlayerPanel<void>(
          host ?? context,
          anchored: host != null,
          builder: (panelContext) => ValueListenableBuilder<int>(
            valueListenable: refresh,
            builder: (context, _, _) => _PlaybackStatisticsOverlay(
              snapshot: _inspectorSnapshot,
              selection: _playbackSelectionFields(context.l10n),
              clock: _clock,
              deviceStatus: _deviceStatus,
              playbackSpeed: _speed,
              asPanel: true,
              decoderChoices: _decoderChoices,
            ),
          ),
        ),
      );
    } finally {
      timer.cancel();
      refresh.dispose();
    }
  }
}
