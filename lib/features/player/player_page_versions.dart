part of 'player_page.dart';

extension _PlaybackVersionSelection on _PlayerPageState {
  Future<Duration?> _versionPosition(int? ticks) async {
    if (ticks == null ||
        ticks <= 0 ||
        _duration <= Duration.zero ||
        _position <= Duration.zero ||
        compatibleRuntime(_duration.inMicroseconds * 10, ticks)) {
      return _position;
    }
    final text = context.l10n;
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: text.text('版本时长不同'),
      message: text.text('两个版本时长相差较大，切换后从头播放？'),
      confirmLabel: text.text('从头播放'),
    );
    return confirmed ? Duration.zero : null;
  }

  int? _versionTrack(List<PlaybackMediaStream>? tracks, MediaStream? original) {
    if (tracks == null || original == null) return null;
    final fingerprint = _trackFingerprint(original);
    int? index;
    var best = 0;
    for (final track in tracks) {
      final score = fingerprint.matchScore(track.selectionFingerprint);
      if (score > best) {
        index = track.index;
        best = score;
      }
    }
    return index;
  }

  void _rememberSuccessfulVersion() {
    final item = _currentItem;
    final source = _target.mediaSourceFingerprint;
    if (!_isServerPlayback ||
        _target.isLive ||
        item == null ||
        item.isAudio ||
        source == null ||
        source.isEmpty ||
        !widget.preferences.rememberVideoSource) {
      return;
    }
    final saved = widget.preferences.playbackSelection(
      _activeServer.id,
      _activeServer.userId,
      item.id,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
    );
    if (!_mediaSourceLocked && saved.sourceDefault == true) return;
    unawaited(
      _rememberPlaybackSelection(
        item,
        PlaybackSelectionPreference(source: source),
      ).catchError((Object error) {
        if (mounted) showCoveFeedback(context, context.l10n.text('版本偏好保存失败'));
      }),
    );
  }

  Future<void> _resetVersionChoice() async {
    final item = _currentItem;
    if (item == null ||
        _switchingItem ||
        _refreshingStream ||
        _switchingEngine) {
      return;
    }
    final run = _playbackRuns.run;
    try {
      await _rememberPlaybackSelection(
        item,
        const PlaybackSelectionPreference(sourceDefault: true),
      );
      if (!mounted || run != _playbackRuns.run) return;
      _preferredSourceFingerprint = null;
      _mediaSourceLocked = false;
      showCoveFeedback(context, context.l10n.text('下次播放将自动选择版本'));
    } on Object {
      if (mounted) showCoveFeedback(context, context.l10n.text('版本偏好保存失败'));
    }
  }
}
