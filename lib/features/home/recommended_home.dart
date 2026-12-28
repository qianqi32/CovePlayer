import '../../core/storage/app_preferences.dart';

const streamingProviders = [
  ('Netflix', '8'),
  ('Disney+', '337'),
  ('Apple TV+', '350'),
  ('Prime Video', '9'),
  ('HBO Max', '1899'),
];

CupertinoHomePageConfiguration recommendedHomePage(String id) {
  const movie = CupertinoHomeTmdbMediaType.movie;
  const series = CupertinoHomeTmdbMediaType.series;
  CupertinoHomeComponentConfiguration row(
    String key,
    String title,
    CupertinoHomeTmdbQuery query, {
    CupertinoHomeComponentView view = CupertinoHomeComponentView.topInfo,
    CupertinoHomeTmdbMediaType type = movie,
    bool ranked = false,
  }) => CupertinoHomeComponentConfiguration(
    id: key,
    title: title,
    source: CupertinoHomeComponentSource.featured,
    view: view,
    cardSize: view == CupertinoHomeComponentView.posterStack
        ? CupertinoHomeCardSize.large
        : CupertinoHomeCardSize.medium,
    showRank: ranked,
    showRating: !ranked,
    dataSource: CupertinoHomeDataSourceConfiguration.tmdb(
      query,
      tmdbMediaType: type,
    ),
  );
  CupertinoHomeComponentConfiguration categories(
    String key,
    String title,
    CupertinoHomeTmdbQuery query,
    List<(String, String)> choices,
  ) => CupertinoHomeComponentConfiguration(
    id: key,
    title: title,
    source: CupertinoHomeComponentSource.libraries,
    view: CupertinoHomeComponentView.categoryLandscape,
    categories: [
      for (final (label, filter) in choices)
        HomeCategory(
          label,
          CupertinoHomeDataSourceConfiguration.tmdb(
            query,
            filterId: filter,
            filterName: label,
            tmdbMediaType: query == CupertinoHomeTmdbQuery.animationDay
                ? series
                : movie,
            watchRegion: query == CupertinoHomeTmdbQuery.watchProvider
                ? 'US'
                : 'CN',
          ),
        ),
    ],
  );
  return CupertinoHomePageConfiguration(
    id: id,
    name: '推荐',
    icon: CupertinoHomePageIcon.star,
    iconArtwork: 'portrait_17',
    carouselEnabled: true,
    carouselSource: const CupertinoHomeDataSourceConfiguration.tmdb(
      CupertinoHomeTmdbQuery.trending,
    ),
    components: [
      row(
        'trend_tv',
        '热门剧集趋势',
        CupertinoHomeTmdbQuery.weeklyTrend,
        view: CupertinoHomeComponentView.landscape,
        type: series,
        ranked: true,
      ),
      row(
        'trend_movie',
        '热门电影趋势',
        CupertinoHomeTmdbQuery.weeklyTrend,
        view: CupertinoHomeComponentView.landscape,
        ranked: true,
      ),
      row('tmdb_movies', '热门电影', CupertinoHomeTmdbQuery.movies),
      row(
        'tmdb_animation',
        '热门动画',
        CupertinoHomeTmdbQuery.animation,
        type: series,
      ),
      categories(
        'anime_calendar',
        '追番日历',
        CupertinoHomeTmdbQuery.animationDay,
        [for (var day = 1; day <= 7; day++) ('周${'一二三四五六日'[day - 1]}', '$day')],
      ),
      row(
        'acclaimed_tv',
        '高分口碑剧集',
        CupertinoHomeTmdbQuery.topRated,
        type: series,
      ),
      categories('genres', '按分类浏览', CupertinoHomeTmdbQuery.genre, const [
        ('动画', '16'),
        ('喜剧', '35'),
        ('科幻', '878'),
        ('悬疑', '9648'),
        ('动作', '28'),
        ('纪录片', '99'),
      ]),
      categories(
        'platforms',
        '流媒体平台',
        CupertinoHomeTmdbQuery.watchProvider,
        streamingProviders,
      ),
      row(
        'tmdb_topRated_tv',
        'TMDB 高分剧集 Top',
        CupertinoHomeTmdbQuery.topRated,
        type: series,
        view: CupertinoHomeComponentView.posterStack,
      ),
      row(
        'tmdb_topRated',
        '高分电影精选合集',
        CupertinoHomeTmdbQuery.topRated,
        view: CupertinoHomeComponentView.playlist,
      ),
    ],
  );
}
