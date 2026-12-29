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
  final _controller = fluent.FlyoutController();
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
    _volume.dispose();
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
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: fluent.FlyoutContent(
              color: const Color(0xEB222222),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              constraints: const BoxConstraints.tightFor(
                width: 276,
                height: 54,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: ValueListenableBuilder<double>(
                valueListenable: _volume,
                builder: (context, volume, _) => Row(
                  children: [
                    fluent.Tooltip(
                      message: context.l10n.text(volume <= 0 ? '取消静音' : '静音'),
                      child: fluent.IconButton(
                        icon: Icon(_icon(volume), size: 18),
                        onPressed: widget.onToggleMute,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: fluent.Slider(
                        value: volume,
                        onChanged: (value) {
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
            tooltip: context.l10n.text('音量'),
            icon: _icon(widget.volume),
            selected: _controller.isOpen,
            onPressed: _showFlyout,
          ),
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
  static const _presets = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0];

  final _controller = fluent.FlyoutController();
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
    if (_speed.value != widget.speed) _speed.value = widget.speed;
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _speed.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _formatSpeed(double value) =>
      '${value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×';

  void _applySpeed(double next) {
    final clamped = (next.clamp(
      playerMinimumSpeed,
      playerMaximumSpeed,
    )).toDouble();
    final rounded = (clamped * 100).round() / 100;
    _speed.value = rounded;
    widget.onChanged(rounded);
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: Builder(
              builder: (context) {
                final fluentTheme = fluent.FluentTheme.of(context);
                final text = context.l10n;
                return fluent.FlyoutContent(
                  color: const Color(0xEB222222),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  constraints: const BoxConstraints(maxWidth: 314),
                  padding: const EdgeInsets.all(14),
                  child: ValueListenableBuilder<double>(
                    valueListenable: _speed,
                    builder: (context, currentSpeed, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              text.text('播放速度'),
                              style: fluentTheme.typography.bodyStrong,
                            ),
                            const Spacer(),
                            Text(
                              _formatSpeed(currentSpeed),
                              style: fluentTheme.typography.bodyStrong
                                  ?.copyWith(
                                    color: fluentTheme.accentColor
                                        .defaultBrushFor(
                                          fluentTheme.brightness,
                                        ),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final preset in _presets)
                              CoveDesktopPill(
                                selected: (currentSpeed - preset).abs() < .01,
                                onPressed: () => _applySpeed(preset),
                                child: Text(_formatSpeed(preset)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        fluent.Slider(
                          min: playerMinimumSpeed,
                          max: playerMaximumSpeed,
                          value: currentSpeed.clamp(
                            playerMinimumSpeed,
                            playerMaximumSpeed,
                          ),
                          onChanged: _applySpeed,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            CoveDesktopPill(
                              onPressed: () => _applySpeed(currentSpeed - 0.1),
                              child: const Text('-0.1×'),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: CoveDesktopPill(
                                onPressed: () => _applySpeed(1.0),
                                child: Text(text.text('重置 1×')),
                              ),
                            ),
                            const SizedBox(width: 6),
                            CoveDesktopPill(
                              onPressed: () => _applySpeed(currentSpeed + 0.1),
                              child: const Text('+0.1×'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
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
            key: const ValueKey('windows-player-speed-button'),
            tooltip: context.l10n.text('倍速'),
            label: _formatSpeed(widget.speed),
            labelFontSize: 11,
            selected: _controller.isOpen || (widget.speed - 1.0).abs() >= 0.01,
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsPlayerTracksButton extends StatefulWidget {
  const _WindowsPlayerTracksButton({
    required this.trackRevision,
    required this.currentAudioTracks,
    required this.currentSubtitleTracks,
    required this.onSelectAudio,
    required this.onSelectSubtitle,
    required this.onOpenFullSubtitleSettings,
    required this.onOpenChanged,
  });

  final ValueListenable<int> trackRevision;
  final List<_Track> Function() currentAudioTracks;
  final List<_Track> Function() currentSubtitleTracks;
  final ValueChanged<_Track?> onSelectAudio;
  final ValueChanged<_Track?> onSelectSubtitle;
  final VoidCallback onOpenFullSubtitleSettings;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerTracksButton> createState() =>
      _WindowsPlayerTracksButtonState();
}

class _WindowsPlayerTracksButtonState
    extends State<_WindowsPlayerTracksButton> {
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
            child: Builder(
              builder: (context) {
                final fluentTheme = fluent.FluentTheme.of(context);
                final text = context.l10n;
                return fluent.FlyoutContent(
                  color: const Color(0xEB222222),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  constraints: const BoxConstraints(
                    maxWidth: 344,
                    maxHeight: 420,
                  ),
                  padding: const EdgeInsets.all(12),
                  child: ValueListenableBuilder<int>(
                    valueListenable: widget.trackRevision,
                    builder: (context, _, _) {
                      final audios = widget.currentAudioTracks();
                      final subtitles = widget.currentSubtitleTracks();
                      final anySubSelected = subtitles.any((t) => t.selected);
                      return SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (audios.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                                child: Text(
                                  text.text('音轨'),
                                  style: fluentTheme.typography.bodyStrong,
                                ),
                              ),
                              for (final track in audios)
                                _WindowsFlyoutTrackRow(
                                  label: track.label,
                                  subtitle: track.language,
                                  selected: track.selected,
                                  onPressed: () => widget.onSelectAudio(track),
                                ),
                              const SizedBox(height: 10),
                            ],
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                              child: Text(
                                text.text('字幕'),
                                style: fluentTheme.typography.bodyStrong,
                              ),
                            ),
                            _WindowsFlyoutTrackRow(
                              label: text.text('关闭字幕'),
                              subtitle: null,
                              selected: !anySubSelected,
                              onPressed: () => widget.onSelectSubtitle(null),
                            ),
                            for (final track in subtitles)
                              _WindowsFlyoutTrackRow(
                                label: track.label,
                                subtitle: track.language,
                                selected: track.selected,
                                onPressed: () => widget.onSelectSubtitle(track),
                              ),
                            const SizedBox(height: 8),
                            CoveDesktopPill(
                              onPressed: () {
                                _controller.close();
                                widget.onOpenFullSubtitleSettings();
                              },
                              child: Text(text.text('更多字幕与双语设置')),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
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
        final hasSub = widget.currentSubtitleTracks().any((t) => t.selected);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-tracks-button'),
            tooltip: context.l10n.text('音轨与字幕'),
            icon: hasSub
                ? Icons.closed_caption_rounded
                : Icons.closed_caption_outlined,
            selected: _controller.isOpen || hasSub,
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsFlyoutTrackRow extends StatelessWidget {
  const _WindowsFlyoutTrackRow({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return fluent.HoverButton(
      onPressed: onPressed,
      builder: (context, states) => Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? fluentTheme.accentColor
                    .defaultBrushFor(fluentTheme.brightness)
                    .withValues(alpha: 0.14)
              : states.isHovered
              ? fluentTheme.resources.subtleFillColorSecondary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: fluentTheme.accentColor.defaultBrushFor(
                        fluentTheme.brightness,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fluentTheme.typography.body,
              ),
            ),
            if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                subtitle!,
                style: fluentTheme.typography.caption?.copyWith(
                  color: fluentTheme.resources.textFillColorSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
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
