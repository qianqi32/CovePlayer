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

/// 黑白随明暗反转。彩色用 HCT 控制文字和图标在中性表面上的对比度。
({Color primary, Color onPrimary}) resolveCoveAccent(
  Color? accent,
  Brightness brightness, {
  CoveColorStyle style = CoveColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final color = accent ?? Colors.black;
  if (style == CoveColorStyle.monochrome || _classic(color)) {
    return (
      primary: dark ? Colors.white : Colors.black,
      onPrimary: dark ? Colors.black : Colors.white,
    );
  }
  final seed = Hct.fromInt(color.toARGB32());
  final chroma = style == CoveColorStyle.soft
      ? math.min(32.0, seed.chroma * .55)
      : seed.chroma;
  // 留出 sRGB 量化余量，亮色上限兼顾白色按钮文字的 4.5:1 对比度。
  final tone = dark
      ? clampDouble(seed.tone, 68.5, 81.5)
      : clampDouble(seed.tone, 34.5, 49);
  final primary = Color(Hct.from(seed.hue, chroma, tone).toInt());
  return (primary: primary, onPrimary: dark ? Colors.black : Colors.white);
}

bool _classic(Color color) =>
    color.toARGB32() == 0xff000000 || color.toARGB32() == 0xffffffff;

ColorScheme coveColorScheme({
  required Color seedColor,
  required Brightness brightness,
  bool oled = false,
  CoveColorStyle style = CoveColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final classic = _classic(seedColor) || style == CoveColorStyle.monochrome;
  final seed = Hct.fromInt(classic ? 0xff000000 : seedColor.toARGB32());
  final scheme = classic
      ? SchemeMonochrome(sourceColorHct: seed, isDark: dark, contrastLevel: 0)
      : SchemeContent(sourceColorHct: seed, isDark: dark, contrastLevel: 0);
  final accent = resolveCoveAccent(seedColor, brightness, style: style);
  final chroma = style == CoveColorStyle.soft ? 12.0 : 22.0;
  final palette = TonalPalette.of(seed.hue, math.min(seed.chroma, chroma));
  final container = classic
      ? Color(dark ? 0xff28282e : 0xffeaeaee)
      : Color(palette.get(dark ? 26 : 92));
  final onContainer = classic
      ? Color(dark ? 0xffeaeaee : 0xff28282e)
      : Color(palette.get(dark ? 90 : 26));
  final plain = classic || style != CoveColorStyle.tinted;
  final tintChroma = plain ? 0.0 : math.min(seed.chroma / 6, 7.5);

  Color neutral(
    DynamicColor role, {
    double? darkTone,
    bool surface = false,
    int oledGray = 0,
  }) {
    if (dark && oled && surface && plain) {
      return Color.fromARGB(255, oledGray, oledGray, oledGray);
    }
    final tone = (dark ? darkTone : null) ?? role.getTone(scheme);
    return Color(Hct.from(seed.hue, surface ? tintChroma : 0, tone).toInt());
  }

  return ColorScheme(
    brightness: brightness,
    primary: accent.primary,
    onPrimary: accent.onPrimary,
    surfaceTint: Colors.transparent,
    primaryContainer: container,
    onPrimaryContainer: onContainer,
    secondary: accent.primary,
    onSecondary: accent.onPrimary,
    secondaryContainer: container,
    onSecondaryContainer: onContainer,
    tertiary: accent.primary,
    onTertiary: accent.onPrimary,
    tertiaryContainer: container,
    onTertiaryContainer: onContainer,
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
        ? (dark ? const Color(0xff121212) : Colors.white)
        : neutral(MaterialDynamicColors.surface, surface: true),
    surfaceBright: plain && !dark
        ? Colors.white
        : neutral(
            MaterialDynamicColors.surfaceBright,
            surface: true,
            oledGray: 18,
          ),
    surfaceDim: neutral(MaterialDynamicColors.surfaceDim, surface: true),
    surfaceContainerLowest: neutral(
      MaterialDynamicColors.surfaceContainerLowest,
      surface: true,
    ),
    surfaceContainerLow: neutral(
      MaterialDynamicColors.surfaceContainerLow,
      surface: true,
      oledGray: 5,
    ),
    surfaceContainer: plain && !dark
        ? const Color(0xFFF2F2F2)
        : neutral(
            MaterialDynamicColors.surfaceContainer,
            surface: true,
            oledGray: 8,
            darkTone: _darkCardTone,
          ),
    surfaceContainerHigh: neutral(
      MaterialDynamicColors.surfaceContainerHigh,
      surface: true,
      oledGray: 12,
      darkTone: _darkBlockTone,
    ),
    surfaceContainerHighest: neutral(
      MaterialDynamicColors.surfaceContainerHighest,
      surface: true,
      oledGray: 18,
      darkTone: _darkInsetTone,
    ),
  );
}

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
