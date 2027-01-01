part of 'player_page.dart';

String _actualDecode(
  PlaybackInspectorSnapshot snapshot,
  CoveLocalizations text,
) {
  if (snapshot.videoHardware == null) return text.text('未知');
  if (snapshot.videoHardware!) return 'HW';
  if (snapshot.decoderRequest == 'preferHardware' ||
      snapshot.decoderRequest == 'hardwareCopy') {
    return snapshot.videoHardwareAvailable == false
        ? text.text('SW · 未发现对应硬解器')
        : text.text('SW · 硬解未生效');
  }
  return 'SW';
}

class _PlaybackStallWindow {
  final _clock = Stopwatch()..start();
  final _samples =
      <({int time, int? dropped, int? decoder, bool starving, bool slow})>[];
  int? _run;
  String? _reason;

  String? sample(
    int run,
    Duration position,
    Duration buffered,
    bool playing,
    bool buffering,
    int? drops,
    int? decoderDrops,
    int? input,
    int? bitrate,
  ) {
    final now = _clock.elapsedMilliseconds;
    if (run != _run ||
        (!playing && !buffering) ||
        (_samples.isNotEmpty && now - _samples.last.time > 5000)) {
      _run = run;
      _samples.clear();
      _reason = null;
    }
    if (!playing && !buffering) return null;
    if (_samples.isNotEmpty && now - _samples.last.time < 950) return _reason;
    _samples.removeWhere((entry) => now - entry.time > 10000);
    _samples.add((
      time: now,
      dropped: drops,
      decoder: decoderDrops,
      slow: buffering && input != null && bitrate != null && input < bitrate,
      starving: buffering && (buffered - position).inMilliseconds < 500,
    ));
    int renderIntervals = 0;
    int decodeIntervals = 0;
    for (var i = 1; i < _samples.length; i++) {
      final prev = _samples[i - 1];
      final current = _samples[i];
      if (prev.dropped != null && (current.dropped ?? 0) - prev.dropped! >= 3) {
        renderIntervals++;
      }
      if (prev.decoder != null && (current.decoder ?? 0) - prev.decoder! >= 3) {
        decodeIntervals++;
      }
    }
    _reason =
        _samples.where((entry) => entry.starving && entry.slow).length >= 3
        ? '拉流速度低于视频码率'
        : _samples.where((entry) => entry.starving).length >= 3
        ? '缓冲耗尽，请检查网络或线路'
        : decodeIntervals >= 3
        ? '解码持续掉帧，可切换解码模式'
        : renderIntervals >= 3
        ? '视频输出持续掉帧，可切换内核或版本'
        : null;
    return _reason;
  }
}

extension _PlayerDecoder on _PlayerPageState {
  MpvDolbyVisionMode get _dvMode {
    if (_detectedP5Run == _playbackRuns.run) return MpvDolbyVisionMode.software;
    if (!_requestDvCorrection || _pendingDecoder == null) {
      return widget.preferences.mpvDolbyVisionMode;
    }
    return _pendingDecoder == DecoderPreference.hardwareCopy
        ? MpvDolbyVisionMode.hardware
        : MpvDolbyVisionMode.software;
  }

  DecoderPreference get _currentDecoder =>
      _pendingDecoder ??
      (_requestDvCorrection
          ? _dvMode.decoder
          : _usesMpv
          ? _preferences.mpvDecoderPreference
          : _preferences.exoVideoDecoderPreference);

  Future<void> _persistDecoder(DecoderPreference value, bool mpv) async {
    try {
      if (mpv && _requestDvCorrection) {
        await widget.preferences.setMpvDolbyVisionMode(
          value == DecoderPreference.hardwareCopy
              ? MpvDolbyVisionMode.hardware
              : MpvDolbyVisionMode.software,
        );
      } else if (mpv) {
        await widget.preferences.setMpvDecoderPreference(value);
      } else {
        await widget.preferences.setExoVideoDecoderPreference(value);
      }
    } on Object {
      if (mounted) showCoveFeedback(context, context.l10n.text('解码偏好保存失败'));
    }
  }

  Future<void> _changeDecoder(DecoderPreference value) async {
    if (_changingDecoder ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _isLeaving ||
        value == _currentDecoder) {
      return;
    }
    _changingDecoder = true;
    try {
      await _switchPlaybackEngine(_engine, decoder: value);
    } finally {
      _changingDecoder = false;
    }
  }

  Widget? get _decoderChoices {
    if (_isCurrentQueueItemAudio || kIsWeb) return null;
    final supportsDecoder =
        _usesMpv || _runtime == PlaybackRuntime.androidMedia3;
    final text = context.l10n;
    final labels = {
      if (!_requestDvCorrection) DecoderPreference.automatic: text.text('自动'),
      if (!_requestDvCorrection)
        DecoderPreference.preferHardware: text.text(
          _usesMpv ? '优先硬解' : '仅硬件解码',
        ),
      if (_usesMpv) DecoderPreference.hardwareCopy: text.text('硬解拷回'),
      DecoderPreference.preferSoftware: text.text('优先软解'),
    };
    final active =
        _requestDvCorrection &&
            _currentDecoder != DecoderPreference.hardwareCopy
        ? DecoderPreference.preferSoftware
        : _currentDecoder;
    final showReset =
        _isServerPlayback &&
        !_target.isLive &&
        _target.mediaSources.length > 1 &&
        widget.preferences.rememberVideoSource;
    if (_isWindows) {
      if (!showReset && !supportsDecoder) return null;
      return Column(
        spacing: 4,
        children: [
          if (supportsDecoder)
            _DrawerOptions(
              children: [
                for (final key in labels.keys)
                  _DrawerChoicePill(
                    label: text.text(switch (key) {
                      DecoderPreference.automatic => '自动',
                      DecoderPreference.preferHardware => '硬解',
                      DecoderPreference.hardwareCopy => '拷回',
                      DecoderPreference.preferSoftware => '软解',
                    }),
                    selected: active == key,
                    onTap: () => unawaited(_changeDecoder(key)),
                  ),
              ],
            ),
          if (showReset)
            _DrawerChoicePill(
              label: text.text('恢复自动选版'),
              selected: false,
              onTap: _resetVersionChoice,
            ),
        ],
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (showReset)
          _PlayerOverlayPanelAction(
            icon: Icons.restore,
            label: text.text('恢复自动选版'),
            selected: false,
            onTap: _resetVersionChoice,
          ),
        if (supportsDecoder)
          for (final entry in labels.entries)
            _PlayerOverlayPanelAction(
              icon: Icons.memory,
              label: entry.value,
              selected: active == entry.key,
              onTap: () => unawaited(_changeDecoder(entry.key)),
            ),
      ],
    );
  }
}
