import '../ui/surface.dart';

import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';

import 'cove_design.dart';
import 'cove_cupertino_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'cove_motion.dart';
import 'device_capabilities.dart';
import 'platform_interactions.dart';
import '../ui/apple_theme.dart';
import '../ui/color.dart';
import '../ui/typography.dart';

export '../ui/cove_wheel_picker_sheet.dart';
part 'cove_modal_surfaces.dart';
part 'cove_modal_choices.dart';
part 'cove_modal_confirmation.dart';

enum CoveModalPresentation { dialog, bottomSheet, sideSheet }

/// The calling workflow, rather than the number of choices, decides whether
/// a choice uses a compact dialog or an adaptive contextual panel.
enum CoveChoicePresentation { dialog, adaptiveSheet }

Future<T?> showCoveDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  CoveInterfaceStyle? interfaceStyle,
  bool barrierDismissible = true,
  String? barrierLabel,
  bool useBackdropBlur = false,
}) => _showCoveModal<T>(
  context,
  presentation: CoveModalPresentation.dialog,
  builder: builder,
  interfaceStyle: interfaceStyle,
  barrierDismissible: barrierDismissible,
  barrierLabel: barrierLabel,
  useBackdropBlur: useBackdropBlur,
);

Future<T?> showCoveAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool cupertinoDarkSheet = false,
  bool longList = false,
  CoveInterfaceStyle? interfaceStyle,
  Widget Function(BuildContext context, ScrollController controller)?
  snapBuilder,
  bool barrierDismissible = true,
  String? barrierLabel,
  bool useBackdropBlur = true,
}) {
  if ((interfaceStyle ?? CoveDesignSystemScope.of(context)) ==
      CoveInterfaceStyle.cupertino) {
    return _showCupertinoAdaptiveSheet<T>(
      context,
      darkSheet: cupertinoDarkSheet,
      barrierLabel: barrierLabel,
      longList: longList,
      builder: interfaceStyle == null
          ? builder
          : (_) => CoveDesignSystemScope(
              style: interfaceStyle,
              child: Builder(builder: builder),
            ),
      snapBuilder: snapBuilder == null || interfaceStyle == null
          ? snapBuilder
          : (_, controller) => CoveDesignSystemScope(
              style: interfaceStyle,
              child: Builder(
                builder: (context) => snapBuilder(context, controller),
              ),
            ),
      barrierDismissible: barrierDismissible,
    );
  }
  final isWide = MediaQuery.sizeOf(context).width >= 720;
  return _showCoveModal<T>(
    context,
    presentation: isWide
        ? CoveModalPresentation.sideSheet
        : CoveModalPresentation.bottomSheet,
    builder: builder,
    interfaceStyle: interfaceStyle,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    useBackdropBlur: useBackdropBlur,
  );
}

Future<T?> showCoveActionSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showCoveAdaptiveSheet<T>(
  context,
  interfaceStyle: CoveInterfaceStyle.cupertino,
  builder: builder,
);

class CoveActionSheet extends StatelessWidget {
  const CoveActionSheet({
    super.key,
    this.title,
    this.message,
    required this.actions,
    this.cancelButton,
  });

  final Widget? title;
  final Widget? message;
  final List<Widget> actions;
  final Widget? cancelButton;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      children: [
        if (title != null)
          Center(
            child: DefaultTextStyle(
              style: CoveTextStyle.headline.of(context),
              child: title!,
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: DefaultTextStyle(
              style: CoveCupertinoTypography.settingsDescription(context),
              textAlign: TextAlign.center,
              child: message!,
            ),
          ),
        if (title != null || message != null) const SizedBox(height: 16),
        CoveCupertinoGroupedSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, action) in actions.indexed)
                CoveCupertinoGroupedRow(
                  first: index == 0,
                  last: index == actions.length - 1,
                  inset: 16,
                  child: action,
                ),
            ],
          ),
        ),
        if (cancelButton != null) ...[
          const SizedBox(height: 10),
          CoveCupertinoGroupedSurface(child: cancelButton!),
        ],
      ],
    ),
  );
}

class CoveSheetAction extends StatelessWidget {
  const CoveSheetAction({
    super.key,
    required this.onPressed,
    required this.child,
    this.isDestructiveAction = false,
    this.isDefaultAction = false,
  });
  final VoidCallback onPressed;
  final Widget child;
  final bool isDestructiveAction;
  final bool isDefaultAction;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    onPressed: onPressed,
    child: DefaultTextStyle(
      style: CoveTextStyle.body
          .of(context, emphasized: isDefaultAction)
          .copyWith(
            color: isDestructiveAction
                ? CupertinoColors.systemRed.resolveFrom(context)
                : CupertinoTheme.of(context).primaryColor,
          ),
      textAlign: TextAlign.center,
      child: child,
    ),
  );
}

Future<T?> _showCupertinoAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  required bool darkSheet,
  required bool longList,
  required String? barrierLabel,
  Widget Function(BuildContext context, ScrollController controller)?
  snapBuilder,
  required bool barrierDismissible,
}) async {
  final dark = darkSheet || Theme.of(context).brightness == Brightness.dark;
  final route = prism.SnapSheetRoute<T>(
    barrierLabel: barrierLabel ?? context.l10n.text('关闭'),
    barrierDismissible: barrierDismissible,
    sheetBarrierColor: prism.ColorScheme.of(context).modalScrim,
    fitsContent: !longList && snapBuilder == null,
    builder: (sheetContext, controller) {
      final body = CoveElevatedSurfaceTheme(
        child: CoveSurfaceScope(
          level: CoveSurfaceLevel.page,
          child: CupertinoUserInterfaceLevel(
            data: CupertinoUserInterfaceLevelData.elevated,
            child: PrimaryScrollController(
              controller: controller!,
              automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
              child: Builder(
                builder: (context) => Material(
                  color: CoveCupertinoColors.baseBackground(context),
                  child: Builder(
                    builder: (context) => snapBuilder == null
                        ? builder(context)
                        : snapBuilder(context, controller),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (dark && Theme.of(sheetContext).brightness != Brightness.dark) {
        return _wrapAppleDarkTheme(
          sheetContext,
          prism.ElevatedSurfaceTheme(child: body),
        );
      }
      return body;
    },
  );
  final result = await prism.sheetNavigatorOf(context).push<T>(route);
  await route.completed;
  return result;
}

Widget _wrapAppleDarkTheme(BuildContext context, Widget child) {
  final darkBase = ThemeData.dark(useMaterial3: true).copyWith(
    colorScheme: coveColorScheme(
      seedColor: Theme.of(context).colorScheme.primary,
      brightness: Brightness.dark,
    ),
  );
  return Theme(
    data: darkBase,
    child: CupertinoTheme(
      data: CupertinoTheme.of(context).copyWith(
        brightness: Brightness.dark,
        primaryColor: darkBase.colorScheme.primary,
        primaryContrastingColor: darkBase.colorScheme.onPrimary,
      ),
      child: AppleMaterialTheme(child: child),
    ),
  );
}

Future<T?> _showCoveModal<T>(
  BuildContext context, {
  required CoveModalPresentation presentation,
  required WidgetBuilder builder,
  CoveInterfaceStyle? interfaceStyle,
  required bool barrierDismissible,
  String? barrierLabel,
  required bool useBackdropBlur,
}) async {
  final style = interfaceStyle ?? CoveDesignSystemScope.of(context);
  if (style == CoveInterfaceStyle.cupertino &&
      presentation == CoveModalPresentation.dialog) {
    return prism.showFloatingDialog<T>(
      context: context,
      dismissible: barrierDismissible,
      child: Center(
        child: CoveDesignSystemScope(
          style: style,
          child: Material(
            type: MaterialType.transparency,
            child: Builder(
              builder: (context) =>
                  CoveAdaptiveDialogContent(child: builder(context)),
            ),
          ),
        ),
      ),
    );
  }
  final duration = CoveMotion.duration(
    context,
    standard: const Duration(milliseconds: 260),
    reduced: const Duration(milliseconds: 150),
  );
  final result = await showGeneralDialog<T>(
    context: context,
    requestFocus: true,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ?? context.l10n.text('关闭'),
    barrierColor: Colors.black.withValues(alpha: .38),
    transitionDuration: duration,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final content = ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              if (useBackdropBlur && !DeviceCapabilities.prefersReducedEffects)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                        child: const ColoredBox(color: Colors.transparent),
                      ),
                    ),
                  ),
                ),
              _CoveModalLayer(
                presentation: presentation,
                barrierDismissible: barrierDismissible,
                child: Builder(
                  builder: (context) {
                    final modalChild = builder(context);
                    final style = CoveDesignSystemScope.of(context);
                    return style == CoveInterfaceStyle.fluent ||
                            style == CoveInterfaceStyle.cupertino
                        ? CoveAdaptiveDialogContent(child: modalChild)
                        : modalChild;
                  },
                ),
              ),
            ],
          ),
        ),
      );
      final scoped = interfaceStyle == null
          ? content
          : CoveDesignSystemScope(style: interfaceStyle, child: content);
      return scoped;
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (!CoveMotion.shouldAnimate(context)) return child;
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final transformed = switch (presentation) {
        CoveModalPresentation.dialog => ScaleTransition(
          scale: Tween<double>(begin: .96, end: 1).animate(curve),
          child: child,
        ),
        CoveModalPresentation.bottomSheet => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .08),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
        CoveModalPresentation.sideSheet => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(.08, 0),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
      };
      return FadeTransition(opacity: curve, child: transformed);
    },
  );
  // Route futures complete when pop is requested, while the reverse
  // transition can still be rendering widgets owned by the caller. Waiting
  // for that transition keeps controllers and other disposable state alive
  // until the modal is actually gone.
  if (duration > Duration.zero) await Future<void>.delayed(duration);
  return result;
}
