import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Q = CupertinoHomeTmdbQuery;
typedef Source = CupertinoHomeDataSourceConfiguration;

void main() {
  late TmdbClient client;
  final urls = <Uri>[];
  setUp(() {
    urls.clear();
    client = TmdbClient(
      token: 'test',
      client: MockClient((request) async {
        urls.add(request.url);
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 3, 'title': 'movie', 'name': 'tv'},
            ],
            'page': 2,
            'total_pages': 12,
            'total_results': 231,
            'genres': [],
          }),
          200,
        );
      }),
    );
  });
  tearDown(() => client.dispose());

  test('固定榜单、趋势和分页元数据', () async {
    for (final (q, path, movie) in [
      (Q.dailyTrend, 'trending/movie/day', true),
      (Q.dailyTrend, 'trending/tv/day', false),
      (Q.weeklyTrend, 'trending/tv/week', false),
      (Q.upcoming, 'movie/upcoming', true),
      (Q.onTheAir, 'tv/on_the_air', false),
    ]) {
      final result = await client.discoverPage(
        Source.tmdb(
          q,
          tmdbMediaType: movie
              ? CupertinoHomeTmdbMediaType.movie
              : CupertinoHomeTmdbMediaType.series,
        ),
        page: 2,
      );
      expect(urls.last.path, '/3/$path');
      expect(urls.last.queryParameters['page'], '2');
      expect(result.items.single.isMovie, movie);
      expect(
        (result.page, result.totalPages, result.totalResults),
        (2, 12, 231),
      );
    }
  });

  test('华语剧、国漫、日漫、综艺使用标准剧集发现条件', () async {
    for (final (q, country, genres, excluded) in [
      (Q.chineseDrama, 'CN', null, '16,10764,10767'),
      (Q.chineseAnimation, 'CN', '16', null),
      (Q.japaneseAnimation, 'JP', '16', null),
      (Q.variety, null, '10764|10767', null),
    ]) {
      await client.discoverPage(Source.tmdb(q));
      expect(urls.last.path, '/3/discover/tv');
      final params = urls.last.queryParameters;
      expect(params['with_origin_country'], country);
      expect(params['with_genres'], genres);
      expect(params['without_genres'], excluded);
    }
  });

  test('固定榜改筛选后切入 discover，出品地和平台地区独立，日期按类型映射', () async {
    const source = Source.tmdb(
      Q.upcoming,
      originCountry: 'JP',
      sortBy: 'vote_average.desc',
    );
    final filters = TmdbDiscoverFilters(source)
      ..provider = '8'
      ..region = 'US'
      ..company = '3'
      ..genre = '16'
      ..dateFrom = '2020-01-01'
      ..dateTo = '2024-12-31';
    await client.discoverPage(source, filters: filters);
    expect(urls.last.path, '/3/discover/movie');
    expect(urls.last.queryParameters, containsPair('vote_count.gte', '100'));
    for (final e in {
      'with_genres': '16',
      'with_origin_country': 'JP',
      'with_companies': '3',
      'watch_region': 'US',
      'with_watch_providers': '8',
      'sort_by': 'vote_average.desc',
      'primary_release_date.gte': '2020-01-01',
      'primary_release_date.lte': '2024-12-31',
    }.entries) {
      expect(urls.last.queryParameters[e.key], e.value);
    }
    filters.sort = TmdbDiscoverSort.releaseDateDesc;
    expect(filters.parameters(1)['sort_by'], 'primary_release_date.desc');
    filters.movie = false;
    expect(filters.parameters(1)['sort_by'], 'first_air_date.desc');
    expect(filters.parameters(1)['first_air_date.lte'], '2024-12-31');
    expect(nextAirDate(1, now: DateTime.utc(2025, 1, 5)), '2025-01-06');
  });

  test('分类按媒体类型缓存，平台按片源地区请求', () async {
    for (final movie in [true, true, false]) {
      await client.filterOptions(kind: 'genre', isMovie: movie);
    }
    expect(urls, hasLength(2));
    await client.filterOptions(
      kind: 'watchProvider',
      isMovie: true,
      watchRegion: 'US',
    );
    expect(urls.last.queryParameters['watch_region'], 'US');
  });
}
