part of 'player_page.dart';

extension _PlayerPageView on _PlayerPageState {
  Widget _buildPlayerPage(BuildContext context) {
    final maximum = _duration.inMilliseconds.toDouble();
    final position = (_seekPreview ?? _position.inMilliseconds.toDouble())
        .clamp(0, maximum == 0 ? 1 : maximum)
        .toDouble();
    final referenceTouch =
        _isAndroid &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final touchGesturesEnabled =
        (_isAndroid || _isWindows) && _canUseTouchGestures;
    final starting = _isAndroid &&
        !_primaryFirstFrameRendered && !_isCurrentQueueItemAudio &&
        _playbackRetry == null && _terminalPlaybackRun != _playbackRuns.run;
    final skipSegment = _activeSkippableSegment;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final playbackRun = _playbackRuns.run;
    final useMpvTlsRelay = _mpvTlsRetryRun == playbackRun;
    final playerBody = PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leavePlayer();
      },
      child: Focus(
        focusNode: _remoteFocusNode,
        autofocus: _isWindows,
        // Keep the desktop command boundary out of Tab traversal. It still
        // receives bubbled shortcuts while a player control has focus.
        skipTraversal: _isWindows,
        onKeyEvent: _onRemoteKey,
        child: ScaffoldMessenger(
          key: _playbackFeedbackMessengerKey,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: MouseRegion(
              onEnter: (_) {
                if (_isWindows && !_controlsLocked) _revealControls();
              },
              onHover: _onDesktopHover,
              child: Listener(
                onPointerDown: _onPlayerPointerDown,
                onPointerUp: _onPlayerPointerUp,
                onPointerCancel: _onPlayerPointerCancel,
                onPointerSignal: _onDesktopPointerSignal,
                child: CoveWindowsContextFlyout(
                  items: _desktopContextMenu(context),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_usesMpv)
                        ClipRect(
                          child: Transform.scale(
                            scale: _videoZoom,
                            child: MpvVideo(
                              key: ValueKey((playbackRun, useMpvTlsRelay)),
                              useTlsRelay: useMpvTlsRelay,
                              isBlurayIso: _isBlurayIso,
                              onDiscChapters: (positions) {
                                if (!mounted || _isLeaving || playbackRun != _playbackRuns.run) return;
                                _updatePlayerState(() {
                                  _target = _target.copyWith(chapters: [
                                    for (final entry in positions.indexed)
                                      MediaChapter(name: '章节 ${entry.$1 + 1}', position: entry.$2),
                                  ]);
                                });
                              },
                              streamingCacheScope: !kIsWeb && _isServerPlayback &&
                                      !_target.isLive && _target.sourceMimeType == null &&
                                      (_target.playMethod == 'DirectPlay' ||
                                          (_target.playMethod == 'DirectStream' &&
                                              !_target.isRemoteDirectSource &&
                                              _source.url.queryParameters.entries.any((entry) =>
                                                  entry.key.toLowerCase() == 'static' &&
                                                  entry.value.toLowerCase() == 'true'))) &&
                                      _target.mediaSourceId.isNotEmpty &&
                                      const {'http', 'https'}.contains(_source.url.scheme) &&
                                      !_source.url.path.toLowerCase().endsWith('.m3u8') &&
                                      !_source.url.path.toLowerCase().endsWith('.mpd')
                                  ? _media3CacheScope(_activeServer, _target.itemId, _target.mediaSourceId)
                                  : null,
                              streamingCacheLimit: _preferences.mpvStreamingCacheSize.bytes,
                              onPreloadReuse: () {
                                if (!mounted || _isLeaving || playbackRun != _playbackRuns.run) return;
                                _inspectorSnapshot = _inspectorSnapshot.copyWith(preloadRangeReused: true);
                                _playbackStatisticsRefresh.value++;
                              },
                              source: _source,
                              startPosition: _target.resumePosition,
                              speed: _speed,
                              anime4kMode: _preferences.anime4kMode,
                              customConfiguration:
                                  _preferences.mpvCustomConfiguration,
                              gpuNextEnabled: _preferences.mpvGpuNextEnabled,
                              hdrSubtitleBrightnessEnabled:
                                  _isWindows &&
                                  widget
                                      .preferences
                                      .playerUiPreferences
                                      .hdrSubtitleBrightnessEnabled,
                              hdrSubtitlePeakNits: widget
                                  .preferences
                                  .playerUiPreferences
                                  .hdrSubtitlePeakNits,
                              hdrToneMapping: widget
                                  .preferences
                                  .playerUiPreferences
                                  .mpvHdrToneMapping,
                              hdrTargetPeakNits: widget
                                  .preferences
                                  .playerUiPreferences
                                  .mpvHdrTargetPeakNits,
                              fastDecodeEnabled:
                                  _preferences.mpvFastDecodeEnabled,
                              dolbyVisionFixEnabled: _requestDvCorrection,
                              dolbyVisionMode: _dvMode,
                              reconnect: widget.preferences.mpvReconnectEnabled,
                              hdr: _inspectorUsesSourceVideoMetadata &&
                                  (_target.videoHdrFormat?.isNotEmpty ?? false),
                              stretchImageSubtitlesEnabled:
                                  _preferences.mpvStretchImageSubtitlesEnabled,
                              bufferPreset: _preferences.mpvBufferPreset,
                              decoderPreference:
                                  _currentDecoder,
                              bufferTimeLimit: _cellular?BufferTimeLimit.seconds10:_preferences.mpvBufferTimeLimit,
                              bufferByteLimit: MpvBufferPolicy.networkLimit(_preferences.mpvBufferByteLimit,_mobileMb),
                              audioOutputMode: _preferences.audioOutputMode,
                              musicReplayGainMode: _isCurrentQueueItemAudio
                                  ? widget.preferences.musicReplayGainMode
                                  : MusicReplayGainMode.off,
                              musicSoundPreferences: _isCurrentQueueItemAudio
                                  ? widget.preferences.musicSoundPreferences
                                  : const MusicSoundPreferences(),
                              isMusic: _isCurrentQueueItemAudio,
                              videoAudioMode: _isCurrentQueueItemAudio
                                  ? VideoAudioMode.original
                                  : widget
                                        .preferences
                                        .playerUiPreferences
                                        .videoAudioMode,
                              onVideoAudioModeUnavailable: () {
                                if (mounted &&
                                    playbackRun == _playbackRuns.run) {
                                  showCoveFeedback(
                                    context,
                                    context.l10n.text('当前 MPV 构建或输出设备不支持视频音效'),
                                    severity: CoveFeedbackSeverity.warning,
                                  );
                                }
                              },
                              subtitleScale: _subtitleScale,
                              subtitleBold: _subtitleBold,
                              resizeMode: _resizeMode,
                              secondarySubtitleScale: _secondarySubtitleScale,
                              secondarySubtitlePosition:
                                  _secondarySubtitlePosition,
                              primaryAssOverride:
                                  _preferences.primaryAssOverride,
                              secondaryAssOverride:
                                  _preferences.secondaryAssOverride,
                              subtitleBottomPadding: _subtitleBottomPadding,
                              subtitleTopPadding:
                                  _preferences.subtitleTopPadding,
                              subtitleBackgroundColor:
                                  _preferences.subtitleBackgroundColor,
                              subtitleBackgroundOpacity:
                                  _preferences.subtitleBackgroundOpacity,
                              audioDelayMilliseconds: _audioDelayMilliseconds,
                              subtitleDelayMilliseconds:
                                  _subtitleDelayMilliseconds,
                              subtitleColor: _preferences.subtitleColor,
                              subtitleOpacity: _preferences.subtitleOpacity,
                              subtitleOutlineSize:
                                  _preferences.subtitleOutlineSize,
                              subtitleShadowOffset:
                                  _preferences.subtitleShadowOffset,
                              subtitleFontPath: _preferences.subtitleFontPath,
                              subtitleFontFamily:
                                  _preferences.subtitleFontFamily,
                              ignoreInvalidCertificates:
                                  widget.preferences.ignoreInvalidCertificates,
                              controller: _mpvController,
                              onSnapshot: (snapshot) =>
                                  _onPlaybackVideoSnapshot(
                                    playbackRun,
                                    snapshot,
                                  ),
                              onTracks: (tracks) =>
                                  _onPlaybackVideoTracks(playbackRun, tracks),
                              onCoreCapabilities: (capabilities) =>
                                  _onMpvCoreCapabilities(
                                    playbackRun,
                                    capabilities,
                                  ),
                              onAnime4kPlan: (plan) =>
                                  _onMpvAnime4kPlan(playbackRun, plan),
                              onCustomConfigurationRejected: (reason) =>
                                  _onMpvCustomConfigurationRejected(
                                    playbackRun,
                                    reason,
                                  ),
                              onNativeOptionsWarning: (result) {
                                if (!mounted ||
                                    _isLeaving ||
                                    !_acceptsPlaybackEvents ||
                                    playbackRun != _playbackRuns.run) {
                                  return;
                                }
                                final labels = result.optionIssues
                                    .map(
                                      (issue) => switch (issue) {
                                        MpvNativeOptionIssue.tlsVerification =>
                                          context.l10n.text('证书校验设置'),
                                        MpvNativeOptionIssue
                                            .decoderPreference =>
                                          context.l10n.text('解码偏好'),
                                        MpvNativeOptionIssue.dolbyVision =>
                                          'Dolby Vision 色调映射',
                                        MpvNativeOptionIssue.replayGain =>
                                          'ReplayGain',
                                      },
                                    )
                                    .join(', ');
                                final messages = [
                                  context.l10n.format(
                                    'MPV 未能应用以下设置：{settings}',
                                    {'settings': labels},
                                  ),
                                  if (result.hasRejectedConfiguration)
                                    context.l10n.format(
                                      '自定义 mpv 配置有 {count} 行未应用',
                                      {
                                        'count':
                                            '${result.rejectedConfigurationLines.length}',
                                      },
                                    ),
                                ];
                                showCoveFeedback(
                                  context,
                                  messages.join('\n'),
                                  severity: CoveFeedbackSeverity.warning,
                                  scaffoldMessenger:
                                      _playbackFeedbackMessengerKey
                                          .currentState,
                                );
                              },
                              onFirstFrame: () =>
                                  _onNativeFirstFrame(playbackRun),
                              onExternalAudioFailure: (failure) =>
                                  _onMpvExternalAudioFailure(
                                    playbackRun,
                                    failure,
                                  ),
                              onMusicSoundUnavailable: () {
                                if (!mounted ||
                                    _isLeaving ||
                                    !_acceptsPlaybackEvents ||
                                    _playbackRuns.run != playbackRun) {
                                  return;
                                }
                                showCoveFeedback(
                                  context,
                                  context.l10n.text('音效设置失败，之前的音效可能仍在生效'),
                                  severity: CoveFeedbackSeverity.warning,
                                  scaffoldMessenger:
                                      _playbackFeedbackMessengerKey
                                          .currentState,
                                );
                              },
                              onCompleted: () =>
                                  _onNativeCompleted(playbackRun),
                              onUnexpectedEnd: (end) =>
                                  _onPlaybackUnexpectedEnd(playbackRun, end),
                              onError: (error) =>
                                  _onNativeError(playbackRun, error),
                            ),
                          ),
                        )
                      else if (_usesMdk)
                        ClipRect(
                          child: Transform.scale(
                            scale: _videoZoom,
                            child: MdkVideo(
                              key: ValueKey(_playbackRuns.run),
                              controller: _mdkController ??=
                                  MdkVideoController(),
                              source: _source,
                              startPosition: _target.resumePosition,
                              speed: _speed,
                              resizeMode: _resizeMode,
                              preferences: _preferences,
                              subtitleScale: _subtitleScale,
                              subtitleBold: _subtitleBold,
                              subtitleBottomPadding: _subtitleBottomPadding,
                              ignoreInvalidCertificates:
                                  widget.preferences.ignoreInvalidCertificates,
                              beforePlay: () => _nativeBridge.attach(
                                'mdk-$playbackRun',
                                _source,
                                mediaSessionEnabled:
                                    _preferences.mediaSessionEnabled,
                              ),
                              onSnapshot: (snapshot) =>
                                  _onPlaybackVideoSnapshot(
                                    playbackRun,
                                    snapshot,
                                  ),
                              onTracks: (tracks) =>
                                  _onPlaybackVideoTracks(playbackRun, tracks),
                              onFirstFrame: () =>
                                  _onNativeFirstFrame(playbackRun),
                              onCompleted: () =>
                                  _onNativeCompleted(playbackRun),
                              onUnexpectedEnd: (end) =>
                                  _onPlaybackUnexpectedEnd(playbackRun, end),
                              onError: (error) =>
                                  _onNativeError(playbackRun, error),
                            ),
                          ),
                        )
                      else
                        ClipRect(
                          child: Transform.scale(
                            scale: _videoZoom,
                            child: Media3Video(
                              key: ValueKey(_playbackRuns.run),
                              source: _source,
                              startPosition: _target.resumePosition,
                              itemId: _target.itemId,
                              sourceMimeType: _target.sourceMimeType,
                              streamingCacheScopeKey:
                                  _isServerPlayback
                                  ? _media3CacheScope(
                                      _activeServer,
                                      _target.itemId,
                                      _target.mediaSourceId,
                                    )
                                  : null,
                              sessionId: _media3SessionId,
                              engine: _engine,
                              bufferPreset: _preferences.exoBufferPreset,
                              startupBufferSeconds:
                                  _preferences.exoStartupBufferSeconds,
                              hlsPrefetchEnabled:
                                  _preferences.exoHlsPrefetchEnabled,
                              videoDecoderPreference:
                                  _currentDecoder,
                              audioDecoderPreference:
                                  _preferences.exoAudioDecoderPreference,
                              mediaSessionEnabled:
                                  _preferences.mediaSessionEnabled,
                              normalizeMovies: widget.preferences.playerUiPreferences.normalizeMovies,
                              boostDialogue: widget.preferences.playerUiPreferences.boostDialogue,
                              exoLibassEnabled: _preferences.exoLibassEnabled,
                              streamingCacheSizeBytes:
                                  _preferences.exoStreamingCacheSize.bytes,
                              clearCacheAfterPlayback:
                                  _preferences.exoClearCacheAfterPlayback,
                              bufferTimeLimit: _preferences.exoBufferTimeLimit,
                              bufferByteLimit: _preferences.exoBufferByteLimit,
                              audioOutputMode: _preferences.audioOutputMode,
                              musicSoundPreferences: _isCurrentQueueItemAudio
                                  ? widget.preferences.musicSoundPreferences
                                  : const MusicSoundPreferences(),
                              isMusic: _isCurrentQueueItemAudio,
                              isLive: _target.isLive,
                              subtitleScale: _subtitleScale,
                              subtitleBold: _subtitleBold,
                              subtitleBottomPadding: _subtitleBottomPadding,
                              subtitleTopPadding:
                                  _preferences.subtitleTopPadding,
                              subtitleBackgroundColor:
                                  _preferences.subtitleBackgroundColor,
                              subtitleBackgroundOpacity:
                                  _preferences.subtitleBackgroundOpacity,
                              subtitleDelayMilliseconds:
                                  _subtitleDelayMilliseconds,
                              subtitleColor: _preferences.subtitleColor,
                              subtitleOpacity: _preferences.subtitleOpacity,
                              subtitleOutlineSize:
                                  _preferences.subtitleOutlineSize,
                              subtitleShadowOffset:
                                  _preferences.subtitleShadowOffset,
                              subtitleFontPath: _preferences.subtitleFontPath,
                              ignoreInvalidCertificates:
                                  widget.preferences.ignoreInvalidCertificates,
                              initialSpeed: _speed,
                              initialResizeMode: _resizeMode,
                              initialSeekMode: _preferences.seekMode.name,
                              initialAudioStreamIndex:
                                  _preferredAudioStreamIndex,
                              initialSubtitleStreamIndex:
                                  _preferredSubtitleStreamIndex,
                              initialSubtitleDisabled:
                                  _subtitleSelectionDisabled,
                              reportContext: _privatePlayback || !_isServerPlayback
                                  ? null
                                  : {
                                      'serverUrl':
                                          _target.reportServerUrl.isEmpty
                                          ? _activeServer.url
                                          : _target.reportServerUrl,
                                      'isPlex': _activeServer.kind == ServerKind.plex,
                                      'isEmby':
                                          _activeServer.kind == ServerKind.emby,
                                      'token': _activeServer.token,
                                      'deviceId': _activeServer.deviceId,
                                      'itemId': _target.itemId,
                                      'mediaSourceId': _target.mediaSourceId,
                                      'playSessionId': _target.playSessionId,
                                      'playMethod': _target.playMethod,
                                      'liveStreamId': _target.liveStreamId,
                                      'audioStreams': _target.audioStreams
                                          .map(_reportableMediaStream)
                                          .toList(),
                                      'subtitleStreams': _target.subtitleStreams
                                          .map(_reportableMediaStream)
                                          .toList(),
                                    },
                            ),
                          ),
                        ),
                      if (_nonMpvSecondaryText case final text
                          when text.isNotEmpty)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 24,
                              ),
                              child: Align(
                                alignment: Alignment(
                                  0,
                                  (SubtitleLayoutPolicy.resolveSecondaryPosition(
                                            requestedSecondaryPos:
                                                _secondarySubtitlePosition,
                                            primaryBottomPadding:
                                                _subtitleBottomPadding,
                                            primaryScale: _subtitleScale,
                                            secondaryScale:
                                                _secondarySubtitleScale,
                                          ) /
                                          50 -
                                      1)
                                      .clamp(-1.0, 1.0),
                                ),
                                child: Text(
                                  text,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(_secondarySubtitleColor)
                                        .withValues(
                                          alpha: _preferences.subtitleOpacity,
                                        ),
                                    fontSize:
                                        55 *
                                        _secondarySubtitleScale *
                                        math.sqrt(
                                          (MediaQuery.sizeOf(context).width *
                                                  MediaQuery.sizeOf(context)
                                                      .height /
                                                  (1920 * 1080))
                                              .clamp(0.0, 1.0),
                                        ),
                                    fontFamily: _flutterSubtitleFontLoaded
                                        ? SubtitleFontRuntime.family
                                        : SubtitlePlaybackPolicy
                                              .fallbackFontFamily,
                                    fontWeight: _secondarySubtitleBold
                                        ? FontWeight.bold
                                        : null,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black,
                                        blurRadius:
                                            _preferences.subtitleOutlineSize,
                                        offset: Offset(
                                          0,
                                          _preferences.subtitleShadowOffset,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_nonMpvSecondaryVisibleImages case final images
                          when images.isNotEmpty)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final size = constraints.biggest;
                                final sourceWidth =
                                    _inspectorSnapshot.videoWidth ??
                                    _target.videoWidth;
                                final sourceHeight =
                                    _inspectorSnapshot.videoHeight ??
                                    _target.videoHeight;
                                final sourceRatio =
                                    sourceWidth != null &&
                                        sourceHeight != null &&
                                        sourceWidth > 0 &&
                                        sourceHeight > 0
                                    ? sourceWidth / sourceHeight
                                    : size.aspectRatio;
                                final fittedWidth = switch (_resizeMode) {
                                  'fill' => math.max(
                                    size.width,
                                    size.height * sourceRatio,
                                  ),
                                  'stretch' || 'original' => size.width,
                                  _ => math.min(
                                    size.width,
                                    size.height * sourceRatio,
                                  ),
                                };
                                final fittedHeight = switch (_resizeMode) {
                                  'fill' => math.max(
                                    size.height,
                                    size.width / sourceRatio,
                                  ),
                                  'stretch' => size.height,
                                  _ => fittedWidth / sourceRatio,
                                };
                                final frameWidth = fittedWidth * _videoZoom;
                                final frameHeight = fittedHeight * _videoZoom;
                                final frameLeft = (size.width - frameWidth) / 2;
                                final frameTop =
                                    (size.height - frameHeight) / 2;
                                final firstLine = images
                                    .map(
                                      (image) =>
                                          image.line -
                                          image.height * image.lineAnchor / 2,
                                    )
                                    .reduce(math.min);
                                final lastLine = images
                                    .map(
                                      (image) =>
                                          image.line +
                                          image.height *
                                              (1 - image.lineAnchor / 2),
                                    )
                                    .reduce(math.max);
                                final imageGroupHeight =
                                    (lastLine - firstLine) *
                                    frameHeight *
                                    _secondarySubtitleScale;
                                final groupTop =
                                    frameTop +
                                    24 +
                                    (_secondarySubtitlePosition / 100) *
                                        (frameHeight - imageGroupHeight - 48);
                                return ClipRect(
                                  child: Stack(
                                    children: [
                                      for (final image in images)
                                        if (image.width > 0 && image.height > 0)
                                          Positioned(
                                            left:
                                                frameLeft +
                                                image.position * frameWidth -
                                                image.width *
                                                    frameWidth *
                                                    _secondarySubtitleScale *
                                                    image.positionAnchor /
                                                    2,
                                            top:
                                                groupTop +
                                                (image.line -
                                                        image.height *
                                                            image.lineAnchor /
                                                            2 -
                                                        firstLine) *
                                                    frameHeight *
                                                    _secondarySubtitleScale,
                                            width:
                                                image.width *
                                                frameWidth *
                                                _secondarySubtitleScale,
                                            height:
                                                image.height *
                                                frameHeight *
                                                _secondarySubtitleScale,
                                            child: Image.memory(
                                              image.bytes,
                                              fit: BoxFit.fill,
                                              gaplessPlayback: true,
                                            ),
                                          ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      // Keep the top controls readable without painting over
                      // danmaku; the comments are composed after this backdrop.
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: _isWindows && !_windowsFullscreen ? 112 : 82,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xA0000000),
                                  Color(0x22000000),
                                  Colors.transparent,
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_activeDanmakuComments case final activeDanmaku
                          when activeDanmaku.isNotEmpty)
                        Positioned(
                          top: _isWindows && !_windowsFullscreen ? 44 : 0,
                          left: 0,
                          right: 0,
                          // 控制栏覆盖在弹幕上，显隐时保持画布和弹道尺寸稳定。
                          bottom: 0,
                          child:
                              (_isAndroid &&
                                  widget
                                          .preferences
                                          .playerUiPreferences
                                          .danmakuRenderer ==
                                      DanmakuRenderer.surfaceView
                              ? SurfaceDanmakuOverlay.new
                              : CoveDanmakuOverlay.new)(
                                comments: activeDanmaku,
                                position: _position,
                                playing: _playing && !_buffering,
                                speed: _speed,
                                duration: _preferences.danmakuDuration,
                                enabled: _sessionDanmakuEnabled,
                                fontSize: _preferences.danmakuFontSize,
                                area: _preferences.danmakuArea,
                                verticalPosition:
                                    _preferences.danmakuVerticalPosition,
                                showTop: _preferences.danmakuShowTop,
                                showBottom: _preferences.danmakuShowBottom,
                                showScroll: _preferences.danmakuShowScroll,
                                maxRows: _preferences.danmakuMaxRows,
                                scrollMaxRows:
                                    _preferences.danmakuScrollMaxRows,
                                topMaxRows: _preferences.danmakuTopMaxRows,
                                bottomMaxRows:
                                    _preferences.danmakuBottomMaxRows,
                                convertToSimplified:
                                    _preferences.danmakuConvertToSimplified,
                                opacity: _preferences.danmakuOpacity,
                                bold: _preferences.danmakuBold,
                                strokeWidth: _preferences.danmakuStrokeWidth,
                                shadow: _preferences.danmakuShadow,
                                allowBlackBars:
                                    _preferences.danmakuOnBlackBars ||
                                    _resizeMode != 'fit' ||
                                    _videoZoom != 1,
                                videoAspectRatio:
                                    ((_inspectorSnapshot.videoWidth ??
                                                _target.videoWidth ??
                                                0) >
                                            0 &&
                                        (_inspectorSnapshot.videoHeight ??
                                                _target.videoHeight ??
                                                0) >
                                            0)
                                    ? (_inspectorSnapshot.videoWidth ??
                                              _target.videoWidth!) /
                                          (_inspectorSnapshot.videoHeight ??
                                              _target.videoHeight!)
                                    : null,
                                viewportHeight: MediaQuery.sizeOf(context)
                                    .height,
                                overlayTop: _isWindows && !_windowsFullscreen
                                    ? 44
                                    : 0,
                                lineHeight: _preferences.danmakuLineHeight,
                                avoidOverlap: _preferences.danmakuAvoidOverlap,
                                mergeDuplicates:
                                    _preferences.danmakuMergeDuplicates,
                                filterRules: _preferences.danmakuFilterRules,
                                timeOffsetMilliseconds:
                                    _preferences.danmakuTimeOffsetMilliseconds,
                              ),
                        ),
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _isAndroid && touchGesturesEnabled
                              ? null
                              : _toggleVideoControls,
                          onTapUp: _isAndroid && touchGesturesEnabled ? _onVideoTapUp : null,
                          onDoubleTapDown:
                              _isAndroid || !touchGesturesEnabled ||
                                  (!_preferences.centerDoubleTapEnabled &&
                                      !_preferences.sideDoubleTapSeekEnabled)
                              ? null
                              : (details) {
                                  if (!_isInSystemGestureEdge(
                                    details.localPosition,
                                  )) {
                                    _onDoubleTapDown(
                                      details,
                                      MediaQuery.sizeOf(context).width,
                                    );
                                  }
                                },
                          onLongPressStart: !touchGesturesEnabled
                              ? null
                              : _startLongPressSpeed,
                          onLongPressMoveUpdate: !touchGesturesEnabled
                              ? null
                              : _updateLongPressSpeed,
                          onLongPressUp: !touchGesturesEnabled
                              ? null
                              : _endLongPressSpeed,
                          onLongPressCancel: !touchGesturesEnabled
                              ? null
                              : _endLongPressSpeed,
                          onScaleStart: !touchGesturesEnabled
                              ? null
                              : _onUnifiedScaleStart,
                          onScaleUpdate: !touchGesturesEnabled
                              ? null
                              : _onUnifiedScaleUpdate,
                          onScaleEnd: !touchGesturesEnabled
                              ? null
                              : _onUnifiedScaleEnd,
                        ),
                      ),
                      if (_aiTranslationSession?.active == true)
                        _buildAiTranslationOverlay(context),
                      if (_showPlaybackStatistics)
                        Positioned(
                          top:
                              math.max(
                                MediaQuery.viewPaddingOf(context).top,
                                MediaQuery.paddingOf(context).top,
                              ) +
                              (_isWindows && !_windowsFullscreen ? 118 : 86),
                          left: 8,
                          child: _playbackStatisticsOverlay,
                        ),
                      if (_verticalGesture != null && _systemLevel != null)
                        _SystemLevelIndicator(
                          gesture: _verticalGesture!,
                          level: _systemLevel!,
                        ),
                      if (_showLongPressSpeedHint)
                        Positioned(
                          top:
                              MediaQuery.paddingOf(context).top +
                              (_isWindows && !_windowsFullscreen ? 118 : 86),
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: _PlayerControlSurface(
                                platformViewBackdrop: !_usesNativeVideo,
                                radius: 18,
                                surfaceColor: Colors.black.withValues(
                                  alpha: _isWindows ? .58 : .42,
                                ),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: _isWindows ? 156 : 144,
                                    minHeight: _isWindows ? 44 : 72,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: _isWindows ? 8 : 0,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isWindows
                                              ? Icons.fast_forward_rounded
                                              : Icons.speed_rounded,
                                          color: Colors.white70,
                                          size: _isWindows ? 20 : 22,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _speedLabel(_longPressSpeedValue),
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: _isWindows ? 18 : 28,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        if (_isWindows) ...[
                                          const SizedBox(width: 8),
                                          Text(
                                            context.l10n.text('临时倍速'),
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_seekBurstSeconds != 0)
                        IgnorePointer(child: _SeekBurstFeedback(seconds: _seekBurstSeconds)),
                      if (_seekPreview != null &&
                          _seekGestureLabel != null &&
                          !(_seekSliderStart != null &&
                              _seekThumbnail != null &&
                              (_canLoadLocalSeekThumbnail(_target) ||
                                  _canLoadServerSeekThumbnail(_target) ||
                                  _allowRemotePreview(_target))))
                        IgnorePointer(
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xCC000000),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                child: Text(
                                  _cancelHorizontalSeek
                                      ? context.l10n.text('松手取消跳转')
                                      : _seekGestureLabel!,
                                  style: TextStyle(
                                    color: _cancelHorizontalSeek ? Colors.amber : Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (starting)
                        const IgnorePointer(child: ColoredBox(color: Colors.black)),
                      if (_buffering || starting)
                        PlayerBufferingIndicator(status: _deviceStatus, isStartup: starting),
                      if (starting)
                        SafeArea(
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: BackButton(color: Colors.white, onPressed: _leavePlayer),
                          ),
                        ),
                      if (_loadingDanmakuFromApi)
                        IgnorePointer(
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xCC1C1C1E),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  width: 0.8,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (CoveDesignSystemScope.of(context) ==
                                        CoveInterfaceStyle.cupertino)
                                      const CupertinoActivityIndicator(
                                        color: Colors.white,
                                        radius: 8.5,
                                      )
                                    else
                                      const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    const SizedBox(width: 10),
                                    Text(
                                      context.l10n.text('正在搜索弹幕'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_nextEpisodeSeconds != null)
                        _NextEpisodeOverlay(
                          seconds: _nextEpisodeSeconds!,
                          onCancel: _cancelNextEpisode,
                          onPlayNow: () async {
                            _cancelNextEpisode();
                            await _playCompletionTarget();
                          },
                        ),
                      if (!_controlsLocked &&
                          !_isInPictureInPicture &&
                          (_isAndroid
                              ? _openControlPanels == 0 && _openSidePanels == 0
                              : _showControls) &&
                          skipSegment != null)
                        Positioned(
                          right: 24,
                          bottom: 128 + bottomInset,
                          child: _PlayerGlassPillButton(
                            icon: Icons.skip_next_rounded,
                            label: skipSegment.label,
                            onPressed: () => _skipSegment(skipSegment),
                          ),
                        ),
                      if (!starting && !_isInPictureInPicture && (!_showControls || _controlsLocked) &&
                          widget.preferences.playerUiPreferences.playerBadges &&
                          !widget.preferences.playerUiPreferences.badgesFollowControls)
                        Positioned(left: 16, top: 12, right: 64,
                          child: SafeArea(child: IgnorePointer(child: Align(alignment: Alignment.topLeft,
                            child: MediaBadgeStrip(
                              source: _target.mediaSources.where((item) => item.id == _target.mediaSourceId).firstOrNull ??
                                  (_target.mediaSources.length == 1 ? _target.mediaSources.single : null),
                              snapshot: _inspectorSnapshot, height: 17, onDark: true,
                            ))))),
                      if (_controlsLocked)
                        _UnlockControlsButton(
                          visible: _showControls,
                          onUnlock: _toggleControlsLock,
                        ),
                      _PlayerSidePanelVisibilityScope(
                        onChanged: _onPlayerSidePanelChanged,
                        child: SafeArea(
                          child: _PlayerControlLayer(
                            visible:
                                !starting &&
                                _showControls &&
                                !_controlsLocked &&
                                (!_isAndroid ||
                                    referenceTouch ||
                                    _openSidePanels == 0) &&
                                (!_isAndroid ||
                                    referenceTouch ||
                                    _openControlPanels == 0),
                            title: _currentItem?.title ?? _source.title,
                            server: _activeServer,
                            currentItem: _currentItem,
                            currentProgramItem: () => _currentItem,
                            programDetailArtwork: _programDetailArtwork(),
                            deviceStatus: _deviceStatus,
                            inspectorSnapshot: _inspectorSnapshot,
                            currentInspectorSnapshot: () => _inspectorSnapshot,
                            playing: _playing,
                            position: position,
                            seeking: _seekPreview != null,
                            maximum: maximum,
                            bufferedPosition: _bufferedPosition.inMilliseconds
                                .toDouble()
                                .clamp(0, maximum)
                                .toDouble(),
                            danmakuHeatmap: _danmakuHeatmap,
                            canSeek: _canSeek && maximum > 0,
                            clock: _clock,
                            seekThumbnail: _seekThumbnail,
                            seekThumbnailPositionMs: _seekPreview?.round() ?? _seekThumbnailPositionMs,
                            onBack: _leavePlayer,
                            onShowQueue: _showQueue,
                            supportsFrameExport:
                                ((_isWindows && _usesNativeVideo) ||
                                (_isAndroid &&
                                    (_usesNativeVideo ||
                                        !_source.offlineOnly))),
                            onExportFrame: _exportCurrentFrame,
                            supportsFrameStep:
                                _playerCapabilities.supportsFrameStep,
                            supportsVolume:
                                _isWindows &&
                                _playerCapabilities.supportsVolume,
                            volume: _volume,
                            onSetVolume: _setPlayerVolume,
                            onToggleMute: _togglePlayerMute,
                            onFrameStepBackward: () =>
                                _stepFrame(backward: true),
                            onFrameStepForward: () =>
                                _stepFrame(backward: false),
                            playbackStatisticsVisible: _showPlaybackStatistics,
                            onTogglePlaybackStatistics:
                                _isAndroid
                                ? () => unawaited(_showPlaybackInformation())
                                : _togglePlaybackStatistics,
                            onShowPlaybackInformation: (panelContext) =>
                                _showPlaybackInformation(host: panelContext),
                            supportsEngineSwitch:
                                _supportsInSessionEngineSwitch,
                            engineLabel: _playerEngineDisplayName(_engineLabel),
                            onTogglePlaybackEngine: _togglePlaybackEngine,
                            supportsAnime4k:
                                _usesMpv && _mpvAnime4kPlan != null,
                            anime4kPlan: _mpvAnime4kPlan,
                            onApplyAnime4kPlan: _applyRuntimeAnime4kPlan,
                            onRuntimeAnime4kFailure: _showRuntimeAnime4kFailure,
                            supportsDynamicBlackBarCrop: _usesMpv,
                            dynamicBlackBarCropEnabled:
                                _dynamicBlackBarCropEnabled,
                            onToggleDynamicBlackBarCrop:
                                _toggleDynamicBlackBarCrop,
                            dimSecondaryDisplays: _dimSecondaryDisplays,
                            onToggleDimSecondaryDisplays:
                                _toggleDimSecondaryDisplays,
                            mediaSources: _target.mediaSources,
                            selectedMediaSourceId: _target.mediaSourceId,
                            currentMediaSources: () => _target.mediaSources,
                            currentSelectedMediaSourceId: () =>
                                _target.mediaSourceId,
                            onSelectMediaSource: _selectPlaybackMediaSource,
                            supportsOtherSources:
                                !_isLocalPlayback &&
                                (widget.sessionController?.servers
                                        .where(
                                          (server) =>
                                              server.id != _activeServer.id &&
                                              server.token.isNotEmpty,
                                        )
                                        .isNotEmpty ??
                                    false),
                            onShowOtherSources: () =>
                                unawaited(_showOtherPlaybackSources()),
                            onShowPlaybackRoutes: _canSelectPlaybackRoute
                                ? () => unawaited(_showPlaybackRoutes())
                                : null,
                            supportsCast:
                                _isAndroid &&
                                _isServerPlayback &&
                                _currentItem != null,
                            onCast: _startPlayerCast,
                            sessionMaxStreamingBitrateMbps:
                                _sessionMaxStreamingBitrateMbps,
                            onSelectBitrate: _selectPlaybackBitrate,
                            subtitleMode: _subtitleMode,
                            supportsSubtitleBurn:
                                !_isLocalPlayback &&
                                _target.subtitleStreams.isNotEmpty,
                            onSelectSubtitleMode: _selectSubtitleMode,
                            supportsExternalMpv:
                                _isWindows && !_isLocalPlayback,
                            onContinueInExternalMpv: _continueInExternalMpv,
                            isLocalPlayback: _isLocalPlayback,
                            subtitleOperationInProgress: () =>
                                _subtitleOperationInProgress,
                            aiTranslationActive: () =>
                                _aiTranslationSession?.active == true,
                            onAddExternalSubtitle: _addExternalSubtitleFromFile,
                            onSearchRemoteSubtitles: _showRemoteSubtitleSearch,
                            onSearchSubtitleDialogue: _showSubtitleDialogueSearch,
                            onRescanExternalSubtitles: _rescanExternalSubtitles,
                            onTranslateSubtitle: _translateSubtitle,
                            onTranslateWholeSubtitle: _translateWholeSubtitle,
                            onConvertChineseSubtitle: _convertChineseSubtitle,
                            onShowSavedTranslatedSubtitles: _showSavedTranslatedSubtitles,
                            onRecognizeSpeech: _recognizeSpeech,
                            onImportDanmaku: _importDanmaku,
                            onLoadDanmakuFromApi: _loadDanmakuFromApi,
                            onManualSearchDanmaku: _showManualDanmakuSearch,
                            onOpenDanmakuApiSettings: _openDanmakuApiSettings,
                            onLoadEmbyDanmaku: _loadEmbyDanmaku,
                            canLoadEmbyDanmaku: _canLoadEmbyDanmaku,
                            loadingEmbyDanmaku: () => _loadingEmbyDanmaku,
                            onRematchDanmaku: () =>
                                _loadDanmakuFromApi(forceRematch: true),
                            onClearDanmakuSeasonOffset: _clearCurrentDanmakuSeasonOffset,
                            hasDanmuApiEndpoints: widget.danmuApiEndpoints.any(
                              (endpoint) => endpoint.enabled,
                            ),
                            canRematchDanmaku: widget.danmuApiEndpoints.any(
                              (endpoint) =>
                                  endpoint.enabled &&
                                  endpoint.protocol != DanmuApiProtocol.fongmi,
                            ),
                            preferences: widget.preferences,
                            mediaDisplayPreference: () =>
                                _mediaDisplayPreference,
                            onSetPrimarySubtitleInheritance:
                                _setPrimarySubtitleInheritance,
                            onSetSecondarySubtitleInheritance:
                                _setSecondarySubtitleInheritance,
                            onSetSubtitleScale: _setMediaSubtitleScale,
                            onSetSecondarySubtitleScale:
                                _setMediaSecondarySubtitleScale,
                            onSetSecondarySubtitlePosition:
                                _setMediaSecondarySubtitlePosition,
                            onSetSecondarySubtitleBold:
                                _setMediaSecondarySubtitleBold,
                            onSetSecondarySubtitleColor:
                                _setMediaSecondarySubtitleColor,
                            onSetSubtitleBottomPadding:
                                _setMediaSubtitleBottomPadding,
                            onSetSubtitleBold: _setMediaSubtitleBold,
                            onResetSubtitleStyle: _resetPlaybackSubtitleStyle,
                            supportsSubtitleDelay:
                                !_usesMdk && (_usesMpv || _isAndroid),
                            supportsSecondarySubtitleDelay:
                                !_usesMpv && _isAndroid,
                            gainDb: () => _gainDb,
                            onSetGain: _usesMpv || _runtime == PlaybackRuntime.androidMedia3
                                ? _applyGain : null,
                            supportsAudioDelay: _usesMpv,
                            audioDelayMilliseconds: () =>
                                _audioDelayMilliseconds,
                            subtitleDelayMilliseconds: () =>
                                _subtitleDelayMilliseconds,
                            secondarySubtitleDelayMilliseconds: () =>
                                _secondarySubtitleDelayMilliseconds,
                            onSetAudioDelay: _setAudioDelay,
                            onSetSubtitleDelay: _setSubtitleDelay,
                            onSetSecondarySubtitleDelay:
                                _setSecondarySubtitleDelay,
                            hasDanmaku: _hasDanmaku,
                            danmakuTracks: _danmakuTracks,
                            danmakuVisible: _sessionDanmakuEnabled,
                            currentDanmakuTracks: () => _danmakuTracks,
                            currentDanmakuVisible: () => _sessionDanmakuEnabled,
                            currentDanmakuStatus: _danmakuStatusLabel,
                            danmakuStatus: _danmakuStatusLabel(context),
                            onToggleDanmaku: _toggleSessionDanmaku,
                            onToggleDanmakuTrack: _toggleDanmakuTrack,
                            onSetDanmakuTrackOffset: _setDanmakuTrackOffset,
                            onRemoveDanmakuTrack: _removeDanmakuTrack,
                            onShowShortcuts: _showShortcuts,
                            onShowSleepTimer: _showSleepTimer,
                            onWatchTogether: kIsWeb || (_target.isLive && _room?.connected != true) ? null : _showRoom,
                            hasQueue: _queue.isNotEmpty,
                            onPlayPause: _togglePlayback,
                            onSeekStart: _onSliderSeekStart,
                            onSeekChanged: _updateSeekPreview,
                            onSeekEnd: _onSliderSeekEnd,
                            onRewind: () => _seekBy(
                              -widget
                                      .preferences
                                      .playerUiPreferences
                                      .rewindSeconds *
                                  1000,
                            ),
                            onForward: () => _seekBy(
                              widget
                                      .preferences
                                      .playerUiPreferences
                                      .forwardSeconds *
                                  1000,
                            ),
                            hasPrevious: _hasPrevious,
                            hasNext: _hasNext,
                            onPrevious: _playPrevious,
                            onNext: _playNext,
                            onPip: () => unawaited(_enterPip()),
                            supportsPip:
                                (_isAndroid &&
                                    !_usesMpv &&
                                    !_source.offlineOnly) ||
                                _isWindows,
                            supportsDetachedWindow: _isWindows,
                            detachedWindow:
                                _windowsPlayerWindowMode ==
                                WindowsPlayerWindowMode.detached,
                            desktopPictureInPicture:
                                _windowsPlayerWindowMode ==
                                WindowsPlayerWindowMode.pictureInPicture,
                            playerWindowAlwaysOnTop:
                                _windowsPlayerWindowAlwaysOnTop,
                            onToggleDetachedWindow: _toggleWindowsPlayerWindow,
                            onTogglePlayerWindowAlwaysOnTop: () =>
                                unawaited(_toggleWindowsAlwaysOnTop()),
                            supportsWindowFullscreen: _isWindows,
                            windowFullscreen: _windowsFullscreen,
                            windowedChrome: _isWindows && !_windowsFullscreen,
                            speed: _speed,
                            resizeMode: _resizeMode,
                            videoZoom: _videoZoom,
                            orientationLocked: _orientationLocked,
                            supportsOrientationLock: _isAndroid,
                            onOrientationAction: _handleOrientationAction,
                            controlsLocked: _controlsLocked,
                            audioTracks: _audioTracksForPicker,
                            subtitleTracks: _subtitleTracksForPicker,
                            trackRevision: _trackPanelRevision,
                            currentAudioTracks: () => _audioTracksForPicker,
                            currentSubtitleTracks: () =>
                                _subtitleTracksForPicker,
                            supportsSecondarySubtitle:
                                _supportsSecondarySubtitle,
                            supportsSecondarySubtitleScale:
                                _supportsSecondarySubtitleScale,
                            chapters:
                                widget
                                        .preferences
                                        .playerUiPreferences
                                        .chapterDisplayMode ==
                                    PlayerChapterDisplayMode.full
                                ? _target.chapters
                                : const [],
                            timelineChapters: _timelineChapters,
                            hasTimeline:
                                _timelineEntries.isNotEmpty ||
                                _timelineChapters.isNotEmpty,
                            onShowTimeline: _showTimelineSearch,
                            onSelectTimelinePosition: (position) => unawaited(
                              _commitSeek(position.inMilliseconds.toDouble()),
                            ),
                            onLoadHoverThumbnail:
                                (_canLoadServerSeekThumbnail(_target) ||
                                        _allowRemotePreview(_target) ||
                                        _canLoadLocalSeekThumbnail(_target)) &&
                                        widget
                                            .preferences
                                            .playerUiPreferences
                                            .showSeekThumbnail
                                    ? (position, isHoverCurrent) {
                                        final run = _playbackRuns.snapshot();
                                        return _loadSeekThumbnailForTarget(
                                          _target,
                                          position,
                                          isCurrent: () =>
                                              mounted &&
                                              !_isLeaving &&
                                              isHoverCurrent() &&
                                              _playbackRuns.isCurrent(run),
                                        );
                                      }
                                    : null,
                            onShowChapters: _showChapterPicker,
                            onSeasonMarkers: _seasonMarkerKey == null ? null : _seasonMarkers,
                            hasSeasonMarkers: _hasSeasonMarkers && _manualMarkerItemId == _target.itemId,
                            onMarkIntroStart: _markManualIntroStart,
                            onMarkIntro: _markManualIntro,
                            onCancelIntroDraft: _cancelManualIntroDraft,
                            onMarkOutro: _markManualOutro,
                            manualIntroStart:
                                _manualMarkerItemId == _target.itemId
                                ? _manualIntroStart
                                : null,
                            manualIntroEnd:
                                _manualMarkerItemId == _target.itemId
                                ? _manualIntroEnd
                                : null,
                            manualIntroDraftStart: _manualIntroDraftStart,
                            manualOutroStart:
                                _manualMarkerItemId == _target.itemId
                                ? _manualOutroStart
                                : null,
                            onClearIntro: () => _clearManualMarker(intro: true),
                            onClearOutro: () =>
                                _clearManualMarker(intro: false),
                            onSetSpeed: _setSpeed,
                            onSetResizeMode: _setResizeMode,
                            onPreviewVideoZoom: _previewVideoZoom,
                            onSetVideoZoom: _setVideoZoom,
                            onToggleWindowFullscreen: _toggleWindowsFullscreen,
                            onToggleControlsLock: _toggleControlsLock,
                            completionBehavior: _completionBehavior,
                            onSetCompletionBehavior: (value) =>
                                _updatePlayerState(
                                  () => _completionBehavior = value,
                                ),
                            onSelectAudio: (track) =>
                                _selectTrack('audio', track),
                            onSelectSubtitle: (track) =>
                                _selectTrack('subtitle', track),
                            onSelectSecondarySubtitle: (track) =>
                                _selectTrack('secondarySubtitle', track),
                            onFocusChange: _onPlayerControlFocusChange,
                            onPanelVisibilityChanged:
                                _onPlayerControlPanelChanged,
                            windowsSideDrawerOpen: _windowsSideDrawerOpen,
                            onToggleWindowsSideDrawer: _isWindows
                                ? () => _toggleWindowsSideDrawer()
                                : null,
                            onOpenWindowsQueueDrawer: _isWindows
                                ? () => _toggleWindowsSideDrawer(tab: 2)
                                : null,
                          ),
                        ),
                      ),
                      if (_isWindows && _windowsSideDrawerOpen)
                        PositionedDirectional(
                          top: 56,
                          bottom: 112,
                          end: 16,
                          child: _WindowsPlayerSideDrawer(
                            activeTab: _windowsSideDrawerTab,
                            onSelectTab: (tab) => _updatePlayerState(
                              () => _windowsSideDrawerTab = tab,
                            ),
                            onClose: _closeWindowsSideDrawer,
                            supportsEngineSwitch: _supportsInSessionEngineSwitch,
                            decoderChoices: _decoderChoices,
                            currentEngine: _engine,
                            onSelectEngine: (choice) => unawaited(
                              _switchPlaybackEngine(choice),
                            ),
                            speed: _speed,
                            onSetSpeed: _setSpeed,
                            resizeMode: _resizeMode,
                            onSetResizeMode: (mode) => unawaited(
                              _setResizeMode(mode),
                            ),
                            supportsDynamicBlackBarCrop: _usesMpv,
                            dynamicBlackBarCropEnabled:
                                _dynamicBlackBarCropEnabled,
                            onToggleDynamicBlackBarCrop: () => unawaited(
                              _toggleDynamicBlackBarCrop(),
                            ),
                            supportsAnime4k: _usesMpv && _mpvAnime4kPlan != null,
                            anime4kPlan: _mpvAnime4kPlan,
                            onApplyAnime4kMode: (mode) => unawaited(
                              _applyRuntimeAnime4kPlan(
                                Anime4kPolicy.resolve(mode),
                              ),
                            ),
                            audioTracks: _audioTracksForPicker,
                            onSelectAudio: (track) =>
                                _selectTrack('audio', track),
                            subtitleTracks: _subtitleTracksForPicker,
                            onSelectSubtitle: (track) =>
                                _selectTrack('subtitle', track),
                            supportsSecondarySubtitle:
                                _supportsSecondarySubtitle,
                            onSelectSecondarySubtitle: (track) =>
                                _selectTrack('secondarySubtitle', track),
                            subtitleScale: _subtitleScale,
                            onSetSubtitleScale: _setMediaSubtitleScale,
                            supportsSubtitleDelay:
                                !_usesMdk && (_usesMpv || _isAndroid),
                            subtitleDelayMs: _subtitleDelayMilliseconds,
                            onSetSubtitleDelay: _setSubtitleDelay,
                            hasDanmakuControls:
                                _hasDanmaku ||
                                widget.danmuApiEndpoints.any((e) => e.enabled) ||
                                _canLoadEmbyDanmaku,
                            danmakuVisible: _sessionDanmakuEnabled,
                            danmakuStatus: _danmakuStatusLabel(context),
                            danmakuTracks: _danmakuTracks,
                            hasDanmuApiEndpoints: widget.danmuApiEndpoints.any(
                              (e) => e.enabled,
                            ),
                            canRematchDanmaku: widget.danmuApiEndpoints.any(
                              (e) =>
                                  e.enabled &&
                                  e.protocol != DanmuApiProtocol.fongmi,
                            ),
                            canLoadEmbyDanmaku: _canLoadEmbyDanmaku,
                            onToggleDanmaku: _toggleSessionDanmaku,
                            onManualSearchDanmaku: _showManualDanmakuSearch,
                            onRematchDanmaku: () =>
                                _loadDanmakuFromApi(forceRematch: true),
                            onLoadEmbyDanmaku: _loadEmbyDanmaku,
                            onImportDanmaku: _importDanmaku,
                            onToggleDanmakuTrack: _toggleDanmakuTrack,
                            onSetDanmakuTrackOffset: _setDanmakuTrackOffset,
                            onRemoveDanmakuTrack: _removeDanmakuTrack,
                            onEditDanmakuFilterRules: () =>
                                showDanmakuFilterRulesEditor(
                                  context,
                                  widget.preferences,
                                ),
                            onOpenDanmakuApiSettings: _openDanmakuApiSettings,
                            queue: _queue,
                            queueIndex: _queueIndex,
                            onSelectQueueIndex: (index) {
                              if (index >= 0 &&
                                  index < _queue.length &&
                                  _queue[index].id != _currentItem?.id) {
                                unawaited(_switchTo(index, queue: _queue));
                              }
                            },
                          ),
                        ),
                      if (_isWindows && _windowsOsdMessage != null)
                        Positioned(
                          top: 56,
                          left: 24,
                          right: 24,
                          child: Center(
                            child: _WindowsPlayerOsdPill(
                              message: _windowsOsdMessage!,
                              severity: _windowsOsdSeverity,
                              action: _windowsOsdAction,
                              onDismiss: _dismissWindowsPlayerOsd,
                            ),
                          ),
                        ),
                      if (_skipUndo case final undo? when
                          undo.run == playbackRun && !_isInPictureInPicture && !_controlsLocked)
                        Positioned(
                          right: 24,
                          bottom: (_showControls ? 128 : 24) + bottomInset,
                          child: _PlayerGlassPillButton(
                            icon: Icons.undo_rounded,
                            label: '${undo.label}  ${undo.seconds}s',
                            onPressed: _undoSkip,
                          ),
                        ),
                      if (_playbackRetry != null ||
                          (_previousPlaybackSource != null &&
                              _terminalPlaybackRun == _playbackRuns.run))
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: _PlayerRetryCard(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    22,
                                    18,
                                    22,
                                    18,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.error_outline_rounded,
                                        size: 24,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _playbackRetry?.message ??
                                            context.l10n.text('新播放源无法播放'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.92,
                                          ),
                                          fontSize: 14,
                                          height: 1.45,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        spacing: 10,
                                        runSpacing: 8,
                                        children: [
                                          if (_playbackRetry case final retry?)
                                            _PlayerGlassPillButton(
                                              label: retry.action.label,
                                              primary: true,
                                              onPressed: retry.action.onPressed,
                                            ),
                                          if (_canSelectPlaybackRoute)
                                            _PlayerGlassPillButton(
                                              label: context.l10n.text('切换线路'),
                                              primary: false,
                                              onPressed: _showPlaybackRoutes,
                                            ),
                                          if (_isServerPlayback && _currentItem != null &&
                                              (_target.mediaSources.length > 1 ||
                                                  widget.sessionController?.servers.any((server) =>
                                                      server.id != _activeServer.id && server.token.isNotEmpty) == true))
                                            _PlayerGlassPillButton(
                                              label: context.l10n.text('切换版本'),
                                              primary: false,
                                              onPressed: _showOtherPlaybackSources,
                                            ),
                                          if (_runtime == PlaybackRuntime.androidMedia3 &&
                                              _playbackRetry?.decoderFailure == true &&
                                              _currentDecoder != DecoderPreference.preferSoftware)
                                            _PlayerGlassPillButton(
                                              label: context.l10n.text('尝试软件解码'),
                                              primary: false,
                                              onPressed: () => _changeDecoder(DecoderPreference.preferSoftware),
                                            ),
                                          if (_supportsInSessionEngineSwitch)
                                            _PlayerGlassPillButton(
                                              label: context.l10n.text('切换内核'),
                                              primary: false,
                                              onPressed: () => _togglePlaybackEngine(),
                                            ),
                                          if (_previousPlaybackSource != null &&
                                              _terminalPlaybackRun ==
                                                  _playbackRuns.run)
                                            _PlayerGlassPillButton(
                                              label: context.l10n.text(
                                                '返回原播放源',
                                              ),
                                              onPressed:
                                                  _restorePreviousPlaybackSource,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (_isCupertinoAndroidPlayer(context)) {
      final darkBase = ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: coveColorScheme(
          seedColor: Theme.of(context).colorScheme.primary,
          brightness: Brightness.dark,
        ),
      );
      return Theme(
        data: darkBase,
        child: CupertinoTheme(
          data: CupertinoTheme.of(context).copyWith(
            brightness: Brightness.dark,
            primaryColor: darkBase.colorScheme.primary,
            primaryContrastingColor: darkBase.colorScheme.onPrimary,
          ),
          child: AppleMaterialTheme(
            child: CoveDesignSystemScope(
              style: CoveInterfaceStyle.cupertino,
              child: playerBody,
            ),
          ),
        ),
      );
    }
    if (!_isWindows) return playerBody;
    final dark = ThemeData.dark(useMaterial3: true);
    final accent = resolveCoveAccent(
      widget.preferences.accentColor,
      Brightness.dark,
    );
    return Theme(
      data: dark.copyWith(
        colorScheme: dark.colorScheme.copyWith(
          primary: accent.primary,
          onPrimary: accent.onPrimary,
        ),
      ),
      child: CoveWindowsFluentTheme(child: playerBody),
    );
  }

  Widget _buildAiTranslationOverlay(BuildContext context) {
    final session = _aiTranslationSession;
    if (session == null || session.playbackRun != _playbackRuns.run) {
      return const SizedBox.shrink();
    }
    final subtitlePosition =
        _position - Duration(milliseconds: _subtitleDelayMilliseconds);
    final text = session.translated.values
        .where(
          (cue) => cue.start <= subtitlePosition && subtitlePosition < cue.end,
        )
        .map((cue) => cue.text)
        .join('\n');
    if (text.isEmpty) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final textScale = math.sqrt(
      (size.width * size.height / (1920 * 1080)).clamp(0.0, 1.0),
    );
    final preferences = _preferences;
    final opacity = preferences.subtitleOpacity;
    return Positioned.fill(
      top: size.height * preferences.subtitleTopPadding,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(0, 1 - 2 * _subtitleBottomPadding),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(preferences.subtitleBackgroundColor)
                    .withValues(alpha: preferences.subtitleBackgroundOpacity),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.linear(textScale),
                  style: TextStyle(
                    color: Color(preferences.subtitleColor)
                        .withValues(alpha: opacity),
                    fontFamily: _flutterSubtitleFontLoaded
                        ? SubtitleFontRuntime.family
                        : SubtitlePlaybackPolicy.fallbackFontFamily,
                    fontSize: 55 * _subtitleScale,
                    fontWeight: _subtitleBold ? FontWeight.bold : null,
                    height: 1.25,
                    shadows: [
                      if (preferences.subtitleOutlineSize > 0 ||
                          preferences.subtitleShadowOffset > 0)
                        Shadow(
                          color: Colors.black.withValues(alpha: opacity),
                          offset: Offset(0, preferences.subtitleShadowOffset),
                          blurRadius: preferences.subtitleOutlineSize / 2,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekBurstFeedback extends StatefulWidget {
  const _SeekBurstFeedback({required this.seconds});
  final int seconds;

  @override
  State<_SeekBurstFeedback> createState() => _SeekBurstFeedbackState();
}

class _SeekBurstFeedbackState extends State<_SeekBurstFeedback>
    with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final forward = widget.seconds > 0;
    const style = TextStyle(
      color: Colors.white,
      fontSize: 22,
      fontWeight: FontWeight.w800,
      fontFeatures: [FontFeature.tabularFigures()],
      shadows: CovePlayerIcon.shadows,
    );
    final arrow = AnimatedBuilder(
      animation: _drift,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          (forward ? 6 : -6) * Curves.easeInOut.transform(_drift.value),
          0,
        ),
        child: child,
      ),
      child: Text(forward ? '»' : '«', style: style.copyWith(fontSize: 30)),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width * .08,
      ),
      child: Align(
        alignment: Alignment(forward ? 1 : -1, -.22),
        child: Row(
          textDirection: TextDirection.ltr,
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (!forward) arrow,
            Text(
              '${forward ? '+' : ''}${widget.seconds}s',
              style: style,
              textDirection: TextDirection.ltr,
            ),
            if (forward) arrow,
          ],
        ),
      ),
    );
  }
}
