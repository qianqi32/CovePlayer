import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/appearance_settings_page.dart';
import 'package:cove_player/features/home/cupertino_home_components.dart';
import 'package:cove_player/features/home/cupertino_search_page.dart';
import 'package:cove_player/ui/apple_navigation_dock.dart';
import 'package:cove_player/ui/apple_theme.dart';
import 'package:cove_player/ui/color.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;
import 'package:prism_ui/prism_ui.dart' as prism;

Widget _host(Widget child, {Color? accent, bool dark = false}) => MaterialApp(
  localizationsDelegates: const [
    PrismLocalizationsDelegate(),
    CoveLocalizations.delegate,
  ],
  themeAnimationDuration: Duration.zero,
  theme: dark
      ? AppTheme.dark(style: AppVisualStyle.cupertino, accentColor: accent)
      : AppTheme.light(AppVisualStyle.cupertino, null, accent),
  home: AppleMaterialTheme(
    child: CoveDesignSystemScope(
      style: CoveInterfaceStyle.cupertino,
      child: Scaffold(body: child),
    ),
  ),
);

Iterable<Color?> _fills(WidgetTester tester, Finder parent) => tester
    .widgetList<DecoratedBox>(
      find.descendant(of: parent, matching: find.byType(DecoratedBox)),
    )
    .map((box) => box.decoration)
    .whereType<ShapeDecoration>()
    .map((shape) => shape.color);

void main() {
  test('明黄、亮青和深蓝紫的明暗色阶、按钮及选中态对比度', () {
    double contrast(Color a, Color b) {
      final values = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (values.last + .05) / (values.first + .05);
    }

    for (final b in Brightness.values) {
      final dark = b == Brightness.dark;
      for (final color in [Colors.black, Colors.white]) {
        final scheme = coveColorScheme(seedColor: color, brightness: b);
        expect(scheme.primary, dark ? Colors.white : Colors.black);
        expect(scheme.primaryContainer, Color(dark ? 0xff28282e : 0xffeaeaee));
      }
      for (final seed in const [
        Color(0xffffff00),
        Color(0xff00ffff),
        Color(0xff000066),
        Color(0xff32005c),
      ]) {
        ColorScheme palette(CoveColorStyle style) =>
            coveColorScheme(seedColor: seed, brightness: b, style: style);
        final vivid = palette(CoveColorStyle.vivid);
        final soft = palette(CoveColorStyle.soft);
        final tinted = palette(CoveColorStyle.tinted);
        expect(
          palette(CoveColorStyle.monochrome).primary,
          dark ? Colors.white : Colors.black,
        );
        expect(soft.surface, vivid.surface);
        expect(
          Hct.fromInt(soft.primary.toARGB32()).chroma,
          lessThan(Hct.fromInt(vivid.primary.toARGB32()).chroma),
        );
        expect(tinted.surfaceContainer, isNot(vivid.surfaceContainer));
        for (final scheme in [soft, vivid, tinted]) {
          expect(
            scheme.primary.coveTone,
            dark ? inInclusiveRange(68, 82) : inInclusiveRange(34, 52),
          );
          expect(
            scheme.primaryContainer.coveTone,
            dark ? inInclusiveRange(24, 30) : inInclusiveRange(90, 93),
          );
          expect(
            scheme.onPrimaryContainer.coveTone,
            dark ? inInclusiveRange(88, 92) : inInclusiveRange(24, 30),
          );
          expect(
            contrast(scheme.primary, scheme.onPrimary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    }
  });

  test('鲜明主题的表面、文字和轮廓使用 HCT 零彩度，强调色位于可读色阶', () {
    for (final brightness in Brightness.values) {
      for (final seed in const [Color(0xFFF44336), Color(0xFFFFEB3B)]) {
        final scheme = coveColorScheme(
          seedColor: seed,
          brightness: brightness,
          style: CoveColorStyle.vivid,
        );
        expect(
          scheme.primary.coveTone,
          brightness == Brightness.dark
              ? inInclusiveRange(68, 82)
              : inInclusiveRange(34, 52),
        );
        for (final color in [
          scheme.surface,
          scheme.surfaceBright,
          scheme.surfaceDim,
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
          scheme.onSurface,
          scheme.onSurfaceVariant,
          scheme.outline,
          scheme.outlineVariant,
        ]) {
          expect(color.r, color.g);
          expect(color.g, color.b);
          // HCT 从 sRGB 反算时，连纯白也有残余彩度，比较同亮度的零彩度目标色。
          final hct = Hct.fromInt(color.toARGB32());
          expect(color.toARGB32(), Hct.from(0, 0, hct.tone).toInt());
        }
      }
    }
  });

  testWidgets('无封面的艺术背景只绘制底色，玻璃工具按钮始终使用墨色', (tester) async {
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    expect(prefs.cupertinoBackgroundStyle, CupertinoBackgroundStyle.artwork);
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        _host(
          CoveCupertinoGeneralScope(
            preferences: prefs,
            notifier: null,
            child: Stack(
              children: [
                const Positioned.fill(child: CoveCupertinoBackdrop()),
                CoveCupertinoGlassIconButton(
                  icon: CupertinoIcons.add,
                  label: '添加',
                  onPressed: () {},
                ),
              ],
            ),
          ),
          accent: const Color(0xFFF44336),
          dark: dark,
        ),
      );
      final backdrop = find.byType(CoveCupertinoBackdrop);
      expect(
        find.descendant(of: backdrop, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      final fill = tester.widget<ColoredBox>(
        find.descendant(of: backdrop, matching: find.byType(ColoredBox)),
      );
      expect(
        fill.color,
        dark ? const Color(0xff121212) : const Color(0xFFF2F2F2),
      );
      final icon = tester.widget<Icon>(find.byIcon(CupertinoIcons.add));
      expect(icon.color?.toARGB32(), dark ? 0xFFFFFFFF : 0xFF000000);
    }
  });

  test('默认色板和主题为黑白自适应', () {
    expect(AppPreferences().accentColor, Colors.black);
    expect(AppPreferences.defaultAccentColors.first, 0xff000000);
    for (final style in AppVisualStyle.values) {
      final light = AppTheme.light(style).colorScheme;
      final dark = AppTheme.dark(style: style).colorScheme;
      expect([light.primary, light.onPrimary], [Colors.black, Colors.white]);
      expect([dark.primary, dark.onPrimary], [Colors.white, Colors.black]);
    }
  });

  testWidgets('深色主题下黑色色球保留选中描边', (tester) async {
    await tester.pumpWidget(
      _host(
        SingleChildScrollView(
          child: CupertinoAppearanceSheet(preferences: AppPreferences()),
        ),
        dark: true,
      ),
    );
    final swatch = find.byWidgetPredicate(
      (w) => w is Semantics && (w.properties.label ?? '').contains('#000000'),
    );
    expect(tester.widget<Semantics>(swatch).properties.selected, isTrue);
    final edges = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: swatch, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>();
    expect(
      edges.any(
        (d) =>
            d.shape == BoxShape.circle &&
            d.border?.top.color == Colors.white &&
            d.border?.top.width == 2,
      ),
      isTrue,
    );
  });

  testWidgets('开关、来源抽屉和主按钮同步响应主题变化', (tester) async {
    for (final (dark, accent) in <(bool, Color?)>[
      (false, null),
      (true, null),
      (false, Colors.red),
      (true, Colors.blue),
    ]) {
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              prism.Switch(value: true, onChanged: (_) {}),
              CoveButton(onPressed: () {}, child: const Text('CTA')),
              const Expanded(
                child: CupertinoSearchSourcePicker(
                  servers: [],
                  includeTmdb: true,
                  selectedSourceIds: {'tmdb'},
                  defaultSourceIds: {'tmdb'},
                  tmdbSourceId: 'tmdb',
                ),
              ),
            ],
          ),
          dark: dark,
          accent: accent,
        ),
      );
      await tester.pumpAndSettle();
      final expected = resolveCoveAccent(
        accent,
        dark ? Brightness.dark : Brightness.light,
      ).primary;
      final contrast =
          ThemeData.estimateBrightnessForColor(expected) == Brightness.dark
          ? Colors.white
          : Colors.black;
      final context = tester.element(find.byType(prism.Switch));
      expect(
        prism.ColorScheme.of(context).primary.toARGB32(),
        expected.toARGB32(),
      );
      expect(prism.ColorScheme.of(context).onPrimary, contrast);
      final fills = _fills(
        tester,
        find.byType(prism.Switch),
      ).map((color) => color?.toARGB32());
      expect(
        fills,
        containsAll([
          expected.toARGB32(),
          (expected == Colors.white ? Colors.black : Colors.white).toARGB32(),
        ]),
      );
      final check = tester.widget<CupertinoCheckbox>(
        find.byType(CupertinoCheckbox),
      );
      expect(check.activeColor?.toARGB32(), expected.toARGB32());
      expect(check.checkColor, contrast);
      final buttons = tester.widgetList<CupertinoButton>(
        find.byType(CupertinoButton),
      );
      expect(
        buttons
            .where((b) => b.foregroundColor?.toARGB32() == expected.toARGB32())
            .length,
        greaterThanOrEqualTo(2),
      );
      expect(
        buttons.where((b) => b.color?.toARGB32() == expected.toARGB32()).length,
        greaterThanOrEqualTo(2),
      );
      final done = buttons.firstWhere(
        (b) => b.child is Text && b.color?.toARGB32() == expected.toARGB32(),
      );
      expect((done.child as Text).style?.color, contrast);
      expect(done.disabledColor.a, closeTo(.35, .01));
    }
  });

  testWidgets('搜索框默认胶囊填充，显式透明仍然可用', (tester) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              prism.SearchField(),
              prism.SearchField(fill: Colors.transparent),
            ],
          ),
          dark: dark,
        ),
      );
      final fields = tester.widgetList<prism.TextField>(
        find.byType(prism.TextField),
      );
      expect(fields.first.decoration!.filled, isTrue);
      expect(
        fields.first.decoration!.fillColor!.a,
        closeTo(dark ? .12 : .075, .001),
      );
      expect(fields.last.decoration!.fillColor, Colors.transparent);
    }
  });

  testWidgets('亮色主题下媒体底栏使用深色玻璃和分级图标颜色', (tester) async {
    for (final media in [false, true]) {
      await tester.pumpWidget(
        _host(
          Stack(
            children: [
              AppleNavigationDock(
                index: 0,
                onMedia: media,
                collapsed: false,
                hidden: false,
                onExpand: () {},
                onSearch: () {},
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(prism.FloatingNavigationBar);
      final colors = prism.ColorScheme.of(tester.element(bar));
      expect(colors.brightness, media ? Brightness.dark : Brightness.light);
      expect(colors.primary, media ? Colors.white : Colors.black);
      expect(colors.onSurfaceVariant.a, closeTo(.7, .001));
      expect(
        _fills(tester, bar).map((c) => c?.toARGB32()),
        contains(media ? 0x29ffffff : 0x14000000),
      );
    }
  });
}
