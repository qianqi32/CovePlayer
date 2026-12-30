import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/theme_customization.dart';
import 'package:cove_player/features/home/theme_preview.dart';
import 'package:cove_player/ui/apple_navigation_dock.dart';
import 'package:cove_player/ui/apple_theme.dart';
import 'package:cove_player/ui/cove_cupertino_icons.dart';
import 'package:cove_player/ui/cove_cupertino_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppPreferences prefs;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    prefs = AppPreferences();
  });
  tearDown(() => prefs.dispose());
  Widget host(Widget child) => MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: CoveLocalizations.supportedLocales,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      PrismLocalizationsDelegate(),
      CoveLocalizations.delegate,
    ],
    theme: AppTheme.light(
      AppVisualStyle.cupertino,
      null,
      const Color(0xff2563eb),
    ),
    home: CoveCupertinoGeneralScope(
      preferences: prefs,
      notifier: null,
      child: AppleMaterialTheme(
        child: CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
  testWidgets('窄屏主题页显示完整影院预览、十色和两项独立开关', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      host(SingleChildScrollView(child: ThemeCustomization(prefs))),
    );
    expect(find.byType(ThemePreview), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(ThemePreview)).dy,
      greaterThanOrEqualTo(0),
    );
    expect(find.byType(CoveDockIcon), findsNWidgets(5));
    expect(find.text('Aa'), findsNothing);
    expect(prefs.accentColors, hasLength(10));
    expect(
      find.byType(CoveCupertinoSwitch, skipOffstage: false),
      findsNWidgets(2),
    );
    await tester.tap(find.byType(CoveCupertinoSwitch).first);
    await tester.pumpAndSettle();
    expect(prefs.amoledDarkMode, isTrue);
    await prefs.setThemeColorStyle(CoveColorStyle.monochrome);
    await tester.pumpAndSettle();
    expect(find.text('单色模式将忽略彩色强调色'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('固定底栏选中胶囊、四个标签和独立搜索入口', (tester) async {
    await prefs.setBottomNavigationStyle(AppBottomNavigationStyle.standard);
    var selected = 0;
    var searched = false;
    await tester.pumpWidget(
      host(
        Stack(
          children: [
            AppleNavigationDock(
              index: 0,
              collapsed: false,
              hidden: false,
              onExpand: () {},
              onSearch: () => searched = true,
              onChanged: (i) => selected = i,
            ),
          ],
        ),
      ),
    );
    for (final label in CoveCupertinoIcons.destinations) {
      expect(find.text(label), findsOneWidget);
    }
    final scheme = Theme.of(tester.element(find.byType(AppleNavigationDock)))
        .colorScheme;
    expect(
      tester.widget<CoveDockIcon>(find.byType(CoveDockIcon).first).color,
      scheme.onPrimaryContainer,
    );
    expect(
      tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where(
            (w) =>
                w.decoration is ShapeDecoration &&
                (w.decoration as ShapeDecoration).color ==
                    scheme.primaryContainer,
          ),
      hasLength(1),
    );
    await tester.tap(find.text('设置'));
    await tester.tap(find.text('搜索'));
    expect(selected, 3);
    expect(searched, isTrue);
  });
}
