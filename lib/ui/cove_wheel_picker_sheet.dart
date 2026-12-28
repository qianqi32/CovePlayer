import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;

import '../app/cove_motion.dart';

Future<T?> showCoveWheelPickerSheet<T>(
  BuildContext context, {
  required String title,
  required T value,
  required Map<T, String> options,
}) {
  assert(options.isNotEmpty);
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (_) => _Wheel(title: title, value: value, options: options),
  );
}

class _Wheel<T> extends StatefulWidget {
  const _Wheel({
    required this.title,
    required this.value,
    required this.options,
  });
  final String title;
  final T value;
  final Map<T, String> options;
  @override
  State<_Wheel<T>> createState() => _WheelState<T>();
}

class _WheelState<T> extends State<_Wheel<T>> {
  late final keys = widget.options.keys.toList();
  late final controller = FixedExtentScrollController(
    initialItem: keys.indexOf(widget.value).clamp(0, keys.length - 1),
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CupertinoButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('取消', style: TextStyle(color: colors.onSurface)),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: CupertinoTheme.of(context)
                        .textTheme
                        .navTitleTextStyle,
                  ),
                ),
                CupertinoButton(
                  onPressed: () =>
                      Navigator.pop(context, keys[controller.selectedItem]),
                  child: Text('完成', style: TextStyle(color: colors.primary)),
                ),
              ],
            ),
            SizedBox(
              height: MediaQuery.sizeOf(context).height.clamp(0, 600) * .36,
              child: CupertinoPicker(
                scrollController: controller,
                itemExtent: 42,
                onSelectedItemChanged: (_) => CoveHaptics.selection(),
                children: [
                  for (final label in widget.options.values)
                    Center(child: Text(label)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
