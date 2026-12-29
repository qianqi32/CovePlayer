part of 'home_page.dart';

class _WindowsWorkspaceCategoryButton extends StatefulWidget {
  const _WindowsWorkspaceCategoryButton({
    super.key,
    required this.category,
    required this.selected,
    required this.onPressed,
    this.compactHorizontal = false,
  });

  final _WindowsWorkspaceCategory category;
  final bool selected;
  final VoidCallback onPressed;
  final bool compactHorizontal;

  @override
  State<_WindowsWorkspaceCategoryButton> createState() =>
      _WindowsWorkspaceCategoryButtonState();
}

class _WindowsWorkspaceCategoryButtonState
    extends State<_WindowsWorkspaceCategoryButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final indicator = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final bg = widget.selected
        ? Colors.black
        : _hovered
        ? (brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04))
        : Colors.transparent;
    final fg = widget.selected
        ? Colors.white
        : _hovered
        ? fluentTheme.resources.textFillColorPrimary
        : fluentTheme.resources.textFillColorSecondary;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: context.l10n.text(widget.category.title),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.compactHorizontal ? 32 : 35,
            margin: widget.compactHorizontal
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(vertical: 1.5),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compactHorizontal ? 12 : 8,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(
                CoveWindowsFluentTokens.controlRadius,
              ),
            ),
            child: Row(
              mainAxisSize: widget.compactHorizontal
                  ? MainAxisSize.min
                  : MainAxisSize.max,
              children: [
                if (!widget.compactHorizontal) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    width: 3,
                    height: widget.selected ? 16 : 0,
                    decoration: BoxDecoration(
                      color: indicator,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(width: widget.selected ? 8 : 9),
                ],
                Icon(widget.category.icon, size: 16, color: fg),
                const SizedBox(width: 9),
                if (widget.compactHorizontal)
                  Text(
                    context.l10n.text(widget.category.title),
                    style: fluentTheme.typography.body?.copyWith(
                      fontSize: 13,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: fg,
                    ),
                  )
                else
                  Expanded(
                    child: Text(
                      context.l10n.text(widget.category.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.body?.copyWith(
                        fontSize: 13.5,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: fg,
                      ),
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

class _WindowsFavoriteSettingCard extends StatefulWidget {
  const _WindowsFavoriteSettingCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
    required this.onOpenCategory,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget action;
  final VoidCallback onOpenCategory;

  @override
  State<_WindowsFavoriteSettingCard> createState() =>
      _WindowsFavoriteSettingCardState();
}

class _WindowsFavoriteSettingCardState
    extends State<_WindowsFavoriteSettingCard> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final isDark = brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark ? const Color(0xFF313131) : const Color(0xFFFFFFFF))
              : (isDark ? const Color(0xFF2B2B2B) : const Color(0xFFFDFDFD)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenCategory,
              child: Row(
                children: [
                  Icon(
                    widget.icon,
                    size: 17,
                    color: fluentTheme.resources.textFillColorPrimary,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.bodyStrong?.copyWith(
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fluentTheme.typography.caption?.copyWith(
                      fontSize: 12,
                      color: fluentTheme.resources.textFillColorSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                widget.action,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteCycleButton extends StatelessWidget {
  const _FavoriteCycleButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => fluent.Button(
    onPressed: onPressed,
    child: Text(
      label,
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    ),
  );
}

class _WindowsShortcutKeycapSection extends StatelessWidget {
  const _WindowsShortcutKeycapSection();

  List<String> _splitKeys(String keysLabel) => [
    for (final part in keysLabel.split('/'))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final l10n = context.l10n;
    final entries = <(String label, List<String> keys)>[
      (l10n.text('全局搜索'), const ['Ctrl', 'K']),
      for (final shortcut in playerShortcuts)
        (l10n.text(shortcut.label), _splitKeys(shortcut.keysLabel)),
    ];

    return Container(
      key: const ValueKey('windows-settings-shortcuts-keycaps'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.contentSurface(brightness),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CoveWindowsFluentTokens.subtleBorder(brightness),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.keyboard_command_key_rounded,
                size: 18,
                color: fluentTheme.accentColor.defaultBrushFor(brightness),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.text('桌面快捷键映射'),
                style: fluentTheme.typography.subtitle?.copyWith(fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 2 : 1;
              final itemWidth = columns == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 20) / 2;
              return Wrap(
                spacing: 20,
                runSpacing: 10,
                children: [
                  for (final entry in entries)
                    SizedBox(
                      width: itemWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: fluentTheme.typography.body?.copyWith(
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final keyLabel in entry.$2)
                                  _KeycapChip(label: keyLabel),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KeycapChip extends StatelessWidget {
  const _KeycapChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.keycapSurface(brightness),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: CoveWindowsFluentTokens.keycapBorder(brightness),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.14),
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFamily: coveWindowsFontFamily,
          color: fluent.FluentTheme.of(context).resources.textFillColorPrimary,
        ),
      ),
    );
  }
}
