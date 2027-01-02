part of 'player_page.dart';

extension _PlayerPageSubtitleAdjustments on _PlayerPageState {
  Future<void> _toggleMirror() async {
    final next = !_mirror;
    try {
      if (_usesMpv && !kIsWeb) {
        await _mpvController.setMirror(next);
      } else if (!_usesNativeVideo && _isAndroid) {
        await Media3Video.control.invokeMethod<void>('setVideoMirror', {
          'enabled': next,
        });
      }
      if (mounted) _updatePlayerState(() => _mirror = next);
    } on Object {
      if (mounted) showCoveFeedback(context, '画面镜像切换失败');
    }
  }

  Future<bool> _setResizeMode(String mode) async {
    final generation = ++_resizeModeChangeGeneration;
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final itemId = _target.itemId;
    try {
      if (!_usesNativeVideo) {
        await _control('setResizeMode', {'mode': mode});
      }
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          generation != _resizeModeChangeGeneration) {
        return false;
      }
      _updatePlayerState(() {
        _resizeMode = mode;
        _videoZoom = 1;
      });
      if (_isWindows && mounted) {
        final modeLabel = switch (mode) {
          'fill' => context.l10n.text('填充'),
          'original' => context.l10n.text('原始比例'),
          'stretch' => context.l10n.text('拉伸'),
          _ => context.l10n.text('适应'),
        };
        _showWindowsPlayerOsd(
          '${context.l10n.text('画面比例')}: $modeLabel',
          duration: const Duration(milliseconds: 1400),
        );
      }
    } on Object {
      if (mounted && !_isLeaving && generation == _resizeModeChangeGeneration) {
        showCoveFeedback(
          context,
          context.l10n.text('画面比例设置失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    }
    final current = widget.preferences.mediaDisplayPreference(serverId, itemId);
    try {
      await widget.preferences.setMediaDisplayPreference(
        serverId,
        itemId,
        current.copyWith(resizeMode: mode, clearVideoZoom: true),
      );
    } on Object {
      if (mounted && !_isLeaving && playbackRun == _playbackRuns.run) {
        showCoveFeedback(
          context,
          context.l10n.text('画面比例已应用到本次播放，但保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
    if (!mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        generation != _resizeModeChangeGeneration) {
      return false;
    }
    _revealControls();
    return true;
  }

  void _previewVideoZoom(double value) {
    _updatePlayerState(() => _videoZoom = value.clamp(.5, 3.0).toDouble());
  }

  void _setVideoZoom(double value) {
    final zoom = value.clamp(.5, 3.0).toDouble();
    _previewVideoZoom(zoom);
    final current = _mediaDisplayPreference;
    unawaited(
      widget.preferences
          .setMediaDisplayPreference(
            _activeServer.id,
            _target.itemId,
            current.copyWith(videoZoom: zoom, clearVideoZoom: zoom == 1),
          )
          .catchError((Object error) {
            if (mounted && !_isLeaving) {
              showCoveFeedback(
                context,
                context.l10n.text('缩放已应用到本次播放，但保存失败'),
                severity: CoveFeedbackSeverity.error,
              );
            }
          }),
    );
  }

  Future<void> _loadAudioRoute() async {
    try {
      final route = await _PlayerPageState._actions.invokeMethod<String>(
        'audioRoute',
      );
      if (mounted && route != null && _routeDelay.route == null) {
        _activateAudioRoute(route);
      }
    } on PlatformException {
      if (mounted) showCoveFeedback(context, '无法读取音频设备');
    } on MissingPluginException {
      // 当前宿主未提供 Android 路由事件。
      return;
    }
  }

  void _activateAudioRoute(String route) {
    if (_routeDelay.route == route) return;
    _updatePlayerState(() => _routeDelay.route = route);
    if (_usesMpv || _media3PrimaryMediaOpened) {
      _setAudioDelay(_audioDelayMilliseconds, remember: false);
    }
  }

  void _setAudioDelay(int milliseconds, {bool remember = true}) {
    if (_usesMdk) return;
    final generation = ++_audioDelayChangeGeneration;
    final playbackRun = _playbackRuns.run;
    final itemId = _target.itemId;
    final route = _routeDelay.route;
    final value = route == null && _usesMpv
        ? milliseconds.clamp(-10000, 10000)
        : milliseconds.clamp(-2000, 2000);
    bool currentRun() =>
        mounted &&
        !_isLeaving &&
        playbackRun == _playbackRuns.run &&
        generation == _audioDelayChangeGeneration &&
        route == _routeDelay.route;
    _audioDelayChange = _audioDelayChange.then((_) async {
      if (!currentRun()) return;
      try {
        if (_usesMpv) {
          await _mpvController.setAudioDelay(value);
        } else if (await Media3Video.control.invokeMethod<bool>(
              'setAudioDelay',
              {'sessionId': _media3SessionId, 'milliseconds': value},
            ) !=
            true) {
          throw StateError('播放会话已切换');
        }
        if (!remember || !currentRun()) return;
        final preferences = widget.preferences;
        if (route != null) {
          await preferences.setPlayerUiPreferences(
            _routeDelay.updated(preferences.playerUiPreferences, value),
          );
          if (mounted && currentRun() && route.startsWith('bluetooth:')) {
            showCoveFeedback(context, '已保存至当前蓝牙设备');
          }
          return;
        }
        final current = preferences.mediaDisplayPreference(
          _activeServer.id,
          itemId,
        );
        await preferences.setMediaDisplayPreference(
          _activeServer.id,
          itemId,
          current.copyWith(audioDelayMilliseconds: value),
        );
      } on Object {
        if (mounted &&
            !_isLeaving &&
            generation == _audioDelayChangeGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('音频延迟设置失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    });
  }

  void _setSubtitleDelay(int milliseconds) {
    if (milliseconds < -10000 || milliseconds > 10000) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(subtitleDelayMilliseconds: milliseconds),
      ),
    );
  }

  void _setSecondarySubtitleDelay(int milliseconds) {
    if (milliseconds < -10000 || milliseconds > 10000 || _usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleBold: _secondarySubtitleBold,
          secondarySubtitleColor: _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: milliseconds,
        ),
      ),
    );
    _syncEmbeddedSecondarySubtitle(force: true);
  }

  void _setPrimarySubtitleInheritance(bool inherit) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: inherit ? null : _subtitleScale,
          subtitleBottomPadding: inherit ? null : _subtitleBottomPadding,
          subtitleBold: inherit ? null : _subtitleBold,
          subtitleDelayMilliseconds: inherit
              ? null
              : _subtitleDelayMilliseconds,
          clearSubtitleScale: inherit,
          clearSubtitleBottomPadding: inherit,
          clearSubtitleBold: inherit,
          clearSubtitleDelay: inherit,
        ),
      ),
    );
  }

  void _setSecondarySubtitleInheritance(bool inherit) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: inherit ? null : _secondarySubtitleScale,
          secondarySubtitlePosition: inherit
              ? null
              : _secondarySubtitlePosition,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : inherit
              ? null
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : inherit
              ? null
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : inherit
              ? null
              : _secondarySubtitleDelayMilliseconds,
          clearSecondarySubtitleScale: inherit,
          clearSecondarySubtitlePosition: inherit,
          clearSecondarySubtitleBold: inherit && !_usesMpv,
          clearSecondarySubtitleColor: inherit && !_usesMpv,
          clearSecondarySubtitleDelay: inherit && !_usesMpv,
        ),
      ),
    );
  }

  void _setMediaSubtitleScale(double scale) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: scale,
          subtitleBottomPadding: _subtitleBottomPadding,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleScale(double scale) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: scale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : _secondarySubtitleDelayMilliseconds,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitlePosition(int position) {
    if (position < 0 || position > 150) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: position,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : _secondarySubtitleDelayMilliseconds,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleBold(bool bold) {
    if (_usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleDelayMilliseconds:
              _secondarySubtitleDelayMilliseconds,
          secondarySubtitleBold: bold,
          secondarySubtitleColor: _secondarySubtitleColor,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleColor(int color) {
    if (_usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleDelayMilliseconds:
              _secondarySubtitleDelayMilliseconds,
          secondarySubtitleBold: _secondarySubtitleBold,
          secondarySubtitleColor: color,
        ),
      ),
    );
  }

  void _setMediaSubtitleBottomPadding(double padding) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: _subtitleScale,
          subtitleBottomPadding: padding,
        ),
      ),
    );
  }

  void _setMediaSubtitleBold(bool bold) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(subtitleBold: bold),
      ),
    );
  }

  Future<void> _resetPlaybackSubtitleStyle() async {
    final current = _mediaDisplayPreference;
    await widget.preferences.setMediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
      current.copyWith(
        clearSubtitleScale: true,
        clearSecondarySubtitleScale: true,
        clearSecondarySubtitlePosition: true,
        clearSecondarySubtitleBold: true,
        clearSecondarySubtitleColor: true,
        clearSecondarySubtitleDelay: true,
        clearSubtitleBottomPadding: true,
        clearSubtitleBold: true,
        clearSubtitleDelay: true,
      ),
    );
  }
}
