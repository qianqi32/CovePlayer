import 'package:flutter/material.dart';
import 'package:prism_ui/switch.dart' as prism;

class CoveCupertinoSwitch extends StatelessWidget {
  const CoveCupertinoSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.activeTrackColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final Color? activeTrackColor;

  @override
  Widget build(BuildContext context) =>
      prism.Switch(
        value: value,
        onChanged: onChanged,
        semanticLabel: label,
        activeTrackColor: activeTrackColor ?? Theme.of(context).colorScheme.primary,
      );
}
