part of 'cove_settings.dart';

/// A short setting choice.
///
/// Material uses a compact anchored choice menu.
class CoveSettingsChoiceTile<T> extends StatelessWidget {
  const CoveSettingsChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.choices,
    required this.onSelected,
    this.description,
    this.subtitle,
  }) : assert(choices.length >= 2);

  final IconData icon;
  final String title;
  final String? description;
  final String? subtitle;
  final T value;
  final List<CoveSettingsChoice<T>> choices;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentLabel = choices
        .firstWhere((choice) => choice.value == value)
        .label;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CoveSettingsTile(
        icon: icon,
        title: title,
        description: description,
        subtitle: subtitle,
        trailing: CoveMenuButton(
          actions: [
            for (final choice in choices)
              CoveMenuAction(
                label: choice.label,
                selected: choice.value == value,
                onPressed: () => onSelected(choice.value),
              ),
          ],
          builder: (context, open, _) => CoveDesktopPill(
            onPressed: open,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    currentLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.expand_more, size: 16),
              ],
            ),
          ),
        ),
      );
    }
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      final android = CoveCupertinoLayout.usesAndroidStyle(context);
      if (android &&
          choices.length <= 3 &&
          choices.every((choice) => choice.label.runes.length <= 4) &&
          MediaQuery.textScalerOf(context).scale(15) <= 18 &&
          MediaQuery.sizeOf(context).width >= 340) {
        final longest = choices.fold<int>(
          0,
          (length, choice) => choice.label.runes.length > length
              ? choice.label.runes.length
              : length,
        );
        final segmentWidth =
            MediaQuery.textScalerOf(context).scale(13) * longest + 18;
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: CoveCupertinoTypography.settingsTitle(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: (segmentWidth * choices.length + 6).clamp(
                      110.0,
                      MediaQuery.sizeOf(context).width * .58,
                    ),
                    child: CoveSegmentedControl<int>(
                      expanded: true,
                      value: choices.indexWhere(
                        (choice) => choice.value == value,
                      ),
                      items: [
                        for (var index = 0; index < choices.length; index++)
                          CoveSegmentedItem(
                            value: index,
                            label: choices[index].label,
                          ),
                      ],
                      onChanged: (index) => onSelected(choices[index].value),
                    ),
                  ),
                ],
              ),
              if ((description ?? subtitle)?.isNotEmpty == true) ...[
                const SizedBox(height: 6),
                Text(
                  (description ?? subtitle)!,
                  style: CoveCupertinoTypography.settingsDescription(context),
                ),
              ],
            ],
          ),
        );
      }
      if (choices.length > (android ? 8 : 4)) {
        return CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () async {
            final selected = await showCoveChoiceDialog<T>(
              context,
              title: title,
              value: value,
              presentation: CoveChoicePresentation.adaptiveSheet,
              choices: [
                for (final choice in choices)
                  CoveChoiceOption(value: choice.value, label: choice.label),
              ],
            );
            if (selected != null) onSelected(selected);
          },
        );
      }
      if (CoveCupertinoLayout.usesAndroidStyle(context)) {
        BuildContext? valueAnchor;

        Future<void> showChoices(BuildContext anchorContext) async {
          final selected = await showCoveCupertinoAnchoredMenu<T>(
            context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭选项'),
            items: [
              for (final choice in choices)
                CoveCupertinoAnchoredMenuItem<T>(
                  value: choice.value,
                  label: choice.label,
                  selected: choice.value == value,
                ),
            ],
          );
          if (selected != null && context.mounted) onSelected(selected);
        }

        return CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () {
            final anchor = valueAnchor;
            if (anchor != null) showChoices(anchor);
          },
          trailing: CoveCupertinoMenuAnchor(
            onPointerOpen: showChoices,
            builder: (anchorContext) {
              valueAnchor = anchorContext;
              return CupertinoButton(
                minimumSize: const Size(0, 40),
                padding: EdgeInsets.zero,
                onPressed: () => showChoices(anchorContext),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        currentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: CoveCupertinoTypography.settingsValue(context),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      CupertinoIcons.chevron_up_chevron_down,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }
      return Builder(
        builder: (anchorContext) => CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () async {
            final selected = await showCoveCupertinoAnchoredMenu<T>(
              context,
              anchorContext: anchorContext,
              barrierLabel: context.l10n.text('关闭选项'),
              items: [
                for (final choice in choices)
                  CoveCupertinoAnchoredMenuItem<T>(
                    value: choice.value,
                    label: choice.label,
                    selected: choice.value == value,
                  ),
              ],
            );
            if (selected != null && context.mounted) onSelected(selected);
          },
        ),
      );
    }
    const menuWidth = 168.0;
    return MenuAnchor(
      style: coveAnchoredMenuStyle(context, minimumWidth: menuWidth),
      alignmentOffset: const Offset(-CoveDesign.space8, -CoveDesign.space4),
      consumeOutsideTap: true,
      menuChildren: [
        for (final choice in choices)
          MenuItemButton(
            onPressed: () => onSelected(choice.value),
            semanticsLabel: choice.label,
            style: ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(menuWidth, 48)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: CoveDesign.space12),
              ),
              alignment: Alignment.centerLeft,
              foregroundColor: WidgetStatePropertyAll(
                choice.value == value
                    ? scheme.onPrimaryContainer
                    : scheme.onSurface,
              ),
              backgroundColor: WidgetStatePropertyAll(
                choice.value == value
                    ? scheme.primaryContainer
                    : Colors.transparent,
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
              ),
            ),
            trailingIcon: choice.value == value
                ? const Icon(Icons.check_rounded, size: 20)
                : null,
            child: Text(
              choice.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      builder: (context, controller, child) => CoveSettingsTile(
        icon: icon,
        title: title,
        description: description,
        subtitle: subtitle,
        value: currentLabel,
        onTap: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        },
        trailing: _CoveSettingsMenuValue(
          value: currentLabel,
          active: controller.isOpen,
        ),
      ),
    );
  }
}
