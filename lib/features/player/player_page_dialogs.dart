part of 'player_page.dart';

extension _PlayerPageDialogs on _PlayerPageState {
  Future<void> _exportCurrentFrame() async {
    if (_usesNativeVideo && (_isWindows || _isAndroid)) {
      await _exportNativeFrame();
      return;
    }
    if (!_isAndroid) return;
    String? status;
    try {
      status = await Media3Video.control.invokeMethod<String>('exportFrame', {
        'positionMs': _position.inMilliseconds,
      });
    } on Object {
      status = 'failed';
    }
    if (!mounted) return;
    final message = switch (status) {
      'saved' => '已保存当前帧',
      'cancelled' => '已取消导出当前帧',
      'in_progress' => '当前帧导出进行中',
      'unsupported' => '当前播放器不支持导出帧',
      _ => '导出当前帧失败',
    };
    showCoveFeedback(context, context.l10n.text(message));
  }

  Future<void> _exportNativeFrame() async {
    Uint8List? bytes;
    try {
      bytes = await _nativeController.screenshot();
    } on Object {
      bytes = null;
    }
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showFrameExportMessage('导出当前帧失败');
      return;
    }
    if (_isAndroid) {
      try {
        final status = await _nativeBridge.exportImage(bytes);
        _showFrameExportMessage(switch (status) {
          'saved' => '已保存当前帧',
          'cancelled' => '已取消导出当前帧',
          'in_progress' => '当前帧导出进行中',
          _ => '导出当前帧失败',
        });
      } on Object {
        _showFrameExportMessage('导出当前帧失败');
      }
      return;
    }
    final fileName =
        'CovePlayer-frame-${DateTime.now().millisecondsSinceEpoch}.png';
    try {
      final location = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'PNG image', extensions: ['png']),
        ],
      );
      if (location == null) {
        _showFrameExportMessage('已取消导出当前帧');
        return;
      }
      final file = XFile.fromData(bytes, mimeType: 'image/png', name: fileName);
      await file.saveTo(location.path);
      _showFrameExportMessage('已保存当前帧');
    } on Object {
      _showFrameExportMessage('导出当前帧失败');
    }
  }

  void _showFrameExportMessage(String message) {
    if (!mounted) return;
    showCoveFeedback(context, context.l10n.text(message));
  }

  Future<void> _showShortcuts() async {
    try {
      await _withPlayerControlPanel(
        () => showCoveAdaptiveSheet<void>(
          _playerModalContext,
          interfaceStyle: _playerModalStyle(context),
          barrierLabel: context.l10n.text('关闭快捷键'),
          builder: (context) => _PlayerShortcutsSheet(
            supportsFrameStep: _playerCapabilities.supportsFrameStep,
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
  }

  Future<void> _showSleepTimer() async {
    try {
      await _withPlayerControlPanel(
        () => showCoveAdaptiveSheet<void>(
          _playerModalContext,
          interfaceStyle: _playerModalStyle(context),
          barrierLabel: context.l10n.text('关闭睡眠定时'),
          builder: (context) => _SleepTimerSheet(controller: _sleepTimer),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
  }

  Future<void> _showQueue() async {
    if (_queue.isEmpty) return;
    ({int index, List<MediaItem> queue})? selection;
    try {
      selection = await _withPlayerControlPanel(() {
        final side =
            (widget.preferences.episodePanelStyle ??
                (MediaQuery.sizeOf(context).shortestSide >= 600
                    ? EpisodePanelStyle.side
                    : EpisodePanelStyle.bottom)) ==
            EpisodePanelStyle.side;
        if (side) {
          return showGeneralDialog<int>(
            context: context,
            barrierDismissible: true,
            barrierLabel: '关闭选集',
            barrierColor: Colors.black38,
            pageBuilder: (ctx, _, _) => Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: MediaQuery.sizeOf(ctx).width.clamp(0, 380),
                height: double.infinity,
                child: Material(
                  color: Colors.black87,
                  child: SafeArea(
                    child: _PlayerQueuePanel(
                      items: _queue,
                      selectedIndex: _queueIndex,
                    ),
                  ),
                ),
              ),
            ),
            transitionBuilder: (_, anim, _, child) => SlideTransition(
              position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                  .animate(
                    CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
                  ),
              child: child,
            ),
          ).then((i) => i == null ? null : (index: i, queue: _queue));
        }
        if (_isAndroid ||
            widget.preferences.episodePanelStyle == EpisodePanelStyle.bottom) {
          return showGeneralDialog<({int index, List<MediaItem> queue})>(
            context: context,
            barrierDismissible: true,
            barrierLabel: context.l10n.text('关闭播放队列'),
            barrierColor: Colors.transparent,
            pageBuilder: (panelContext, _, _) => AnimatedBuilder(
              animation: _trackPanelRevision,
              builder: (panelContext, _) => Align(
                alignment: Alignment.bottomCenter,
                child: _PlayerEpisodeStrip(
                  server: _activeServer,
                  repository: _repository,
                  items: _queue,
                  selectedIndex: _queueIndex,
                  loadSeasons: _isServerPlayback,
                ),
              ),
            ),
          );
        }
        return _showPlayerPanel<int>(
          context,
          builder: (context) => AnimatedBuilder(
            animation: _trackPanelRevision,
            builder: (context, _) =>
                _PlayerQueuePanel(items: _queue, selectedIndex: _queueIndex),
          ),
        ).then((index) => index == null ? null : (index: index, queue: _queue));
      });
    } finally {
      _restoreRemoteFocus();
    }
    if (selection != null &&
        selection.queue[selection.index].id != _currentItem?.id) {
      await _switchTo(selection.index, queue: selection.queue);
    }
  }

  Future<void> _showTimelineSearch() async {
    final playbackRun = _playbackRuns.run;
    final entries = _timelineEntries;
    final chapters = _timelineChapters;
    if (entries.isEmpty && chapters.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前媒体没有可检索的时间轴内容'));
      return;
    }
    Duration? position;
    try {
      position = await _withPlayerControlPanel(
        () => _showPlayerPanel<Duration>(
          context,
          builder: (panelContext) => PlayerTimelinePanel(
            entries: entries,
            chapters: chapters,
            currentPosition: () => _position,
            clock: _clock,
            onSelectPosition: (position) =>
                _popPlayerPanel(panelContext, position),
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
    if (position == null ||
        !mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents) {
      return;
    }
    await _commitSeek(position.inMilliseconds.toDouble());
    _revealControls();
  }

  Future<void> _showChapterPicker() async {
    final playbackRun = _playbackRuns.run;
    final chapters = _target.chapters;
    if (chapters.isEmpty) return;
    MediaChapter? chapter;
    try {
      chapter = await _withPlayerControlPanel(
        () => _showPlayerPanel<MediaChapter>(
          context,
          builder: (sheetContext) => FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: _PlayerOverlayPanel(
              title: sheetContext.l10n.text('章节'),
              children: [
                SizedBox(
                  height: (MediaQuery.sizeOf(sheetContext).height * .5)
                      .clamp(180.0, 420.0)
                      .toDouble(),
                  child: ListView.builder(
                    primary: false,
                    itemCount: chapters.length,
                    itemBuilder: (context, index) {
                      final value = chapters[index];
                      return _PlayerTimelineListTile(
                        key: ValueKey(
                          'player-chapter-${value.position.inMilliseconds}',
                        ),
                        icon: Icons.bookmark_outline_rounded,
                        title: value.name,
                        detail: _clock(value.position),
                        active: false,
                        autofocus: index == 0,
                        onTap: () => _popPlayerPanel(context, value),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
    if (chapter == null ||
        !mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents) {
      return;
    }
    await _commitSeek(chapter.position.inMilliseconds.toDouble());
    _revealControls();
  }

  void _restoreRemoteFocus() {
    if (!mounted ||
        !_isWindows ||
        _remoteFocusNode.hasFocus ||
        _hasTextInputFocus()) {
      return;
    }
    _remoteFocusNode.requestFocus();
  }

  bool _hasTextInputFocus() {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    return focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() != null);
  }
}
