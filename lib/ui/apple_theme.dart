import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter/material.dart';

import '../app/cove_cupertino_scope.dart';
import 'color.dart';
import 'shape.dart';
import 'surface.dart';
import 'typography.dart';

/// Limits the smaller media hierarchy to migrated Apple Home subtrees. Shared
/// rails outside this scope (settings, other themes and platforms) are unchanged.
class AppleMediaTypographyScope extends InheritedWidget {
  const AppleMediaTypographyScope({super.key, required super.child});

  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppleMediaTypographyScope>() !=
      null;

  @override
  bool updateShouldNotify(AppleMediaTypographyScope oldWidget) => false;
}

/// Apple 展示层共享同一套色板和字阶；媒体区可单独启用更紧凑的层级。
class AppleMaterialTheme extends StatelessWidget {
  const AppleMaterialTheme({
    super.key,
    required this.child,
    this.compactMedia = true,
  });

  final Widget child;
  final bool compactMedia;

  @override
  Widget build(BuildContext context) {
    final current = Theme.of(context);
    final dark = current.brightness == Brightness.dark;
    final accent = context
            .getInheritedWidgetOfExactType<CoveCupertinoGeneralScope>()
            ?.preferences.accentColor ??
        current.colorScheme.primary;
    final scheme = coveColorScheme(
      seedColor: accent,
      brightness: current.brightness,
    ).copyWith(
      error: dark ? const Color(0xffff453a) : const Color(0xffff3b30),
    );
    final prismScheme =
        prism.ColorScheme.fromSeed(
          seedColor: scheme.primary,
          brightness: current.brightness,
        ).copyWith(
          primary: scheme.primary,
          onPrimary: scheme.onPrimary,
          primaryContainer: scheme.primaryContainer,
          onPrimaryContainer: scheme.onPrimaryContainer,
          primaryFixed: scheme.primaryFixed,
          secondary: scheme.secondary,
          secondaryContainer: scheme.secondaryContainer,
          onSecondaryContainer: scheme.onSecondaryContainer,
          tertiary: scheme.tertiary,
          tertiaryContainer: scheme.tertiaryContainer,
          onTertiaryContainer: scheme.onTertiaryContainer,
          error: scheme.error,
          onError: scheme.onError,
          errorContainer: scheme.errorContainer,
          onErrorContainer: scheme.onErrorContainer,
          surface: scheme.surface,
          onSurface: scheme.onSurface,
          surfaceBright: scheme.surfaceBright,
          surfaceContainerLowest: scheme.surfaceContainerLowest,
          surfaceContainerLow: scheme.surfaceContainerLow,
          surfaceContainer: scheme.surfaceContainer,
          surfaceContainerHigh: scheme.surfaceContainerHigh,
          surfaceContainerHighest: scheme.surfaceContainerHighest,
          onSurfaceVariant: scheme.onSurfaceVariant,
          outline: scheme.outline,
          outlineVariant: scheme.outlineVariant,
          shadow: scheme.shadow,
          scrim: scheme.scrim,
          inverseSurface: scheme.inverseSurface,
          onInverseSurface: scheme.onInverseSurface,
          inversePrimary: scheme.inversePrimary,
        );
    final textTheme = coveTextTheme(current.textTheme);
    final scoped = CoveSurfaceScope(level: CoveSurfaceLevel.page, child: child);
    return Theme(
      data: current.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: CoveSurfaceLevel.page.colorOf(scheme),
        textTheme: textTheme
            .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
            .copyWith(
              bodySmall: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        iconTheme: current.iconTheme.copyWith(color: scheme.onSurface),
        iconButtonTheme: IconButtonThemeData(
          style: (current.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
            foregroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.disabled)
                    ? scheme.onSurface.withValues(alpha: .35)
                    : scheme.onSurface),
          ),
        ),
        cardTheme: current.cardTheme.copyWith(
          color: CoveSurfaceLevel.card.colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: CoveShape.xl,
          clipBehavior: Clip.antiAlias,
        ),
        popupMenuTheme: current.popupMenuTheme.copyWith(
          color: CoveSurfaceLevel.floatingOf(scheme).colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.lg,
        ),
        bottomSheetTheme: current.bottomSheetTheme.copyWith(
          backgroundColor: CoveSurfaceLevel.page.colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.top(CoveCorner.xxl),
        ),
        dialogTheme: current.dialogTheme.copyWith(
          backgroundColor: CoveSurfaceLevel.floatingOf(scheme).colorOf(scheme),
          surfaceTintColor: Colors.transparent,
          shape: CoveShape.all(CoveCorner.alert),
        ),
        dividerTheme: current.dividerTheme.copyWith(
          color: scheme.onSurface.withValues(alpha: .14),
          thickness: .5,
        ),
        splashFactory: NoSplash.splashFactory,
      ),
      child: prism.Theme(
        data: prism.ThemeData(
          colorScheme: prismScheme,
          fontFamily: current.textTheme.bodyMedium?.fontFamily,
        ),
        child: compactMedia ? AppleMediaTypographyScope(child: scoped) : scoped,
      ),
    );
  }
}
