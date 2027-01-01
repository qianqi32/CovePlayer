part of 'player_page.dart';

extension _PlayerPageEngineSwitch on _PlayerPageState {
  Future<void> _switchToMpv({required String reason}) =>
      _switchPlaybackEngine(PlayerEnginePreference.mpv, reason: reason);

  Future<void> _togglePlaybackEngine([BuildContext? anchorContext]) async {
    if (!_supportsInSessionEngineSwitch || _switchingEngine) return;
    String choiceLabel(PlayerEnginePreference choice) => switch (choice) {
      PlayerEnginePreference.exoPlayer => _playerEngineDisplayName('Media3'),
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.automatic => context.l10n.text('自动'),
    };

    final position =
        _isAndroid && anchorContext != null && anchorContext.mounted
        ? _playerMenuPosition(anchorContext)
        : null;
    if (position != null && anchorContext != null) {
      final activeColor = playerColorScheme(widget.preferences).primary;
      final menuWidth = _playerTouchMenuWidth(anchorContext);
      final selected = await showCoveCupertinoGlassMenu<PlayerEnginePreference>(
        context: anchorContext,
        position: position,
        constraints: BoxConstraints(
          minWidth: menuWidth,
          maxWidth: menuWidth,
          maxHeight: MediaQuery.sizeOf(anchorContext).height * .68,
        ),
        fallbackColor: const Color(0xFF1D1D20),
        borderColor: Colors.transparent,
        radius: 16,
        fitToContent: true,
        builder: (menuContext) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in [
                PlayerEnginePreference.exoPlayer,
                PlayerEnginePreference.mdk,
                PlayerEnginePreference.mpv,
              ])
                CoveCupertinoGlassMenuRow(
                  minHeight: 48,
                  onPressed: () => Navigator.of(menuContext).pop(choice),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            choiceLabel(choice),
                            style: TextStyle(
                              color: choice == _engine
                                  ? activeColor
                                  : Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (choice == _engine)
                          Icon(
                            Icons.check_rounded,
                            color: activeColor,
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      if (mounted && selected != null) await _switchPlaybackEngine(selected);
      return;
    }
    final selected = _isWindows
        ? await showDialog<PlayerEnginePreference>(
            context: context,
            barrierDismissible: true,
            builder: (dialogContext) => Theme(
              data: ThemeData.dark(useMaterial3: true),
              child: CoveWindowsFluentTheme(
                child: Builder(
                  builder: (context) {
                    final fluentTheme = fluent.FluentTheme.of(context);
return CoveDesktopDialog(
                      title: Text(context.l10n.text('播放内核')),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final choice in const [
                            PlayerEnginePreference.mdk,
                            PlayerEnginePreference.mpv,
                          ])
ListTile(
                              title: Text(choiceLabel(choice)),
                              subtitle: Text(
                                choice == PlayerEnginePreference.mdk
                                    ? context.l10n.text('硬解优先 · 低延迟响应')
                                    : context.l10n.text('强兼容 · 支持动漫滤镜与精准音画'),
                                style: fluentTheme.typography.caption?.copyWith(
                                  color: fluentTheme
                                      .resources
                                      .textFillColorSecondary,
                                ),
                              ),
                              selected: choice == _engine,
                              trailing: choice == _engine
                                  ? const Icon(Icons.check_rounded, size: 16)
                                  : null,
onTap: () =>
                                  Navigator.of(dialogContext).pop(choice),
                            ),
                        ],
                      ),
                      actions: [
                        CoveDesktopPill(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          child: Text(context.l10n.text('取消')),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          )
        : await showCoveAdaptiveSheet<PlayerEnginePreference>(
            _playerModalContext,
            interfaceStyle: _playerModalStyle(context),
            builder: (sheetContext) => _PlayerOverlayPanel(
              title: context.l10n.text('播放内核'),
              children: [
                for (final choice in [
                  if (_isAndroid) PlayerEnginePreference.exoPlayer,
                  PlayerEnginePreference.mpv,
                  PlayerEnginePreference.mdk,
                ])
                  _PlayerOverlayPanelAction(
                    icon: Icons.play_circle_outline,
                    label: choiceLabel(choice),
                    selected: choice == _engine,
                    onTap: () => Navigator.of(sheetContext).pop(choice),
                  ),
              ],
            ),
          );
    if (mounted && selected != null) await _switchPlaybackEngine(selected);
  }

  Future<void> _switchPlaybackEngine(
    PlayerEnginePreference targetEngine, {
    String reason = 'manual',
    DecoderPreference? decoder,
  }) async {
    final keepPaused = _pauseOnFrameRun == _playbackRuns.run ||
        (_acceptsPlaybackEvents && _primaryFirstFrameRendered && !_playing && !_buffering);
    if (_isBlurayIso && targetEngine != PlayerEnginePreference.mpv) {
      if (mounted) showCoveFeedback(context, '蓝光 ISO 需要使用 MPV 播放');
      return;
    }
    final switchingToNative =
        targetEngine == PlayerEnginePreference.mpv ||
        targetEngine == PlayerEnginePreference.mdk;
    final canSwitch = targetEngine == PlayerEnginePreference.mpv
        ? _canRecoverMedia3WithMpv
        : _supportsInSessionEngineSwitch;
    if (_switchingEngine ||
        _switchingItem ||
        _refreshingStream ||
        _isLeaving ||
        (decoder == null &&
            ((!canSwitch &&
                    !(_isAndroid && _isLocalPlayback && switchingToNative)) ||
                targetEngine == _engine))) {
      return;
    }
    _stopAiTranslation();
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _sleepTimer.cancelForPlaybackReplacement();
    _cancelTransientPlayerInteractions();
    _switchingEngine = true;
    final replacement = _playbackRuns.beginReplacement();
    final previousEngine = _engineLabel;
    final position = !_primaryFirstFrameRendered && _position == Duration.zero
        ? _target.resumePosition
        : _position;
    final itemId = _target.itemId;
    final mediaSourceId = _target.mediaSourceId;
    final runtime = resolveCurrentPlaybackRuntime(targetEngine).runtime;
    final selectedAudioStream = _preferredMediaStream(
      _audioTracks,
      _target.audioStreams,
      _preferredAudioStreamIndex,
    );
    final selectedSubtitleStream = _preferredMediaStream(
      _subtitleTracks,
      _target.subtitleStreams,
      _preferredSubtitleStreamIndex,
    );
    final selectedSecondarySubtitleStream = _target.subtitleStreams
        .where(
          (stream) => stream.index == _preferredSecondarySubtitleStreamIndex,
        )
        .firstOrNull;
    int? switchedRun;
    try {
      if (!_ownsPlaybackReplacement(replacement)) return;
      // 同核重建在请求新地址前已经停止旧实例，协商失败后无需重复上报停止。
      final stopped = _playbackRuns.retryRun == replacement.run ||
          await _endCurrentPlaybackForReplacement(
            replacement,
            position,
            retainLocalPlayback: true,
          );
      if (!stopped || !_ownsPlaybackReplacement(replacement)) return;
      final target = (_isLocalPlayback || _source.offlineOnly)
          ? _target
          : await resolveEngineSwitchTarget(
              mediaSourceId: mediaSourceId.isEmpty ? null : mediaSourceId,
              mediaSourceLocked: _mediaSourceLocked,
              autoVersion: widget.preferences.playerUiPreferences.autoVersion,
              isCurrent: () => _ownsPlaybackReplacement(replacement),
              audioStreamIndex: selectedAudioStream?.index,
              subtitleStreamIndex: _subtitleSelectionDisabled
                  ? -1
                  : selectedSubtitleStream?.index ?? _preferredSubtitleStreamIndex,
              negotiate:
                  ({
                    required String? mediaSourceId,
                    required int? audioStreamIndex,
                    required int? subtitleStreamIndex,
                  }) => _sessionOptions.negotiate(
                    _repository,
                    _activeServer,
                    itemId,
                    abortTrigger: replacement.abortTrigger,
                    preferences: _preferences,
                    runtime: runtime,
                    allowRecentPlayback: _playbackRuns.retryRun == null,
                    mediaSourceId: mediaSourceId,
                    mediaSourceFingerprint: _preferredSourceFingerprint,
                    audioStreamIndex: audioStreamIndex,
                    subtitleStreamIndex: subtitleStreamIndex,
                    startPosition: position,
                    enableDirectPlay: true,
                  ),
            );
      if (!_ownsPlaybackReplacement(replacement)) return;
      final switchedTarget = target.copyWith(resumePosition: position);
      if (!_playbackRuns.commit(replacement)) return;
      _playbackRuns.resetDecoderFailures();
      _detectedP5Run = reason == 'dv_p5' ? _playbackRuns.run : null;
      _pendingDecoder = decoder;
      if (reason == 'decoder' && targetEngine == PlayerEnginePreference.mpv &&
          _runtime == PlaybackRuntime.androidMedia3) {
        _mpvSoftwareRetryRun = _playbackRuns.run;
      }
      _pauseOnFrameRun = keepPaused ? _playbackRuns.run : null;
      _preferredSourceFingerprint =
          target.mediaSourceFingerprint ?? _preferredSourceFingerprint;
      _preferredAudioStreamIndex = _matchingMediaStream(
        target.audioStreams,
        selectedAudioStream,
      )?.index;
      _preferredSubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSubtitleStream,
      )?.index;
      _preferredSecondarySubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSecondarySubtitleStream,
      )?.index;
      _updatePlayerState(() {
        _cancelEmbyDanmakuLoad();
        _runtime = runtime;
        _clearNonMpvSecondarySubtitle();
        _engine = targetEngine;
        _target = switchedTarget;
        _source = PlayerSource(
          url: target.source,
          title: _source.title,
          subtitle: _source.subtitle,
          artworkUri: _artworkForTarget(target, _currentItem),
          headers: target.headers,
          mediaHeaders: target.mediaHeaders,
          offlineCacheKey: _source.offlineCacheKey,
          offlineOnly: _source.offlineOnly,
          danmakuComments: _source.danmakuComments,
          danmakuProvider: _source.danmakuProvider,
          danmakuTracks: _danmakuTracks,
          externalAudioTracks: _source.externalAudioTracks,
          externalAudioFailures: _source.externalAudioFailures,
          externalSubtitles: _mergePlayerSubtitles(
            _externalSubtitlesForTarget(
              target,
              primarySubtitleStreamIndex: _preferredSubtitleStreamIndex,
              secondarySubtitleStreamIndex:
                  _preferredSecondarySubtitleStreamIndex,
              burnedSubtitleStreamIndex: target.burnedSubtitleStreamIndex(
                _preferredSubtitleStreamIndex,
                _subtitleMode,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ),
              subtitlesDisabled: _subtitleSelectionDisabled,
            ),
            _source.externalSubtitles
                .where(
                  (subtitle) =>
                      subtitle.url.scheme == 'file' ||
                      subtitle.url.scheme == 'content',
                )
                .map(
                  (subtitle) => PlayerSubtitle(
                    url: subtitle.url,
                    label: subtitle.label,
                    codec: subtitle.codec,
                    selectedByDefault:
                        !_subtitleSelectionDisabled &&
                        subtitle.selectedByDefault,
                    cues: subtitle.cues,
                  ),
                ),
          ),
        );
        _externalAudioFailures = _source.externalAudioFailures;
        _position = position;
        _duration = _knownPlaybackDuration();
        _buffering = true;
        _audioTracks = const [];
        _subtitleTracks = const [];
        _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
        _mpvAnime4kPlan = null;
        _dynamicBlackBarCropEnabled = false;
        _nativePrimaryMediaOpened = false;
        _media3PrimaryMediaOpened = false;
        _primaryFirstFrameRendered = false;
        _startupTimeoutRetryUsed = reason == 'first_frame_timeout';
        _appliedAudioLanguage = false;
        _appliedSubtitleLanguage = false;
        _appliedSecondarySubtitleLanguage = false;
        _appliedInitialAudioSelection = false;
        _appliedInitialSubtitleSelection = false;
        _refreshedCurrentStream = false;
        _remoteDirectFallbackAttempted = false;
        _resetInspectorSnapshot();
        _inspectorSnapshot = _inspectorSnapshot.copyWith(engineReason: reason);
      });
      switchedRun = _playbackRuns.run;
      _armPrimaryMediaStartupTimeout();
      CrashReporter.instance.setPlaybackContext(
        engine: _engineLabel,
        playMethod: _target.playMethod,
      );
      _sessionDiagnostics.recordEngineSwitch(
        fromEngine: previousEngine,
        toEngine: _engineLabel,
        reason: reason,
      );
      if (switchingToNative) {
        await _cancelMedia3Events();
        if (!mounted || _isLeaving || switchedRun != _playbackRuns.run) return;
        if (_isServerPlayback) {
          _nativeReporter = _createNativeReporter(switchedTarget);
        }
      } else {
        await _listenToMedia3Events();
        if (!mounted || _isLeaving || switchedRun != _playbackRuns.run) return;
        Media3Video.control.invokeMethod<void>('requestNotifications');
        _control('setSpeed', {'speed': _speed});
        _control('setResizeMode', {'mode': _resizeMode});
        _control('setSeekMode', {'mode': _preferences.seekMode.name});
        _loadDuration();
      }
      _loadPlaybackMetadata(switchedTarget);
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.format('正在切换至 {engine} 播放器', {
            'engine': _playerEngineDisplayName(_engineLabel),
          }),
          severity: CoveFeedbackSeverity.info,
        );
      }
    } on http.RequestAbortedException {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        '播放请求已取消，请重试。',
        category: 'engine-switch',
      );
      _showPlaybackError(diagnostic.message, category: 'engine-switch');
    } on MediaServerException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'engine-switch',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text('切换播放内核'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'engine-switch',
      );
    } on PlaybackException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'engine-switch',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text('切换播放内核'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'engine-switch',
      );
    } finally {
      _switchingEngine = false;
      if (switchedRun != null &&
          switchedRun == _playbackRuns.run &&
          _media3PrimaryMediaOpened) {
        unawaited(_preloadNextEpisode());
      }
    }
  }
}
