part of 'player_page.dart';

extension _PlayerPageNativeFailure on _PlayerPageState {
  // 仅在首帧前开流失败时检查兼容路径。重复错误共用本轮恢复预算。
  bool _tryStreamPrefix(String? category, VoidCallback onUnchanged) {
    if (!_isServerPlayback ||
        _isLeaving ||
        _primaryFirstFrameRendered ||
        _target.isLive ||
        _target.isRemoteDirectSource ||
        _refreshedCurrentStream ||
        _activeServer.kind != ServerKind.emby ||
        _activeServer.streamUrlPrefix.isNotEmpty ||
        !const {
          'network',
          'stream_expired',
          'unknown',
          'server_unavailable',
        }.contains(category)) {
      return false;
    }
    final run = _playbackRuns.run;
    if (_prefixProbeRun == run) return true;
    _prefixProbeRun = run;
    _cancelPrimaryMediaStartupTimeout();
    unawaited(
      _repository
          .probePlaybackRangePrefix(_serverForTarget(_target), _target)
          .then((prefix) {
            if (_prefixProbeRun == run) _prefixProbeRun = null;
            if (!mounted ||
                _isLeaving ||
                run != _playbackRuns.run ||
                !_acceptsPlaybackEvents ||
                _primaryFirstFrameRendered ||
                _refreshingStream ||
                _switchingItem ||
                _switchingEngine) {
              return;
            }
            if (prefix == null) {
              onUnchanged();
            } else {
              unawaited(_refreshPlaybackTarget(retryReason: '切换播放路径'));
            }
          }),
    );
    return true;
  }

  bool _retryMpvDirect(int run) {
    if (!mounted ||
        _isLeaving ||
        !_usesMpv ||
        !_acceptsPlaybackEvents ||
        run != _playbackRuns.run ||
        _primaryFirstFrameRendered ||
        _mpvDirectRetryRun == run ||
        _mpvTlsRetryRun == run ||
        _refreshingStream ||
        _switchingItem ||
        _switchingEngine) {
      return false;
    }
    // 只替换当前 MPV 实例，沿用协商好的地址、选轨和续播位置。
    _updatePlayerState(() {
      _mpvDirectRetryRun = run;
      _nativePrimaryMediaOpened = false;
    });
    _armPrimaryMediaStartupTimeout();
    return true;
  }

  void _onNativeError(int playbackRun, String error) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    if (_usesMdk && error.startsWith('mdk_resume_failed:')) {
      showCoveFeedback(context, 'MDK 未能恢复播放位置，请拖动进度条定位');
      return;
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return;
    final failure = MpvNetworkPolicy.classifyOpenFailure(
      error,
      playMethod: _target.playMethod,
    );
    if (_nativePrimaryMediaOpened && failure.category == 'subtitle') {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'native_subtitle_load_failed',
        fields: {
          'engine': _engineLabel,
          'stage': failure.stage,
          'error': PlaybackDiagnostic.redact(
            error,
            sensitiveValues: _diagnosticSensitiveValues,
          ),
        },
      );
      return;
    }
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'native_source_open_failed',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'category': failure.category,
        'http_status': ?MpvNetworkPolicy.httpFailureStatus(error),
        'has_media_headers': _source.requestHeaders.isNotEmpty,
        'media_header_count': _source.requestHeaders.length,
        'emya_redirect_source': _isEmyaRedirectSource(_source.url),
        'error': PlaybackDiagnostic.redact(
          error,
          sensitiveValues: _diagnosticSensitiveValues,
        ),
      },
    );
    if (_isLocalPlayback && failure.category == 'stream_expired') {
      _recoverNativeOpenFailure(playbackRun, error, failure);
      return;
    }
    if (_isAndroid &&
        _usesMpv &&
        _mpvTlsRetryRun != playbackRun &&
        _isServerPlayback &&
        !_nativePrimaryMediaOpened &&
        failure.stage == 'tls-peer-alert' &&
        _source.url.scheme == 'https' &&
        !_target.isLive &&
        _target.sourceMimeType == null &&
        const {'DirectPlay', 'DirectStream'}.contains(_target.playMethod)) {
      _updatePlayerState(() => _mpvTlsRetryRun = playbackRun);
      _armPrimaryMediaStartupTimeout();
      return;
    }
    if (_requiresUserAction(failure.category)) {
      final replacement = _playbackRuns.beginReplacement();
      unawaited(_finishNativeError(playbackRun, replacement, error, failure));
      return;
    }
    if (_tryRebuildCurrentEngine(failure.category)) return;
    if ((_playbackRuns.retryRun != null ||
            !_nativePrimaryMediaOpened ||
            failure.category == 'decoder') &&
        _tryEngineFallback(failure.category)) {
      return;
    }
    if (_fallbackRemoteDirectSource(failureCategory: failure.category)) return;
    void recover() {
      _recoverNativeOpenFailure(playbackRun, error, failure);
    }

    if (!_tryStreamPrefix(failure.category, recover)) recover();
  }

  void _recoverNativeOpenFailure(
    int playbackRun,
    String error,
    MpvOpenFailure failure,
  ) {
    if (failure.category == 'stream_expired' &&
        ((_isServerPlayback &&
                !_refreshedCurrentStream &&
                _playbackRuns.retryRun == null) ||
            (_isLocalPlayback && !_playbackRuns.localRecoveryAttempted))) {
      unawaited(_refreshPlaybackTarget());
      return;
    }
    if (_isServerPlayback &&
        _playbackRuns.retryRun == null &&
        !_nativePrimaryMediaOpened &&
        !_refreshedCurrentStream &&
        MpvNetworkPolicy.shouldRenegotiateBeforeReady(failure)) {
      unawaited(
        _refreshPlaybackTarget(
          retryReason: '$_engineLabel 未能打开当前媒体源',
          showRetryFeedback: false,
        ),
      );
      return;
    }
    if (failure.category != 'security' &&
        _tryNextMediaSourceFallback(
          '$_engineLabel 未能打开当前媒体源',
          allowRoute:
              failure.category == 'network' ||
              failure.category == 'stream_expired',
        )) {
      return;
    }
    final replacement = _playbackRuns.beginReplacement();
    unawaited(_finishNativeError(playbackRun, replacement, error, failure));
  }

  bool _isEmyaRedirectSource(Uri source) {
    final segments = source.pathSegments;
    return segments.length >= 3 &&
        segments[segments.length - 3].toLowerCase() == 'videos' &&
        segments.last.toLowerCase() == 'original.strm';
  }

  Future<void> _finishNativeError(
    int playbackRun,
    PlaybackRunToken replacement,
    String error,
    MpvOpenFailure failure,
  ) async {
    if (!await _finishFailedPlaybackReplacement(
      replacement,
      _position,
      network: failure.category == 'network',
    )) {
      return;
    }
    if (playbackRun != _playbackRuns.run || !mounted) return;
    _recordPlaybackDiagnostic(
      error,
      category: failure.category,
      failureStage: failure.stage,
    );
    _showPlaybackError(
      context.l10n.format(
        '${_playerEngineDisplayName(_engineLabel)} 播放失败：{error}',
        {'error': context.l10n.text(failure.message)},
      ),
      category: failure.category,
    );
    _revealControls();
  }
}
