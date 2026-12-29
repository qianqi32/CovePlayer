import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/storage/app_font_store.dart';
import 'platform_interactions.dart';
import '../player/subtitle_playback_policy.dart';
import 'windows_window_controls.dart';

part 'desktop/cinema.dart';
part 'desktop/controls.dart';

const coveWindowsFontFamily = SubtitlePlaybackPolicy.fallbackFontFamily;

// Flutter 仅支持按平台筛选普通资源。动态字体族同时注册两个字重，避免遮蔽常规体。
Future<void> loadCoveFontWeights() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return;
  final loader = FontLoader(coveWindowsFontFamily)
    ..addFont(rootBundle.load(SubtitlePlaybackPolicy.fallbackFontAsset))
    ..addFont(rootBundle.load('assets/fonts/HarmonyOS_Sans_SC_Bold.ttf'));
  await loader.load();
}

abstract final class CoveWindowsFluentTokens {
  static const double titleBarHeight = 48;
  static const double windowControlWidth = 46;
  static const double paneOpenWidth = 220;
  static const double paneOpenMinWidth = 220;
  static const double paneOpenMaxWidth = 220;
  static const double paneCompactWidth = 0;
  static const double searchWidth = 356;
  static const double controlHeight = 32;
  static const double pageMaxWidth = 1520;
  static const double pageGutter = 24;
  static const double compactPageGutter = 18;
  static const double sectionRadius = 20;
  static const double cardRadius = 14;
  static const double heroRadius = 10;
  static const double popoverRadius = 12;
  static const double controlRadius = 999;
  static const double pillRadius = 999;
  static const BorderRadius sectionBorderRadius = BorderRadius.all(
    Radius.circular(sectionRadius),
  );

  static Color windowControlHover(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.05);

  static Color windowControlPressed(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.black.withValues(alpha: 0.09);

  static const Color windowCloseHover = Color(0xFFC42B1C);
  static const Color windowClosePressed = Color(0xFFA42619);

  static Color pageBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF06070A)
      : const Color(0xFFF2F2F5);

  static Color micaBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF06070A)
      : const Color(0xFFF2F2F5);

  static Color paneBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF141518)
      : const Color(0xFFE9EAEE);

  static Color contentSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF121316)
      : const Color(0xFFFFFFFF);

  static Color contentSurfaceSecondary(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF1B1C20)
      : const Color(0xFFF1F1F1);

  static Color elevatedHoverSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF24252A)
      : const Color(0xFFEAEAEA);

  static Color selectedPillSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.085)
      : const Color(0xFFEAEAEA);

  static Color selectedIndicatorColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFFE5E7EB)
      : const Color(0xFF1B1C20);

  static Color cardBorderColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.08)
      : const Color(0xFFEAEAEA);

  static Color chipSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.12)
      : const Color(0xFFEFEFEF);

  static Color glassSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xA814151A)
      : const Color(0xD6FFFFFF);

  static Color glassBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.black.withValues(alpha: 0.10);

  static Color keycapSurface(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF1B1C20)
      : const Color(0xFFFFFFFF);

  static Color keycapBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.16)
      : const Color(0xFFDCDCDC);

  static Color border(Brightness brightness) => Colors.transparent;

  static Color subtleBorder(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.08);

  static fluent.Typography typography(
    Brightness brightness, {
    String fontFamily = coveWindowsFontFamily,
  }) {
    final base = fluent.Typography.fromBrightness(brightness: brightness);
    TextStyle? style(
      TextStyle? source,
      double fontSize,
      double lineHeight,
      FontWeight weight,
    ) => source?.copyWith(
      fontFamily: fontFamily,
      fontSize: fontSize,
      height: lineHeight / fontSize,
      fontWeight: weight,
    );

    return fluent.Typography.raw(
      display: style(base.display, 48, 60, FontWeight.w600),
      titleLarge: style(base.titleLarge, 28, 36, FontWeight.w600),
      title: style(base.title, 24, 32, FontWeight.w600),
      subtitle: style(base.subtitle, 18, 24, FontWeight.w600),
      bodyLarge: style(base.bodyLarge, 16, 22, FontWeight.w400),
      bodyStrong: style(base.bodyStrong, 14, 20, FontWeight.w600),
      body: style(base.body, 14, 20, FontWeight.w400),
      caption: style(base.caption, 12, 16, FontWeight.w400),
    );
  }
}

class CoveWindowsWindowButton extends StatelessWidget {
  const CoveWindowsWindowButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.height = CoveWindowsFluentTokens.titleBarHeight,
    this.iconSize,
    this.destructive = false,
    this.darkSurface = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double height;
  final double? iconSize;
  final bool destructive;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final theme = fluent.FluentTheme.of(context);
    final hoverBackground = destructive
        ? CoveWindowsFluentTokens.windowCloseHover
        : CoveWindowsFluentTokens.windowControlHover(
            darkSurface ? Brightness.dark : theme.brightness,
          );
    final pressedBackground = destructive
        ? CoveWindowsFluentTokens.windowClosePressed
        : CoveWindowsFluentTokens.windowControlPressed(
            darkSurface ? Brightness.dark : theme.brightness,
          );
    return Semantics(
      button: true,
      label: label,
      child: fluent.Tooltip(
        message: label,
        child: SizedBox(
          width: CoveWindowsFluentTokens.windowControlWidth,
          height: height,
          child: fluent.IconButton(
            iconButtonMode: fluent.IconButtonMode.small,
            onPressed: onPressed,
            style: fluent.ButtonStyle(
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.isPressed) return pressedBackground;
                if (states.isHovered || states.isFocused) {
                  return hoverBackground;
                }
                return Colors.transparent;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (destructive &&
                    (states.isHovered ||
                        states.isFocused ||
                        states.isPressed)) {
                  return Colors.white;
                }
                if (darkSurface) return Colors.white;
                return theme.resources.textFillColorPrimary;
              }),
            ),
            icon: Icon(icon, size: iconSize),
          ),
        ),
      ),
    );
  }
}

/// Supplies the Fluent tokens used by Windows-only Cove UI primitives while
/// keeping the surrounding Material color mode in sync with the app setting.
class CoveWindowsFluentTheme extends StatelessWidget {
  const CoveWindowsFluentTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final materialTheme = Theme.of(context);
    final brightness = materialTheme.brightness;
    final fontFamily =
        materialTheme.textTheme.bodyMedium?.fontFamily == AppFontRuntime.family
        ? AppFontRuntime.family
        : coveWindowsFontFamily;
    final pageBackground = CoveWindowsFluentTokens.pageBackground(brightness);
    final micaBackground = CoveWindowsFluentTokens.micaBackground(brightness);
    final paneBackground = CoveWindowsFluentTokens.paneBackground(brightness);
    final contentSurface = CoveWindowsFluentTokens.contentSurface(brightness);
    final contentSurfaceSecondary =
        CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
    final border = CoveWindowsFluentTokens.border(brightness);
    final windowsMaterialTheme = materialTheme.copyWith(
      scaffoldBackgroundColor: pageBackground,
      colorScheme: materialTheme.colorScheme.copyWith(
        primary: brightness == Brightness.dark
            ? Colors.white
            : const Color(0xFF111114),
        onPrimary: brightness == Brightness.dark ? Colors.black : Colors.white,
        secondary: brightness == Brightness.dark ? Colors.white : Colors.black,
        secondaryContainer: brightness == Brightness.dark
            ? Colors.white
            : Colors.black,
        onSecondaryContainer: brightness == Brightness.dark
            ? Colors.black
            : Colors.white,
        surface: pageBackground,
        surfaceContainerLowest: micaBackground,
        surfaceContainerLow: contentSurface,
        surfaceContainer: contentSurface,
        surfaceContainerHigh: contentSurfaceSecondary,
        surfaceContainerHighest: contentSurfaceSecondary,
        outlineVariant: border,
      ),
      textTheme: materialTheme.textTheme.apply(fontFamily: fontFamily),
      primaryTextTheme: materialTheme.primaryTextTheme.apply(
        fontFamily: fontFamily,
      ),
    );
    final fluentTypography = CoveWindowsFluentTokens.typography(
      brightness,
      fontFamily: fontFamily,
    );
    return Theme(
      data: windowsMaterialTheme,
      child: fluent.FluentTheme(
        data: fluent.FluentThemeData(
          brightness: brightness,
          accentColor: fluent.Colors.grey.toAccentColor(),
          fontFamily: fontFamily,
          typography: fluentTypography,
          visualDensity: fluent.VisualDensity.standard,
          scaffoldBackgroundColor: pageBackground,
          micaBackgroundColor: micaBackground,
          acrylicBackgroundColor: CoveWindowsFluentTokens.glassSurface(
            brightness,
          ),
          cardColor: contentSurface,
          navigationPaneTheme: fluent.NavigationPaneThemeData(
            backgroundColor: paneBackground,
            overlayBackgroundColor: paneBackground,
            headerPadding: EdgeInsetsDirectional.zero,
            iconPadding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 0),
            labelPadding: const EdgeInsetsDirectional.only(start: 2),
            selectedTextStyle: WidgetStatePropertyAll(
              fluentTypography.body?.copyWith(fontWeight: FontWeight.w600),
            ),
            unselectedTextStyle: WidgetStatePropertyAll(fluentTypography.body),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Lightweight frosted cinema glass container for Windows desktop overlays,
/// search pills, hero buttons, and floating popovers.
class CoveWindowsGlassSurface extends StatelessWidget {
  const CoveWindowsGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveWindowsFluentTokens.cardRadius),
    ),
    this.padding,
    this.blur = 18,
    this.enableBlur = true,
    this.color,
    this.borderColor,
    this.borderWidth = 0,
    this.shadows,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final bool enableBlur;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final fill = color ?? CoveWindowsFluentTokens.glassSurface(brightness);
    final border =
        borderColor ?? CoveWindowsFluentTokens.glassBorder(brightness);
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        border: borderWidth > 0
            ? Border.all(color: border, width: borderWidth)
            : null,
        boxShadow: shadows,
      ),
      child: child,
    );
    if (!enableBlur || blur <= 0) {
      return ClipRRect(borderRadius: borderRadius, child: inner);
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: inner,
      ),
    );
  }
}

class CoveWindowsMenuItem {
  const CoveWindowsMenuItem({
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.separatorBefore = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool destructive;
  final bool separatorBefore;
}

/// Adds a native Windows context menu without exposing Flyout controllers to
/// business pages. Other platforms keep the supplied child unchanged.
class CoveWindowsContextFlyout extends StatefulWidget {
  const CoveWindowsContextFlyout({
    super.key,
    required this.child,
    required this.items,
  });

  final Widget child;
  final List<CoveWindowsMenuItem> items;

  @override
  State<CoveWindowsContextFlyout> createState() =>
      _CoveWindowsContextFlyoutState();
}

class _CoveWindowsContextFlyoutState extends State<CoveWindowsContextFlyout> {
  final _controller = fluent.FlyoutController();
  late final FocusNode _focusNode;
  late final VoidCallback _focusedContextMenu;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'Windows context menu target');
    _focusedContextMenu = _showMenu;
  }

  @override
  void dispose() {
    CoveWindowsWindowControls.unregisterFocusedContextMenu(_focusedContextMenu);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _showMenu({Offset? position}) {
    if (_controller.isOpen || widget.items.isEmpty) return;
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        position: position,
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: fluent.MenuFlyout(
              items: [
                for (final item in widget.items) ...[
                  if (item.separatorBefore) const fluent.MenuFlyoutSeparator(),
                  fluent.MenuFlyoutItem(
                    leading: item.icon == null
                        ? null
                        : Icon(
                            item.icon,
                            color: item.destructive ? Colors.red : null,
                          ),
                    text: Text(
                      item.label,
                      style: item.destructive
                          ? const TextStyle(color: Colors.red)
                          : null,
                    ),
                    selected: item.selected,
                    onPressed: item.onPressed,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _handleKeyboard(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final isContextMenuKey = event.logicalKey == LogicalKeyboardKey.contextMenu;
    final isShiftF10 =
        event.logicalKey == LogicalKeyboardKey.f10 &&
        HardwareKeyboard.instance.isShiftPressed;
    if (!isContextMenuKey && !isShiftF10) return KeyEventResult.ignored;
    _showMenu();
    return KeyEventResult.handled;
  }

  void _handleFocusChange(bool focused) {
    if (focused) {
      CoveWindowsWindowControls.registerFocusedContextMenu(_focusedContextMenu);
    } else {
      CoveWindowsWindowControls.unregisterFocusedContextMenu(
        _focusedContextMenu,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isWindowsDesktop) return widget.child;
    return CoveWindowsFluentTheme(
      child: fluent.FlyoutTarget(
        controller: _controller,
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: _handleKeyboard,
          onFocusChange: _handleFocusChange,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _focusNode.requestFocus(),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTapDown: (details) {
                final overlay = Navigator.of(context).overlay?.context
                    .findRenderObject();
                final position = overlay is RenderBox && overlay.hasSize
                    ? overlay.globalToLocal(details.globalPosition)
                    : null;
                _showMenu(position: position);
              },
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
