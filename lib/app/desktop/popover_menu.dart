part of '../cove_fluent.dart';

Future<void> showCoveDesktopPopoverMenu(
  BuildContext context,
  List<CoveWindowsMenuItem> items, {
  Offset? position,
  double width = 248,
}) => showDesktopPopover(
  context,
  builder: (_) => CoveDesktopPopoverMenu(items: items, width: width),
  position: position,
);
Future<void> showDesktopPopover(
  BuildContext context, {
  required WidgetBuilder builder,
  Offset? position,
}) {
  final box = context.findRenderObject()! as RenderBox;
  final anchor = position == null
      ? box.localToGlobal(Offset.zero) & box.size
      : position & Size.zero;
  final themes = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (ctx, animation, _) => CustomSingleChildLayout(
      delegate: _PopoverPosition(anchor),
      child: themes.wrap(
        FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: .96, end: 1.0).animate(animation),
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

class _PopoverPosition extends SingleChildLayoutDelegate {
  const _PopoverPosition(this.anchor);
  final Rect anchor;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(const EdgeInsets.all(8));
  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final below = anchor.bottom + 6;
    final top = below + childSize.height <= size.height - 8
        ? below
        : anchor.top - childSize.height - 6;
    return Offset(
      anchor.left.clamp(8.0, size.width - childSize.width - 8),
      top.clamp(8.0, size.height - childSize.height - 8),
    );
  }

  @override
  bool shouldRelayout(_PopoverPosition oldDelegate) =>
      anchor != oldDelegate.anchor;
}

class CoveDesktopPopoverMenu extends StatelessWidget {
  const CoveDesktopPopoverMenu({
    super.key,
    required this.items,
    this.width = 248,
  });
  final List<CoveWindowsMenuItem> items;
  final double width;
  @override
  Widget build(BuildContext context) => CoveDesktopPanel(
    constraints: BoxConstraints.tightFor(width: width),
    padding: const EdgeInsets.all(6),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items) ...[
            if (item.separatorBefore) const Divider(height: 9, thickness: .5),
            InkWell(
              key: item.key,
              borderRadius: BorderRadius.circular(9),
              onTap: item.onPressed == null
                  ? null
                  : () {
                      Navigator.pop(context);
                      item.onPressed!();
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Builder(
                  builder: (context) {
                    final color = item.onPressed == null
                        ? Theme.of(context).disabledColor
                        : item.destructive
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurface;
                    return Row(
                      spacing: 9,
                      children: [
                        if (item.icon != null)
                          Icon(item.icon, size: 17, color: color),
                        Expanded(
                          child: Text(
                            item.label,
                            style: TextStyle(color: color, fontSize: 13),
                          ),
                        ),
                        if (item.hint != null)
                          Text(
                            item.hint!,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        if (item.selected)
                          Icon(Icons.check_rounded, size: 16, color: color),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class CoveDesktopPanel extends StatelessWidget {
  const CoveDesktopPanel({
    super.key,
    required this.child,
    this.constraints = const BoxConstraints(),
    this.padding,
    this.color,
    this.radius = 14,
  });
  final Widget child;
  final BoxConstraints constraints;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ConstrainedBox(
      constraints: constraints,
      child: CoveWindowsGlassSurface(
        borderRadius: BorderRadius.circular(radius),
        color:
            color ?? (dark ? const Color(0xe6101116) : const Color(0xf2ffffff)),
        borderWidth: 1,
        borderColor: dark ? Colors.white12 : Colors.black12,
        blur: 26,
        padding: padding,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}
