import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/cupertino_custom_home_page.dart';
import 'package:cove_player/features/home/cupertino_home_shell.dart';
import 'package:cove_player/features/home/cupertino_home_component_preview.dart';
import 'package:cove_player/features/home/cupertino_home_content_controller.dart';
import 'package:cove_player/features/home/cupertino_public_home.dart';
import 'package:cove_player/features/home/recommended_home.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _EmptySession extends SessionController {
  _EmptySession(ServerAuthenticator auth) : super(SessionStore(), auth);
  @override
  bool get isLoading => false;
}

class _Preferences extends AppPreferences {
  @override
  String get tmdbReadAccessToken => '';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final page = recommendedHomePage('recommended');
  test('查询与筛选配置可往返，旧 JSON 不强制新增条件', () {
    for (final query in CupertinoHomeTmdbQuery.values) {
      final source = CupertinoHomeDataSourceConfiguration.tmdb(
        query,
        filterId: query == CupertinoHomeTmdbQuery.decade ? '1990' : '1',
        originCountry: 'JP',
        sortBy: 'vote_average.desc',
      );
      final loaded = CupertinoHomeDataSourceConfiguration.fromJson(
        jsonDecode(jsonEncode(source.toJson())),
      );
      expect(loaded, source);
      expect(loaded.hashCode, source.hashCode);
      final legacy = source.toJson()
        ..remove('sortBy')
        ..remove('originCountry');
      expect(
        CupertinoHomeDataSourceConfiguration.fromJson(legacy),
        source.copyWith(clearOriginCountry: true, clearSortBy: true),
      );
    }
  });
  test('推荐页十五个组件和轮播均可持久化，已有页面不被覆盖', () async {
    final prefs = AppPreferences();
    await prefs.initializeCupertinoHomePage(page);
    final saved = prefs.availableHomePages({}).single;
    expect(saved.name, '推荐');
    expect(saved.carouselSource.tmdbQuery, CupertinoHomeTmdbQuery.trending);
    expect(saved.components.map((row) => row.id), [
      'trend_tv',
      'trend_movie',
      'tmdb_nowPlaying',
      'tmdb_onTheAir',
      'anime_calendar',
      'tmdb_upcoming',
      'tmdb_chineseDrama',
      'tmdb_japaneseAnimation',
      'tmdb_chineseAnimation',
      'tmdb_variety',
      'genres',
      'platforms',
      'studios',
      'tmdb_topRated_tv',
      'tmdb_topRated',
    ]);
    expect(saved.components.where((c) => c.showRank), hasLength(2));
    expect(
      saved.components
          .where((c) => c.view.isCategory)
          .map((c) => c.categories.length),
      [7, 6, 7, 8],
    );
    expect(
      saved.components
          .firstWhere((c) => c.id == 'platforms')
          .categories
          .first
          .source
          .watchRegion,
      'US',
    );
    expect(saved.components.last.view, CupertinoHomeComponentView.playlist);
    await prefs.setCupertinoHomePages([saved.copyWith(name: '我的主页')]);
    await prefs.initializeCupertinoHomePage(page);
    expect(prefs.cupertinoHomePages.single.name, '我的主页');
    final legacy = page.components.first.toJson()..remove('showRank');
    expect(
      CupertinoHomeComponentConfiguration.fromJson(legacy)!.showRank,
      isFalse,
    );
    expect(
      CupertinoHomeDataSourceConfiguration.fromJson(
        page.carouselSource.toJson(),
      )!.watchRegion,
      'CN',
    );
  });
  testWidgets('无服务器自动进入可编辑推荐，删除后保留干净空态，可以重新添加', (tester) async {
    final auth = ServerAuthenticator();
    final session = _EmptySession(auth);
    addTearDown(session.dispose);
    addTearDown(auth.dispose);
    final prefs = AppPreferences();
    await prefs.setTmdbUserToken('test');
    await tester.pumpWidget(
      MaterialApp(
        home: CupertinoHomeShell(
          session: session,
          preferences: prefs,
          settings: const SizedBox(),
          onAdd: () {},
          onAddServer: (_) async {},
          onBatchImport: () async {},
          onAddLocal: () async {},
          onLocal: () async {},
          onRemote: ({addProtocol}) async {},
          onEditServer: (_) async {},
          onChangeServerIcon: (_) async {},
          onShowServerStatistics: (_) async {},
          onServerRoutes: (_) async {},
          onChangeServerPassword: (_) async {},
          onReauthenticate: (_) async {},
          onNote: (_) async {},
          onFolder: (_) async {},
          onPrivate: (_, _) async {},
          onDeleteServer: (_) async {},
          initialTab: 0,
          onTabChanged: (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CupertinoCustomHomePage), findsOneWidget);
    expect(find.text('添加服务器'), findsNothing);
    expect(find.text('本地文件'), findsNothing);
    expect(find.text('推荐'), findsWidgets);
    await prefs.setCupertinoHomePages([]);
    await tester.pump();
    await tester.pump();
    expect(find.text('无可用资源'), findsOneWidget);
    expect(find.text('请在资源管理中添加媒体服务器'), findsOneWidget);
    await AppPreferences().initializeCupertinoHomePage(page);
    expect(
      await const FlutterSecureStorage().read(key: 'cupertino_home_pages'),
      '[]',
    );
    await prefs.saveCupertinoHomeLayout(recommendedHomePage('new'));
    await tester.pump();
    expect(find.byType(CupertinoCustomHomePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('未配置 TMDB 时直接显示空态', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CupertinoPublicHome(
          preferences: _Preferences(),
          sourceControl: const Text('页面管理'),
        ),
      ),
    );
    expect(find.text('无可用资源'), findsOneWidget);
    expect(find.text('页面管理'), findsOneWidget);
  });
  testWidgets('榜单序号和合集完整列表入口', (tester) async {
    const items = [
      TmdbDiscoveryItem(
        id: 1,
        title: '电影',
        overview: '简介',
        date: '2020',
        isMovie: true,
      ),
    ];
    HomeCategoryContent? opened;
    Future<void> render(CupertinoHomeComponentConfiguration component) =>
        tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: CupertinoHomeComponentPreview(
                component: component,
                snapshot: CupertinoHomeContentSnapshot(
                  source: component.dataSource,
                  connectionState: ConnectionState.done,
                  tmdbItems: items,
                ),
                onCategory: (entry) => opened = entry,
              ),
            ),
          ),
        );
    await render(page.components.first);
    expect(find.text('1'), findsOneWidget);
    await render(
      page.components.firstWhere(
        (row) => row.view == CupertinoHomeComponentView.posterStack,
      ),
    );
    expect(find.byType(CupertinoPublicImage), findsOneWidget);
    await render(page.components.last);
    await tester.tap(find.text('1 部作品'));
    expect(opened?.publicItems, items);
  });
  testWidgets('追番日历可横滑到周日并打开对应的放送列表', (tester) async {
    final component = page.components.firstWhere(
      (row) => row.id == 'anime_calendar',
    );
    final days = [
      for (final category in component.categories)
        HomeCategoryContent(
          category,
          publicItems: [
            TmdbDiscoveryItem(
              id: int.parse(category.source.filterId!),
              title: category.title,
              overview: '',
              isMovie: false,
            ),
          ],
          total: 1,
        ),
    ];
    HomeCategoryContent? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 340,
            child: CupertinoHomeComponentPreview(
              component: component,
              snapshot: CupertinoHomeContentSnapshot(
                source: component.dataSource,
                connectionState: ConnectionState.done,
                categories: days,
              ),
              onCategory: (entry) => opened = entry,
            ),
          ),
        ),
      ),
    );
    expect(find.text('周一'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(-720, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周日'));
    expect(opened?.publicItems.single.id, 7);
  });
  test('趋势、放送日和年代筛选使用真实 TMDB 路由', () async {
    final urls = <Uri>[];
    final client = TmdbClient(
      token: 'test',
      client: MockClient((request) async {
        urls.add(request.url);
        return http.Response(jsonEncode({'results': []}), 200);
      }),
    );
    addTearDown(client.dispose);
    await client.discover(TmdbDiscoveryCategory.series, weeklyTrend: true);
    await client.discover(TmdbDiscoveryCategory.movies, weeklyTrend: true);
    await client.discover(TmdbDiscoveryCategory.animation, animationWeekday: 1);
    await client.discover(TmdbDiscoveryCategory.movies, decade: 1990);
    expect(urls.map((url) => url.path), [
      '/3/trending/tv/week',
      '/3/trending/movie/week',
      '/3/discover/tv',
      '/3/discover/movie',
    ]);
    expect(urls[2].queryParameters['air_date.gte'], animationAirDate(1));
    expect(urls[2].queryParameters['air_date.lte'], animationAirDate(1));
    expect(urls[3].queryParameters['primary_release_date.lte'], '1999-12-31');
    expect(animationAirDate(1, now: DateTime(2025, 1, 1)), '2024-12-30');
  });
}
