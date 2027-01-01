part of 'player_page.dart';

extension _PlayerPageSwipes on _PlayerPageState {
  Widget _zoomReset(BuildContext context) {
    final visible =
        _canUseTouchGestures &&
        !_pinchZoomActive &&
        PlayerGestureMath.showZoomReset(
          _videoZoom,
          controls: _showControls,
          recent: _zoomHint,
        );
    return Positioned(
      left: MediaQuery.paddingOf(context).left + 20,
      bottom: MediaQuery.paddingOf(context).bottom + (_showControls ? 132 : 28),
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: visible ? 1 : 0,
          child: GestureDetector(
            onTap: () {
              _zoomHintTimer?.cancel();
              _zoomHint = false;
              _setVideoZoom(1);
              _hapticFeedback();
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: _GesturePill(
                  icon: Icons.zoom_out_map_rounded,
                  text:
                      '${_videoZoom.toStringAsFixed(2).replaceFirst(RegExp(r"0$"), "")}× · 还原',
                  semanticLabel: '还原 100%',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _videoPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch || !_canUseTouchGestures) return;
    _twoFinger.down(event);
    if (_isInSystemGestureEdge(event.localPosition)) _twoFinger.cancelTap();
    if (_playerTouchPointers.isNotEmpty &&
        (_firstVideoTap != null || _seekBurstSeconds != 0)) {
      _updatePlayerState(_clearVideoTaps);
    }
  }

  void _videoPointerUp(PointerUpEvent event) {
    if (_twoFinger.up(event) &&
        _canUseTouchGestures &&
        _hasDanmaku &&
        widget.preferences.playerUiPreferences.twoFingerDanmaku) {
      _toggleSessionDanmaku();
      _hapticFeedback();
    }
  }

  void _onPinchZoomStart(ScaleStartDetails details) {
    if (!_canUseTouchGestures) return;
    _endLongPressSpeed();
    _hideControlsTimer?.cancel();
    _pinchZoomStart = _videoZoom;
    _pinchZoomActive = false;
  }

  void _onPinchZoomUpdate(ScaleUpdateDetails details) {
    if (!_canUseTouchGestures) return;
    if (details.pointerCount < 2) return;
    final start = _pinchZoomStart;
    if (start == null) return;
    final zoom = (start * details.scale).clamp(.5, 3.0).toDouble();
    if ((zoom - _videoZoom).abs() < .005) return;
    _twoFinger.cancelTap();
    _updatePlayerState(() {
      _videoZoom = zoom;
      _pinchZoomActive = true;
    });
  }

  void _onPinchZoomEnd(ScaleEndDetails details) {
    if (!_canUseTouchGestures) return;
    final changed = _pinchZoomActive;
    _pinchZoomStart = null;
    _pinchZoomActive = false;
    if (changed) {
      _zoomHintTimer?.cancel();
      _updatePlayerState(() => _zoomHint = true);
      _zoomHintTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) _updatePlayerState(() => _zoomHint = false);
      });
      final current = widget.preferences.mediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
      );
      _saveMediaDisplayPreference(
        widget.preferences.setMediaDisplayPreference(
          _activeServer.id,
          _target.itemId,
          current.copyWith(videoZoom: _videoZoom),
        ),
      );
      _hapticFeedback();
    }
    _scheduleControlHide();
  }

  void _onUnifiedScaleStart(ScaleStartDetails details) {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_canUseTouchGestures || (!_isTouchGestureInput && !isWindowsMouse)) {
      return;
    }
    _singlePointerGesture = null;
    _singlePointerMovement = Offset.zero;
    if (details.kind != PointerDeviceKind.touch) {
      _singlePointerStart = details.localFocalPoint;
    }
    if (_firstVideoTap != null || _seekBurstSeconds != 0) {
      _updatePlayerState(_clearVideoTaps);
    }
    if (isWindowsMouse) return;
    if (details.kind != PointerDeviceKind.touch) {
      _gestureStartedInSystemEdge = _isInSystemGestureEdge(
        details.localFocalPoint,
      );
    }
    if (_gestureStartedInSystemEdge) return;
    _onPinchZoomStart(details);
  }

  void _onUnifiedScaleUpdate(ScaleUpdateDetails details) {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_canUseTouchGestures || (!_isTouchGestureInput && !isWindowsMouse)) {
      return;
    }
    if (_gestureStartedInSystemEdge) return;
    if (isWindowsMouse) {
      if (details.pointerCount > 1 || _longPressSpeedActive) return;
      var gesture = _singlePointerGesture;
      var delta = details.focalPointDelta;
      if (gesture == null) {
        _singlePointerMovement += delta;
        final movement = _singlePointerMovement;
        if (movement.dx.abs() < 12 ||
            PlayerGestureMath.axis(movement) != Axis.horizontal ||
            !_preferences.horizontalSeekGestureEnabled ||
            !widget
                .preferences
                .playerUiPreferences
                .horizontalSwipeSeekEnabled) {
          return;
        }
        gesture = _SinglePointerGesture.seek;
        _onGestureSeekStart();
        _singlePointerGesture = gesture;
        delta = movement;
      }
      _updateSeekCancellation(details.localFocalPoint);
      _onGestureSeekUpdate(delta.dx, MediaQuery.sizeOf(context).width);
      return;
    }
    if (details.pointerCount >= 2) {
      final gesture = _singlePointerGesture;
      if (gesture == _SinglePointerGesture.seek) {
        _clearSeekPreview();
      } else if (gesture == _SinglePointerGesture.vertical) {
        _onVerticalGestureEnd();
      }
      _singlePointerGesture = null;
      _onPinchZoomUpdate(details);
      return;
    }
    if (_gestureHadMultiplePointers) return;

    var gesture = _singlePointerGesture;
    var delta = details.focalPointDelta;
    if (gesture == null) {
      _singlePointerMovement = details.localFocalPoint - _singlePointerStart;
      final movement = _singlePointerMovement;
      final axis = PlayerGestureMath.axis(movement);
      if (axis == null) return;
      final horizontal = axis == Axis.horizontal;
      final preferences = _preferences;
      if (horizontal &&
          widget.preferences.playerUiPreferences.horizontalSwipeSeekEnabled &&
          preferences.horizontalSeekGestureEnabled) {
        gesture = _SinglePointerGesture.seek;
        _onGestureSeekStart();
      } else if (!horizontal &&
          (preferences.brightnessGestureEnabled ||
              preferences.volumeGestureEnabled ||
              widget.preferences.playerUiPreferences.swipeEpisodes)) {
        gesture = _SinglePointerGesture.vertical;
        unawaited(
          _onVerticalGestureStart(
            DragStartDetails(localPosition: _singlePointerStart),
            MediaQuery.sizeOf(context).width,
          ),
        );
      } else {
        return;
      }
      _singlePointerGesture = gesture;
      delta = movement;
    }

    switch (gesture) {
      case _SinglePointerGesture.seek:
        _updateSeekCancellation(details.localFocalPoint);
        _onGestureSeekUpdate(delta.dx, MediaQuery.sizeOf(context).width);
      case _SinglePointerGesture.vertical:
        _onVerticalGestureUpdate(delta.dy, MediaQuery.sizeOf(context).height);
    }
  }

  Future<void> _onUnifiedScaleEnd(ScaleEndDetails details) async {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_isTouchGestureInput && !isWindowsMouse) return;
    if (isWindowsMouse) {
      final gesture = _singlePointerGesture;
      _singlePointerGesture = null;
      _singlePointerMovement = Offset.zero;
      if (gesture == _SinglePointerGesture.seek) {
        if (_gestureCancelled) {
          _clearSeekPreview();
        } else {
          await _onGestureSeekEnd();
        }
      }
      return;
    }
    final excluded = _gestureStartedInSystemEdge;
    if (details.pointerCount == 0) _gestureStartedInSystemEdge = false;
    if (excluded) return;
    final gesture = _singlePointerGesture;
    _singlePointerGesture = null;
    _singlePointerMovement = Offset.zero;
    switch (gesture) {
      case _SinglePointerGesture.seek:
        if (_gestureCancelled ||
            _gestureHadMultiplePointers ||
            details.pointerCount > 0) {
          _clearSeekPreview();
        } else {
          _onPinchZoomEnd(details);
          await _onGestureSeekEnd();
          return;
        }
      case _SinglePointerGesture.vertical:
        final changeEpisode =
            _episodeSwipe &&
            !_gestureCancelled &&
            !_gestureHadMultiplePointers &&
            details.pointerCount == 0 &&
            _canUseTouchGestures &&
            !_switchingItem;
        final distance = _verticalGestureDelta;
        _onVerticalGestureEnd();
        if (changeEpisode && distance <= -72 && _hasNext) {
          unawaited(_playNext());
        } else if (changeEpisode && distance >= 72 && _hasPrevious) {
          unawaited(_playPrevious());
        }
      case null:
        break;
    }
    _onPinchZoomEnd(details);
  }

  bool _isInSystemGestureEdge(Offset position) {
    final media = MediaQuery.of(context);
    final insets = media.systemGestureInsets;
    final size = media.size;
    final left = insets.left.clamp(24.0, 48.0);
    final right = insets.right.clamp(24.0, 48.0);
    final top = insets.top.clamp(16.0, 32.0);
    final bottom = insets.bottom.clamp(24.0, 48.0);
    return position.dx <= left ||
        position.dx >= size.width - right ||
        position.dy <= top ||
        position.dy >= size.height - bottom;
  }
}
