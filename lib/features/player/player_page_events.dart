part of 'player_page.dart';

extension _PlayerPageEvents on _PlayerPageState {
  void _handleEvent(Map<dynamic, dynamic> event) {
    if (!_acceptsPlaybackEvents || event['sessionId'] != _media3SessionId) {
      return;
    }
    switch (event['type']) {
      case 'position':
        if (_seekPreview == null && mounted) {
          final position = Duration(
            milliseconds: (event['value'] as num).toInt(),
          );
          if (_shouldIgnoreSeekEvent(position.inMilliseconds)) return;
          _updatePlayerState(() {
            _position = position;
            _inspectorSnapshot = _inspectorSnapshot.copyWith(
              position: position,
            );
          });
          _syncEmbeddedSecondarySubtitle();
          _autoSkipSegmentAtPosition();
          _updateAiTranslation(position);
          _updateTraktPlayback();
          _maybeRecordTraktProgress();
        }
      case 'snapshot':
        if (_seekPreview == null && mounted) {
          final position = Duration(
            milliseconds: (event['positionMs'] as num).toInt(),
          );
          if (_shouldIgnoreSeekEvent(position.inMilliseconds)) return;
          final reportedDuration = Duration(
            milliseconds: (event['durationMs'] as num).toInt(),
          );
          final duration = reportedDuration > Duration.zero
              ? reportedDuration
              : _duration;
          final rawBufferedPosition = Duration(
            milliseconds: (event['bufferedPositionMs'] as num?)?.toInt() ?? 0,
          );
          final bufferedPosition = rawBufferedPosition < position
              ? position
              : rawBufferedPosition;
          final canSeek =
              !_target.isLive && (event['canSeek'] as bool? ?? false);
          final isPlaying = event['isPlaying'] as bool? ?? false;
          final requestedBuffering = event['isBuffering'] as bool? ?? false;
          final seekInBuffer = _seekPreview != null &&
              _seekPreview! >= _position.inMilliseconds - 12000 &&
              _seekPreview! <= ((event['bufferedPositionMs'] as num?)?.toDouble() ?? 0);
          final isBuffering = seekInBuffer ? false : requestedBuffering;
          if (isPlaying && event['videoFrameRate'] != null) {
            final fps = _eventDouble(event['videoFrameRate']);
            _matchRefreshRate(
              fps != null && event['interpolationActive'] == true ? fps * 2 : fps,
            );
          }
          final rendered = _eventInt(event['renderedFrames']);
          if (!_primaryFirstFrameRendered &&
              ((rendered ?? 0) > 0 ||
                  (isPlaying && _isCurrentQueueItemAudio))) {
            _markPrimaryFirstFrameRendered();
          }
          _updatePlayerState(() {
            _position = position;
            _duration = duration;
            _bufferedPosition = bufferedPosition;
            _canSeek = canSeek;
            _playing = isPlaying;
            _syncPipActions();
            _buffering = isBuffering;
            _inspectorSnapshot = PlaybackInspectorSnapshot(
              engine: _engineLabel,
              playMethod: _target.playMethod,
              position: position,
              duration: duration,
              bufferedPosition: bufferedPosition,
              canSeek: canSeek,
              isPlaying: isPlaying,
              isBuffering: isBuffering,
              videoCodec: _technicalEventValue(event['videoCodec']),
              audioCodec: _technicalEventValue(event['audioCodec']),
              videoWidth: _eventInt(event['videoWidth']),
              videoHeight: _eventInt(event['videoHeight']),
              videoBitrate: _eventInt(event['videoBitrate']),
              videoHdrFormat: _technicalEventValue(event['videoHdrFormat']),
              displayHdr: _inspectorSnapshot.displayHdr,
              renderPath: _technicalEventValue(event['renderPath']),
              interpolation: _technicalEventValue(event['interpolation']),
              interpolatedFrames: _eventInt(event['interpolatedFrames']),
              dvDetails: _technicalEventValue(event['dvPath']) ?? switch (_eventInt(event['dvProfile'])) {
                final int profile when profile > 0 && profile <= 15 =>
                  'P$profile (codec)',
                _ => _technicalEventValue(event['videoHdrFormat']) == null &&
                        _technicalEventValue(event['videoCodec']) == null
                    ? _sourceDvDetails
                    : null,
              },
              videoColorSpace: _technicalEventValue(event['videoColorSpace']),
              videoColorRange: _technicalEventValue(event['videoColorRange']),
              videoColorTransfer: _technicalEventValue(
                event['videoColorTransfer'],
              ),
              networkRoute: _networkRoute,
              videoFrameRate: _eventDouble(event['videoFrameRate']),
              videoDecoder: _technicalEventValue(event['videoDecoder']),
              audioDecoder: _technicalEventValue(event['audioDecoder']),
              normalization: _technicalEventValue(event['normalization']),
              assCorrectionUs: _eventInt(event['assCorrectionUs']),
              inputBitrate: _eventInt(event['inputBitrate']),
              videoHardware: event['videoHardware'] as bool?,
              videoHardwareAvailable: event['videoHardwareAvailable'] as bool?,
              renderedFrames: rendered,
              videoBitDepth: _eventInt(event['videoBitDepth']),
              stallReason: _stallWindow.sample(
                _playbackRuns.run,
                position,
                bufferedPosition,
                isPlaying,
                isBuffering,
                _eventInt(event['droppedFrames']),
                null,
                _eventInt(event['inputBitrate']),
                _eventInt(event['videoBitrate']) ?? _target.videoBitrate,
              ),
              droppedFrames: _eventInt(event['droppedFrames']),
              audioTrackOutput: _technicalEventValue(event['audioOutput']),
              audioSampleRate: _eventInt(event['audioSampleRate']),
              audioChannels: _eventInt(event['audioChannels']),
              audioBitrate: _eventInt(event['audioBitrate']),
              transcodingReasons: _target.transcodingReasons,
              requestedEngine: _inspectorSnapshot.requestedEngine,
              engineReason: _inspectorSnapshot.engineReason,
              engineStage: _inspectorSnapshot.engineStage,
              decoderRequest: _inspectorSnapshot.decoderRequest,
              preloadStatus: _inspectorSnapshot.preloadStatus,
              preloadReason: _inspectorSnapshot.preloadReason,
              preloadBytes: _inspectorSnapshot.preloadBytes,
              preloadNegotiationMs: _inspectorSnapshot.preloadNegotiationMs,
              startupMetrics: _inspectorSnapshot.startupMetrics,
              switchFirstFrameMs: _inspectorSnapshot.switchFirstFrameMs,
              preloadTakeover: _inspectorSnapshot.preloadTakeover,
              preloadRangeReused: _inspectorSnapshot.preloadRangeReused,
              sampledAt: DateTime.now(),
            );
          });
          _syncEmbeddedSecondarySubtitle();
          _recordRuntimeState(isPlaying: isPlaying, isBuffering: isBuffering);
          if (_nextPreloadAttemptId != null &&
              (isBuffering ||
                  (_inspectorSnapshot.bufferAhead <
                          const Duration(seconds: 2) &&
                      (_duration <= Duration.zero ||
                          _duration - position >
                              const Duration(seconds: 2))))) {
            _cancelNextPreload(reason: 'current_buffer_low');
          } else if (_nextPreloadSession == null && isPlaying && !isBuffering) {
            unawaited(_preloadNextEpisode());
          }
          if (isPlaying) _maybeCacheMusic();
          _recordPrematureEndRecoveryProgress(position);
          _autoSkipSegmentAtPosition();
          _updateAiTranslation(position);
          _updateTraktPlayback();
          _maybeRecordTraktProgress();
        }
      case 'playbackInfo':
        if (mounted) {
          final reportedDuration = Duration(
            milliseconds: (event['durationMs'] as num).toInt(),
          );
          final duration = reportedDuration > Duration.zero
              ? reportedDuration
              : _duration;
          final position = Duration(
            milliseconds: (event['positionMs'] as num).toInt(),
          );
          if (_shouldIgnoreSeekEvent(position.inMilliseconds)) return;
          final canSeek =
              !_target.isLive && (event['canSeek'] as bool? ?? false);
          _updatePlayerState(() {
            _duration = duration;
            _position = position;
            _canSeek = canSeek;
            _inspectorSnapshot = _inspectorSnapshot.copyWith(
              position: position,
              duration: duration,
              canSeek: canSeek,
            );
          });
          _autoSkipSegmentAtPosition();
          _recordPrematureEndRecoveryProgress(position);
          _updateAiTranslation(position);
          _updateTraktPlayback();
          _maybeRecordTraktProgress();
        }
      case 'playing':
        if (mounted) {
          final isPlaying = event['value'] as bool;
          if (isPlaying && _isCurrentQueueItemAudio) {
            _markPrimaryFirstFrameRendered();
          }
          _updatePlayerState(() {
            _playing = isPlaying;
            _syncPipActions();
            _inspectorSnapshot = _inspectorSnapshot.copyWith(
              isPlaying: isPlaying,
            );
          });
          _syncEmbeddedSecondarySubtitle(force: true);
          _recordRuntimeState(isPlaying: isPlaying, isBuffering: _buffering);
          _updateTraktPlayback();
        }
      case 'firstFrame':
        if (!_primaryFirstFrameRendered) {
          if (_gainDb > 0) unawaited(_applyGain(_gainDb));
          _inspectorSnapshot = _inspectorSnapshot.copyWith(
            preloadTakeover: event['preloadTakeover'] as String?,
          );
        }
        _markPrimaryFirstFrameRendered();
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'media3_first_frame',
          fields: {
            'engine': 'Media3',
            'elapsed_ms': (event['elapsedMs'] as num?)?.toInt(),
          },
        );
      case 'state':
        final state = event['value'] as String? ?? 'idle';
        if (mounted) {
          final isBuffering = state == 'buffering' || state == 'idle';
          _updatePlayerState(() {
            _buffering = isBuffering;
            if (state == 'completed') _playing = false;
            _inspectorSnapshot = _inspectorSnapshot.copyWith(
              isBuffering: isBuffering,
              isPlaying: state == 'completed' ? false : null,
            );
          });
          _syncEmbeddedSecondarySubtitle(force: true);
          _recordMedia3State(state);
          if (isBuffering && _nextPreloadAttemptId != null) {
            _cancelNextPreload(reason: 'current_buffer_low');
          }
          if (state == 'ready') {
            if (!_media3PrimaryMediaOpened && _audioDelayMilliseconds != 0) {
              _setAudioDelay(_audioDelayMilliseconds, remember: false);
            }
            _networkFailurePlaybackRun = null;
            _media3PrimaryMediaOpened = true;
            if (_playing && _isCurrentQueueItemAudio) {
              _markPrimaryFirstFrameRendered();
            } else if (!_primaryFirstFrameRendered && !_isCurrentQueueItemAudio) {
              _armMedia3ReadyNoFrameTimeout();
            }
            _loadDuration();
            unawaited(_preloadNextEpisode());
          }
          if (state == 'completed') {
            if (_previousPlaybackSource != null &&
                !_primaryFirstFrameRendered) {
              final replacement = _playbackRuns.beginReplacement();
              unawaited(() async {
                if (await _finishFailedPlaybackReplacement(
                  replacement,
                  _position,
                )) {
                  _showPlaybackError('新播放源在显示首帧前结束', category: 'stream_ended');
                  _revealControls();
                }
              }());
              return;
            }
            final remaining = _duration - _position;
            if (_duration > Duration.zero &&
                remaining > const Duration(seconds: 5)) {
              _onPlaybackUnexpectedEnd(
                _playbackRuns.run,
                PlaybackUnexpectedEnd(position: _position, duration: _duration),
              );
            } else {
              _onCompleted();
            }
          }
        }
      case 'engineOpening':
        _source.startup?.opening();
      case 'primaryHttpResponse':
        _source.startup?.response();
        RuntimeDiagnosticLog.instance.record(
          level: event['contentType'] == 'text/html'
              ? RuntimeDiagnosticLevel.warning
              : RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'media3_primary_http_response',
          fields: {
            'http_status': event['responseCode'],
            'content_type': event['contentType'],
            'initial_scheme': event['initialScheme'],
            'final_scheme': event['finalScheme'],
            'url_changed': event['urlChanged'],
            'range_requested': event['rangeRequested'],
            'elapsed_ms': event['elapsedMs'],
            'repositioned': event['repositioned'],
            'cached_redirect': event['cachedRedirect'],
          },
        );
      case 'loadError':
        if (_isServerPlayback) PlaybackPreloadGate.status(_activeServer.id,_eventInt(event['responseCode']));
        _sessionDiagnostics.recordSourceLoadError(
          category: event['category'] as String?,
          failureStage: event['stage'] as String?,
          resourceKind: event['resourceKind'] as String?,
          httpStatus: _eventInt(event['responseCode']),
          loadCanceled: event['loadCanceled'] as bool?,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'media3_source_load_error',
          fields: {
            'category': event['category'],
            'failure_stage': event['stage'],
            'resource_kind': event['resourceKind'],
            'http_status': event['responseCode'],
            'load_canceled': event['loadCanceled'],
            'error_type': event['errorType'],
          },
        );
      case 'loadRetry':
        if (const {
          'primary',
          'hls_main',
          'hls_video',
          'hls_audio',
          'hls_key_main',
          'hls_key_video',
          'hls_key_audio',
          'dash_manifest',
          'dash_init_video',
          'dash_init_audio',
          'dash_video',
          'dash_audio',
        }.contains(event['resourceKind'])) {
          _extendMedia3StartupTimeout(0);
        }
        _sessionDiagnostics.recordSourceLoadRetry(
          resourceKind: event['resourceKind'] as String?,
          attempt: _eventInt(event['attempt']),
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'media3_source_load_retry',
          fields: {
            'resource_kind': event['resourceKind'],
            'attempt': event['attempt'],
          },
        );
      case 'retrying':
        if (mounted) {
          final delayMs = (event['delayMs'] as num?)?.toInt();
          if (event['stage'] == 'ts-compatibility') {
            // 原生侧已重建播放实例，旧实例的首帧不能取消新实例的超时保护。
            _primaryFirstFrameRendered = false;
            _media3PrimaryMediaOpened = false;
            _armPrimaryMediaStartupTimeout();
          } else if (delayMs != null) {
            _extendMedia3StartupTimeout(delayMs);
          }
          _updatePlayerState(() {
            _buffering = true;
            _inspectorSnapshot = _inspectorSnapshot.copyWith(isBuffering: true);
          });
          _syncEmbeddedSecondarySubtitle(force: true);
          _sessionDiagnostics.recordRetry(
            category: event['category'] as String?,
            failureStage: event['stage'] as String?,
            attempt: _eventInt(event['attempt']),
            delayMs: delayMs,
          );
          CrashReporter.instance.recordBreadcrumb(
            CrashBreadcrumbKind.playerRetrying,
          );
          RuntimeDiagnosticLog.instance.record(
            level: RuntimeDiagnosticLevel.warning,
            category: RuntimeDiagnosticCategory.playback,
            event: 'playback_retrying',
            fields: {
              'engine': _engineLabel,
              'category': event['category'],
              'failure_stage': event['stage'],
              'attempt': event['attempt'],
              'delay_ms': delayMs,
              'error_code': event['errorCodeName'],
              'causes': event['causes'],
              'failure_frames': event['failureFrames'],
              'ts_compatibility': event['tsCompatibility'],
              'after_first_frame': event['renderedVideo'],
              'renderer': event['renderer'],
            },
          );
        }
      case 'preload_takeover_hit':
      case 'preload_takeover_fallback':
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: event['type'] as String,
          fields: {'reason': event['reason']},
        );
      case 'preload_range_reused':
        _inspectorSnapshot = _inspectorSnapshot.copyWith(
          preloadRangeReused: true,
        );
        _playbackStatisticsRefresh.value++;
      case 'preload':
        if (_eventInt(event['attemptId']) != _nextPreloadAttemptId ||
            _nextPreloadAttemptId == null) {
          return;
        }
        _inspectorSnapshot = _inspectorSnapshot.copyWith(
          preloadStatus: event['status'] as String?,
          preloadReason: event['reason'] as String?,
          preloadBytes: _eventInt(event['bytes']),
          clearPreloadDetails: true,
        );
        _playbackStatisticsRefresh.value++;
        if (const {
          'completed',
          'failed',
          'skipped',
          'canceled',
          'cancel_requested',
        }.contains(event['status'])) {
          PlaybackPreloadGate.release(this);
          PlaybackPreloadGate.status(_activeServer.id,_eventInt(event['responseCode']));
          if (event['status'] == 'completed') _prefetchEpisodeDanmaku();
          _nextPreloadAttemptId = null;
        }
        _sessionDiagnostics.recordPreload(
          status: event['status'] as String,
          reason: event['reason'] as String?,
          bytes: _eventInt(event['bytes']),
          httpStatus: _eventInt(event['responseCode']),
        );
        RuntimeDiagnosticLog.instance.record(
          level: event['status'] == 'failed'
              ? RuntimeDiagnosticLevel.warning
              : RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'next_episode_preload',
          fields: {
            'status': event['status'],
            'bytes': event['bytes'],
            'reason': event['reason'],
            'http_status': event['responseCode'],
          },
        );
      case 'tracks':
        if (mounted) {
          _updatePlayerState(() {
            _audioTracks = _tracksFromEvent(event['audio']);
            _subtitleTracks = _tracksFromEvent(event['subtitles']);
          });
          _applyLanguagePreferences();
          _observeAutomaticSubtitleTracks();
        }
      case 'subtitleRestoreError':
        if (mounted && _automaticPrimaryRestoring) {
          _updatePlayerState(() {
            _automaticPrimaryRestoring = false;
            _subtitleSelectionDisabled = true;
          });
          showCoveFeedback(
            context,
            context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      case 'subtitleError':
        if (mounted) {
          _recordPlaybackDiagnostic(
            event['message'] as String? ?? 'EXO 字幕加载失败。',
            category: 'subtitle',
            failureStage: 'subtitle',
          );
          showCoveFeedback(
            context,
            context.l10n.text(
              event['message'] as String? ?? 'Exo 字幕加载失败，可重新选择或加载字幕。',
            ),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      case 'musicSoundError':
        if (mounted && _isCurrentQueueItemAudio) {
          showCoveFeedback(
            context,
            context.l10n.text('当前设备不支持此音效'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      case 'engineFallback':
        if (mounted && !_showedEngineFallback) {
          _showedEngineFallback = true;
          showCoveFeedback(
            context,
            context.l10n.text('MPV 内核尚未接入，已使用 Exo 播放'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      case 'pip':
        final active = event['active'] == true;
        if (mounted) {
          _updatePlayerState(() => _isInPictureInPicture = active);
          if (active) {
            _stopDeviceStatusUpdates();
          } else {
            _startDeviceStatusUpdates();
            if (_restoreControlsAfterPip && !_controlsLocked && !_isLeaving) {
              _restoreControlsAfterPip = false;
              _showControls = true;
              _scheduleControlHide();
            }
            _restoreRemoteFocus();
          }
        }
      case 'error':
        if (_refreshingStream || _switchingItem || _switchingEngine || _isLeaving) {
          return;
        }
        final category = event['category'] as String?;
        final message = event['message'] as String? ?? '播放失败，请重试。';
        _cancelPrimaryMediaStartupTimeout();
        final diagnostic = _recordPlaybackDiagnostic(
          message,
          category: category,
          failureStage: event['stage'] as String?,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'media3_retries_finished',
          fields: {
            'category': category,
            'failure_stage': event['stage'],
            'attempts': event['attempts'],
            'error_code': event['errorCodeName'],
            'causes': event['causes'],
            'failure_frames': event['failureFrames'],
            'ts_compatibility': event['tsCompatibility'],
            'renderer': event['renderer'],
            'after_first_frame': event['renderedVideo'],
          },
        );
        final blocked = _requiresUserAction(category);
        if (!blocked && event['dvProfile'] == 5 &&
            widget.preferences.playbackFallbackEngine == PlaybackFallbackEngine.mpv &&
            _tryEngineFallback('dv_p5')) {
          return;
        }
        if (_tryRebuildCurrentEngine(category)) return;
        if (!blocked && _sameEngineRetryRun != null &&
            _tryEngineFallback(category ?? 'startup')) {
          return;
        }
        if (category == 'stream_expired' && !_refreshedCurrentStream &&
            _sameEngineRetryRun == null) {
          _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.retrying);
          unawaited(_refreshPlaybackTarget());
          return;
        }
        // 内核运行时异常不能作为远程直链失效的依据。
        if (!blocked && event['errorCodeName'] != 'ERROR_CODE_FAILED_RUNTIME_CHECK' &&
            _fallbackRemoteDirectSource(failureCategory: category)) {
          return;
        }
        if (!blocked && _sameEngineRetryRun == null &&
            (category == 'decoder' || !_primaryMediaOpened ||
                (category == 'unknown' && _target.isRemoteTransportStream)) &&
            _tryEngineFallback(category ?? 'startup')) {
          return;
        }
        void recover() {
          if (!blocked && _tryNextMediaSourceFallback(
            event['message'] as String? ?? 'Media3 未能打开当前媒体源',
            allowRoute: category == 'network' || category == 'stream_expired',
          )) {
            return;
          }
          if (mounted) {
            _cancelNextPreload();
            _updatePlayerState(() {
              _terminalPlaybackRun = _playbackRuns.run;
              _networkFailurePlaybackRun = category == 'network'
                  ? _playbackRuns.run
                  : null;
              _playing = false;
              _buffering = false;
              _inspectorSnapshot = _inspectorSnapshot.copyWith(
                isPlaying: false,
                isBuffering: false,
                engineStage: 'failed',
              );
            });
            _showPlaybackError(diagnostic.message, category: category);
            _revealControls();
          }
        }
        if (!_tryStreamPrefix(category, recover)) recover();
    }
  }
}
