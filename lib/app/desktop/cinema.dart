part of '../cove_fluent.dart';

class CoveDesktopSurface extends StatelessWidget {
  const CoveDesktopSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: CoveWindowsFluentTokens.contentSurface(
        Theme.of(context).brightness,
      ),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

class CoveDesktopGlassPill extends StatelessWidget {
  const CoveDesktopGlassPill({
    super.key,
    required this.child,
    this.onMedia = false,
    this.padding = const EdgeInsets.all(4),
    this.radius = 32,
    this.strong = false,
  });
  final Widget child;
  final bool onMedia, strong;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final dark = onMedia || Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xff111114);
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .21 : .09),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: CoveWindowsGlassSurface(
        borderRadius: corners,
        padding: padding,
        blur: 24,
        color: strong
            ? (dark ? const Color(0xe0101116) : const Color(0xf0ffffff))
            : CoveWindowsFluentTokens.glassSurface(
                dark ? Brightness.dark : Brightness.light,
              ),
        child: Material(
          type: MaterialType.transparency,
          child: IconTheme(
            data: IconThemeData(color: ink, size: 19),
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyMedium!
                  .copyWith(color: ink, fontWeight: FontWeight.w600),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class CinemaButton extends StatelessWidget {
  const CinemaButton(
    this.icon,
    this.label,
    this.action, {
    super.key,
    this.selected = false,
    this.size = 36,
    this.destructive = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? action;
  final bool selected, destructive;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ink =
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: label,
      decoration: BoxDecoration(
        color: const Color(0xe61b1c20),
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 13),
      child: Material(
        shape: const CircleBorder(),
        color: selected ? ink : Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          hoverColor: destructive
              ? const Color(0xffc42b1c)
              : ink.withValues(alpha: .12),
          onTap: action,
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              icon,
              size: 19,
              color: action == null
                  ? ink.withValues(alpha: .38)
                  : selected
                  ? (ink.computeLuminance() > .5 ? Colors.black : Colors.white)
                  : ink,
            ),
          ),
        ),
      ),
    );
  }
}

class CoveDesktopWindowPill extends StatelessWidget {
  const CoveDesktopWindowPill({
    super.key,
    this.onMedia = false,
    this.onFullscreen,
  });
  final bool onMedia;
  final VoidCallback? onFullscreen;
  @override
  Widget build(BuildContext context) => CoveDesktopGlassPill(
    onMedia: onMedia,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder(
          valueListenable: CoveWindowsWindowControls.fullscreenState,
          builder: (_, full, _) => CinemaButton(
            full ? Icons.fullscreen_exit : Icons.fullscreen,
            full ? '退出全屏' : '全屏',
            onFullscreen ??
                () => CoveWindowsWindowControls.setFullscreen(!full),
          ),
        ),
        const CinemaButton(
          Icons.remove,
          '最小化',
          CoveWindowsWindowControls.minimize,
        ),
        ValueListenableBuilder(
          valueListenable: CoveWindowsWindowControls.maximizedState,
          builder: (_, max, _) => CinemaButton(
            max ? Icons.filter_none : Icons.crop_square,
            max ? '还原' : '最大化',
            CoveWindowsWindowControls.toggleMaximize,
          ),
        ),
        const CinemaButton(
          Icons.close,
          '关闭',
          CoveWindowsWindowControls.close,
          destructive: true,
        ),
      ],
    ),
  );
}
