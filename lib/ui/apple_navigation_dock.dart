import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoTheme;
import 'package:flutter/material.dart';

import '../app/cove_motion.dart';

import '../app/cove_localizations.dart';
import '../app/cove_navigation.dart';
import '../app/cove_cupertino_design.dart';
import '../core/storage/app_preferences.dart';
import 'apple_material.dart';
import 'cove_cupertino_icons.dart';
import 'shape.dart';

/// Four neutral media destinations with an independent search orb.
/// Pointer-down raises a tab immediately; horizontal movement tracks the finger
/// and pointer-cancel restores the last committed destination.
class AppleNavigationDock extends StatelessWidget {
  const AppleNavigationDock({
    super.key,
    this.destinations,
    required this.index,
    required this.collapsed,
    required this.hidden,
    required this.onExpand,
    required this.onSearch,
    required this.onChanged,
    this.onMedia = false,
  });

  final List<CoveNavigationDestination>? destinations;
  final int index;
  final bool onMedia;
  final bool collapsed;
  final bool hidden;
  final VoidCallback onExpand;
  final VoidCallback onSearch;
  final ValueChanged<int> onChanged;

  static const _destinations = CoveCupertinoIcons.destinations;
  int get _destinationCount => destinations?.length ?? _destinations.length;

  Widget _icon(int slot, Color color, double size) {
    final destination = destinations?[slot];
    if (destination == null) {
      return CoveDockIcon(slot, color: color, size: size);
    }
    return Icon(
      slot == index ? destination.selectedIcon : destination.icon,
      color: color,
      size: size,
    );
  }

  @override
  Widget build(BuildContext context) {
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final scheme = Theme.of(context).colorScheme;
    final glass =
        CoveCupertinoGeneralScope.maybeOf(context)?.cupertinoGlassStyle !=
        CupertinoGlassStyle.none;
    final onMedia = glass && this.onMedia;
    final brightness = onMedia ? Brightness.dark : Theme.of(context).brightness;
    final accent = useAndroidStyle || glass
        ? scheme.primary
        : CupertinoTheme.of(context).primaryColor;
    final panelFill = onMedia
        ? CoveCupertinoColors.mediaFloatingSurface
        : !glass
        ? (brightness == Brightness.light
              ? const Color(0xFFF9F9FB)
              : const Color(0xFF28282C))
        : brightness == Brightness.light
        ? (useAndroidStyle && !CoveCupertinoLayout.isTablet(context)
              ? scheme.surface.withValues(alpha: .84)
              : const Color(0x99FFFFFF))
        : const Color(0x8A1F2126);
    final ink = CoveDockIcon.ink(dark: brightness == Brightness.dark);
    final selectedInk = useAndroidStyle || !glass ? accent : ink;
    final outline = onMedia
        ? CoveCupertinoColors.mediaFloatingBorder
        : brightness == Brightness.light
        ? (glass ? const Color(0x70FFFFFF) : const Color(0x1A000000))
        : const Color(0x38FFFFFF);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = screenWidth > 552 ? (screenWidth - 520) / 2 : 16.0;
    const searchSize = 56.0;
    const searchGap = 10.0;
    final dockMaxWidth =
        screenWidth - horizontalInset * 2 - searchSize - searchGap;
    const lensInset = 16.0;
    final bottom = math.max(
      0.0,
      MediaQuery.viewPaddingOf(context).bottom + 13 - lensInset,
    );
    final reducedMotion = !CoveMotion.spatial(context);
    final height = math.max(searchSize, prism.NavigationDock.heightOf(context));
    final liquid = prism.LiquidGlassScope.of(context);
    final colors = prism.ColorScheme.of(context)
        .copyWith(onSurfaceVariant: ink, primary: selectedInk);
    Widget panel(String role, Widget child) {
      if (liquid) {
        return prism.ElasticPress(
          maxGrowth: role == 'search-orb' ? 12 : 5,
          child: prism.GooPane(child: child),
        );
      }
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          AppleMaterialSurface(
            role: role,
            borderRadius: CoveRadius.full,
            fillColor: panelFill,
            borderColor: outline,
            brightness: brightness,
            elevated: true,
            child: const SizedBox.expand(),
          ),
          child,
        ],
      );
    }

    final dock = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 210),
          curve: CoveMotion.feedbackCurve,
          left: 0,
          bottom: lensInset,
          width: collapsed ? searchSize : dockMaxWidth,
          height: collapsed ? searchSize : height,
          child: panel(
            'navigation-dock',
            collapsed
                ? _CollapsedEntry(
                    icon: _icon(index, selectedInk, 24),
                    onExpand: onExpand,
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => ClipRect(
                      clipper: const _DockWidthClipper(),
                      clipBehavior: constraints.maxWidth < dockMaxWidth
                          ? Clip.hardEdge
                          : Clip.none,
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: dockMaxWidth,
                        maxWidth: dockMaxWidth,
                        child: prism.FloatingNavigationBar(
                          externalSurface: true,
                          selectedIndex: index,
                          onSelected: onChanged,
                          destinations: [
                            for (var i = 0; i < _destinationCount; i++)
                              prism.NavigationDockDestination.custom(
                                label:
                                    destinations?[i].label ??
                                    context.l10n.text(_destinations[i]),
                                iconBuilder: (color, size) =>
                                    _icon(i, color, size),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: lensInset,
          width: searchSize,
          height: searchSize,
          child: panel(
            'search-orb',
            Semantics(
              label: context.l10n.text('搜索媒体'),
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSearch,
                child: Center(child: CoveDockIcon.search(color: ink)),
              ),
            ),
          ),
        ),
      ],
    );
    return Positioned(
      left: horizontalInset,
      right: horizontalInset,
      bottom: bottom,
      height: height + lensInset * 2,
      child: AnimatedSlide(
        offset: hidden ? const Offset(0, 1.8) : Offset.zero,
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 190),
        curve: CoveMotion.feedbackCurve,
        child: ExcludeSemantics(
          excluding: hidden,
          child: IgnorePointer(
            ignoring: hidden,
            child: prism.Theme(
              data: prism.Theme.of(context).copyWith(colorScheme: colors),
              child: prism.LiquidGlassGroup(
                child: liquid
                    ? prism.GooSurface(
                        color: panelFill,
                        glass: prism.LiquidGlassStyle.pill(colors).copyWith(
                          tint: onMedia ? const Color(0x2416181D) : null,
                        ),
                        child: dock,
                      )
                    : dock,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockWidthClipper extends CustomClipper<Rect> {
  const _DockWidthClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height, size.width, size.height * 2);

  @override
  bool shouldReclip(_DockWidthClipper oldClipper) => false;
}

class _CollapsedEntry extends StatelessWidget {
  const _CollapsedEntry({required this.icon, required this.onExpand});

  final Widget icon;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.text('展开导航'),
    onTap: onExpand,
    child: ExcludeSemantics(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onExpand,
          customBorder: const CircleBorder(),
          splashFactory: NoSplash.splashFactory,
          child: Center(child: icon),
        ),
      ),
    ),
  );
}
