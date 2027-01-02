import '../../core/storage/app_preferences.dart';

import '../library/tmdb_api.dart';

const streamingProviders = tmdbProviders;

CupertinoHomePageConfiguration recommendedHomePage(String id) {
  const movie = CupertinoHomeTmdbMediaType.movie;
  const series = CupertinoHomeTmdbMediaType.series;
  CupertinoHomeComponentConfiguration row(
    String key,
    String title,
    CupertinoHomeTmdbQuery query, {
    CupertinoHomeComponentView view = CupertinoHomeComponentView.poster,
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
      row('tmdb_nowPlaying', '正在热映', CupertinoHomeTmdbQuery.nowPlaying),
      row(
        'tmdb_onTheAir',
        '正在热播剧集',
        CupertinoHomeTmdbQuery.onTheAir,
        type: series,
      ),
      categories(
        'anime_calendar',
        '追番日历',
        CupertinoHomeTmdbQuery.animationDay,
        [for (var day = 1; day <= 7; day++) ('周${'一二三四五六日'[day - 1]}', '$day')],
      ),
      row('tmdb_upcoming', '即将上映', CupertinoHomeTmdbQuery.upcoming),
      row(
        'tmdb_chineseDrama',
        '华语热剧',
        CupertinoHomeTmdbQuery.chineseDrama,
        type: series,
      ),
      row(
        'tmdb_japaneseAnimation',
        '热门日漫',
        CupertinoHomeTmdbQuery.japaneseAnimation,
        type: series,
      ),
      row(
        'tmdb_chineseAnimation',
        '热门国漫',
        CupertinoHomeTmdbQuery.chineseAnimation,
        type: series,
      ),
      row('tmdb_variety', '热门综艺', CupertinoHomeTmdbQuery.variety, type: series),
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
      categories(
        'studios',
        '精选出品方',
        CupertinoHomeTmdbQuery.company,
        tmdbFeaturedStudios,
      ),
      row(
        'tmdb_topRated_tv',
        '高分口碑剧集',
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
