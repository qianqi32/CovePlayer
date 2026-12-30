part of 'player_page.dart';

extension _PlayerPageControlVisibility on _PlayerPageState {
  void _scheduleControlHide() {
    _hideControlsTimer?.cancel();
    if (_playing &&
        _showControls &&
        !_controlsHaveFocus &&
        _openControlPanels == 0) {
      _hideControlsTimer = Timer(
        Duration(seconds: _preferences.controlOverlayDurationSeconds),
        () {
          if (mounted) _refreshView(() => _showControls = false);
        },
      );
    }
  }

  void _revealControls() {
    if (_controlsLocked) return;
    _refreshView(() => _showControls = true);
    _scheduleControlHide();
  }

  void _onPlayerControlFocusChange(bool focused) {
    if (!_isWindows || !mounted || _controlsHaveFocus == focused) {
      return;
    }
    _refreshView(() => _controlsHaveFocus = focused);
    if (focused) {
      _hideControlsTimer?.cancel();
    } else {
      _scheduleControlHide();
    }
  }

  void _onPlayerControlPanelChanged(bool open) {
    if (!mounted) return;
    if (open) {
      _cancelTransientPlayerInteractions();
      _refreshView(() {
        _openControlPanels += 1;
        if (!_showControls && !_controlsLocked) _showControls = true;
      });
      _hideControlsTimer?.cancel();
      return;
    }
    if (_openControlPanels > 0) {
      _refreshView(() => _openControlPanels -= 1);
    }
    if (_openControlPanels == 0) _scheduleControlHide();
  }

  void _toggleWindowsSideDrawer({int? tab}) {
    if (!_isWindows || !mounted) return;
    final switchingTab =
        _windowsSideDrawerOpen && tab != null && tab != _windowsSideDrawerTab;
    final nextOpen = switchingTab ? true : !_windowsSideDrawerOpen;
    final nextTab = tab ?? _windowsSideDrawerTab;
    _updatePlayerState(() {
      _windowsSideDrawerOpen = nextOpen;
      _windowsSideDrawerTab = nextTab;
    });
    if (nextOpen && !_windowsSideDrawerHoldingPanel) {
      _windowsSideDrawerHoldingPanel = true;
      _onPlayerControlPanelChanged(true);
    } else if (!nextOpen && _windowsSideDrawerHoldingPanel) {
      _windowsSideDrawerHoldingPanel = false;
      _onPlayerControlPanelChanged(false);
    }
  }

  void _closeWindowsSideDrawer() {
    if (!_windowsSideDrawerOpen) return;
    _toggleWindowsSideDrawer();
  }

  void _showWindowsPlayerOsd(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
    CoveFeedbackAction? action,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!_isWindows || !mounted || _isLeaving) return;
    _windowsOsdTimer?.cancel();
    _updatePlayerState(() {
      _windowsOsdMessage = message;
      _windowsOsdSeverity = severity;
      _windowsOsdAction = action;
    });
    _windowsOsdTimer = Timer(duration, () {
      _windowsOsdTimer = null;
      _dismissWindowsPlayerOsd();
    });
  }

  void _dismissWindowsPlayerOsd() {
    _windowsOsdTimer?.cancel();
    _windowsOsdTimer = null;
    if (!mounted || _windowsOsdMessage == null) return;
    _updatePlayerState(() {
      _windowsOsdMessage = null;
      _windowsOsdAction = null;
    });
  }

  void _onPlayerSidePanelChanged(bool open) {
    if (!mounted) return;
    _refreshView(() {
      if (open) {
        _openSidePanels++;
      } else if (_openSidePanels > 0) {
        _openSidePanels--;
      }
    });
  }

  Future<T> _withPlayerControlPanel<T>(Future<T> Function() showPanel) async {
    _onPlayerControlPanelChanged(true);
    if (_isAndroid) {
      _onPlayerSidePanelChanged(true);
    }
    try {
      return await showPanel();
    } finally {
      if (_isAndroid && mounted) {
        _onPlayerSidePanelChanged(false);
      }
      _onPlayerControlPanelChanged(false);
    }
  }

  void _onDesktopHover(PointerHoverEvent _) {
    if (!_isWindows || _controlsLocked) return;
    _revealControls();
  }

  void _onDesktopPointerSignal(PointerSignalEvent event) {
    if (_windowsSideDrawerOpen || _openControlPanels > 0 || _openSidePanels > 0) {
      return;
    }
    if (!_isWindows || _controlsLocked || !_canSeek) return;
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    final ui = widget.preferences.playerUiPreferences;
    unawaited(
      _seekBy((delta > 0 ? -ui.rewindSeconds : ui.forwardSeconds) * 1000),
    );
  }

  List<CoveWindowsMenuItem> _desktopContextMenu(BuildContext context) {
    final ui = widget.preferences.playerUiPreferences;
    return [
      CoveWindowsMenuItem(
        label: context.l10n.text(_playing ? '暂停' : '播放'),
        icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        onPressed: _togglePlayback,
      ),
      CoveWindowsMenuItem(
        label: context.l10n.format('后退 {seconds} 秒', {
          'seconds': ui.rewindSeconds,
        }),
        icon: Icons.replay_rounded,
        onPressed: _canSeek
            ? () => unawaited(_seekBy(-ui.rewindSeconds * 1000))
            : null,
      ),
      CoveWindowsMenuItem(
        label: context.l10n.format('前进 {seconds} 秒', {
          'seconds': ui.forwardSeconds,
        }),
        icon: Icons.forward_rounded,
        onPressed: _canSeek
            ? () => unawaited(_seekBy(ui.forwardSeconds * 1000))
            : null,
      ),
      if (_queue.isNotEmpty)
        CoveWindowsMenuItem(
          label: context.l10n.text('选集与播放队列'),
          icon: Icons.playlist_play_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(_showQueue()),
        ),
      if (_supportsInSessionEngineSwitch)
        CoveWindowsMenuItem(
          label:
              '${context.l10n.text('播放内核')}: ${_playerEngineDisplayName(_engineLabel)}',
          icon: Icons.swap_horiz_rounded,
          separatorBefore: _queue.isEmpty,
          onPressed: () => unawaited(_togglePlaybackEngine(context)),
        ),
      if (_usesMpv)
        CoveWindowsMenuItem(
          label: context.l10n.text('动态去黑边'),
          icon: Icons.crop_rounded,
          selected: _dynamicBlackBarCropEnabled,
          separatorBefore: _queue.isEmpty && !_supportsInSessionEngineSwitch,
          onPressed: () => unawaited(_toggleDynamicBlackBarCrop()),
        ),
      if (!_target.isLive || _room?.connected == true)
        CoveWindowsMenuItem(
          label: '一起看',
          icon: Icons.groups_outlined,
          onPressed: () => unawaited(_showRoom()),
        ),
      CoveWindowsMenuItem(
        label: context.l10n.text('播放信息'),
        icon: Icons.memory_outlined,
        selected: _showPlaybackStatistics,
        separatorBefore: true,
        onPressed: _togglePlaybackStatistics,
      ),
      if (_isWindows) ...[
        CoveWindowsMenuItem(
          label: context.l10n.text(
            _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached
                ? '返回主窗口'
                : '独立播放窗口',
          ),
          icon: Icons.open_in_new_rounded,
          selected:
              _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached,
          onPressed: _toggleWindowsPlayerWindow,
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text(
            _windowsPlayerWindowMode == WindowsPlayerWindowMode.pictureInPicture
                ? '退出画中画'
                : '画中画',
          ),
          icon: Icons.picture_in_picture_alt_outlined,
          selected:
              _windowsPlayerWindowMode ==
              WindowsPlayerWindowMode.pictureInPicture,
          onPressed: () => unawaited(_enterPip()),
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text('全屏时遮黑副屏'),
          icon: Icons.contrast_rounded,
          selected: _dimSecondaryDisplays,
          onPressed: () => unawaited(_toggleDimSecondaryDisplays()),
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text(_windowsFullscreen ? '退出全屏' : '全屏'),
          icon: _windowsFullscreen
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          onPressed: _toggleWindowsFullscreen,
        ),
      ],
      if (_isWindows && _usesNativeVideo)
        CoveWindowsMenuItem(
          label: context.l10n.text('导出当前帧'),
          icon: Icons.photo_camera_outlined,
          onPressed: () => unawaited(_exportCurrentFrame()),
        ),
      CoveWindowsMenuItem(
        label: context.l10n.text('退出播放器'),
        icon: Icons.close_rounded,
        separatorBefore: true,
        onPressed: _leavePlayer,
      ),
    ];
  }

  void _toggleControlsLock() {
    final locking = !_controlsLocked;
    if (locking) _cancelTransientPlayerInteractions();
    _refreshView(() {
      _controlsLocked = locking;
      _showControls = !_controlsLocked;
      if (locking) {
        _controlsHaveFocus = false;
        _openControlPanels = 0;
      }
    });
    if (_controlsLocked) {
      _hideControlsTimer?.cancel();
    } else {
      _scheduleControlHide();
    }
  }

  void _showUnlockButton() {
    if (_controlsLocked) _refreshView(() => _showControls = true);
  }

  PlaybackSessionReporter? _createNativeReporter(PlaybackTarget target) {
    if (_privatePlayback) return null;
    final server = _activeServer;
    final pinToServerUrl = _playbackRouteUrl != null;
    return PlaybackSessionReporter(
      onStart: (snapshot) => _ignoreReportError(
        _repository.reportStart(
          server,
          target,
          snapshot.position,
          audioStreamIndex: snapshot.audioStreamIndex,
          subtitleStreamIndex: snapshot.subtitleStreamIndex,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
      onProgress: (snapshot) => _ignoreReportError(
        _repository.reportProgress(
          server,
          target,
          snapshot.position,
          isPaused: snapshot.isPaused,
          audioStreamIndex: snapshot.audioStreamIndex,
          subtitleStreamIndex: snapshot.subtitleStreamIndex,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
      onStop: (snapshot) => _ignoreReportError(
        _repository.reportStopped(
          server,
          target,
          snapshot.position,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
    );
  }

  MediaResource? get _localResource {
    final session = widget.localSession;
    if (session == null ||
        _queueIndex < 0 ||
        _queueIndex >= session.queue.items.length) {
      return null;
    }
    return session.queue.items[_queueIndex];
  }
}
