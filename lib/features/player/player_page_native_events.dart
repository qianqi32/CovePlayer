part of 'player_page.dart';

extension _PlayerPageNativeEvents on _PlayerPageState {
  void _matchRefreshRate(double? frameRate) {
    if (!_isAndroid || kIsWeb) return;
    final fps =
        widget.preferences.playerUiPreferences.matchFrameRate &&
            frameRate != null &&
            frameRate.isFinite &&
            frameRate >= 1 &&
            frameRate <= 240
        ? frameRate
        : null;
    if (_displayFps == fps) return;
    _displayFps = fps;
    const channel = MethodChannel(CovePlatformChannels.deviceCapabilities);
    unawaited(
      channel
          .invokeMethod<void>('setPlaybackFrameRate', {
            'owner': _media3OwnerId.toString(),
            'fps': fps,
          })
          .onError<PlatformException>((error, _) {
            RuntimeDiagnosticLog.instance.record(
              level: RuntimeDiagnosticLevel.warning,
              category: RuntimeDiagnosticCategory.playback,
              event: 'display_mode_change_failed',
              fields: {'code': error.code},
            );
          }),
    );
  }

  void _onPlaybackVideoSnapshot(
    int playbackRun,
    PlaybackVideoSnapshot snapshot,
  ) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    if (snapshot.playing && snapshot.videoFrameRate != null) {
      _matchRefreshRate(snapshot.videoFrameRate);
    }
    if (_usesMdk) unawaited(_nativeBridge.update(snapshot));
    if (_isCurrentQueueItemAudio && snapshot.playing) {
      _markPrimaryFirstFrameRendered();
    }
    final hasMediaReadyEvidence =
        snapshot.mediaReady ||
        snapshot.duration > Duration.zero ||
        (snapshot.videoWidth ?? 0) > 0 && (snapshot.videoHeight ?? 0) > 0 ||
        snapshot.videoCodec?.isNotEmpty == true ||
        snapshot.audioCodec?.isNotEmpty == true;
    if (hasMediaReadyEvidence) {
      _nativePrimaryMediaOpened = true;
      _playbackRuns.networkFailed = false;
    }
    final displayDuration = _nativeDisplayDuration(snapshot.duration);
    final reportSnapshot = _nativeReportingSnapshot(snapshot: snapshot);
    final reporter = _nativeReporter;
    if (reporter != null) {
      reporter.updateSnapshot(reportSnapshot);
      if (snapshot.duration > Duration.zero ||
          (_target.isLive && snapshot.playing)) {
        unawaited(reporter.onReady(reportSnapshot));
      }
      unawaited(reporter.onPlaybackStateChanged(reportSnapshot));
    }
    if (!mounted) return;
    final volume = snapshot.volume.clamp(0.0, 100.0).toDouble();
    if (_seekPreview != null) {
      if (_volume != volume) {
        _refreshView(() {
          _volume = volume;
          if (volume > 0) _lastAudibleVolume = volume;
        });
      }
      return;
    }
    final seekInBuffer =
        _seekPreview != null &&
        _seekPreview! >= snapshot.position.inMilliseconds - 12000 &&
        _seekPreview! <= snapshot.bufferedPosition.inMilliseconds;
    final bufferedPosition = snapshot.bufferedPosition < snapshot.position
        ? snapshot.position
        : snapshot.bufferedPosition;
    final bufferingChanged =
        _buffering != (seekInBuffer ? false : snapshot.buffering);
    _refreshView(() {
      _position = snapshot.position;
      _duration = displayDuration;
      _bufferedPosition = bufferedPosition;
      _canSeek = !_target.isLive && displayDuration > Duration.zero;
      _playing = snapshot.playing;
      _syncPipActions();
      _buffering = snapshot.buffering;
      _volume = volume;
      if (volume > 0) _lastAudibleVolume = volume;
      _inspectorSnapshot = PlaybackInspectorSnapshot(
        engine: _engineLabel,
        playMethod: _target.playMethod,
        position: snapshot.position,
        duration: displayDuration,
        bufferedPosition: bufferedPosition,
        isPlaying: snapshot.playing,
        isBuffering: snapshot.buffering,
        canSeek: !_target.isLive && displayDuration > Duration.zero,
        videoCodec: sanitizePlaybackTechnicalValue(snapshot.videoCodec),
        audioCodec: sanitizePlaybackTechnicalValue(snapshot.audioCodec),
        videoWidth: snapshot.videoWidth,
        videoHeight: snapshot.videoHeight,
        videoBitrate: _inspectorUsesSourceVideoMetadata
            ? _target.videoBitrate
            : null,
        videoHdrFormat: _inspectorUsesSourceVideoMetadata
            ? _target.videoHdrFormat
            : null,
        networkRoute: _networkRoute,
        transcodingReasons: _target.transcodingReasons,
        requestedEngine: _inspectorSnapshot.requestedEngine,
        engineReason: _inspectorSnapshot.engineReason,
        engineStage: _inspectorSnapshot.engineStage,
        decoderRequest: _inspectorSnapshot.decoderRequest,
        preloadStatus: _inspectorSnapshot.preloadStatus,
        preloadReason: _inspectorSnapshot.preloadReason,
        preloadBytes: _inspectorSnapshot.preloadBytes,
        preloadNegotiationMs: _inspectorSnapshot.preloadNegotiationMs,
        switchFirstFrameMs: _inspectorSnapshot.switchFirstFrameMs,
        preloadTakeover: _inspectorSnapshot.preloadTakeover,
        preloadRangeReused: _inspectorSnapshot.preloadRangeReused,
        dvDetails: _sourceDvDetails,
        mpvDvProfile: snapshot.dvProfile,
        enhancementStatus: snapshot.enhancementStatus,
        renderTelemetry: snapshot.renderTelemetry,
        displayHdr: _inspectorSnapshot.displayHdr,
        renderPath: snapshot.renderPath,
        videoFrameRate: snapshot.videoFrameRate,
        videoHardware: snapshot.videoHardware,
        renderedFrames: snapshot.renderedFrames,
        decoderDrops: snapshot.decoderDrops,
        inputBitrate: snapshot.inputBitrate,
        droppedFrames: snapshot.droppedFrames,
        videoBitDepth: snapshot.videoBitDepth,
        stallReason: _stallWindow.sample(
          playbackRun,
          snapshot.position,
          snapshot.bufferedPosition,
          snapshot.playing,
          snapshot.buffering,
          snapshot.droppedFrames,
          snapshot.decoderDrops,
          snapshot.inputBitrate,
          _target.videoBitrate,
        ),
        videoDecoder: sanitizePlaybackTechnicalValue(snapshot.videoDecoder),
        audioDecoder: sanitizePlaybackTechnicalValue(snapshot.audioDecoder),
        audioSampleRate: snapshot.audioSampleRate,
        audioChannels: snapshot.audioChannels,
        sampledAt: DateTime.now(),
      );
    });
    if (_usesMpv && _nextPreloadAvailable) {
      if (_nextPreloadAttemptId != null &&
          (snapshot.buffering ||
              (_inspectorSnapshot.bufferAhead < const Duration(seconds: 2) &&
                  (displayDuration <= Duration.zero ||
                      displayDuration - snapshot.position >
                          const Duration(seconds: 2))))) {
        _cancelNextPreload(reason: 'current_buffer_low');
      } else if (_nextPreloadSession == null &&
          snapshot.playing &&
          !snapshot.buffering) {
        unawaited(_preloadNextEpisode());
      }
    }
    _syncEmbeddedSecondarySubtitle(force: bufferingChanged);
    _syncWindowsTaskbarPlaybackState();
    _recordRuntimeState(
      isPlaying: snapshot.playing,
      isBuffering: snapshot.buffering,
    );
    _recordPrematureEndRecoveryProgress(snapshot.position);
    _autoSkipSegmentAtPosition();
    _updateAiTranslation(snapshot.position);
    _updateTraktPlayback();
    _maybeRecordTraktProgress();
  }

  void _onNativeFirstFrame(int playbackRun) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    _markPrimaryFirstFrameRendered();
    _maybeCacheMusic();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: _usesMpv && !_isAndroid
          ? 'mpv_video_size_available'
          : 'native_first_frame_rendered',
      fields: {'engine': _engineLabel},
    );
  }

  void _onPlaybackVideoTracks(int playbackRun, PlaybackVideoTracks tracks) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _refreshView(() {
      _audioTracks = tracks.audio
          .map(
            (track) => _Track(
              id: track.id,
              streamIndex: track.streamIndex,
              label: track.label,
              language: track.language,
              selected: track.selected,
            ),
          )
          .toList();
      _subtitleTracks = tracks.subtitles
          .map(
            (track) => _Track(
              id: track.id,
              streamIndex: track.streamIndex,
              label: track.label,
              language: track.language,
              selected: track.selected,
              secondarySelected: _usesMpv
                  ? track.id == tracks.secondarySubtitleId ||
                        (_mpvController.externalSubtitleUriForId(track.id) !=
                                null &&
                            _mpvController.externalSubtitleUriForId(track.id) ==
                                _mpvController.externalSubtitleUriForId(
                                  tracks.secondarySubtitleId,
                                ))
                  : _nonMpvSecondaryTrack != null &&
                        track.id == _nonMpvSecondaryTrack!.id &&
                        track.streamIndex ==
                            _nonMpvSecondaryTrack!.streamIndex &&
                        track.label == _nonMpvSecondaryTrack!.label,
            ),
          )
          .toList();
    });
    _trackPanelRevision.value++;
    _nativeReporter?.updateSnapshot(_nativeReportingSnapshot());
    _applyLanguagePreferences();
    _observeAutomaticSubtitleTracks();
  }

  void _onMpvCustomConfigurationRejected(int playbackRun, String reason) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_custom_configuration_rejected',
      fields: {'rejected_line_count': reason.split('\n').length},
    );
    showCoveFeedback(
      context,
      context.l10n.format('自定义 mpv 配置有 {count} 行未应用', {
        'count': '${reason.split('\n').length}',
      }),
      severity: CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _applyRuntimeAnime4kPlan(Anime4kPlan plan) async {
    if (!_usesMpv || !_acceptsPlaybackEvents || !mounted) {
      throw StateError('当前播放内核不可使用 Anime4K');
    }
    final playbackRun = _playbackRuns.run;
    late final Anime4kPlan appliedPlan;
    try {
      appliedPlan = await _mpvController.applyAnime4kMode(plan.requestedMode);
    } catch (error) {
      final cleanupSucceeded =
          error is Anime4kApplyFailure && error.cleanupSucceeded;
      RuntimeDiagnosticLog.instance.record(
        level: cleanupSucceeded
            ? RuntimeDiagnosticLevel.warning
            : RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_anime4k_runtime_apply_failed',
        fields: {
          'requested': plan.requestedMode.name,
          'cleanup_succeeded': cleanupSucceeded,
          'error_type': error.runtimeType.toString(),
        },
      );
      if (mounted && playbackRun == _playbackRuns.run) {
        _refreshView(
          () => _mpvAnime4kPlan = cleanupSucceeded
              ? Anime4kPolicy.resolve(Anime4kMode.off)
              : null,
        );
      }
      rethrow;
    }
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _onMpvAnime4kPlan(playbackRun, appliedPlan);
  }

  void _showRuntimeAnime4kFailure() {
    if (!mounted) return;
    final message = _mpvAnime4kPlan == null
        ? 'Anime4K 清理状态不确定，请重启当前媒体恢复'
        : 'Anime4K 会话设置失败，已关闭着色器';
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: CoveFeedbackSeverity.error,
    );
  }

  void _onMpvAnime4kPlan(int playbackRun, Anime4kPlan plan) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _refreshView(
      () => _mpvAnime4kPlan =
          plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
          ? null
          : plan,
    );
    RuntimeDiagnosticLog.instance.record(
      level: plan.isFallback
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_anime4k_application',
      fields: {
        'requested': plan.requestedMode.name,
        'configured':
            plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
            ? null
            : plan.effectiveMode.name,
        'confirmation': plan.isEnabled ? 'commands_accepted' : null,
        'fallback': plan.fallbackReason?.name,
      },
    );
    if (plan.isFallback) {
      showCoveFeedback(
        context,
        context.l10n.text('Anime4K 设置未能应用，请检查播放诊断'),
        severity: CoveFeedbackSeverity.warning,
      );
    }
  }
}
