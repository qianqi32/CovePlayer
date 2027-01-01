part of 'player_page.dart';

class _PlayerRetryCard extends StatelessWidget {
  const _PlayerRetryCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xCC1C1C1E),
              borderRadius: radius,
              border: Border.all(
                color: Colors.white.withValues(alpha: .12),
                width: .8,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _PlayerGlassPillButton extends StatelessWidget {
  const _PlayerGlassPillButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final background = primary
        ? Colors.white
        : Colors.white.withValues(alpha: 0.14);
    final foreground = primary ? const Color(0xFF111113) : Colors.white;
    return CovePressable(
      enabled: onPressed != null,
      child: CupertinoButton(
        minimumSize: const Size(0, 38),
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(999),
        pressedOpacity: 0.72,
        onPressed: onPressed,
        child: Container(
          constraints: expanded ? const BoxConstraints(minHeight: 42) : null,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(999),
            border: primary
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 0.8,
                  ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: icon == null ? 18 : 14,
              vertical: 8,
            ),
            child: Row(
              mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 17, color: foreground),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13.5,
                    fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnlockControlsButton extends StatelessWidget {
  const _UnlockControlsButton({required this.visible, required this.onUnlock});

  final bool visible;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: _isCupertinoAndroidPlayer(context)
          ? SafeArea(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: CoveCupertinoLayout.isAndroidPad(context) ? 28 : 12,
                  ),
                  child: _PlayerOverlayIconButton(
                    tooltip: context.l10n.text('解锁控制'),
                    glyph: const CovePlayerIcon(CovePlayerGlyph.locked),
                    onPressed: onUnlock,
                  ),
                ),
              ),
            )
          : Center(
              child: _PlayerGlassPillButton(
                icon: Icons.lock_open_rounded,
                label: context.l10n.text('解锁控制'),
                onPressed: onUnlock,
              ),
            ),
    ),
  );
}

class _NextEpisodeOverlay extends StatelessWidget {
  static const _bottomClearance = 112.0;

  const _NextEpisodeOverlay({
    this.seconds,
    this.onCancel,
    required this.onPlayNow,
  });

  final int? seconds;
  final VoidCallback? onCancel;
  final Future<void> Function() onPlayNow;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return Align(
      alignment: Alignment.bottomRight,
      child: SafeArea(
        // Keep the completion action above the progress and track controls.
        minimum: const EdgeInsets.only(
          left: 20,
          top: 20,
          right: 20,
          bottom: _bottomClearance,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xCC1C1C1E),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 0.8,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  seconds == null
                      ? text.text('本集播放完成')
                      : text.format('即将播放下一集 {seconds}', {'seconds': seconds}),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onCancel != null) ...[
                      _PlayerGlassPillButton(
                        label: text.text('取消'),
                        onPressed: onCancel,
                      ),
                      const SizedBox(width: 8),
                    ],
                    _PlayerGlassPillButton(
                      label: text.text('播放下一集'),
                      primary: true,
                      onPressed: onPlayNow,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepTimerSheet extends StatefulWidget {
  const _SleepTimerSheet({required this.controller});

  final SleepTimerController controller;

  @override
  State<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<_SleepTimerSheet> {
  final _minutesController = TextEditingController();
  String? _customDurationError;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.controller.state.isCountdown) _refresh();
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    widget.controller.removeListener(_refresh);
    _minutesController.dispose();
    super.dispose();
  }

  void _start(Duration duration) {
    widget.controller.start(duration);
    Navigator.of(context).pop();
  }

  void _startCustomDuration() {
    final minutes = int.tryParse(_minutesController.text.trim());
    if (minutes == null || minutes <= 0) {
      setState(() => _customDurationError = context.l10n.text('请输入大于 0 的分钟数'));
      return;
    }
    _start(Duration(minutes: minutes));
  }

  String? _subtitle() {
    final state = widget.controller.state;
    final text = context.l10n;
    if (state.isCountdown) {
      final remaining = widget.controller.remaining ?? Duration.zero;
      final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
      final hours = seconds ~/ 3600;
      final minutes = (seconds ~/ 60) % 60;
      final secondPart = (seconds % 60).toString().padLeft(2, '0');
      final minutePart = minutes.toString().padLeft(2, '0');
      final time = hours > 0
          ? '$hours:$minutePart:$secondPart'
          : '$minutePart:$secondPart';
      return text.format('剩余 {time} 后暂停', {'time': time});
    }
    if (state.stopsAfterCurrentItem) {
      return text.text('当前媒体结束后暂停');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final state = widget.controller.state;
    return CoveModalSheetContent(
      title: text.text('睡眠定时'),
      subtitle: _subtitle(),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final preset in SleepTimerPreset.options)
            CoveInteractiveSurface(
              onTap: () => _start(preset.duration),
              semanticLabel: text.format('{minutes} 分钟', {
                'minutes': preset.minutes,
              }),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timer_outlined),
                title: Text(
                  text.format('{minutes} 分钟', {'minutes': preset.minutes}),
                ),
                trailing: state.isCountdown && state.duration == preset.duration
                    ? const Icon(Icons.check_rounded)
                    : null,
              ),
            ),
          const Divider(height: 24),
          CoveInteractiveSurface(
            onTap: () {
              widget.controller.stopAfterCurrentItem();
              Navigator.of(context).pop();
            },
            semanticLabel: text.text('当前媒体结束后暂停'),
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.playlist_add_check_outlined),
              title: Text(text.text('当前媒体结束后暂停')),
              trailing: state.stopsAfterCurrentItem
                  ? const Icon(Icons.check_rounded)
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoveTextField(
                  controller: _minutesController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmitted: (_) => _startCustomDuration(),
                  label: text.text('自定义分钟数'),
                  errorText: _customDurationError,
                ),
              ),
              const SizedBox(width: 8),
              CoveIconButton(
                tooltip: text.text('开始定时'),
                onPressed: _startCustomDuration,
                icon: const Icon(Icons.check_rounded),
              ),
            ],
          ),
        ],
      ),
      footer: state.isActive
          ? Align(
              alignment: Alignment.centerRight,
              child: CoveButton(
                onPressed: () {
                  widget.controller.cancel();
                  Navigator.of(context).pop();
                },
                tone: CoveButtonTone.text,
                icon: const Icon(Icons.timer_off_outlined),
                child: Text(text.text('取消睡眠定时')),
              ),
            )
          : null,
    );
  }
}

class _PlayerQueuePanel extends StatelessWidget {
  const _PlayerQueuePanel({required this.items, required this.selectedIndex});

  final List<MediaItem> items;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) => _PlayerOverlayPanel(
    title: context.l10n.text('播放队列'),
    subtitle: context.l10n.format('{count} 个项目', {'count': items.length}),
    children: [
      for (var index = 0; index < items.length; index++)
        _PlayerOverlayPanelAction(
          icon: index == selectedIndex
              ? Icons.equalizer
              : index < selectedIndex
              ? Icons.check_rounded
              : Icons.play_circle_outline,
          label: '${index + 1}. ${items[index].title}',
          detail: items[index].seriesName,
          selected: index == selectedIndex,
          onTap: () => _popPlayerPanel(context, index),
        ),
    ],
  );
}

class _PreciseSpeedEditor extends StatefulWidget {
  const _PreciseSpeedEditor({
    required this.initialSpeed,
    required this.onSaved,
  });

  final double initialSpeed;
  final ValueChanged<double> onSaved;

  @override
  State<_PreciseSpeedEditor> createState() => _PreciseSpeedEditorState();
}

class _PreciseSpeedEditorState extends State<_PreciseSpeedEditor> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialSpeed.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = parsePlayerSpeed(_controller.text);
    if (value == null) {
      setState(() => _error = context.l10n.text('请输入 0.25 至 8.0 之间的数字'));
      return;
    }
    widget.onSaved(value);
    _popPlayerPanel(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return _PlayerOverlayPanel(
      title: text.text('精确播放速度'),
      subtitle: text.text('范围 0.25x 至 8.0x'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: CoveTextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            label: text.text('播放速度'),
            errorText: _error,
            onSubmitted: (_) => _save(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: CoveButton(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              child: Text(text.text('应用')),
            ),
          ),
        ),
      ],
    );
  }
}
