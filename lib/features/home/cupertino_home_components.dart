import 'dart:async';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import '../../ui/cove_cupertino_icons.dart';

import 'package:flutter/material.dart'
    show
        ColorScheme,
        DynamicSchemeVariant,
        Tooltip,
        LinearProgressIndicator,
        Material,
        Theme;
import 'package:flutter/services.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/artwork_average_color.dart';
import '../../app/display_layout.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/device_capabilities.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_home_card_button.dart';
import '../../ui/apple_material.dart';
import '../../ui/typography.dart';

import '../../core/cache/cove_image_cache_manager.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../servers/server.dart';

part 'cupertino_home_hero.dart';
part 'cupertino_home_rails.dart';
part 'cupertino_home_artwork.dart';

/// Cupertino 模式的页面画布。内容负责滚动，导航与操作控件保持悬浮。
class CoveCupertinoPage extends StatelessWidget {
  const CoveCupertinoPage({
    super.key,
    required this.title,
    required this.children,
    this.role = CoveCupertinoPageRole.root,
    this.trailing,
    this.header,
    this.onRefresh,
    this.scrollController,
  });
  final String title;
  final List<Widget> children;
  final CoveCupertinoPageRole role;
  final Widget? trailing;
  final Widget? header;
  final Future<void> Function()? onRefresh;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    assert(
      role != CoveCupertinoPageRole.immersive,
      '沉浸页面必须让内容延伸至安全区，并自行提供叠加导航。',
    );
    final pad = CoveCupertinoLayout.isAndroidPad(context);
    final padRoot = pad && role == CoveCupertinoPageRole.root;
    final inset = CoveCupertinoLayout.pageHorizontalInset(context);
    final canPop =
        role == CoveCupertinoPageRole.standard &&
        Navigator.of(context).canPop();
    final background = CoveCupertinoColors.background(context);
    final page = Material(
      color: background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CoveCupertinoBackdrop(),
          DefaultTextStyle(
            style: Theme.of(context).textTheme.bodyMedium!
                .copyWith(decoration: TextDecoration.none),
            child: CovePinnedHeader(
              header: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    padRoot ? 8 : CoveCupertinoTokens.pageTopInset,
                    inset,
                    CoveCupertinoTokens.pageTopInset,
                  ),
                  child:
                      header ??
                      (role == CoveCupertinoPageRole.standard
                          ? SizedBox(
                              height:
                                  CoveCupertinoTypography.navigationBarHeight(
                                    context,
                                  ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 56,
                                    ),
                                    child: Text(
                                      context.l10n.text(title),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          CoveCupertinoTypography.navigationTitle(
                                            context,
                                          ),
                                    ),
                                  ),
                                  if (canPop)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: CoveCupertinoGlassIconButton(
                                        icon: CupertinoIcons.back,
                                        label: context.l10n.text('返回'),
                                        onPressed: () => Navigator.pop(context),
                                      ),
                                    ),
                                  if (trailing != null)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: trailing,
                                    ),
                                ],
                              ),
                            )
                          : SizedBox(
                              height: padRoot ? 48 : null,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      context.l10n.text(title),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: CoveCupertinoTypography.rootTitle(
                                        context,
                                      ),
                                    ),
                                  ),
                                  ?trailing,
                                ],
                              ),
                            )),
                ),
              ),
              child: prism.RefreshScrollView(
                controller: scrollController,
                padding: EdgeInsets.zero,
                bounces: true,
                onRefresh: onRefresh,
                sliver: SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    10,
                    inset,
                    padRoot
                        ? CoveCupertinoLayout.bottomClearance(context)
                        : (role == CoveCupertinoPageRole.root
                                  ? CoveCupertinoTokens.rootNavigationClearance
                                  : CoveCupertinoTokens.pageBottomInset) +
                              MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverList.list(children: children),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (background.computeLuminance() > .35
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: const Color(0x00000000)),
      child: page,
    );
  }
}

/// 沉浸页面的图片和场景延伸到安全区，导航控件由 overlays 叠加。
class CoveCupertinoImmersivePage extends StatelessWidget {
  const CoveCupertinoImmersivePage({
    super.key,
    required this.slivers,
    this.overlays = const [],
    this.onRefresh,
    this.backgroundColor,
    this.backgroundTint,
    this.scrollController,
  });

  final List<Widget> slivers;
  final List<Widget> overlays;
  final Future<void> Function()? onRefresh;
  final Color? backgroundColor;
  final Color? backgroundTint;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => Material(
    color: backgroundColor ?? CoveCupertinoColors.background(context),
    child: DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!
          .copyWith(decoration: TextDecoration.none),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoBackdrop(
            color: backgroundColor,
            heroTint: backgroundTint,
          ),
          prism.RefreshScrollView(
            controller: scrollController,
            bounces: true,
            padding: EdgeInsets.zero,
            onRefresh: onRefresh,
            sliver: SliverMainAxisGroup(slivers: slivers),
          ),
          if (overlays.isNotEmpty)
            prism.LiquidGlassGroup(
              child: Stack(fit: StackFit.expand, children: overlays),
            ),
        ],
      ),
    ),
  );
}

class CoveCupertinoGlassIconButton extends StatelessWidget {
  const CoveCupertinoGlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => CoveCupertinoFloatingSurface(
    shape: BoxShape.circle,
    child: SizedBox.square(
      dimension: CoveCupertinoTokens.controlSize,
      child: Tooltip(
        message: label,
        child: CovePressable(
          enabled: onPressed != null,
          child: CupertinoButton(
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            onPressed: onPressed,
            child: Icon(
              icon,
              size: CoveCupertinoTokens.controlIconSize,
              color: CoveCupertinoColors.primaryText(context)
                  .withValues(alpha: onPressed == null ? .35 : 1.0),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<T?> showCoveCupertinoPicker<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T? selected,
  BuildContext? anchorContext,
}) {
  final compact =
      CoveCupertinoLayout.usesAndroidStyle(context) &&
      options.values.every((label) => label.runes.length <= 18);
  if (anchorContext != null && options.length <= (compact ? 8 : 4)) {
    return showCoveCupertinoAnchoredMenu<T>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭选项'),
      items: [
        for (final entry in options.entries)
          CoveCupertinoAnchoredMenuItem<T>(
            value: entry.key,
            label: entry.value,
            selected: selected == entry.key,
          ),
      ],
    );
  }
  return showCoveChoiceDialog<T>(
    context,
    title: context.l10n.text(title),
    value: selected,
    presentation: CoveChoicePresentation.adaptiveSheet,
    choices: [
      for (final entry in options.entries)
        CoveChoiceOption<T>(value: entry.key, label: entry.value),
    ],
  );
}

class CoveCupertinoFloatingTabBar extends StatefulWidget {
  const CoveCupertinoFloatingTabBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onSearch,
    required this.collapsed,
    required this.hidden,
    required this.onExpand,
  });
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback? onSearch;
  final bool collapsed;
  final bool hidden;
  final VoidCallback onExpand;

  @override
  State<CoveCupertinoFloatingTabBar> createState() =>
      _CoveCupertinoFloatingTabBarState();
}

class _TabletSelection extends StatefulWidget {
  const _TabletSelection({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<_TabletSelection> createState() => _TabletSelectionState();
}

class _TabletSelectionState extends State<_TabletSelection>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  static final _spring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 220),
  );

  @override
  void didUpdateWidget(_TabletSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!CoveMotion.spatial(context)) {
      _position.value = widget.index.toDouble();
    } else if (oldWidget.index != widget.index) {
      _position.animateWith(
        SpringSimulation(
          _spring,
          _position.value,
          widget.index.toDouble(),
          _position.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _position,
    child: widget.child,
    builder: (_, child) => Align(
      alignment: AlignmentDirectional(
        -1 + _position.value.clamp(0.0, 3.0) * 2 / 3,
        0,
      ),
      child: child,
    ),
  );
}

class CoveCupertinoTabletNavigation extends StatelessWidget {
  const CoveCupertinoTabletNavigation({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onSearch,
    this.onMedia = false,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onSearch;
  final bool onMedia;

  @override
  Widget build(BuildContext context) {
    final width = CoveCupertinoLayout.navigationWidth(context);
    final dark = onMedia || Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? CupertinoColors.white : CupertinoColors.black;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: (MediaQuery.sizeOf(context).width - width) / 2,
      width: width,
      height: 48,
      child: AppleMaterialSurface(
        role: 'tablet-navigation',
        borderRadius: BorderRadius.circular(24),
        elevated: true,
        blur: 22,
        fillColor: dark ? const Color(0xAA1C1C1E) : const Color(0xBBFFFFFF),
        borderColor: dark ? const Color(0x24FFFFFF) : const Color(0x99FFFFFF),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _TabletSelection(
                      index: index,
                      child: FractionallySizedBox(
                        widthFactor: .25,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: RoundedSuperellipseBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            color: ink.withValues(alpha: dark ? .16 : .09),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var value = 0; value < 4; value++)
                          Expanded(
                            child: Semantics(
                              selected: value == index,
                              child: CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                minimumSize: const Size(0, 40),
                                onPressed: () => onChanged(value),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CoveDockIcon(value, color: ink),
                                      const SizedBox(width: 4),
                                      Text(
                                        context.l10n.text(
                                          CoveCupertinoIcons
                                              .destinations[value],
                                        ),
                                        style: CoveTextStyle.subheadline
                                            .of(
                                              context,
                                              emphasized: value == index,
                                            )
                                            .copyWith(color: ink),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size.square(40),
                onPressed: onSearch,
                child: Semantics(
                  label: context.l10n.text('搜索媒体'),
                  child: CoveDockIcon.search(color: ink, size: 23),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoveCupertinoFloatingTabBarState
    extends State<CoveCupertinoFloatingTabBar>
    with TickerProviderStateMixin {
  static const _items = CoveCupertinoIcons.destinations;

  late final AnimationController _selectionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final Listenable _dockAnimation = _selectionController;
  late double _fromIndex = widget.index.toDouble();
  late double _toIndex = widget.index.toDouble();
  double? _dragPosition;
  int? _hoveredIndex;
  bool _searchPressed = false;

  Duration get _selectionDuration => CoveMotion.duration(
    context,
    standard: const Duration(milliseconds: 220),
    reduced: Duration.zero,
  );

  double get _selectionPosition {
    if (_dragPosition case final dragPosition?) return dragPosition;
    if (!_selectionController.isAnimating) return _toIndex;
    final curve = _selectionDuration == Duration.zero
        ? Curves.easeOutCubic
        : CoveMotion.feedbackCurve;
    final progress = curve.transform(_selectionController.value);
    return lerpDouble(_fromIndex, _toIndex, progress) ?? _toIndex;
  }

  @override
  void didUpdateWidget(CoveCupertinoFloatingTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final duration = _selectionDuration;
    _selectionController.duration = duration;
    if (duration == Duration.zero && _selectionController.isAnimating) {
      _selectionController.stop();
      _fromIndex = widget.index.toDouble();
      _toIndex = widget.index.toDouble();
      _selectionController.value = 1;
    }
    if (oldWidget.index == widget.index) return;
    if (_toIndex == widget.index.toDouble() &&
        _selectionController.isAnimating) {
      return;
    }
    _fromIndex = _selectionPosition;
    _toIndex = widget.index.toDouble();
    if (duration == Duration.zero) {
      _selectionController.value = 1;
      return;
    }
    _selectionController.forward(from: 0);
  }

  @override
  void dispose() {
    _selectionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: MediaQuery.sizeOf(context).width > 552
        ? (MediaQuery.sizeOf(context).width - 520) / 2
        : 16,
    right: MediaQuery.sizeOf(context).width > 552
        ? (MediaQuery.sizeOf(context).width - 520) / 2
        : 16,
    bottom:
        MediaQuery.viewPaddingOf(context).bottom +
        CoveCupertinoTokens.dockBottomInset,
    height: CoveCupertinoTokens.dockHeight,
    child: AnimatedSlide(
      offset: widget.hidden ? const Offset(0, 1.8) : Offset.zero,
      duration: CoveCupertinoTokens.stateDuration,
      child: IgnorePointer(
        ignoring: widget.hidden,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: CoveCupertinoTokens.dockSearchSize + 12,
              top: 0,
              bottom: 0,
              child: LayoutBuilder(
                builder: (context, dockConstraints) {
                  final contentWidth = dockConstraints.maxWidth - 6;
                  final reduced =
                      !CoveMotion.shouldAnimate(context) ||
                      CoveMotionScope.preferenceOf(context) ==
                          AppMotionPreference.reduced;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(end: widget.collapsed ? 1 : 0),
                    duration: CoveMotion.duration(
                      context,
                      standard: CoveCupertinoTokens.stateDuration,
                      reduced: const Duration(milliseconds: 80),
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) {
                      final shapeProgress = reduced
                          ? (widget.collapsed ? 1.0 : 0.0)
                          : progress;
                      final width = lerpDouble(
                        dockConstraints.maxWidth,
                        CoveCupertinoTokens.dockSearchSize,
                        shapeProgress,
                      )!;
                      final expandedOpacity = (1 - progress * 3).clamp(
                        0.0,
                        1.0,
                      );
                      final compactOpacity = (progress * 3 - 2).clamp(0.0, 1.0);
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: width,
                          height: lerpDouble(
                            CoveCupertinoTokens.dockHeight,
                            CoveCupertinoTokens.dockSearchSize,
                            shapeProgress,
                          ),
                          child: CoveCupertinoLiquidSurface(
                            radius:
                                CoveCupertinoTokens.floatingNavigationRadius,
                            floating: true,
                            child: ClipRSuperellipse(
                              borderRadius: BorderRadius.circular(
                                CoveCupertinoTokens.floatingNavigationRadius,
                              ),
                              child: Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    width: dockConstraints.maxWidth,
                                    height: CoveCupertinoTokens.dockHeight,
                                    child: IgnorePointer(
                                      ignoring: widget.collapsed,
                                      child: ExcludeSemantics(
                                        excluding: widget.collapsed,
                                        child: Opacity(
                                          opacity: expandedOpacity,
                                          child: _expandedNavigation(
                                            context,
                                            contentWidth,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    width: CoveCupertinoTokens.dockSearchSize,
                                    height: CoveCupertinoTokens.dockSearchSize,
                                    child: IgnorePointer(
                                      ignoring: !widget.collapsed,
                                      child: ExcludeSemantics(
                                        excluding: !widget.collapsed,
                                        child: Opacity(
                                          opacity: compactOpacity,
                                          child: Semantics(
                                            button: true,
                                            label: context.l10n.text('展开导航'),
                                            child: CupertinoButton(
                                              minimumSize: const Size.square(
                                                CoveCupertinoTokens
                                                    .dockSearchSize,
                                              ),
                                              padding: EdgeInsets.zero,
                                              onPressed: widget.onExpand,
                                              child: CoveDockIcon(
                                                widget.index,
                                                size: 24,
                                                color:
                                                    CoveCupertinoColors.selectionAccent(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Positioned(
              right: 0,
              top: 2,
              width: CoveCupertinoTokens.dockSearchSize,
              height: CoveCupertinoTokens.dockSearchSize,
              child: Listener(
                onPointerDown: (_) => setState(() => _searchPressed = true),
                onPointerUp: (_) => setState(() => _searchPressed = false),
                onPointerCancel: (_) => setState(() => _searchPressed = false),
                child: AnimatedScale(
                  scale: _searchPressed ? 1.09 : 1,
                  duration: Duration(milliseconds: _searchPressed ? 140 : 240),
                  curve: Curves.easeOutCubic,
                  child: Semantics(
                    button: true,
                    label: context.l10n.text('搜索媒体'),
                    child: _CoveCupertinoSearchOrb(
                      dimension: CoveCupertinoTokens.dockSearchSize,
                      onTap: widget.onSearch,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _expandedNavigation(BuildContext context, double contentWidth) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (details) =>
            _startLongPress(details.localPosition.dx, contentWidth),
        onLongPressMoveUpdate: (details) =>
            _updateLongPress(details.localPosition.dx, contentWidth),
        onLongPressEnd: (_) => _finishLongPress(commit: true),
        onLongPressCancel: () => _finishLongPress(commit: false),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: AnimatedBuilder(
            animation: _dockAnimation,
            builder: (context, _) {
              final tabWidth = contentWidth / _items.length;
              final position = _selectionPosition.clamp(
                0.0,
                (_items.length - 1).toDouble(),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: position * tabWidth,
                    top: 0,
                    width: tabWidth,
                    height: CoveCupertinoTokens.dockTabHeight,
                    child: _selectionDroplet(context),
                  ),
                  Row(
                    children: [
                      for (
                        var itemIndex = 0;
                        itemIndex < _items.length;
                        itemIndex++
                      )
                        Expanded(child: _tabItem(context, itemIndex, position)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      );

  Widget _tabItem(
    BuildContext context,
    int itemIndex,
    double selectionPosition,
  ) {
    final selected = itemIndex == widget.index;
    final item = _items[itemIndex];
    final activation = (1 - (selectionPosition - itemIndex).abs()).clamp(
      0.0,
      1.0,
    );
    final color = selected
        ? CupertinoColors.white
        : CoveDockIcon.ink(
            dark: CupertinoTheme.brightnessOf(context) == Brightness.dark,
          );
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.text(item),
      child: CupertinoButton(
        minimumSize: Size(0, CoveCupertinoTokens.dockTabHeight),
        padding: EdgeInsets.zero,
        pressedOpacity: .76,
        onPressed: () => widget.onChanged(itemIndex),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CoveDockIcon(itemIndex, color: color),
            const SizedBox(height: 3),
            Text(
              context.l10n.text(item),
              maxLines: 1,
              style: CoveTextStyle.caption2
                  .of(context, emphasized: activation > .5)
                  .copyWith(color: color, letterSpacing: 0),
            ),
          ],
        ),
      ),
    );
  }

  void _startLongPress(double localX, double contentWidth) {
    _selectionController.stop();
    _hoveredIndex = null;
    _updateLongPress(localX, contentWidth);
    CoveHaptics.medium();
  }

  void _updateLongPress(double localX, double contentWidth) {
    final tabWidth = contentWidth / _items.length;
    final position = ((localX - 4) / tabWidth - .5).clamp(
      0.0,
      (_items.length - 1).toDouble(),
    );
    final hoveredIndex = position.round();
    if (_hoveredIndex != null && hoveredIndex != _hoveredIndex) {
      CoveHaptics.selection();
    }
    setState(() {
      _dragPosition = position;
      _hoveredIndex = hoveredIndex;
    });
  }

  void _finishLongPress({required bool commit}) {
    final start = _dragPosition;
    if (start == null) return;
    final target = commit ? start.round() : widget.index;
    setState(() {
      _dragPosition = null;
      _hoveredIndex = null;
      _fromIndex = start;
      _toIndex = target.toDouble();
    });
    _selectionController.duration = _selectionDuration;
    if (_selectionDuration == Duration.zero) {
      _selectionController.stop();
      _selectionController.value = 1;
    } else {
      _selectionController.forward(from: 0);
    }
    if (commit && target != widget.index) widget.onChanged(target);
  }

  Widget _selectionDroplet(BuildContext context) {
    // Capy 基调：活跃 droplet 是玻璃上的白色高光药丸，icon/文字保持白色。
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: const Color(0x3DFFFFFF),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    );
  }
}

/// Dock 右侧的独立搜索大圆钮：Capy 是暖白实心 orb（暗色深灰），不是玻璃。
class _CoveCupertinoSearchOrb extends StatelessWidget {
  const _CoveCupertinoSearchOrb({required this.dimension, required this.onTap});

  final double dimension;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [CoveCupertinoTokens.overlayShadow],
      ),
      child: CupertinoButton(
        minimumSize: Size.square(dimension),
        padding: EdgeInsets.zero,
        pressedOpacity: .82,
        onPressed: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? const Color(0xE6222226) : const Color(0xFFF3EFE7),
          ),
          child: Semantics(
            label: context.l10n.text('搜索媒体'),
            child: CoveDockIcon.search(
              size: 23,
              color: CoveDockIcon.ink(dark: dark),
            ),
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoLiquidSurface extends StatelessWidget {
  const CoveCupertinoLiquidSurface({
    super.key,
    required this.radius,
    required this.child,
    this.borderColor,
    this.elevated = true,
    this.floating = false,
  });

  final double radius;
  final Widget child;
  final Color? borderColor;
  final bool elevated;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final liquid =
        floating &&
        preferences?.cupertinoGlassStyle == CupertinoGlassStyle.liquid;
    final radiusValue = BorderRadius.circular(radius);
    final fallbackColor = DeviceCapabilities.prefersReducedEffects
        ? CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context)
        : liquid
        ? CupertinoTheme.brightnessOf(context) == Brightness.light
              ? CoveCupertinoColors.glassTintLight
              : CoveCupertinoColors.glassTintDark
        : CupertinoColors.systemBackground
              .resolveFrom(context)
              .withValues(alpha: .72);
    return CoveCupertinoMaterialSurface(
      borderRadius: radiusValue,
      fallbackColor: fallbackColor,
      borderColor:
          borderColor ??
          (CupertinoTheme.brightnessOf(context) == Brightness.light
              ? const Color(0x82FFFFFF)
              : const Color(0x24FFFFFF)),
      liquid: liquid,
      frostedFallback: floating,
      elevated: elevated,
      blur: defaultTargetPlatform == TargetPlatform.android ? 30 : 18,
      child: ClipRSuperellipse(borderRadius: radiusValue, child: child),
    );
  }
}

class CoveCupertinoGroup extends StatelessWidget {
  const CoveCupertinoGroup({
    super.key,
    required this.children,
    this.dividerInset = 16,
  });
  final List<Widget> children;
  final double dividerInset;

  @override
  Widget build(BuildContext context) =>
      CoveCupertinoFormSection(indent: dividerInset, children: children);
}

class CoveCupertinoRow extends StatelessWidget {
  const CoveCupertinoRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.color = CupertinoColors.systemBlue,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => CovePressable(
    scale: .985,
    child: CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: CoveCupertinoTokens.rowIconSize,
            height: CoveCupertinoTokens.rowIconSize,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(
              CoveCupertinoIcons.resolve(icon),
              size: 17,
              color: CupertinoColors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(title),
                  style: CoveCupertinoTypography.body(context),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      context.l10n.text(subtitle!),
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
          const SizedBox(width: 8),
          Icon(
            CupertinoIcons.chevron_forward,
            size: 15,
            color: CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
        ],
      ),
    ),
  );
}

class CoveCupertinoSectionTitle extends StatelessWidget {
  const CoveCupertinoSectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.l10n.text(title),
            style: CoveCupertinoTypography.sectionTitle(context),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class CoveCupertinoLibrarySectionTitle extends StatelessWidget {
  const CoveCupertinoLibrarySectionTitle({
    super.key,
    required this.title,
    required this.onOpen,
    this.count,
    this.trailing,
  });

  final String title;
  final int? count;
  final VoidCallback onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: CupertinoButton(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.zero,
            onPressed: onOpen,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.headline
                        .of(context, emphasized: true)
                        .copyWith(
                          color: CoveCupertinoColors.primaryText(context),
                        ),
                  ),
                ),
                if (count != null) ...[
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      // 中性胶囊徽章：不再使用系统蓝强调，随主题明暗解析。
                      color: CupertinoColors.tertiarySystemFill.resolveFrom(
                        context,
                      ),
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        '$count',
                        style: CoveTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: CoveCupertinoColors.secondaryText(context),
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 16,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ],
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 4), trailing!],
      ],
    ),
  );
}

class CoveCupertinoStatus extends StatelessWidget {
  const CoveCupertinoStatus({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        Text(
          context.l10n.text(message),
          textAlign: TextAlign.center,
          style: CoveCupertinoTypography.status(context),
        ),
        if (onRetry != null)
          CupertinoButton(
            onPressed: onRetry,
            child: Text(context.l10n.text('重试')),
          ),
      ],
    ),
  );
}
