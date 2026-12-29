part of 'cove_design_system.dart';

class CoveChoiceItem<T> {
  const CoveChoiceItem({required this.value, required this.label});

  final T value;
  final String label;
}

/// An exclusive compact choice group with native control language per backend.
class CoveSegmentedItem<T extends Object> {
  const CoveSegmentedItem({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final material.Widget? icon;
}

class CoveSegmentedControl<T extends Object> extends material.StatelessWidget {
  const CoveSegmentedControl({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.expanded = false,
    this.backgroundColor,
  }) : assert(items.length >= 2);

  final T value;
  final List<CoveSegmentedItem<T>> items;
  final ValueChanged<T>? onChanged;
  final bool expanded;
  final material.Color? backgroundColor;

  material.Widget _label(CoveSegmentedItem<T> item) => material.Row(
    mainAxisSize: material.MainAxisSize.min,
    children: [
      if (item.icon != null) ...[item.icon!, const material.SizedBox(width: 6)],
      material.Flexible(
        child: material.Text(
          item.label,
          maxLines: 1,
          softWrap: false,
          overflow: material.TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  material.Widget _cupertinoLabel(
    material.BuildContext context,
    CoveSegmentedItem<T> item,
  ) {
    final selected = item.value == value;
    final enabled = onChanged != null;
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final color = enabled
        ? selected
              ? material.Theme.of(context).colorScheme.primary
              : CupertinoColors.secondaryLabel.resolveFrom(context)
        : CupertinoColors.tertiaryLabel.resolveFrom(context);
    return material.SizedBox(
      height: 32,
      child: material.Center(
        child: material.Padding(
          padding: material.EdgeInsets.symmetric(
            horizontal: useAndroidStyle ? 6 : 10,
          ),
          child: material.IconTheme.merge(
            data: material.IconThemeData(color: color, size: 16),
            child: material.DefaultTextStyle(
              style:
                  (useAndroidStyle
                          ? CoveTextStyle.footnote.of(
                              context,
                              emphasized: selected,
                            )
                          : CoveCupertinoTypography.body(context))
                      .copyWith(
                        color: color,
                        fontWeight: selected
                            ? material.FontWeight.w600
                            : material.FontWeight.w500,
                      ),
              child: _label(item),
            ),
          ),
        ),
      ),
    );
  }

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    return switch (style) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: material.Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              CoveDesktopPill(
                selected: item.value == value,
                label: item.label,
                onPressed: onChanged == null
                    ? null
                    : () => onChanged!(item.value),
                child: _label(item),
              ),
          ],
        ),
      ),
      CoveInterfaceStyle.cupertino => _cupertinoSegments(context),
      CoveInterfaceStyle.material3 => material.SegmentedButton<T>(
        segments: [
          for (final item in items)
            material.ButtonSegment<T>(
              value: item.value,
              icon: item.icon,
              label: material.Text(
                item.label,
                maxLines: 1,
                softWrap: false,
                overflow: material.TextOverflow.ellipsis,
              ),
            ),
        ],
        selected: {value},
        showSelectedIcon: false,
        expandedInsets: expanded ? material.EdgeInsets.zero : null,
        onSelectionChanged: onChanged == null
            ? null
            : (selection) => onChanged!(selection.first),
      ),
    };
  }

  material.Widget _cupertinoSegments(material.BuildContext context) {
    if (items.every((item) => item.icon == null)) {
      final segments = material.IgnorePointer(
        ignoring: onChanged == null,
        child: prism.SegmentedControl<T>(
          value: value,
          segments: [for (final item in items) (item.value, item.label)],
          onChanged: (next) => onChanged?.call(next),
        ),
      );
      if (expanded) return segments;
      final painter = material.TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      var width = 0.0;
      for (final item in items) {
        painter.text = TextSpan(
          text: item.label,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        );
        painter.layout();
        if (painter.width > width) width = painter.width;
      }
      painter.dispose();
      return SizedBox(width: (width + 28) * items.length + 6, child: segments);
    }

    final index = items.indexWhere((item) => item.value == value);
    final brightness = material.Theme.of(context).brightness;
    final dark = brightness == material.Brightness.dark;
    final duration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 250),
      reduced: Duration.zero,
    );
    final control = material.Container(
      height: 36,
      padding: const material.EdgeInsets.all(3),
      decoration: material.ShapeDecoration(
        color:
            backgroundColor ??
            const Color(0xFF767680).withValues(alpha: dark ? .24 : .12),
        shape: material.RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(19),
        ),
      ),
      child: material.Stack(
        children: [
          if (index >= 0)
            material.AnimatedAlign(
              duration: duration,
              curve: CoveMotion.feedbackCurve,
              alignment: material.AlignmentDirectional(
                items.length == 1 ? 0 : index * 2 / (items.length - 1) - 1,
                0,
              ),
              child: material.FractionallySizedBox(
                widthFactor: 1 / items.length,
                heightFactor: 1,
                child: material.DecoratedBox(
                  decoration: material.ShapeDecoration(
                    color:
                        (dark
                                ? const material.Color(0xFF636366)
                                : CupertinoColors.white)
                            .withValues(alpha: onChanged == null ? .6 : 1),
                    shadows: const [
                      material.BoxShadow(
                        color: material.Color(0x1A000000),
                        blurRadius: 6,
                        offset: material.Offset(0, 2),
                      ),
                    ],
                    shape: material.RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ),
          material.Row(
            children: [
              for (final item in items)
                material.Expanded(
                  child: material.Semantics(
                    selected: item.value == value,
                    child: CupertinoButton(
                      minimumSize: material.Size.zero,
                      padding: material.EdgeInsets.zero,
                      onPressed: onChanged == null
                          ? null
                          : item.value == value
                          ? () {}
                          : () {
                              CoveHaptics.selection();
                              onChanged!(item.value);
                            },
                      child: _cupertinoLabel(context, item),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return expanded ? control : material.IntrinsicWidth(child: control);
  }
}

/// A compact selectable token used for filters and other multi-select facets.
class CoveSelectionChip extends material.StatelessWidget {
  const CoveSelectionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: CoveDesktopPill(
            selected: selected,
            onPressed: onPressed,
            child: material.Text(label),
          ),
        ),
        CoveInterfaceStyle.cupertino => CupertinoButton(
          padding: const material.EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          minimumSize: material.Size.zero,
          color: selected
              ? CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveCupertinoColors.selectionAccent(context)
                          .withValues(alpha: .14)
                    : material.Theme.of(context).colorScheme.primary
              : CupertinoColors.tertiarySystemFill.resolveFrom(context),
          borderRadius: BorderRadius.circular(16),
          onPressed: onPressed,
          child: material.Text(
            label,
            style: material.TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? CoveCupertinoLayout.usesAndroidStyle(context)
                        ? CoveCupertinoColors.selectionAccent(context)
                        : material.Theme.of(context).colorScheme.onPrimary
                  : CupertinoColors.label.resolveFrom(context),
            ),
          ),
        ),
        CoveInterfaceStyle.material3 => material.ChoiceChip(
          label: material.Text(label),
          selected: selected,
          onSelected: onPressed == null ? null : (_) => onPressed!(),
        ),
      };
}

/// A compact command token used for history and suggestion shortcuts.
class CoveActionChip extends material.StatelessWidget {
  const CoveActionChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final material.Widget? icon;

  material.Widget _content() => material.Row(
    mainAxisSize: material.MainAxisSize.min,
    children: [
      if (icon != null) ...[icon!, const material.SizedBox(width: 6)],
      material.Text(label),
    ],
  );

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: CoveDesktopPill(onPressed: onPressed, child: _content()),
        ),
        CoveInterfaceStyle.cupertino => CupertinoButton(
          padding: const material.EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          minimumSize: material.Size.zero,
          color: CupertinoColors.systemGrey5.resolveFrom(context),
          onPressed: onPressed,
          child: _content(),
        ),
        CoveInterfaceStyle.material3 => material.ActionChip(
          avatar: icon,
          label: material.Text(label),
          onPressed: onPressed,
        ),
      };
}

/// Form-aware compact selection control with platform-native presentation.
class CoveChoiceFormField<T> extends material.StatelessWidget {
  const CoveChoiceFormField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.enabled = true,
    this.validator,
  }) : assert(items.length >= 2);

  final T value;
  final List<CoveChoiceItem<T>> items;
  final ValueChanged<T>? onChanged;
  final String? label;
  final bool enabled;
  final FormFieldValidator<T>? validator;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.material3) {
      final field = material.DropdownButtonFormField<T>(
        initialValue: value,
        decoration: material.InputDecoration(labelText: label),
        items: [
          for (final item in items)
            material.DropdownMenuItem(
              value: item.value,
              child: material.Text(item.label),
            ),
        ],
        onChanged: !enabled || onChanged == null
            ? null
            : (next) {
                if (next == null && !items.any((item) => item.value == null)) {
                  return;
                }
                onChanged!(next as T);
              },
        validator: validator,
      );
      return material.Shortcuts(
        shortcuts: coveActivationShortcuts,
        child: field,
      );
    }
    return material.FormField<T>(
      initialValue: value,
      validator: validator,
      builder: (field) {
        final selected = items.firstWhere((item) => item.value == field.value);
        if (style == CoveInterfaceStyle.fluent) {
          return material.Column(
            crossAxisAlignment: material.CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                material.Text(
                  label!,
                  style: material.Theme.of(context).textTheme.labelLarge,
                ),
                const material.SizedBox(height: 6),
              ],
              CoveMenuButton(
                actions: [
                  for (final item in items)
                    CoveMenuAction(
                      label: item.label,
                      selected: item.value == selected.value,
                      onPressed: () {
                        field.didChange(item.value);
                        onChanged?.call(item.value);
                      },
                    ),
                ],
                builder: (context, open, _) => CoveDesktopPill(
                  onPressed: enabled && onChanged != null ? open : null,
                  child: material.Text(selected.label),
                ),
              ),
              if (field.errorText != null) ...[
                const material.SizedBox(height: 4),
                material.Text(
                  field.errorText!,
                  style: material.TextStyle(
                    color: material.Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          );
        }
        material.Widget choiceButton(VoidCallback? onPressed) =>
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPressed,
              child: material.Row(
                mainAxisAlignment: material.MainAxisAlignment.spaceBetween,
                children: [
                  material.Text(label ?? ''),
                  material.Text(selected.label),
                ],
              ),
            );

        if (CoveCupertinoLayout.usesAndroidStyle(context)) {
          final canChange = enabled && onChanged != null;
          Future<void> showChoices(BuildContext anchorContext) async {
            if (!canChange) return;
            final index = await showCoveCupertinoAnchoredMenu<int>(
              context,
              anchorContext: anchorContext,
              barrierLabel: label ?? '关闭选项',
              items: [
                for (var i = 0; i < items.length; i++)
                  CoveCupertinoAnchoredMenuItem<int>(
                    value: i,
                    label: items[i].label,
                    selected: items[i].value == field.value,
                  ),
              ],
            );
            if (index == null || !field.mounted) return;
            final next = items[index].value;
            field.didChange(next);
            onChanged!(next);
          }

          return CoveCupertinoMenuAnchor(
            enabled: canChange,
            onPointerOpen: showChoices,
            builder: (anchorContext) => choiceButton(
              canChange ? () => showChoices(anchorContext) : null,
            ),
          );
        }

        return material.Builder(
          builder: (anchorContext) => choiceButton(
            !enabled || onChanged == null
                ? null
                : () async {
                    final next = items.length <= 4
                        ? await showCoveCupertinoAnchoredMenu<T>(
                            context,
                            anchorContext: anchorContext,
                            barrierLabel: label ?? '关闭选项',
                            items: [
                              for (final item in items)
                                CoveCupertinoAnchoredMenuItem<T>(
                                  value: item.value,
                                  label: item.label,
                                  selected: item.value == field.value,
                                ),
                            ],
                          )
                        : await showCoveActionSheet<T>(
                            context: context,
                            builder: (sheetContext) => CoveActionSheet(
                              title: label == null
                                  ? null
                                  : material.Text(label!),
                              actions: [
                                for (final item in items)
                                  CoveSheetAction(
                                    isDefaultAction:
                                        item.value == selected.value,
                                    onPressed: () =>
                                        Navigator.of(sheetContext)
                                            .pop(item.value),
                                    child: material.Text(item.label),
                                  ),
                              ],
                              cancelButton: CoveSheetAction(
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
                                child: const material.Text('取消'),
                              ),
                            ),
                          );
                    if (next == null || !field.mounted) return;
                    field.didChange(next);
                    onChanged!(next);
                  },
          ),
        );
      },
    );
  }
}

/// A platform-native binary setting control.
class CoveSwitch extends material.StatelessWidget {
  const CoveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: CoveDesktopSwitch(
            checked: value,
            onChanged: onChanged,
            semanticLabel: label,
          ),
        ),
        CoveInterfaceStyle.cupertino => CoveCupertinoSwitch(
          value: value,
          onChanged: onChanged,
          label: label,
        ),
        CoveInterfaceStyle.material3 => material.Switch(
          value: value,
          onChanged: onChanged,
        ),
      };
}
