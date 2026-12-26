import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import '../app/cove_motion.dart';
import 'apple_theme.dart';

/// Migrates shared media-card actions only inside the new Home skin. Editor,
/// public legacy pages and other themes retain their existing button renderer.
class AppleScopedCardButton extends StatelessWidget {
  const AppleScopedCardButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.minimumSize,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.center,
    this.pressedOpacity = .76,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Size? minimumSize;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final double pressedOpacity;

  @override
  Widget build(BuildContext context) {
    if (!AppleMediaTypographyScope.contains(context)) {
      return cupertino.CupertinoButton(
        onPressed: onPressed,
        minimumSize: minimumSize,
        padding: padding,
        alignment: alignment,
        pressedOpacity: pressedOpacity,
        child: child,
      );
    }
    return CovePressable(
      enabled: onPressed != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          enableFeedback: false,
          onTap: onPressed,
          splashFactory: NoSplash.splashFactory,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: minimumSize?.width ?? 0,
              minHeight: minimumSize?.height ?? 44,
            ),
            child: Padding(
              padding: padding,
              child: Align(alignment: alignment, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
