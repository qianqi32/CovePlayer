part of 'tmdb_api.dart';

enum TmdbDiscoverSort {
  popularityDesc('最热门'),
  voteAverageDesc('高评分'),
  releaseDateDesc('最新上映'),
  revenueDesc('票房');

  const TmdbDiscoverSort(this.label);
  final String label;
  String parameter(bool movie) => switch (this) {
    popularityDesc => 'popularity.desc',
    voteAverageDesc => 'vote_average.desc',
    releaseDateDesc =>
      movie ? 'primary_release_date.desc' : 'first_air_date.desc',
    revenueDesc => movie ? 'revenue.desc' : 'popularity.desc',
  };
}

const tmdbFeaturedStudios = [
  ('Pixar', '3'),
  ('吉卜力', '10342'),
  ('A24', '41077'),
  ('Marvel Studios', '420'),
  ('HBO', '3268'),
  ('Netflix Studios', '178464'),
  ('华纳兄弟', '174'),
  ('Sony Pictures', '5'),
];
const tmdbProviders = [
  ('Netflix', '8'),
  ('Disney+', '337'),
  ('Apple TV+', '350'),
  ('Prime Video', '9'),
  ('HBO Max', '1899'),
  ('Hulu', '15'),
  ('Paramount+', '531'),
];
const tmdbRegions = {
  'CN': '中国大陆',
  'JP': '日本',
  'KR': '韩国',
  'US': '美国',
  'GB': '英国',
  'HK': '中国香港',
  'TW': '中国台湾',
};

class TmdbDiscoverPageResult {
  const TmdbDiscoverPageResult(
    this.items,
    this.page,
    this.totalPages,
    this.totalResults,
  );
  final List<TmdbDiscoveryItem> items;
  final int page;
  final int totalPages;
  final int totalResults;
}

typedef _Query = CupertinoHomeTmdbQuery;

extension TmdbQueryType on CupertinoHomeTmdbQuery {
  bool get trend =>
      this == _Query.trending ||
      this == _Query.dailyTrend ||
      this == _Query.weeklyTrend;
  CupertinoHomeTmdbMediaType? get fixedType => switch (this) {
    _Query.upcoming || _Query.nowPlaying => CupertinoHomeTmdbMediaType.movie,
    _Query.animationDay ||
    _Query.onTheAir ||
    _Query.variety ||
    _Query.chineseDrama ||
    _Query.chineseAnimation ||
    _Query.japaneseAnimation => CupertinoHomeTmdbMediaType.series,
    _ => null,
  };
}

DateTime tmdbToday() => DateTime.now().toUtc().add(const Duration(hours: 8));

int tmdbWeekday(String? id) =>
    (int.tryParse(id ?? '') ?? tmdbToday().weekday).clamp(1, 7);

String nextAirDate(int weekday, {DateTime? now}) {
  final today = now ?? tmdbToday();
  return animationAirDate(
    weekday,
    now: today.add(Duration(days: (weekday - today.weekday) % 7)),
  );
}

class TmdbDiscoverFilters {
  TmdbDiscoverFilters(CupertinoHomeDataSourceConfiguration source)
    : query = source.tmdbQuery,
      mixed =
          source.tmdbQuery == _Query.trending ||
          (source.tmdbQuery.trend &&
              source.tmdbMediaType == CupertinoHomeTmdbMediaType.all),
      region = source.watchRegion,
      country = source.originCountry {
    movie = switch (query) {
      _Query.movies => true,
      _Query.series || _Query.animation => false,
      _ =>
        (query.fixedType ?? source.tmdbMediaType) !=
            CupertinoHomeTmdbMediaType.series,
    };
    final id = source.filterId;
    switch (query) {
      case _Query.genre:
        genre = id;
      case _Query.company:
        company = id;
      case _Query.watchProvider:
        provider = id;
      case _Query.decade:
        decade = int.tryParse(id ?? '');
      case _Query.animationDay:
        airDate = nextAirDate(tmdbWeekday(id));
        genre = '16';
      case _Query.animation:
        genre = '16';
      case _Query.chineseDrama:
        country ??= 'CN';
        excluded = '16,10764,10767';
      case _Query.japaneseAnimation:
      case _Query.chineseAnimation:
        country ??= query == _Query.chineseAnimation ? 'CN' : 'JP';
        genre = '16';
      case _Query.variety:
        genre = '10764|10767';
      default:
        break;
    }
    sort = TmdbDiscoverSort.values
        .where(
          (s) =>
              s.parameter(true) == source.sortBy ||
              s.parameter(false) == source.sortBy,
        )
        .firstOrNull;
  }

  final CupertinoHomeTmdbQuery query;
  final bool mixed;
  late bool movie;
  String region;
  String? country,
      genre,
      provider,
      company,
      excluded,
      airDate,
      dateFrom,
      dateTo;
  int? decade;
  TmdbDiscoverSort? sort;
  bool edited = false;
  String get type => movie ? 'movie' : 'tv';
  bool get combined =>
      edited ||
      [
        country,
        genre,
        provider,
        company,
        excluded,
        airDate,
        dateFrom,
        dateTo,
        decade,
        sort,
      ].any((value) => value != null);
  String get path => combined
      ? '/3/discover/$type'
      : switch (query) {
          _Query.trending ||
          _Query.weeklyTrend => '/3/trending/${mixed ? "all" : type}/week',
          _Query.dailyTrend => '/3/trending/${mixed ? "all" : type}/day',
          _Query.nowPlaying => '/3/movie/now_playing',
          _Query.upcoming => '/3/movie/upcoming',
          _Query.onTheAir => '/3/tv/on_the_air',
          _Query.topRated => '/3/$type/top_rated',
          _ => '/3/$type/popular',
        };

  Map<String, String> parameters(int page) {
    final date = movie ? 'primary_release_date' : 'first_air_date';
    final start = decade;
    final order =
        sort ??
        (start != null || query == _Query.topRated
            ? TmdbDiscoverSort.voteAverageDesc
            : TmdbDiscoverSort.popularityDesc);
    return {
      'page': '$page',
      if (combined) ...{
        'with_genres': ?genre,
        'without_genres': ?excluded,
        'with_origin_country': ?country,
        'with_companies': ?company,
        if (provider != null) ...{
          'with_watch_providers': provider!,
          'watch_region': region.isEmpty ? 'CN' : region,
        },
        'sort_by': order.parameter(movie),
        if (order == TmdbDiscoverSort.voteAverageDesc)
          'vote_count.gte': start != null && sort == null ? '500' : '100',
        '$date.gte': ?(dateFrom ?? (start == null ? null : '$start-01-01')),
        '$date.lte': ?(dateTo ?? (start == null ? null : '${start + 9}-12-31')),
        if (airDate != null) ...{
          'air_date.gte': airDate!,
          'air_date.lte': airDate!,
          'timezone': 'Asia/Shanghai',
        },
      },
    };
  }
}

extension TmdbPagedDiscovery on TmdbClient {
  Future<TmdbDiscoverPageResult> discoverPage(
    CupertinoHomeDataSourceConfiguration source, {
    int? page,
    TmdbDiscoverFilters? filters,
  }) async {
    final number = page ?? source.page;
    if (number < 1 || number > 500) {
      throw const TmdbApiException(null, 'TMDB 页码无效');
    }
    final request = filters ?? TmdbDiscoverFilters(source);
    final path = request.path;
    final movie = request.movie;
    final json = await _get(
      path,
      language: source.language,
      usePersistentCache: false,
      query: request.parameters(number),
    );
    final results = json['results'];
    if (results is! List) throw const TmdbApiException(null, 'TMDB 列表响应无效');
    final items = [
      for (final item in results.whereType<Map>())
        if (item['media_type'] != 'person' && item['id'] is int)
          TmdbDiscoveryItem.fromJson(
            item,
            isMovie: path.startsWith('/3/trending/all/')
                ? item['media_type'] == 'movie'
                : movie,
          ),
    ];
    return TmdbDiscoverPageResult(
      items,
      json['page'] as int? ?? number,
      json['total_pages'] as int? ??
          (results.length == 20 ? number + 1 : number),
      json['total_results'] as int? ?? items.length,
    );
  }
}
