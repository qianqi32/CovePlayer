import 'cove_localizations.dart';
import '../ui/shape.dart';

import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show
        Divider,
        Material,
        MaterialType,
        Theme,
        TextFormField,
        InputDecoration,
        InputBorder;
import 'package:flutter/rendering.dart'
    show RenderPointerListener, RenderRepaintBoundary;

import 'cove_motion.dart';
import 'cove_cupertino_scope.dart';
import 'device_capabilities.dart';
import 'device_layout.dart';
import '../core/storage/app_preferences.dart';
import '../ui/apple_material.dart';
import '../ui/cove_cupertino_icons.dart';
import '../ui/apple_theme.dart';
import '../ui/color.dart';
import '../ui/surface.dart';
import '../ui/typography.dart';

export 'cove_cupertino_scope.dart';

/// Cupertino 页面只允许使用这三种骨架角色。
enum CoveCupertinoPageRole { root, standard, immersive }

enum CoveCupertinoFloatingSurfaceStyle { neutral, onMedia }

abstract final class CoveCupertinoLayout {
  static bool usesAndroidStyle(BuildContext context) =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool isTablet(BuildContext context) => DeviceLayout.isTablet(context);

  static bool isAndroidPad(BuildContext context) =>
      usesAndroidStyle(context) && isTablet(context);

  static bool isTabletLandscape(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return isTablet(context) && size.width > size.height && size.width >= 840;
  }

  static double pageHorizontalInset(BuildContext context) {
    if (!isAndroidPad(context)) return CoveCupertinoTokens.pageHorizontalInset;
    final size = MediaQuery.sizeOf(context);
    return size.width >= 960 && size.width > size.height ? 24 : 20;
  }

  static double navigationWidth(BuildContext context) =>
      (384 * MediaQuery.textScalerOf(context).scale(1)).clamp(384.0, 410.0);

  static double headerSideWidth(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return topNavigation(context)
        ? (width - navigationWidth(context)) / 2 -
              pageHorizontalInset(context) -
              12
        : width * .72;
  }

  static double bottomClearance(BuildContext context) =>
      MediaQuery.viewPaddingOf(context).bottom +
      (topNavigation(context)
          ? CoveCupertinoTokens.pageBottomInset
          : CoveCupertinoTokens.rootNavigationClearance);

  static bool usesAndroidPhoneLayout(BuildContext context) =>
      usesAndroidStyle(context) && !isTablet(context);

  static bool topNavigation(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (CoveCupertinoGeneralScope.maybeOf(context)
            ?.cupertinoLandscapeMenuBottom ==
        true) {
      return false;
    }
    if (usesAndroidStyle(context)) return isTabletLandscape(context);
    return isTablet(context) && size.width >= 960 && size.width > size.height;
  }

  static double heroHeight(BuildContext context, {bool detail = false}) {
    final size = MediaQuery.sizeOf(context);
    if (!isTablet(context)) {
      // Capy portrait baseline: roughly 42% of the available screen height.
      // Keep detail art slightly taller without shrinking the home hero.
      return (size.height * (detail ? .48 : .42)).clamp(
        detail ? 360.0 : 340.0,
        detail ? 520.0 : 500.0,
      );
    }
    if (isAndroidPad(context) && size.width > size.height) {
      return detail
          ? (size.height * .72).clamp(420.0, 620.0)
          : (size.height * .68).clamp(440.0, 620.0);
    }
    return (size.height * (size.width > size.height ? .74 : .60)).clamp(
      400.0,
      760.0,
    );
  }
}

/// Cupertino 组件的稳定几何与动效参数。
abstract final class CoveCupertinoTokens {
  static const pageHorizontalInset = 16.0;
  static const compactPageInset = 16.0;
  static const pageTopInset = 4.0;
  static const pageBottomInset = 20.0;
  // 悬浮 Dock 会覆盖滚动内容，根页面末端需要留出完整的触控高度。
  static const rootNavigationClearance = 112.0;

  static const navigationBarHeight = 40.0;
  static const controlSize = 40.0;
  static const controlIconSize = 19.0;
  static const rowIconSize = 26.0;
  static const groupContentInset = 16.0;
  static const formFieldRadius = CoveCorner.sm;
  static const formFieldVerticalInset = 7.0;
  static const formFieldSpacing = 12.0;

  static const posterCardWidth = 100.0;
  static const posterCardSpacing = 10.0;
  static const posterAspectRatio = 2 / 3;
  static const landscapeCardWidth = 156.0;
  static const landscapeAspectRatio = 16 / 9;

  // iOS 26 精致超椭圆圆角比例：海报错落有致、分组卡片收紧不显臃肿。
  static const posterRadius = CoveCorner.md;
  static const thumbnailRadius = CoveCorner.md;
  static const groupRadius = CoveCorner.md;
  static const floatingControlRadius = 20.0;
  static const floatingPillRadius = CoveCorner.full;
  static const floatingNavigationRadius = 28.0;
  static const modalRadius = 28.0;
  static const anchoredMenuWidth = 216.0;
  static const anchoredMenuRowHeight = 40.0;
  static const anchoredMenuRadius = CoveCorner.lg;
  static const anchoredMenuHorizontalInset = 8.0;
  static const anchoredMenuVerticalInset = 6.0;
  static const anchoredMenuDuration = CoveMotion.release;

  static const dockHeight = 62.0;
  static const dockTabHeight = 54.0;
  static const dockSearchSize = 56.0;
  static const dockBottomInset = 10.0;

  static const immediateDuration = Duration(milliseconds: 140);
  static const stateDuration = Duration(milliseconds: 180);
  static const transitionDuration = Duration(milliseconds: 280);

  static const overlayBlur = 22.0;
  static const overlayShadow = BoxShadow(
    color: Color(0x16000000),
    blurRadius: 16,
    offset: Offset(0, 5),
  );
}

/// 页面与控件只能通过这些语义颜色建立层级。
abstract final class CoveCupertinoColors {
  static const pageBackground = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFF2F2F7),
    darkColor: Color(0xFF060608),
  );
  static const floatingSurface = CupertinoDynamicColor.withBrightness(
    color: Color(0x9EFFFFFF),
    darkColor: Color(0x8C23252A),
  );
  static const floatingBorder = CupertinoDynamicColor.withBrightness(
    color: Color(0xD6FFFFFF),
    darkColor: Color(0x3DFFFFFF),
  );
  static const mediaFloatingSurface = Color(0x9616181D);
  static const mediaFloatingBorder = Color(0x2EFFFFFF);
  static const mediaFloatingInk = Color(0xFFF3F2F0);

  /// 玻璃 tint/backer 在亮暗两种外观下的固定调性。暗色黑主导但压低 alpha，
  /// 让 Dock 背后的页面颜色透出来——Capy 的玻璃读起来是"有色雾"而非黑板。
  static const glassTintLight = Color(0x5CFFFFFF);
  static const glassTintDark = Color(0x4D101014);
  static const glassBackerLight = Color(0x12FFFFFF);
  static const glassBackerDark = Color(0x33000000);

  static Color hairline(BuildContext context) =>
      Theme.of(context).colorScheme.coveHairline;

  static Color baseBackground(BuildContext context) =>
      CoveSurfaceScope.maybeOf(context) != null
      ? CoveSurfaceLevel.page.colorOf(Theme.of(context).colorScheme)
      : pageBackground.resolveFrom(context);

  static Color background(BuildContext context) {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    if (preferences?.cupertinoBackgroundStyle ==
        CupertinoBackgroundStyle.dynamicColor) {
      return CoveCupertinoGeneralScope.artworkOf(context)?.color ??
          baseBackground(context);
    }
    return baseBackground(context);
  }

  static Color groupedSurface(BuildContext context) {
    final level = CoveSurfaceScope.maybeOf(context);
    if (level != null) return level.next.colorOf(Theme.of(context).colorScheme);
    return CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
  }

  static Color controlAccent(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.primary
      : CupertinoColors.label.resolveFrom(context);

  static Color selectionAccent(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.primary
      : CupertinoColors.activeBlue.resolveFrom(context);

  static Color primaryText(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.onSurface
      : CupertinoColors.label.resolveFrom(context);

  static Color secondaryText(BuildContext context) =>
      CoveCupertinoLayout.usesAndroidStyle(context)
      ? Theme.of(context).colorScheme.onSurfaceVariant
      : CupertinoColors.secondaryLabel.resolveFrom(context);
}

/// 分栏设置由外层统一铺底，避免每个嵌入页面重复绘制独立的背景渐变。
class CoveSettingsSplitSurface extends InheritedWidget {
  const CoveSettingsSplitSurface({super.key, required super.child});

  @override
  bool updateShouldNotify(CoveSettingsSplitSurface oldWidget) => false;
}

class CoveCupertinoBackdrop extends StatelessWidget {
  const CoveCupertinoBackdrop({
    super.key,
    this.color,
    this.heroTint,
    this.image,
  });
  final ImageProvider? image;
  final Color? color;

  /// Hero 取色浓色：非空时背景改为自顶部向下沉入页面底色的长渐变
  /// （Capy 首页的"环境色雾"），整页沉浸而非灰底。
  final Color? heroTint;

  @override
  Widget build(BuildContext context) {
    final background = color ?? CoveCupertinoColors.background(context);
    if (heroTint == null &&
        image == null &&
        context
                .dependOnInheritedWidgetOfExactType<
                  CoveSettingsSplitSurface
                >() !=
            null) {
      return ColoredBox(color: background);
    }
    final style = CoveCupertinoGeneralScope.maybeOf(context)
        ?.cupertinoBackgroundStyle;
    final artwork = CoveCupertinoGeneralScope.artworkOf(context);
    if (heroTint != null) {
      final base = CoveCupertinoColors.baseBackground(context);
      final tint = heroTint!;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .48, 1],
            colors: [tint, Color.lerp(tint, base, .55)!, base],
          ),
        ),
      );
    }
    if (style == CupertinoBackgroundStyle.artwork &&
        !MediaQuery.highContrastOf(context)) {
      final provider = image ?? artwork?.image;
      final dark = Theme.of(context).brightness == Brightness.dark;
      final accent = Theme.of(context).colorScheme.primary;
      return RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: background),
            if (provider != null &&
                !DeviceCapabilities.prefersReducedEffects) ...[
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: 48,
                  sigmaY: 48,
                  tileMode: TileMode.clamp,
                ),
                child: Image(
                  image: provider,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
              ColoredBox(color: background.withValues(alpha: dark ? .91 : .83)),
            ],
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withValues(alpha: dark ? .045 : .075),
                    background.withValues(alpha: .18),
                    const Color(0xFFFFAB7A)
                        .withValues(alpha: dark ? .035 : .07),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (style == CupertinoBackgroundStyle.dynamicColor &&
        artwork?.color != null) {
      // Hero 取色的长渐变：颜色在近半页保持可感知，再缓慢沉入页面底色。
      final base = CoveCupertinoColors.baseBackground(context);
      final tint = artwork!.color!;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .48, 1],
            colors: [tint, Color.lerp(tint, base, .55)!, base],
          ),
        ),
      );
    }
    return ColoredBox(
      color: style == CupertinoBackgroundStyle.defaultColor
          ? CoveCupertinoColors.baseBackground(context)
          : background,
    );
  }
}

/// 文本角色固定字号、字重和字距，颜色仍由当前主题解析。
abstract final class CoveCupertinoTypography {
  static double navigationBarHeight(BuildContext context) => math.max(
    CoveCupertinoTokens.navigationBarHeight,
    MediaQuery.textScalerOf(context).scale(CoveTextStyle.headline.size) *
            CoveTextStyle.headline.leading /
            CoveTextStyle.headline.size +
        4,
  );

  static TextStyle rootTitle(BuildContext context) =>
      (CoveCupertinoLayout.usesAndroidStyle(context)
              ? CoveTextStyle.largeTitle
              : CoveTextStyle.title1)
          .of(context)
          .copyWith(
            fontWeight: FontWeight.w600,
            color: CoveCupertinoColors.primaryText(context),
          );

  static TextStyle navigationTitle(BuildContext context) => CoveTextStyle
      .headline
      .of(context, emphasized: true)
      .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle sectionTitle(BuildContext context) => CoveTextStyle.headline
      .of(context, emphasized: true)
      .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle settingsTitle(BuildContext context) => CoveTextStyle.callout
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurface);

  static TextStyle settingsValue(BuildContext context) => CoveTextStyle.callout
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  static TextStyle settingsDescription(BuildContext context) => CoveTextStyle
      .footnote
      .of(context)
      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  static TextStyle body(BuildContext context) =>
      (AppleMediaTypographyScope.contains(context)
              ? CoveTextStyle.caption1
              : CoveTextStyle.subheadline)
          .of(context, emphasized: AppleMediaTypographyScope.contains(context))
          .copyWith(color: CoveCupertinoColors.primaryText(context));

  static TextStyle metadata(BuildContext context) =>
      (AppleMediaTypographyScope.contains(context)
              ? CoveTextStyle.caption2
              : CoveTextStyle.caption1)
          .of(context)
          .copyWith(
            color: CoveCupertinoColors.secondaryText(context),
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          );

  static TextStyle status(BuildContext context) => CoveTextStyle.footnote
      .of(context)
      .copyWith(color: CoveCupertinoColors.secondaryText(context));
}

/// 旧页面与新 Apple 展示层共享同一套浮层材质和降级策略。
class CoveCupertinoMaterialSurface extends StatelessWidget {
  const CoveCupertinoMaterialSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    required this.fallbackColor,
    required this.borderColor,
    this.liquid = true,
    this.frostedFallback = false,
    this.elevated = false,
    this.allowLargeCorners = false,
    this.blur = CoveCupertinoTokens.overlayBlur,
    this.brightness,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color fallbackColor;
  final Color borderColor;
  final bool liquid;
  final bool frostedFallback;
  final bool elevated;
  final bool allowLargeCorners;
  final double blur;
  final Brightness? brightness;

  @override
  Widget build(BuildContext context) => AppleMaterialSurface(
    role: 'cupertino-floating',
    borderRadius: borderRadius,
    fillColor: fallbackColor,
    borderColor: borderColor,
    allowLiquid: liquid,
    forceSolid: !liquid && !frostedFallback,
    elevated: elevated,
    allowLargeCorners: allowLargeCorners,
    blur: blur,
    brightness: brightness,
    child: child,
  );
}

/// 普通内容保持平面；该表面只用于悬浮导航与悬浮操作。
class CoveCupertinoFloatingSurface extends StatelessWidget {
  const CoveCupertinoFloatingSurface({
    super.key,
    required this.child,
    this.shape = BoxShape.rectangle,
    this.style = CoveCupertinoFloatingSurfaceStyle.neutral,
    this.allowLargeCorners = false,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.floatingControlRadius),
    ),
  });

  final Widget child;
  final BoxShape shape;
  final CoveCupertinoFloatingSurfaceStyle style;
  final bool allowLargeCorners;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final onMedia = style == CoveCupertinoFloatingSurfaceStyle.onMedia;
    if (shape == BoxShape.circle && prism.GooSurface.of(context)) {
      return prism.ElasticPress(child: prism.GooPane(child: child));
    }
    final radius = shape == BoxShape.circle
        ? BorderRadius.circular(CoveCupertinoTokens.controlSize / 2)
        : borderRadius;
    return CoveCupertinoMaterialSurface(
      borderRadius: radius,
      fallbackColor: onMedia
          ? CoveCupertinoColors.mediaFloatingSurface
          : CoveCupertinoColors.floatingSurface.resolveFrom(context),
      borderColor: onMedia
          ? CoveCupertinoColors.mediaFloatingBorder
          : CoveCupertinoColors.floatingBorder.resolveFrom(context),
      liquid: true,
      frostedFallback: true,
      elevated: true,
      brightness: onMedia ? Brightness.dark : null,
      allowLargeCorners: allowLargeCorners,
      child: child,
    );
  }
}

class CoveCupertinoGlassGroup extends StatelessWidget {
  const CoveCupertinoGlassGroup({
    super.key,
    required this.child,
    this.onMedia = false,
  });
  final Widget child;
  final bool onMedia;

  @override
  Widget build(BuildContext context) {
    if (!prism.LiquidGlassScope.of(context)) return child;
    final scheme = prism.ColorScheme.of(context);
    return prism.LiquidGlassGroup(
      child: prism.GooSurface(
        color: scheme.surfaceContainer,
        glass: prism.LiquidGlassStyle.regular(scheme)
            .copyWith(tint: onMedia ? const Color(0x2416181D) : null),
        child: child,
      ),
    );
  }
}

class CoveCupertinoAnchoredMenuItem<T> {
  const CoveCupertinoAnchoredMenuItem({
    this.key,
    required this.value,
    required this.label,
    this.detail,
    this.labelLines = 1,
    this.icon,
    this.leading,
    this.selected,
    this.enabled = true,
    this.destructive = false,
    this.separatorBefore = false,
    this.children,
    this.submenuTitle,
    this.useCircleCheckmark = false,
  });

  final Key? key;
  final T value;
  final String label;
  final String? detail;
  final int labelLines;
  final IconData? icon;
  final Widget? leading;
  final bool? selected;
  final bool enabled;
  final bool destructive;
  final bool separatorBefore;
  final List<CoveCupertinoAnchoredMenuItem<T>>? children;
  final String? submenuTitle;
  final bool useCircleCheckmark;

  bool get hasSubmenu => children != null && children!.isNotEmpty;
}

class CoveCupertinoMenuAnchor extends StatefulWidget {
  const CoveCupertinoMenuAnchor({
    super.key,
    required this.builder,
    this.enabled = true,
    this.onPointerOpen,
  });

  final WidgetBuilder builder;
  final bool enabled;
  final ValueChanged<BuildContext>? onPointerOpen;

  @override
  State<CoveCupertinoMenuAnchor> createState() =>
      _CoveCupertinoMenuAnchorState();
}

class _CoveCupertinoMenuAnchorState extends State<CoveCupertinoMenuAnchor> {
  final _boundaryKey = GlobalKey();
  bool _hidden = false;
  bool _busy = false;
  PointerDownEvent? _pointerDown;
  prism.AnchoredPopupRoute<void>? route;
  bool _moved = false;

  void _carry(Offset position, {bool release = false}) {
    final down = _pointerDown;
    if (down == null) return;
    final slop = computeHitSlop(
      down.kind,
      MediaQuery.maybeGestureSettingsOf(context),
    );
    _moved = _moved || (position - down.position).distance > slop;
    if (_moved) {
      if (release) {
        route?.carryRelease(position);
      } else {
        route?.carryMove(position);
      }
    }
  }

  void capture(ValueNotifier<ui.Image?> snapshot) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || route?.isCurrent != true) return;
      final boundary = _boundaryKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return;
      snapshot.value = prism.LiquidGlass.withoutPanes(
        () => boundary.toImageSync(
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
        ),
      );
      setState(() => _hidden = true);
    });
  }

  void reveal() {
    _busy = false;
    if (mounted && _hidden) setState(() => _hidden = false);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _boundaryKey,
    child: Opacity(
      opacity: _hidden ? 0 : 1,
      child: Builder(
        builder: (anchorContext) {
          final child = widget.builder(anchorContext);
          if (!widget.enabled || widget.onPointerOpen == null) return child;
          return Listener(
            onPointerDown: (event) {
              _pointerDown = event;
              _moved = false;
            },
            onPointerCancel: (event) {
              if (_pointerDown?.pointer == event.pointer) route?.carryCancel();
            },
            child: RawGestureDetector(
              excludeFromSemantics: true,
              gestures: {
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      LongPressGestureRecognizer
                    >(
                      () => LongPressGestureRecognizer(duration: Duration.zero),
                      (recognizer) {
                        recognizer.onLongPressStart = (_) {
                          if (!_busy) widget.onPointerOpen?.call(anchorContext);
                        };
                        recognizer.onLongPressMoveUpdate = (details) =>
                            _carry(details.globalPosition);
                        recognizer.onLongPressEnd = (details) =>
                            _carry(details.globalPosition, release: true);
                      },
                    ),
              },
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

List<prism.PopupMenuItem> covePopupItems<T>(
  BuildContext context,
  List<CoveCupertinoAnchoredMenuItem<T>> items,
  ValueChanged<T> onSelected,
) {
  prism.PopupMenuItem convert(CoveCupertinoAnchoredMenuItem<T> item) =>
      prism.PopupMenuItem(
        rowKey: item.key,
        label: item.label,
        labelLines: item.labelLines,
        detail: item.detail,
        leading: item.leading ?? (item.icon == null ? null : Icon(item.icon)),
        danger: item.destructive,
        checked: item.selected,
        checkmark: item.useCircleCheckmark
            ? Icon(
                CupertinoIcons.check_mark_circled_solid,
                color: Theme.of(context).colorScheme.primary,
                size: 19,
              )
            : null,
        section: item.separatorBefore ? const prism.PopupMenuSection() : null,
        subItems: item.enabled && item.hasSubmenu
            ? item.children!.map(convert).toList()
            : const [],
        onPressed: item.enabled ? () => onSelected(item.value) : null,
      );
  return items.map(convert).toList();
}

Future<T?> showCoveCupertinoAnchoredMenu<T>(
  BuildContext context, {
  BuildContext? anchorContext,
  Rect? anchorRect,
  required String barrierLabel,
  required List<CoveCupertinoAnchoredMenuItem<T>> items,
  bool onMedia = false,
}) async {
  assert((anchorContext == null) != (anchorRect == null));
  if (items.isEmpty) return null;
  final navigator = prism.sheetNavigatorOf(context);
  final overlay = navigator.overlay?.context.findRenderObject();
  if (overlay is! RenderBox) return null;
  final source = anchorContext?.findRenderObject();
  final anchor = anchorContext
      ?.findAncestorStateOfType<_CoveCupertinoMenuAnchorState>();
  if (anchor?._busy == true) return null;
  Rect? position() {
    if (anchorRect != null) {
      return overlay.globalToLocal(anchorRect.topLeft) & anchorRect.size;
    }
    if (source is! RenderBox || !source.attached || !source.hasSize) {
      return null;
    }
    return MatrixUtils.transformRect(
      source.getTransformTo(overlay),
      Offset.zero & source.size,
    );
  }

  if (position() == null) return null;
  T? selected;
  final menu = prism.PopupMenu(
    items: covePopupItems(context, items, (value) => selected = value),
  );
  final snapshot = anchor != null && CoveMotion.spatial(context)
      ? ValueNotifier<ui.Image?>(null)
      : null;
  final route = prism.AnchoredPopupRoute<void>(
    anchorOf: position,
    sourceImage: snapshot,
    sourceColor: prism.SurfaceLevel.floatingOf(prism.ColorScheme.of(context))
        .colorOf(prism.ColorScheme.of(context)),
    placement: anchorRect == null
        ? prism.PopupPlacement.overAnchorEnd
        : prism.PopupPlacement.belowPoint,
    elevated: prism.ElevatedSurfaceTheme.isIn(context),
    barrierLabel: barrierLabel,
    builder: (context) =>
        onMedia && Theme.of(context).brightness == Brightness.light
        ? prism.Theme(
            data: prism.ThemeData(brightness: Brightness.dark),
            child: menu,
          )
        : menu,
  );
  anchor?._busy = true;
  anchor?.route = route;
  try {
    final down = anchor?._pointerDown;
    final listener = navigator.context.findRenderObject();
    if (down != null && listener is RenderPointerListener) {
      listener.onPointerCancel?.call(PointerCancelEvent(pointer: down.pointer));
    }
    final closed = navigator.push(route);
    if (snapshot != null) anchor!.capture(snapshot);
    await closed;
    await route.completed;
    return selected;
  } finally {
    anchor?.route = null;
    anchor?.reveal();
    snapshot?.value?.dispose();
    snapshot?.dispose();
  }
}

/// 播放器与其他深色场景共用的轻量玻璃菜单。
///
/// 面板统一经 [CoveCupertinoMaterialSurface] 渲染：支持 shader 的
/// Android 走玻璃，其余走同色磨砂/实底；内容行由调用方自行描述。
Future<T?> showCoveCupertinoGlassMenu<T>({
  required BuildContext context,
  BuildContext? anchorContext,
  RelativeRect? position,
  BoxConstraints constraints = const BoxConstraints(
    minWidth: 150,
    maxWidth: 320,
  ),
  Color fallbackColor = const Color(0xF01D1D20),
  Color borderColor = const Color(0x24FFFFFF),
  double radius = 18,
  bool fitToContent = false,
  required WidgetBuilder builder,
}) {
  assert((anchorContext == null) != (position == null));
  final navigator = prism.sheetNavigatorOf(context);
  final overlay = navigator.overlay?.context.findRenderObject();
  if (overlay is! RenderBox || !overlay.hasSize) return Future.value();
  final anchor = anchorContext?.findRenderObject();
  Rect? anchorOf() {
    if (position != null) return position.toRect(Offset.zero & overlay.size);
    if (anchor is! RenderBox || !anchor.attached || !anchor.hasSize) {
      return null;
    }
    return MatrixUtils.transformRect(
      anchor.getTransformTo(overlay),
      Offset.zero & anchor.size,
    );
  }

  if (anchorOf() == null) return Future.value();
  return navigator.push(
    prism.AnchoredPopupRoute<T>(
      anchorOf: anchorOf,
      placement: prism.PopupPlacement.belowPoint,
      elevated: prism.ElevatedSurfaceTheme.isIn(context),
      barrierLabel: context.l10n.text('关闭菜单'),
      builder: (overlayContext) => ConstrainedBox(
        constraints: constraints,
        child: CoveCupertinoMaterialSurface(
          borderRadius: BorderRadius.circular(radius),
          fallbackColor: fallbackColor,
          borderColor: borderColor,
          liquid: true,
          frostedFallback: true,
          elevated: true,
          blur: 16,
          child: Material(
            type: MaterialType.transparency,
            child: fitToContent
                ? builder(overlayContext)
                : SizedBox(
                    width: constraints.maxWidth,
                    child: builder(overlayContext),
                  ),
          ),
        ),
      ),
    ),
  );
}

/// 菜单行/列的统一分隔线。
class CoveCupertinoMenuDivider extends StatelessWidget {
  const CoveCupertinoMenuDivider({super.key, this.inset = 12});

  final double inset;

  @override
  Widget build(BuildContext context) => Container(
    height: .5,
    margin: EdgeInsets.symmetric(horizontal: inset),
    color: Theme.of(context).colorScheme.coveHairline,
  );
}

/// 玻璃菜单的通用行容器：统一最小高度与按压语义，内容自由组合。
class CoveCupertinoGlassMenuRow extends StatelessWidget {
  const CoveCupertinoGlassMenuRow({
    super.key,
    required this.child,
    this.onPressed,
    this.onLongPress,
    this.enabled = true,
    this.minHeight = 40,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: child,
    );
    if (!enabled || (onPressed == null && onLongPress == null)) {
      return Opacity(opacity: enabled ? 1 : .45, child: row);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      onLongPress: onLongPress,
      child: row,
    );
  }
}

class CovePinnedHeader extends StatelessWidget {
  const CovePinnedHeader({
    super.key,
    required this.header,
    required this.child,
  });

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = CoveCupertinoColors.background(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 10,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [color, color.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CoveCupertinoInputRow extends StatelessWidget {
  const CoveCupertinoInputRow({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    this.placeholder,
    this.obscureText = false,
    this.keyboardType,
    this.suffix,
    this.onChanged,
  });

  final ValueChanged<String>? onChanged;
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String? placeholder;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => CoveCupertinoInsetFieldRow(
    label: label,
    labelWidth: keyboardType == TextInputType.number ? 116 : 86,
    child: CupertinoTextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      cursorOpacityAnimates: false,
      placeholder: placeholder,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: keyboardType,
      decoration: null,
      padding: const EdgeInsets.symmetric(vertical: 8),
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(context),
      suffix: suffix,
    ),
  );
}

class CoveCupertinoInsetFieldRow extends StatelessWidget {
  const CoveCupertinoInsetFieldRow({
    super.key,
    this.labelWidth = 86,
    required this.label,
    required this.child,
  });

  final String label;
  final double labelWidth;
  final Widget child;

  static TextStyle placeholderStyle(BuildContext context) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: CupertinoColors.tertiaryLabel.resolveFrom(context),
  );

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(16) > 19;
          final title = Text(
            label,
            style: CoveCupertinoTypography.settingsTitle(context).copyWith(
              fontSize: 15.5,
              fontWeight: FontWeight.w400,
            ),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [const SizedBox(height: 4), title, child],
            );
          }
          return Row(
            children: [
              SizedBox(width: labelWidth, child: title),
              const SizedBox(width: 8),
              Expanded(child: child),
            ],
          );
        },
      ),
    ),
  );
}

class CoveCupertinoFormField extends StatelessWidget {
  const CoveCupertinoFormField({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.keyboardType,
    this.obscureText = false,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.enabled = true,
    this.maxLength,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enableSuggestions;
  final bool autocorrect;
  final bool enabled;
  final int? maxLength;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(
          label,
          style: CoveCupertinoTypography.settingsDescription(context),
        ),
      ),
      Container(
        decoration: ShapeDecoration(
          color: CoveCupertinoColors.groupedSurface(context),
          shape: CoveShape.md,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: CoveCupertinoTokens.controlSize,
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(
                  right: suffix == null ? 0 : CoveCupertinoTokens.controlSize,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: TextFormField(
                    controller: controller,
                    style: CoveCupertinoTypography.settingsTitle(context),
                    keyboardType: keyboardType,
                    obscureText: obscureText,
                    enableSuggestions:
                        enableSuggestions &&
                        !obscureText &&
                        keyboardType != TextInputType.url,
                    autocorrect:
                        autocorrect &&
                        !obscureText &&
                        keyboardType != TextInputType.url,
                    enableIMEPersonalizedLearning: false,
                    enabled: enabled,
                    maxLength: maxLength,
                    onChanged: onChanged,
                    onFieldSubmitted: onSubmitted,
                    validator: validator,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      filled: false,
                      hintText: placeholder,
                      hintStyle: CoveCupertinoTypography.settingsDescription(
                        context,
                      ),
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: CoveCupertinoTokens.groupContentInset,
                        vertical: CoveCupertinoTokens.formFieldVerticalInset,
                      ),
                    ),
                  ),
                ),
              ),
              if (suffix != null)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox.square(
                      dimension: CoveCupertinoTokens.controlSize,
                      child: Center(child: suffix),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class CoveCupertinoSelectionBadge extends StatelessWidget {
  const CoveCupertinoSelectionBadge({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
        child: Icon(
          CupertinoIcons.check_mark,
          size: size * .65,
          color: scheme.onPrimary,
        ),
      ),
    );
  }
}

/// 设置项共用的彩色图标底座。
class CoveCupertinoSettingsIcon extends StatelessWidget {
  const CoveCupertinoSettingsIcon({
    super.key,
    required this.icon,
    this.color,
    this.neutral = false,
  });

  final bool neutral;

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = prism.ColorScheme.of(context);
    final (plate, ink) = neutral
        ? (scheme.onSurface.withValues(alpha: .08), scheme.onSurfaceVariant)
        : scheme.glyphFills.of(prism.GlyphTone.settings);
    return ClipRSuperellipse(
      borderRadius: CoveRadius.sm,
      child: ColoredBox(
        color: color == null
            ? plate
            : CupertinoDynamicColor.resolve(color!, context),
        child: SizedBox.square(
          dimension: CoveCupertinoTokens.rowIconSize,
          child: Icon(
            CoveCupertinoIcons.resolve(icon),
            size: 18,
            color: color == null ? ink : CupertinoColors.white,
          ),
        ),
      ),
    );
  }
}

/// 设置分组和普通管理内容使用稳定实色，不使用模糊或悬浮阴影。
class CoveCupertinoFormSection extends StatelessWidget {
  const CoveCupertinoFormSection({
    super.key,
    this.title,
    this.footer,
    required this.children,
    this.indent = 16,
  });
  final String? title;
  final String? footer;
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 7),
            child: Text(
              title!,
              style: TextStyle(
                color: secondary,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        if (children.isNotEmpty)
          CoveCupertinoGroupedSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: .5,
                      margin: EdgeInsetsDirectional.only(start: indent),
                      color: CoveCupertinoColors.hairline(context),
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: children[i],
                  ),
                ],
              ],
            ),
          ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
            child: Text(
              footer!,
              style: TextStyle(
                color: secondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
      ],
    );
  }
}

class CoveCupertinoFormAction extends StatelessWidget {
  const CoveCupertinoFormAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.destructive = false,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      onPressed: busy ? null : onPressed,
      child: busy
          ? const CupertinoActivityIndicator()
          : Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: destructive && onPressed != null
                    ? CupertinoColors.systemRed.resolveFrom(context)
                    : null,
              ),
            ),
    ),
  );
}

class CoveCupertinoGroupedSurface extends StatelessWidget {
  const CoveCupertinoGroupedSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final level = CoveSurfaceScope.maybeOf(context);
    final surface = DecoratedBox(
      decoration: ShapeDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        child: child,
      ),
    );
    return level == null
        ? surface
        : CoveSurfaceScope(level: level.next, child: surface);
  }
}

class CoveCupertinoGroupedRow extends StatelessWidget {
  const CoveCupertinoGroupedRow({
    super.key,
    required this.first,
    required this.last,
    required this.child,
    this.inset = 50,
  });

  final bool first;
  final bool last;
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) {
    const corner = Radius.circular(CoveCupertinoTokens.groupRadius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(
            top: first ? corner : Radius.zero,
            bottom: last ? corner : Radius.zero,
          ),
        ),
      ),
      child: CoveSurfaceScope(
        level: context.coveRaisedSurfaceLevel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            if (!last)
              Divider(
                height: .5,
                thickness: .5,
                indent: inset,
                endIndent: 12,
                color: Theme.of(context).colorScheme.coveHairline,
              ),
          ],
        ),
      ),
    );
  }
}

class CoveCupertinoModalSurface extends StatelessWidget {
  const CoveCupertinoModalSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.modalRadius),
    ),
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scoped = CoveSurfaceScope.maybeOf(context) != null;
    final scheme = Theme.of(context).colorScheme;
    final level = scheme.brightness == Brightness.dark
        ? CoveSurfaceLevel.card
        : CoveSurfaceLevel.page;
    final content = scoped
        ? CoveSurfaceScope(level: level, child: child)
        : child;
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      final color = scoped
          ? level.colorOf(scheme)
          : CupertinoColors.secondarySystemBackground.resolveFrom(context);
      return CoveCupertinoMaterialSurface(
        borderRadius: borderRadius,
        fallbackColor: color.withValues(alpha: .78),
        borderColor: CoveCupertinoColors.floatingBorder.resolveFrom(context),
        frostedFallback: true,
        elevated: true,
        child: content,
      );
    }
    return ClipRSuperellipse(
      borderRadius: borderRadius,
      child: ColoredBox(
        color: scoped
            ? level.colorOf(scheme)
            : CupertinoColors.secondarySystemBackground.resolveFrom(context),
        child: content,
      ),
    );
  }
}

class CoveCupertinoAlert extends StatelessWidget {
  const CoveCupertinoAlert({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
    this.constraints,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final label = title is Text ? (title as Text).data : null;
    final last = actions.lastOrNull;
    final alert = prism.AlertDialog(
      title: label ?? '',
      destructive: last is CoveCupertinoAlertAction && last.destructive,
      actions: actions,
      child: label == null && title != null
          ? Column(mainAxisSize: MainAxisSize.min, children: [title!, ?content])
          : content,
    );
    return ConstrainedBox(
      constraints: constraints ?? const BoxConstraints(maxWidth: 348),
      child: alert,
    );
  }
}

class CoveCupertinoAlertAction extends StatelessWidget {
  const CoveCupertinoAlertAction({
    super.key,
    required this.child,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) => prism.TextButton(
    onPressed: onPressed,
    child: destructive
        ? DefaultTextStyle.merge(
            style: TextStyle(
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
            child: child,
          )
        : child,
  );
}

class CoveCupertinoNavigationBar extends StatelessWidget
    implements ObstructingPreferredSizeWidget {
  const CoveCupertinoNavigationBar({
    super.key,
    required this.middle,
    this.trailing,
  });
  final Widget middle;
  final Widget? trailing;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  bool shouldFullyObstruct(BuildContext context) => true;

  @override
  Widget build(BuildContext context) {
    final back = Navigator.canPop(context);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: preferredSize.height,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
          ),
          child: Row(
            children: [
              if (back)
                CoveCupertinoFloatingSurface(
                  shape: BoxShape.circle,
                  child: CupertinoButton(
                    minimumSize: const Size.square(
                      CoveCupertinoTokens.controlSize,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.maybePop(context),
                    child: Icon(
                      CupertinoIcons.back,
                      size: 19,
                      semanticLabel: context.l10n.text('返回'),
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                ),
              Expanded(
                child: DefaultTextStyle(
                  style: CoveCupertinoTypography.navigationTitle(context),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: middle,
                ),
              ),
              if (trailing != null)
                trailing!
              else if (back)
                const SizedBox(width: CoveCupertinoTokens.controlSize),
            ],
          ),
        ),
      ),
    );
  }
}
