part of '../cove_fluent.dart';

Color desktopSoftFill(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.white.withValues(alpha: .08)
    : Colors.black.withValues(alpha: .06);

class CoveDesktopPill extends StatelessWidget {
  const CoveDesktopPill({
    super.key,
    required this.child,
    required this.onPressed,
    this.selected = false,
    this.label,
    this.grouped = false,
    this.padding,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final bool selected, grouped;
  final EdgeInsetsGeometry? padding;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : Colors.black;
    return Semantics(
      selected: selected,
      label: label,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : grouped
              ? Colors.transparent
              : desktopSoftFill(context),
          foregroundColor: selected
              ? Theme.of(context).colorScheme.onPrimaryContainer
              : ink,
          shape: const StadiumBorder(),
          side: BorderSide.none,
          minimumSize: const Size(32, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        ),
        child: child,
      ),
    );
  }
}

class CoveDesktopSegments<T> extends StatelessWidget {
  const CoveDesktopSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Material(
    color: desktopSoftFill(context),
    shape: const StadiumBorder(),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Wrap(
        children: [
          for (final option in options.entries)
            CoveDesktopPill(
              grouped: true,
              selected: option.key == selected,
              onPressed: () => onChanged(option.key),
              child: Text(option.value),
            ),
        ],
      ),
    ),
  );
}

class CoveDesktopSwitch extends StatelessWidget {
  const CoveDesktopSwitch({
    super.key,
    required this.checked,
    required this.onChanged,
    this.semanticLabel,
  });
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? Colors.white : Colors.black;
    return Semantics(
      label: semanticLabel,
      toggled: checked,
      enabled: onChanged != null,
      child: Switch(
        value: checked,
        onChanged: onChanged,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackOutlineWidth: const WidgetStatePropertyAll(0),
        activeTrackColor: Theme.of(context).colorScheme.primary,
        inactiveTrackColor: fill.withValues(alpha: dark ? .16 : .14),
        activeThumbColor: Theme.of(context).colorScheme.onPrimary,
        inactiveThumbColor: Colors.white,
        thumbIcon: const WidgetStatePropertyAll(
          Icon(Icons.circle, color: Colors.transparent),
        ),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
