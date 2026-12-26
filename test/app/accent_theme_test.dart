import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/appearance_settings_page.dart';
import 'package:cove_player/features/home/cupertino_search_page.dart';
import 'package:cove_player/ui/apple_navigation_dock.dart';
import 'package:cove_player/ui/apple_theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
        CupertinoAppearanceSheet(preferences: AppPreferences()),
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
      final expected = accent ?? (dark ? Colors.white : Colors.black);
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
