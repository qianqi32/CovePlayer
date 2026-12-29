part of 'home_page.dart';

class _WindowsWorkspaceCategoryButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : Colors.black;
    final fg = selected
        ? (dark ? Colors.black : Colors.white)
        : Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.text(category.title),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: selected ? ink : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: compactHorizontal ? 6 : 10,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(category.icon, size: 17, color: fg),
                  const SizedBox(width: 10),
                  Text(
                    context.l10n.text(category.title),
                    style: TextStyle(
                      color: fg,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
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
  Widget build(BuildContext context) => CoveDesktopPill(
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
        borderRadius: BorderRadius.circular(20),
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
