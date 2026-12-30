import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show
        DynamicColor,
        Hct,
        MaterialDynamicColors,
        SchemeContent,
        SchemeMonochrome,
        SchemeTonalSpot,
        TonalPalette;

import '../core/storage/app_preferences.dart'
    show AppPreferences, CoveColorStyle;
export '../core/storage/app_preferences.dart' show CoveColorStyle;

ColorScheme playerColorScheme(AppPreferences preferences) => coveColorScheme(
  seedColor: preferences.playerFollowAccent
      ? preferences.accentColor ?? Colors.white
      : Colors.white,
  brightness: Brightness.dark,
  style: preferences.playerFollowAccent
      ? preferences.themeColorStyle
      : CoveColorStyle.vivid,
  oled: preferences.amoledDarkMode,
);

/// 黑白强调色随表面反转，彩色保留用户选择的原色。
({Color primary, Color onPrimary}) resolveCoveAccent(
  Color? accent,
  Brightness brightness,
) {
  final color = accent ?? Colors.black;
  final mono =
      color.toARGB32() == 0xFFFFFFFF ||
      (color.computeLuminance() < .06 &&
          math.max(color.r, math.max(color.g, color.b)) -
                  math.min(color.r, math.min(color.g, color.b)) <
              .08);
  final primary = mono
      ? (brightness == Brightness.dark ? Colors.white : Colors.black)
      : color;
  return (
    primary: primary,
    onPrimary: primary.computeLuminance() < .179
        ? Colors.white
        : Colors.black,
  );
}

/// 由一个函数生成整套 [ColorScheme]:先取 Material scheme,再按需替换角色。
///
/// - 中性色使用零彩度，只有 tinted 的表面跟随种子色相。
/// - 鲜明与染色模式直接使用解析后的强调色，内文根据亮度反色。
/// - 暗色表面阶梯 tone 15/21/27 对齐 iOS 27 分组卡片,步距约亮色 2.3 倍。
ColorScheme coveColorScheme({
  required Color seedColor,
  required Brightness brightness,
  bool oled = false,
  CoveColorStyle style = CoveColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final seed = Hct.fromInt(seedColor.toARGB32());
  final scheme = switch (style) {
    CoveColorStyle.vivid || CoveColorStyle.tinted => SchemeContent(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
    CoveColorStyle.soft => SchemeTonalSpot(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
    CoveColorStyle.monochrome => SchemeMonochrome(
      sourceColorHct: seed,
      isDark: dark,
      contrastLevel: 0,
    ),
  };

  // primaryContainer 从 primary 的色板取(封 chroma),不从 seed 自身 tone 取:
  // 黄 seed 会填出一块纯黄,红 seed 看着像报错。
  final primaryPalette = scheme.primaryPalette;
  final containerPalette = TonalPalette.of(
    primaryPalette.hue,
    math.min(primaryPalette.chroma, _primaryContainerChroma),
  );

  // tinted 风格:全表面统一 seed 色相、chroma 收到种子的 1/6,封顶 10。
  final tintChroma = style == CoveColorStyle.tinted
      ? math.min(seed.chroma / _tintDivisor, _maxTintChroma)
      : 0.0;

  Color neutral(DynamicColor role, {double? darkTone, bool surface = false}) {
    final tone = (dark ? darkTone : null) ?? role.getTone(scheme);
    return Color(Hct.from(seed.hue, surface ? tintChroma : 0, tone).toInt());
  }

  final plain = style != CoveColorStyle.tinted;
  final accent = resolveCoveAccent(seedColor, brightness);
  final useSeedAccent =
      style == CoveColorStyle.vivid || style == CoveColorStyle.tinted;
  final primary = useSeedAccent
      ? accent.primary
      : Color(MaterialDynamicColors.primary.getArgb(scheme));
  final onPrimary = useSeedAccent
      ? accent.onPrimary
      : Color(MaterialDynamicColors.onPrimary.getArgb(scheme));

  return ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    surfaceTint: plain ? Colors.transparent : primary,
    primaryContainer: Color(containerPalette.get(dark ? 30 : 90)),
    onPrimaryContainer: Color(containerPalette.get(dark ? 90 : 30)),
    secondary: Color(MaterialDynamicColors.secondary.getArgb(scheme)),
    onSecondary: Color(MaterialDynamicColors.onSecondary.getArgb(scheme)),
    secondaryContainer: Color(
      MaterialDynamicColors.secondaryContainer.getArgb(scheme),
    ),
    onSecondaryContainer: Color(
      MaterialDynamicColors.onSecondaryContainer.getArgb(scheme),
    ),
    tertiary: Color(MaterialDynamicColors.tertiary.getArgb(scheme)),
    onTertiary: Color(MaterialDynamicColors.onTertiary.getArgb(scheme)),
    tertiaryContainer: Color(
      MaterialDynamicColors.tertiaryContainer.getArgb(scheme),
    ),
    onTertiaryContainer: Color(
      MaterialDynamicColors.onTertiaryContainer.getArgb(scheme),
    ),
    error: Color(MaterialDynamicColors.error.getArgb(scheme)),
    onError: Color(MaterialDynamicColors.onError.getArgb(scheme)),
    errorContainer: Color(MaterialDynamicColors.errorContainer.getArgb(scheme)),
    onErrorContainer: Color(
      MaterialDynamicColors.onErrorContainer.getArgb(scheme),
    ),
    outline: neutral(MaterialDynamicColors.outline),
    outlineVariant: neutral(MaterialDynamicColors.outlineVariant),
    onSurface: dark ? Colors.white : Colors.black,
    onSurfaceVariant: neutral(MaterialDynamicColors.onSurfaceVariant),
    inverseSurface: neutral(MaterialDynamicColors.inverseSurface),
    onInverseSurface: neutral(MaterialDynamicColors.inverseOnSurface),
    inversePrimary: Color(MaterialDynamicColors.inversePrimary.getArgb(scheme)),
    shadow: Color(MaterialDynamicColors.shadow.getArgb(scheme)),
    scrim: Color(MaterialDynamicColors.scrim.getArgb(scheme)),
    surface: dark && oled
        ? Colors.black
        : plain
        ? (dark ? const Color(0xff121214) : Colors.white)
        : neutral(MaterialDynamicColors.surface, surface: true),
    surfaceBright: plain && !dark
        ? Colors.white
        : neutral(MaterialDynamicColors.surfaceBright, surface: true),
    surfaceDim: neutral(MaterialDynamicColors.surfaceDim, surface: true),
    surfaceContainerLowest: neutral(
      MaterialDynamicColors.surfaceContainerLowest,
      surface: true,
    ),
    surfaceContainerLow: neutral(
      MaterialDynamicColors.surfaceContainerLow,
      surface: true,
    ),
    surfaceContainer: plain && !dark
        ? const Color(0xFFF2F2F2)
        : neutral(
            MaterialDynamicColors.surfaceContainer,
            surface: true,
            darkTone: _darkCardTone,
          ),
    surfaceContainerHigh: neutral(
      MaterialDynamicColors.surfaceContainerHigh,
      surface: true,
      darkTone: _darkBlockTone,
    ),
    surfaceContainerHighest: neutral(
      MaterialDynamicColors.surfaceContainerHighest,
      surface: true,
      darkTone: _darkInsetTone,
    ),
  );
}

const _tintDivisor = 6.0;
const _maxTintChroma = 10.0;
const _primaryContainerChroma = 48.0;
const _darkCardTone = 15.0;
const _darkBlockTone = 21.0;
const _darkInsetTone = 27.0;

/// 状态色固定板,不受 seed 调和:调和会把橙拉向红,警告和错误就分不清了
/// (Material 的 error 本就不受 seed 影响,success/warning 照做)。
final _successPalette = TonalPalette.fromHct(Hct.fromInt(0xFF4CAF50));
final _warningPalette = TonalPalette.fromHct(Hct.fromInt(0xFFFF9800));

extension CoveStatusColors on ColorScheme {
  Color _toneOf(TonalPalette palette, int light, int dark) =>
      Color(palette.get(brightness == Brightness.dark ? dark : light));

  Color get coveSuccess => _toneOf(_successPalette, 40, 80);
  Color get coveSuccessContainer => _toneOf(_successPalette, 90, 30);
  Color get coveOnSuccessContainer => _toneOf(_successPalette, 30, 90);
  Color get coveWarning => _toneOf(_warningPalette, 40, 80);
  Color get coveWarningContainer => _toneOf(_warningPalette, 90, 30);
  Color get coveOnWarningContainer => _toneOf(_warningPalette, 30, 90);

  /// iOS 27 的 systemRed,alert 里的破坏性动作用它,不与 error 混用;
  /// 两种外观同色,让"删除"在任何模式下读起来都是同一个动作。
  Color get coveDestructive =>
      Color(brightness == Brightness.dark ? 0xFFFF4245 : 0xFFFF383C);

  Color get coveModalScrim => scrim.withValues(alpha: 0.32);

  /// iOS 27 的 alert 背后变暗程度。
  Color get coveAlertScrim =>
      scrim.withValues(alpha: brightness == Brightness.dark ? 0.48 : 0.2);

  /// 分隔线统一半透明 hairline(onSurface @ 14%):任何表面、亮暗模式
  /// 对比度一致;outlineVariant 在暗色页面上对比度是亮色的两倍。
  Color get coveHairline => onSurface.withValues(alpha: 0.14);
}

extension CoveColorTone on Color {
  double get coveTone => Hct.fromInt(toARGB32()).tone;

  Color coveShiftTone(double delta) {
    final hct = Hct.fromInt(toARGB32());
    return Color(
      Hct.from(
        hct.hue,
        hct.chroma,
        clampDouble(hct.tone + delta, 0, 100),
      ).toInt(),
    );
  }
}
