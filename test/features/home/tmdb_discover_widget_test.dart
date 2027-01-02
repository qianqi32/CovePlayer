import 'dart:async';
import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/home/cupertino_home_content_controller.dart';
import 'package:cove_player/features/home/recommended_home.dart';
import 'package:cove_player/features/home/tmdb_discover_browse_page.dart';
import 'package:cove_player/features/home/tmdb_calendar_rail.dart';
import 'package:cove_player/features/home/tmdb_rail_controls.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response result(List<int> ids, {int page = 1, int pages = 1}) =>
    http.Response(
      jsonEncode({
        'page': page,
        'total_pages': pages,
        'results': [
          for (final id in ids)
            {'id': id, 'title': 'item-$id', 'name': 'item-$id'},
        ],
      }),
      200,
    );

void main() {
  Widget browse(
    MockClient httpClient, {
    ValueChanged<TmdbDiscoveryItem>? onOpen,
    CupertinoHomeDataSourceConfiguration? source,
  }) {
    final client = TmdbClient(token: 'test', client: httpClient);
    addTearDown(client.dispose);
    return MaterialApp(
      home: TmdbDiscoverBrowsePage(
        title: '发现',
        source:
            source ??
            const CupertinoHomeDataSourceConfiguration.tmdb(
              CupertinoHomeTmdbQuery.movies,
            ),
        client: client,
        preferences: AppPreferences(),
        onOpen: onOpen ?? (_) {},
      ),
    );
  }

  testWidgets('浏览页自动续页、失败重试、跨页去重、点击打开详情', (tester) async {
    final requests = <String?>[];
    int? opened;
    await tester.pumpWidget(
      browse(
        MockClient((r) async {
          requests.add(r.url.queryParameters['page']);
          if (requests.length == 1) return result([1], pages: 2);
          if (requests.length == 2) return http.Response('', 500);
          return result([1, 2], page: 2, pages: 2);
        }),
        onOpen: (item) => opened = item.id,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载失败，点击重试'));
    await tester.pumpAndSettle();
    expect(requests, ['1', '2', '2']);
    expect(find.text('item-1'), findsOneWidget);
    await tester.tap(find.text('item-2'));
    expect(opened, 2);
  });

  testWidgets('日历重置筛选清除日期和动画类型，回到剧集第一页', (tester) async {
    final requests = <Uri>[];
    await tester.pumpWidget(
      browse(
        MockClient((request) async {
          requests.add(request.url);
          return result([
            1,
          ], page: int.parse(request.url.queryParameters['page']!));
        }),
        source: const CupertinoHomeDataSourceConfiguration.tmdb(
          CupertinoHomeTmdbQuery.animationDay,
          filterId: '2',
          page: 2,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.single.queryParameters, contains('air_date.gte'));
    await tester.ensureVisible(find.text('重置筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置筛选'));
    await tester.pumpAndSettle();
    expect(requests.last.path, '/3/tv/popular');
    expect(requests.last.queryParameters['page'], '1');
    expect(requests.last.queryParameters, isNot(contains('air_date.gte')));
    expect(requests.last.queryParameters, isNot(contains('with_genres')));
    expect(find.text('重置筛选'), findsNothing);
  });

  testWidgets('切换排序后丢弃旧响应', (tester) async {
    final slow = Completer<http.Response>();
    final requests = <Uri>[];
    await tester.pumpWidget(
      browse(
        MockClient((r) async {
          requests.add(r.url);
          return requests.length == 1 ? slow.future : result([2]);
        }),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('排序'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('高评分'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    slow.complete(result([1]));
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters['sort_by'], 'vote_average.desc');
    expect(find.text('item-2'), findsOneWidget);
    expect(find.text('item-1'), findsNothing);
  });

  testWidgets('趋势切换与日历只拉选中项，返回命中缓存', (tester) async {
    final auth = ServerAuthenticator();
    final session = SessionController(SessionStore(), auth);
    final page = recommendedHomePage('test');
    final trend = page.components.first;
    final calendar = page.components.firstWhere(
      (c) => c.id == 'anime_calendar',
    );
    final requests = <Uri>[];
    final controller = CupertinoHomeContentController(
      session: session,
      tmdbToken: 'test',
      page: page.copyWith(
        carouselEnabled: false,
        components: [trend, calendar],
      ),
      client: MockClient((r) async {
        requests.add(r.url);
        return result([requests.length]);
      }),
    );
    addTearDown(() {
      controller.dispose();
      session.dispose();
      auth.dispose();
    });
    String? window;
    await tester.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final current = controller.snapshots[trend.id]!.source;
            final selected = controller.snapshots[calendar.id]!.source;
            return Center(
              child: Column(
                children: [
                  TmdbRailControls(
                    source: current,
                    onChanged: (v) => controller.selectRail(trend.id, v),
                    onMore: () => window = current.tmdbQuery.name,
                  ),
                  TmdbCalendarRail(
                    days: calendar.calendarDays,
                    selected: selected,
                    onChanged: (v) => controller.selectRail(calendar.id, v),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(
      controller.snapshots[calendar.id]!.source.filterId,
      '${tmdbToday().weekday}',
    );
    expect(find.textContaining('今天'), findsOneWidget);
    for (final label in ['今日', '更多', '本周', '明天']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(window, 'dailyTrend');
    expect(requests[2].path, '/3/trending/tv/day');
    expect(
      requests.last.queryParameters['air_date.gte'],
      nextAirDate(tmdbToday().weekday % 7 + 1),
    );
    await tester.tap(find.textContaining('今天'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(4));
    expect(controller.snapshots[trend.id]!.source, trend.dataSource);
  });
}
