part of 'player_page.dart';

class _PlayerControlSurface extends StatelessWidget {
  const _PlayerControlSurface({
    required this.child,
    required this.platformViewBackdrop,
    this.radius = 18,
    this.surfaceColor,
  });

  final Widget child;
  final bool platformViewBackdrop;
  final double radius;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    if (cupertino && !platformViewBackdrop) {
      return CoveCupertinoMaterialSurface(
        borderRadius: BorderRadius.circular(radius),
        fallbackColor: surfaceColor ?? const Color(0xCC202124),
        borderColor: Colors.white.withValues(alpha: .14),
        liquid: true,
        frostedFallback: true,
        elevated: true,
        blur: 8,
        child: child,
      );
    }
    if (isWindowsDesktop) {
      return CoveWindowsGlassSurface(
        borderRadius: BorderRadius.circular(radius),
        color: surfaceColor ?? const Color(0xC810141D),
        borderColor: Colors.white.withValues(alpha: .14),
        blur: 18,
        shadows: const [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaceColor ?? const Color(0xCC202124),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18)],
      ),
      child: child,
    );
  }
}

class _WindowsPlayerVolumeButton extends StatefulWidget {
  const _WindowsPlayerVolumeButton({
    required this.volume,
    required this.onChanged,
    required this.onToggleMute,
    required this.onOpenChanged,
  });

  final double volume;
  final ValueChanged<double> onChanged;
  final VoidCallback onToggleMute;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerVolumeButton> createState() =>
      _WindowsPlayerVolumeButtonState();
}

class _WindowsPlayerVolumeButtonState
    extends State<_WindowsPlayerVolumeButton> {
  final _controller = ValueNotifier(false);
  late final ValueNotifier<double> _volume = ValueNotifier(widget.volume);
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void didUpdateWidget(covariant _WindowsPlayerVolumeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_volume.value != widget.volume) _volume.value = widget.volume;
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    if (!_controller.value) _volume.dispose();
    _controller.dispose();
    super.dispose();
  }

  IconData _icon(double volume) => volume <= 0
      ? Icons.volume_off_rounded
      : volume < 34
      ? Icons.volume_mute_rounded
      : volume < 67
      ? Icons.volume_down_rounded
      : Icons.volume_up_rounded;

  void _showFlyout() {
    if (_controller.value) {
      Navigator.of(context, rootNavigator: true).pop();
      return;
    }
    _controller.value = true;
    final inheritedTheme = Theme.of(context);
    unawaited(
      showDesktopPopover(
        context,
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: CoveDesktopPanel(
              color: const Color(0xEB222222),
              constraints: const BoxConstraints.tightFor(
                width: 276,
                height: 54,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: ValueListenableBuilder<double>(
                valueListenable: _volume,
                builder: (context, volume, _) => Row(
                  children: [
                    Tooltip(
                      message: context.l10n.text(volume <= 0 ? '取消静音' : '静音'),
                      child: IconButton(
                        icon: Icon(_icon(volume), size: 18),
                        onPressed: () {
                          if (mounted) widget.onToggleMute();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        max: 100,
                        value: volume,
                        onChanged: (value) {
                          if (!mounted) return;
                          _volume.value = value;
                          widget.onChanged(value);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '${volume.round()}%',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ).whenComplete(() {
        if (mounted) {
          _controller.value = false;
        } else {
          _volume.dispose();
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.value);
        return _PlayerOverlayIconButton(
          tooltip: context.l10n.text('音量'),
          icon: _icon(widget.volume),
          selected: _controller.value,
          onPressed: _showFlyout,
        );
      },
    ),
  );
}

class _WindowsPlayerSpeedButton extends StatefulWidget {
  const _WindowsPlayerSpeedButton({
    required this.speed,
    required this.onChanged,
    required this.onOpenChanged,
  });

  final double speed;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerSpeedButton> createState() =>
      _WindowsPlayerSpeedButtonState();
}

class _WindowsPlayerSpeedButtonState extends State<_WindowsPlayerSpeedButton> {
  final _controller = ValueNotifier(false);
  late final ValueNotifier<double> _speed = ValueNotifier(widget.speed);
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void didUpdateWidget(covariant _WindowsPlayerSpeedButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_speed.value == widget.speed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _speed.value = widget.speed;
    });
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    if (!_controller.value) _speed.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _showFlyout() async {
    if (_controller.value) return;
    _controller.value = true;
    try {
      await showDesktopPopover(
        context,
        builder: (_) => CoveDesktopPanel(
          color: const Color(0xEB222222),
          constraints: const BoxConstraints.tightFor(width: 320),
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            child: ValueListenableBuilder<double>(
              valueListenable: _speed,
              builder: (_, value, _) => _WindowsPlaybackSpeedPanel(
                speed: value,
                onChanged: (speed) {
                  if (mounted) widget.onChanged(speed);
                },
              ),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        _controller.value = false;
      } else {
        _speed.dispose();
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      _syncOpenState(_controller.value);
      return CoveDesktopPill(
        key: const ValueKey('windows-player-speed-button'),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        label: context.l10n.text('倍速'),
        selected: _controller.value,
        onPressed: _showFlyout,
        child: Text(_WindowsPlaybackSpeedPanel.label(widget.speed)),
      );
    },
  );
}

class _WindowsPlaybackSpeedPanel extends StatefulWidget {
  const _WindowsPlaybackSpeedPanel({
    required this.speed,
    required this.onChanged,
  });

  final double speed;
  final ValueChanged<double> onChanged;

  static String label(double speed) =>
      '${speed == speed.truncate() ? speed.toInt() : speed}×';

  @override
  State<_WindowsPlaybackSpeedPanel> createState() =>
      _WindowsPlaybackSpeedPanelState();
}

class _WindowsPlaybackSpeedPanelState
    extends State<_WindowsPlaybackSpeedPanel> {
  final _input = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _apply(double value) {
    _input.clear();
    if (_invalid) setState(() => _invalid = false);
    widget.onChanged(value);
  }

  void _submit() {
    final value = parsePlayerSpeed(_input.text);
    if (value == null) {
      setState(() => _invalid = true);
      return;
    }
    _apply(value);
  }

  void _step(double delta) => _apply(
    ((widget.speed + delta) * 100).round().clamp(
          (playerMinimumSpeed * 100).round(),
          (playerMaximumSpeed * 100).round(),
        ) /
        100,
  );

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final speed = widget.speed;
    const compact = EdgeInsets.symmetric(horizontal: 7);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 6,
          children: [
            Expanded(child: _DrawerSectionHeader(text.text('播放速度'))),
            DecoratedBox(
              decoration: const ShapeDecoration(
                color: Colors.white12,
                shape: StadiumBorder(),
              ),
              child: Padding(
                padding: compact,
                child: Text(
                  _WindowsPlaybackSpeedPanel.label(speed),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (speed != 1)
              CoveDesktopPill(
                padding: compact,
                onPressed: () => _apply(1),
                child: Text(text.text('重置 1×')),
              ),
          ],
        ),
        const SizedBox(height: 6),
        _DrawerOptions(
          children: [
            for (final value in const [0.75, 1.0, 1.25, 1.5, 2.0])
              _DrawerChoicePill(
                key: ValueKey('speed-preset-$value'),
                label: _WindowsPlaybackSpeedPanel.label(value),
                selected: speed == value,
                onTap: () => _apply(value),
              ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2,
            trackShape: const RoundedRectSliderTrackShape(),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(
            value: speed.clamp(playerMinimumSpeed, playerMaximumSpeed),
            min: playerMinimumSpeed,
            max: playerMaximumSpeed,
            activeColor: Theme.of(context).colorScheme.primary,
            inactiveColor: Colors.white24,
            onChanged: (value) => _apply((value * 100).round() / 100),
          ),
        ),
        Row(
          spacing: 4,
          children: [
            CoveDesktopPill(
              padding: compact,
              onPressed: () => _step(-0.1),
              child: const Text('-0.1×'),
            ),
            Expanded(
              child: TextField(
                key: const ValueKey('windows-speed-input'),
                controller: _input,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: '0.25–8.0',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            CoveDesktopPill(
              padding: compact,
              onPressed: () => _step(0.1),
              child: const Text('+0.1×'),
            ),
            CoveDesktopPill(
              padding: compact,
              onPressed: _submit,
              child: Text(text.text('应用')),
            ),
          ],
        ),
        if (_invalid)
          Text(
            text.text('请输入 0.25 至 8.0 之间的数字'),
            style: const TextStyle(color: Colors.redAccent, fontSize: 12),
          ),
      ],
    );
  }
}

class _WindowsPlayerEngineBadgeButton extends StatefulWidget {
  const _WindowsPlayerEngineBadgeButton({
    required this.engineLabel,
    required this.onPressed,
  });

  final String engineLabel;
  final VoidCallback onPressed;

  @override
  State<_WindowsPlayerEngineBadgeButton> createState() =>
      _WindowsPlayerEngineBadgeButtonState();
}

class _WindowsPlayerEngineBadgeButtonState
    extends State<_WindowsPlayerEngineBadgeButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l10n.text('切换播放内核'),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const ValueKey('windows-player-engine-switch'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: Colors.white.withValues(alpha: _hovered ? 0.28 : 0.14),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.engineLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 14,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WindowsPlayerOsdPill extends StatelessWidget {
  const _WindowsPlayerOsdPill({
    required this.message,
    required this.severity,
    this.action,
    required this.onDismiss,
  });

  final String message;
  final CoveFeedbackSeverity severity;
  final CoveFeedbackAction? action;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final (icon, accent) = switch (severity) {
      CoveFeedbackSeverity.error => (
        Icons.error_outline_rounded,
        const Color(0xFFFF6B6B),
      ),
      CoveFeedbackSeverity.warning => (
        Icons.warning_amber_rounded,
        const Color(0xFFF5B742),
      ),
      CoveFeedbackSeverity.success => (
        Icons.check_circle_outline_rounded,
        const Color(0xFF51CF66),
      ),
      CoveFeedbackSeverity.info => (Icons.info_outline_rounded, Colors.white),
    };
    return CoveWindowsGlassSurface(
      key: const ValueKey('windows-player-osd-pill'),
      color: const Color(0xE618181B),
      borderColor: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      blur: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shadows: const [
        BoxShadow(
          color: Color(0x88000000),
          blurRadius: 20,
          offset: Offset(0, 6),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: accent),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 10),
              CoveDesktopPill(
                onPressed: () {
                  onDismiss();
                  action!.onPressed();
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Text(
                  action!.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (severity == CoveFeedbackSeverity.error || action != null) ...[
              const SizedBox(width: 6),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
