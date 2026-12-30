import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/cove_motion.dart';

import '../app/cove_localizations.dart';
import '../app/cove_navigation.dart';
import '../app/cove_cupertino_design.dart';
import '../core/storage/app_preferences.dart';
import 'apple_material.dart';
import 'cove_cupertino_icons.dart';
import 'shape.dart';
import 'color.dart';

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

  Widget _fixedBar(BuildContext context, ColorScheme scheme) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 190),
        offset: hidden ? const Offset(0, 1) : Offset.zero,
        child: Material(
          color: scheme.surface,
          elevation: 4,
          child: SafeArea(
            top: false,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (collapsed)
                  IconButton(
                    tooltip: context.l10n.text('展开导航'),
                    onPressed: onExpand,
                    icon: _icon(index, scheme.primary, 24),
                  )
                else
                  for (var i = 0; i < _destinationCount; i++)
                    Expanded(
                      child: Semantics(
                        selected: index == i,
                        child: IconButton(
                          tooltip:
                              destinations?[i].label ??
                              context.l10n.text(_destinations[i]),
                          onPressed: () => onChanged(i),
                          icon: _icon(
                            i,
                            index == i
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            24,
                          ),
                        ),
                      ),
                    ),
                IconButton(
                  tooltip: context.l10n.text('搜索媒体'),
                  onPressed: onSearch,
                  icon: CoveDockIcon.search(color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final scheme = Theme.of(context).colorScheme;
    if (CoveCupertinoGeneralScope.maybeOf(context)?.bottomNavigationStyle ==
        AppBottomNavigationStyle.standard) {
      return _fixedBar(context, scheme);
    }
    final glass =
        CoveCupertinoGeneralScope.maybeOf(context)?.cupertinoGlassStyle !=
        CupertinoGlassStyle.none;
    final onMedia = glass && this.onMedia;
    final brightness = onMedia ? Brightness.dark : Theme.of(context).brightness;
    final accent = resolveCoveAccent(scheme.primary, brightness);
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
    final selectedInk = accent.primary;
    final mono = selectedInk == Colors.black || selectedInk == Colors.white;
    final idle = mono ? selectedInk.withValues(alpha: .70) : ink;
    final outline = onMedia
        ? CoveCupertinoColors.mediaFloatingBorder
        : brightness == Brightness.light
        ? (glass ? const Color(0x70FFFFFF) : const Color(0x1A000000))
        : const Color(0x38FFFFFF);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = screenWidth > 552 ? (screenWidth - 520) / 2 : 16.0;
    final height = math.max(56.0, prism.NavigationDock.heightOf(context));
    final orbSize = height;
    const searchGap = 10.0;
    final dockMaxWidth =
        screenWidth - horizontalInset * 2 - orbSize - searchGap;
    const lensInset = 16.0;
    final bottom = math.max(
      0.0,
      MediaQuery.viewPaddingOf(context).bottom + 13 - lensInset,
    );
    final reducedMotion = !CoveMotion.spatial(context);
    final liquid = prism.LiquidGlassScope.of(context);
    final inherited = prism.ColorScheme.of(context);
    final colors =
        (inherited.brightness == brightness
                ? inherited
                : prism.ColorScheme.fromSeed(
                    seedColor: selectedInk,
                    brightness: brightness,
                  ))
            .copyWith(
              brightness: brightness,
              onSurfaceVariant: idle,
              primary: selectedInk,
              onPrimary: accent.onPrimary,
            );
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
          width: collapsed ? orbSize : dockMaxWidth,
          height: collapsed ? orbSize : height,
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
                          glassSelection: glass,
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
          width: orbSize,
          height: orbSize,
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
