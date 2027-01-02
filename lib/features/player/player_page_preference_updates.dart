part of 'player_page.dart';

extension _PlayerPagePreferenceUpdates on _PlayerPageState {
  void _onPreferencesChanged() {
    _syncPipActions(force: true);
    _applyNetworkLimit();
    if (!mounted) return;
    if (_wholeSubtitleStillCurrent?.call() == false) {
      _cancelWholeSubtitleTranslation();
    }
    final preferences = _preferences;
    final seconds = preferences.controlOverlayDurationSeconds;
    if (_lastControlOverlayDurationSeconds != seconds) {
      _lastControlOverlayDurationSeconds = seconds;
      _scheduleControlHide();
    }
    final showSeekThumbnail =
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    if (_lastShowSeekThumbnail != showSeekThumbnail) {
      _lastShowSeekThumbnail = showSeekThumbnail;
      _cancelSeekThumbnail();
      _seekThumbnail = null;
      _seekThumbnailPositionMs = null;
    }
    final preloadAvailable = _nextPreloadAvailable;
    if (_lastNextPreloadAvailable != preloadAvailable) {
      _lastNextPreloadAvailable = preloadAvailable;
      _cancelNextPreload();
      if (preloadAvailable && _media3PrimaryMediaOpened && !_usesNativeVideo) {
        unawaited(_preloadNextEpisode());
      }
    }
    final sound = widget.preferences.musicSoundPreferences;
    if (_isAndroid &&
        !_usesNativeVideo &&
        _isCurrentQueueItemAudio &&
        _lastMusicSoundPreferences != sound) {
      unawaited(_applyMusicSoundPreferences());
    }
    _lastMusicSoundPreferences = sound;
    if (_isAndroid &&
        !_lastMusicCacheEnabled &&
        widget.preferences.musicCacheEnabled) {
      _musicCacheRequestedRun = -1;
    }
    _lastMusicCacheEnabled = widget.preferences.musicCacheEnabled;
    final aiSession = _aiTranslationSession;
    if (aiSession != null && !aiSession.matches(widget.preferences)) {
      _stopAiTranslation(restoreTrack: aiSession.active);
    }
    if (_lastFlutterSubtitleFontPath != preferences.subtitleFontPath) {
      _lastFlutterSubtitleFontPath = preferences.subtitleFontPath;
      if (_nonMpvSecondaryTrack != null || aiSession?.active == true) {
        unawaited(_loadFlutterSubtitleFont());
      }
    }
    if (_isAndroid) {
      unawaited(
        _setAutoPictureInPicture(widget.preferences.autoPictureInPicture),
      );
    }
    final autoPlayNext = widget.explicitLocalQueue || preferences.autoPlayNext;
    if (_lastAutoPlayNext != autoPlayNext) {
      _lastAutoPlayNext = autoPlayNext;
      _completionBehavior = _lastAutoPlayNext
          ? _CompletionBehavior.next
          : _CompletionBehavior.stop;
    }
    if (!_longPressSpeedActive &&
        _lastPreferredDefaultSpeed != preferences.defaultSpeed) {
      _lastPreferredDefaultSpeed = preferences.defaultSpeed;
      _speed = preferences.defaultSpeed;
      _lastAppliedManualSpeed = _speed;
      unawaited(_dispatchSpeed(_speed));
    }
    if (_lastPreferredResizeMode != preferences.defaultResizeMode) {
      _lastPreferredResizeMode = preferences.defaultResizeMode;
      if (_mediaDisplayPreference.resizeMode == null) {
        _resizeMode = preferences.defaultResizeMode;
        unawaited(_control('setResizeMode', {'mode': _resizeMode}));
      }
    }
    if (_lastPreferredAudioLanguage != preferences.audioLanguage) {
      _lastPreferredAudioLanguage = preferences.audioLanguage;
      _appliedAudioLanguage = false;
      _applyLanguagePreferences();
    }
    if (_lastSubtitleChineseConversion !=
        preferences.subtitleChineseConversion) {
      _lastSubtitleChineseConversion = preferences.subtitleChineseConversion;
      _onAutomaticSubtitlePreferenceChanged();
    }
    if (_lastPreferredSubtitleLanguage != preferences.subtitleLanguage) {
      _lastPreferredSubtitleLanguage = preferences.subtitleLanguage;
      _appliedSubtitleLanguage = false;
      _applyLanguagePreferences();
    }
    if (_lastPreferredSecondarySubtitleLanguage !=
        preferences.secondarySubtitleLanguage) {
      _lastPreferredSecondarySubtitleLanguage =
          preferences.secondarySubtitleLanguage;
      _appliedSecondarySubtitleLanguage = false;
      _applyPreferredSecondarySubtitle(forcePreference: true);
    }
    unawaited(_control('setSeekMode', {'mode': preferences.seekMode.name}));
    if (_usesNativeVideo) {
      if (!_usesMdk || _mdkController?.textureId.value != null) {
        unawaited(
          _nativeController.setSubtitleStyle(
            scale: _subtitleScale,
            secondaryScale: _secondarySubtitleScale,
            secondaryPosition: _secondarySubtitlePosition,
            primaryAssOverride: preferences.primaryAssOverride,
            secondaryAssOverride: preferences.secondaryAssOverride,
            bottomPadding: _subtitleBottomPadding,
            bold: _subtitleBold,
            topPadding: preferences.subtitleTopPadding,
            backgroundColor: preferences.subtitleBackgroundColor,
            backgroundOpacity: preferences.subtitleBackgroundOpacity,
            delayMilliseconds: _subtitleDelayMilliseconds,
            color: preferences.subtitleColor,
            opacity: preferences.subtitleOpacity,
            outlineSize: preferences.subtitleOutlineSize,
            shadowOffset: preferences.subtitleShadowOffset,
            fontPath: preferences.subtitleFontPath,
            fontFamily: preferences.subtitleFontFamily,
          ),
        );
      }
    } else {
      unawaited(
        _control('setSubtitleStyle', {
          'scale': _subtitleScale,
          'bottomPadding': _subtitleBottomPadding,
          'bold': _subtitleBold,
          'topPadding': preferences.subtitleTopPadding,
          'backgroundColor': preferences.subtitleBackgroundColor,
          'backgroundOpacity': preferences.subtitleBackgroundOpacity,
          'delayMilliseconds': _subtitleDelayMilliseconds,
          'color': preferences.subtitleColor,
          'opacity': preferences.subtitleOpacity,
          'outlineSize': preferences.subtitleOutlineSize,
          'shadowOffset': preferences.subtitleShadowOffset,
          'fontPath': preferences.subtitleFontPath,
        }),
      );
    }
    if (_isAndroid) {
      CoveDiscLaunchTransition.whenOrientationReady(context, () {
        unawaited(
          _orientationController.setAlwaysShowStatusBar(
            widget.preferences.playerUiPreferences.alwaysShowStatusBar,
          ),
        );
        unawaited(
          _orientationController.setDefaultOrientation(
            preferences.defaultOrientation,
            videoWidth: _target.videoWidth,
            videoHeight: _target.videoHeight,
          ),
        );
      });
    }
    _refreshView(() {});
  }

  Future<void> _applyMusicSoundPreferences() async {
    if (_engine != PlayerEnginePreference.exoPlayer ||
        !_isCurrentQueueItemAudio) {
      return;
    }
    final sound = widget.preferences.musicSoundPreferences;
    try {
      final applied = await Media3Video.control.invokeMethod<bool>(
        'setMusicSound',
        {
          'enabled': sound.equalizerEnabled,
          'bandGains': sound.bandGains,
          'bassBoost': sound.bassBoost,
          'spatialAudio': sound.spatialAudioEnabled,
          'channelMode': sound.channelMode.name,
          'balance': sound.balance,
          'preampDb': sound.preampDb,
          'skipSilence': sound.skipSilence,
        },
      );
      if (applied == false && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('当前设备不支持此音效'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('音效设置失败'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _maybeCacheMusic() {
    if (!_isAndroid ||
        _engine != PlayerEnginePreference.exoPlayer ||
        !widget.preferences.musicCacheEnabled ||
        !_isCurrentQueueItemAudio ||
        widget.localSession != null ||
        _source.offlineOnly ||
        _musicCacheRequestedRun == _playbackRuns.run) {
      return;
    }
    _musicCacheRequestedRun = _playbackRuns.run;
    unawaited(_cacheCurrentSong(_playbackRuns.run));
  }

  Future<void> _cacheCurrentSong(int playbackRun) async {
    try {
      await OfflineDownloads.configureMusicCache(
        enabled: widget.preferences.musicCacheEnabled,
        size: widget.preferences.musicCacheSize,
      );
      final item = _currentItem;
      if (item == null || !item.isAudio || item.canDownload == false) return;
      final server = _serverForTarget(_target);
      final target = await _repository.downloadTarget(
        server,
        item.id,
        itemCanDownload: item.canDownload,
      );
      if (!mounted || playbackRun != _playbackRuns.run) return;
      final size = target.contentLength;
      if (size == null || size <= 0) {
        throw const FormatException('Music file size unavailable.');
      }
      await OfflineDownloads.enqueueMusic(
        id: OfflineDownloads.musicCacheIdFor(server.id, item.id),
        source: target.source,
        headers: target.headers,
        title: item.title,
        expectedBytes: size,
      );
    } on Object {
      if (mounted && playbackRun == _playbackRuns.run) {
        showCoveFeedback(
          context,
          context.l10n.text('此歌曲无法保存到音乐缓存'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _onSleepTimerChanged() {
    if (mounted) _refreshView(() {});
  }

  void _onSleepTimerElapsed() {
    unawaited(_pauseForSleepTimer());
  }

  Future<void> _pauseForSleepTimer() async {
    if (_isLeaving) return;
    try {
      await _control('pause');
    } on Object {
      return;
    }
    if (!mounted) return;
    _refreshView(() {
      _playing = false;
      _inspectorSnapshot = _inspectorSnapshot.copyWith(isPlaying: false);
    });
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.paused);
    _revealControls();
    showCoveFeedback(context, context.l10n.text('睡眠定时结束，已暂停播放'));
  }

  Future<void> _loadDuration() async {
    final duration = await Media3Video.control.invokeMethod<int>('duration');
    if (mounted && duration != null) {
      final value = Duration(milliseconds: duration);
      if (value <= Duration.zero && _duration > Duration.zero) return;
      _refreshView(() {
        _duration = value;
        _inspectorSnapshot = _inspectorSnapshot.copyWith(duration: value);
      });
      _autoSkipSegmentAtPosition();
    }
  }

  Duration _metadataDuration(MediaItem? item) {
    final ticks = item?.runtimeTicks;
    if (ticks == null || ticks <= 0) return Duration.zero;
    return Duration(microseconds: ticks ~/ 10);
  }

  Duration _knownPlaybackDuration({PlaybackTarget? target}) {
    final negotiatedDuration = (target ?? _target).mediaDuration;
    if (negotiatedDuration != null && negotiatedDuration > Duration.zero) {
      return negotiatedDuration;
    }
    return _metadataDuration(_currentItem);
  }

  Duration _nativeDisplayDuration(Duration reportedDuration) {
    final knownDuration = _knownPlaybackDuration();
    if (knownDuration > Duration.zero) return knownDuration;
    return reportedDuration > Duration.zero ? reportedDuration : _duration;
  }
}
