part of 'player_page.dart';

String _formatBitrate(int? bitrate) {
  if (bitrate == null || bitrate <= 0) return '—';
  if (bitrate >= 1000000) {
    return '${(bitrate / 1000000).toStringAsFixed(1)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

class _WindowsPlayerMediaInfoButton extends StatefulWidget {
  const _WindowsPlayerMediaInfoButton({
    required this.currentSnapshot,
    required this.currentSpeed,
    required this.clock,
    required this.statisticsVisible,
    required this.onToggleStatisticsOverlay,
    required this.onOpenChanged,
  });

  final PlaybackInspectorSnapshot Function() currentSnapshot;
  final double Function() currentSpeed;
  final String Function(Duration) clock;
  final bool Function() statisticsVisible;
  final VoidCallback onToggleStatisticsOverlay;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerMediaInfoButton> createState() =>
      _WindowsPlayerMediaInfoButtonState();
}

class _WindowsPlayerMediaInfoButtonState
    extends State<_WindowsPlayerMediaInfoButton> {
  final _controller = fluent.FlyoutController();
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _controller.dispose();
    super.dispose();
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (flyoutContext) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: _WindowsMediaInfoFlyoutBody(
              currentSnapshot: widget.currentSnapshot,
              currentSpeed: widget.currentSpeed,
              clock: widget.clock,
              statisticsVisible: widget.statisticsVisible,
              onToggleStatisticsOverlay: () {
                _controller.close();
                widget.onToggleStatisticsOverlay();
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-media-info-button'),
            tooltip: context.l10n.text('媒体信息'),
            icon: Icons.info_outline_rounded,
            selected: _controller.isOpen || widget.statisticsVisible(),
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsMediaInfoFlyoutBody extends StatefulWidget {
  const _WindowsMediaInfoFlyoutBody({
    this.mediaPath,
    required this.currentSnapshot,
    required this.currentSpeed,
    required this.clock,
    required this.statisticsVisible,
    required this.onToggleStatisticsOverlay,
  });

  final PlaybackInspectorSnapshot Function() currentSnapshot;
  final double Function() currentSpeed;
  final String Function(Duration) clock;
  final bool Function() statisticsVisible;
  final VoidCallback onToggleStatisticsOverlay;
  final String? mediaPath;
  @override
  State<_WindowsMediaInfoFlyoutBody> createState() =>
      _WindowsMediaInfoFlyoutBodyState();
}

class _WindowsMediaInfoFlyoutBodyState
    extends State<_WindowsMediaInfoFlyoutBody> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final text = context.l10n;
    final snap = widget.currentSnapshot();
    final path = widget.mediaPath;
    final filename = path?.split(RegExp(r'[\\/]')).last ?? '';
    final extension = filename.lastIndexOf('.');
    final valueStyle = fluentTheme.typography.caption?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final pathRow = path == null || path.isEmpty
        ? null
        : (text.text('文件路径'), path);
    final rows = <(String, String)>[
      (
        text.text('播放内核'),
        '${_playerEngineDisplayName(snap.engine)} · ${snap.playMethod}',
      ),
      if (snap.videoResolution != null || snap.videoCodec != null)
        (
          text.text('视频'),
          [
            if (snap.videoResolution != null) snap.videoResolution!,
            if (snap.videoCodec != null) snap.videoCodec!.toUpperCase(),
            if (snap.videoFrameRate != null)
              '${snap.videoFrameRate!.toStringAsFixed(snap.videoFrameRate! == snap.videoFrameRate!.roundToDouble() ? 0 : 2)} fps',
            if (snap.videoHdrFormat != null && snap.videoHdrFormat!.isNotEmpty)
              snap.videoHdrFormat!,
          ].join(' · '),
        ),
      if (snap.videoDecoder != null || snap.videoBitrate != null)
        (
          text.text('解码与码率'),
          [
            if (snap.videoDecoder != null) snap.videoDecoder!,
            if (snap.videoBitrate != null) _formatBitrate(snap.videoBitrate),
          ].join(' · '),
        ),
      if (snap.audioCodec != null || snap.audioOutput != null)
        (
          text.text('音频'),
          [
            if (snap.audioCodec != null) snap.audioCodec!.toUpperCase(),
            if (snap.audioOutput != null) snap.audioOutput!,
          ].join(' · '),
        ),
      (
        text.text('进度与缓冲'),
        '${widget.clock(snap.position)} / ${widget.clock(snap.duration)} · 缓冲 ${widget.clock(snap.bufferAhead)}',
      ),
      (text.text('实际解码'), _actualDecode(snap, text)),
      if (snap.inputBitrate != null)
        (
          text.text('估算拉流速率'),
          '${(snap.inputBitrate! / 1000000).toStringAsFixed(2)} Mbps',
        ),
      if (snap.stallReason != null)
        (text.text('卡顿诊断'), text.text(snap.stallReason!)),
      if (snap.droppedFrames != null)
        (text.text('丢帧'), '${snap.droppedFrames}'),
      if (extension > 0 && extension < filename.length - 1)
        (text.text('封装'), filename.substring(extension + 1).toUpperCase()),
      ?pathRow,
    ];
    return fluent.FlyoutContent(
      color: const Color(0x44121316),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      constraints: const BoxConstraints(maxWidth: 364),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                text.text('实时媒体信息'),
                style: fluentTheme.typography.bodyStrong,
              ),
              const Spacer(),
              Text(
                '${widget.currentSpeed().toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×',
                style: fluentTheme.typography.caption?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      row.$1,
                      style: fluentTheme.typography.caption?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: row == pathRow
                        ? SelectableText(row.$2, style: valueStyle)
                        : Text(row.$2, style: valueStyle),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          CoveDesktopPill(
            onPressed: widget.onToggleStatisticsOverlay,
            child: Text(
              text.text(widget.statisticsVisible() ? '隐藏常驻播放信息' : '固定显示播放信息'),
            ),
          ),
        ],
      ),
    );
  }
}
