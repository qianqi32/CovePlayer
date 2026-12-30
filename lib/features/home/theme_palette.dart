import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_localizations.dart';
import '../../app/platform_interactions.dart';
import '../../core/storage/app_preferences.dart';
import 'theme_color_editor.dart';

class ThemePalette extends StatelessWidget {
  const ThemePalette(this.preferences, {super.key, this.systemColor = false});
  final AppPreferences preferences;
  final bool systemColor;
  static const _names = {
    0xff000000: '经典黑白',
    0xff2563eb: '影院蓝',
    0xff0891b2: '海湾青',
    0xff0d9488: '雾松绿',
    0xff4d7c0f: '橄榄绿',
    0xffd97706: '琥珀金',
    0xffe11d48: '珊瑚红',
    0xff7c3aed: '绛紫',
    0xff4f46e5: '靛蓝',
    0xff475569: '石板灰蓝',
  };

  Future<void> edit(BuildContext context, [Color? previous]) async {
    final result = await editThemeColor(
      context,
      previous ?? preferences.accentColor ?? Colors.blue,
      preferences.themeColorStyle,
      preferences.amoledDarkMode,
    );
    if (result == null) return;
    if (previous == null) {
      await preferences.addAccentColor(result);
    } else {
      await preferences.replaceAccentColor(previous, result);
    }
  }

  Future<void> remove(BuildContext context, Color color) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('移除 ${colorHex(color)}？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed == true) await preferences.removeAccentColor(color);
  }

  Future<void> menu(
    BuildContext context,
    Offset point,
    Color color,
    bool custom,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final position = overlay.globalToLocal(point);
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        position & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        if (custom) const PopupMenuItem(value: 'edit', child: Text('编辑')),
        const PopupMenuItem(value: 'copy', child: Text('复制色值')),
        if (custom) const PopupMenuItem(value: 'remove', child: Text('移除')),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'edit':
        await edit(context, color);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: colorHex(color)));
      case 'remove':
        await remove(context, color);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = preferences.accentColors;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.text('应用强调色'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (preferences.accentColor case final color?)
              Text(
                colorHex(color),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            IconButton(
              tooltip: context.l10n.text('恢复默认色板'),
              onPressed: preferences.resetAccentColors,
              icon: const Icon(Icons.restart_alt_rounded, size: 20),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) {
            final columns = (box.maxWidth / 38).floor().clamp(1, 6);
            final width = box.maxWidth / columns;
            final cells = <Widget>[
              if (systemColor)
                SizedBox(
                  width: width,
                  height: 48,
                  child: IconButton.filledTonal(
                    isSelected: preferences.accentColor == null,
                    tooltip: context.l10n.text('跟随系统颜色'),
                    onPressed: () => preferences.setAccentColor(null),
                    icon: const Icon(Icons.auto_awesome, size: 18),
                  ),
                ),
              for (final color in colors)
                SizedBox(
                  width: width,
                  height: 48,
                  child: swatch(context, color),
                ),
            ];
            final canAdd = colors.length < AppPreferences.maxAccentColors;
            final add = SizedBox(
              width: width,
              height: 48,
              child: Center(
                child: IconButton(
                  tooltip: context.l10n.text('添加颜色'),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                  onPressed: () => edit(context),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
            );
            if (cells.length + (canAdd ? 1 : 0) <= columns * 2) {
              return Wrap(children: [...cells, if (canAdd) add]);
            }
            return Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 96,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Wrap(direction: Axis.vertical, children: cells),
                    ),
                  ),
                ),
                if (canAdd) add,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget swatch(BuildContext context, Color color) {
    final scheme = Theme.of(context).colorScheme;
    final selected = preferences.accentColor == color;
    final custom = !AppPreferences.defaultAccentColors.contains(
      color.toARGB32(),
    );
    final fill = selected ? scheme.primary : color;
    final ink = scheme.onPrimary;
    final ring =
        (fill.computeLuminance() - scheme.surface.computeLuminance()).abs() <
            .12
        ? scheme.onSurface
        : fill;
    return Semantics(
      selected: selected,
      button: true,
      label: '${_names[color.toARGB32()] ?? "自定义"} ${colorHex(color)}',
      child: GestureDetector(
        onSecondaryTapUp: (d) => menu(context, d.globalPosition, color, custom),
        child: InkResponse(
          onTap: () => selected && custom
              ? edit(context, color)
              : preferences.setAccentColor(color),
          onLongPress: custom && !supportsDesktopPointerInteractions
              ? () => remove(context, color)
              : null,
          child: Center(
            child: Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? ring : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: fill,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: scheme.onSurface.withValues(alpha: .12),
                        ),
                      ),
                      child: selected
                          ? Icon(Icons.check_rounded, size: 20, color: ink)
                          : null,
                    ),
                  ),
                ),
                if (custom)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.edit_rounded,
                        size: 11,
                        color: scheme.onSurface,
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
