part of 'player_page.dart';

class _GestureLevels {
  double? brightness, volume;
  Timer? _timer;
  VoidCallback? _trailing;

  void submit(VoidCallback write) {
    if (_timer != null) {
      _trailing = write;
      return;
    }
    write();
    _timer = Timer(const Duration(milliseconds: 18), () {
      final next = _trailing;
      cancel();
      if (next != null) submit(next);
    });
  }

  void finish() {
    final last = _trailing;
    cancel();
    last?.call();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _trailing = null;
  }
}

extension _PlayerLevels on _PlayerPageState {
  Future<void> _onVerticalGestureStart(
    DragStartDetails details,
    double width,
  ) async {
    if (!_canUseTouchGestures) return;
    _endLongPressSpeed();
    _hideControlsTimer?.cancel();
    final zone = PlayerGestureMath.verticalZone(
      details.localPosition.dx,
      width,
    );
    final ui = widget.preferences.playerUiPreferences;
    _verticalGestureDelta = 0;
    if (zone == 0) {
      _episodeSwipe = ui.swipeEpisodes && _queue.length > 1 && !_target.isLive;
      return;
    }
    if (!ui.verticalSwipeBrightnessVolumeEnabled) return;
    final brightness = zone < 0;
    if (brightness
        ? !_preferences.brightnessGestureEnabled
        : !_preferences.volumeGestureEnabled ||
              (_isWindows && !_playerCapabilities.supportsVolume)) {
      return;
    }
    _systemLevelTimer?.cancel();
    final generation = ++_verticalGestureGeneration;
    _verticalGesture = brightness
        ? _VerticalGesture.brightness
        : _VerticalGesture.volume;
    final cached = brightness ? _levels.brightness : _levels.volume;
    _verticalGestureStart = cached;
    if (_isWindows) {
      _verticalGestureStart = brightness ? cached ?? 1.0 : _volume / 100;
      return;
    }
    try {
      final actual = await Media3Video.control.invokeMethod<double>(
        brightness ? 'brightness' : 'volume',
      );
      if (actual == null || actual == cached) return;
      // 以系统读数校正起点，保留等待读数期间手指已滑过的距离。
      final steps = cached == null ? 1 : 3;
      for (var step = 1; step <= steps; step++) {
        if (step > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 18));
        }
        if (!mounted ||
            !_canUseTouchGestures ||
            generation != _verticalGestureGeneration ||
            _singlePointerGesture != _SinglePointerGesture.vertical) {
          return;
        }
        _verticalGestureStart = cached == null
            ? actual
            : cached + (actual - cached) * step / steps;
        _onVerticalGestureUpdate(0, MediaQuery.sizeOf(context).height);
      }
    } on PlatformException {
      if (mounted && generation == _verticalGestureGeneration) {
        _levelError(brightness);
      }
    }
  }

  void _levelError(bool brightness) {
    showCoveFeedback(
      context,
      brightness ? '亮度调节失败' : '音量调节失败',
      severity: CoveFeedbackSeverity.warning,
    );
  }

  void _onVerticalGestureUpdate(double deltaY, double height) {
    if (!_canUseTouchGestures) return;
    if (_episodeSwipe) {
      _verticalGestureDelta += deltaY;
      return;
    }
    final gesture = _verticalGesture;
    final start = _verticalGestureStart;
    if (gesture == null || height <= 0) return;
    _verticalGestureDelta += PlayerGestureMath.scaled(
      deltaY,
      widget.preferences.playerUiPreferences.brightnessVolumeSensitivity,
    );
    if (start == null) return;
    final level = (start - _verticalGestureDelta / (height * .72))
        .clamp(0.0, 1.0)
        .toDouble();
    final brightness = gesture == _VerticalGesture.brightness;
    _updatePlayerState(() {
      _systemLevel = level;
      if (brightness) {
        _levels.brightness = level;
        if (_isAndroid) _pendingMediaBrightness = level;
      } else {
        _levels.volume = level;
        if (_isWindows) _volume = level * 100;
      }
    });
    if (_isWindows && brightness) return;
    _levels.submit(() => unawaited(_writeLevel(brightness, level)));
  }

  Future<void> _writeLevel(bool brightness, double level) async {
    if (_isWindows) return _dispatchPlayerVolume(level * 100);
    try {
      await Media3Video.control.invokeMethod<double>(
        brightness ? 'setBrightness' : 'setVolume',
        {'value': level},
      );
    } on PlatformException {
      if (mounted && !_isLeaving) _levelError(brightness);
    }
  }

  void _onVerticalGestureEnd() {
    _levels.finish();
    _episodeSwipe = false;
    _verticalGestureGeneration++;
    _persistPendingBrightness();
    _verticalGesture = null;
    _verticalGestureStart = null;
    _verticalGestureDelta = 0;
    _systemLevelTimer?.cancel();
    _systemLevelTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _updatePlayerState(() => _systemLevel = null);
    });
    _scheduleControlHide();
  }
}
