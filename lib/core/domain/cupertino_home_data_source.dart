part of 'cupertino_home_configuration.dart';

class CupertinoHomeDataSourceConfiguration {
  const CupertinoHomeDataSourceConfiguration({
    required this.provider,
    this.widgetId,
    this.functionName,
    this.parameters = const {},
    this.serverSource = CupertinoHomeComponentSource.featured,
    this.tmdbQuery = CupertinoHomeTmdbQuery.trending,
    this.tmdbMediaType = CupertinoHomeTmdbMediaType.movie,
    this.serverId,
    this.filterId,
    this.filterName,
    this.watchRegion = 'CN',
    this.originCountry,
    this.sortBy,
    this.language = 'zh-CN',
    this.page = 1,
    this.itemCount = 20,
  });

  const CupertinoHomeDataSourceConfiguration.server(
    CupertinoHomeComponentSource source, {
    String? serverId,
    String? filterId,
    String? filterName,
  }) : this(
         provider: CupertinoHomeDataProvider.server,
         serverSource: source,
         serverId: serverId,
         filterId: filterId,
         filterName: filterName,
       );

  const CupertinoHomeDataSourceConfiguration.tmdb(
    CupertinoHomeTmdbQuery query, {
    String? filterId,
    String? filterName,
    String watchRegion = 'CN',
    String? originCountry,
    String? sortBy,
    String language = 'zh-CN',
    int page = 1,
    CupertinoHomeTmdbMediaType tmdbMediaType = CupertinoHomeTmdbMediaType.movie,
    int itemCount = 20,
  }) : this(
         provider: CupertinoHomeDataProvider.tmdb,
         tmdbQuery: query,
         filterId: filterId,
         filterName: filterName,
         watchRegion: watchRegion,
         originCountry: originCountry,
         sortBy: sortBy,
         language: language,
         page: page,
         tmdbMediaType: tmdbMediaType,
         itemCount: itemCount,
       );

  final CupertinoHomeDataProvider provider;
  final String? widgetId;
  final String? functionName;
  final Map<String, dynamic> parameters;
  final CupertinoHomeComponentSource serverSource;
  final CupertinoHomeTmdbQuery tmdbQuery;
  final CupertinoHomeTmdbMediaType tmdbMediaType;
  final String? serverId;
  final String? filterId;
  final String? filterName;
  final String watchRegion;
  final String? originCountry;
  final String? sortBy;
  final String language;
  final int page;
  final int itemCount;

  CupertinoHomeDataSourceConfiguration copyWith({
    CupertinoHomeDataProvider? provider,
    CupertinoHomeComponentSource? serverSource,
    CupertinoHomeTmdbQuery? tmdbQuery,
    CupertinoHomeTmdbMediaType? tmdbMediaType,
    String? serverId,
    bool clearServerId = false,
    String? filterId,
    bool clearFilterId = false,
    String? filterName,
    bool clearFilterName = false,
    String? watchRegion,
    String? originCountry,
    bool clearOriginCountry = false,
    String? sortBy,
    bool clearSortBy = false,
    String? language,
    int? page,
    int? itemCount,
  }) => CupertinoHomeDataSourceConfiguration(
    provider: provider ?? this.provider,
    widgetId: widgetId,
    functionName: functionName,
    parameters: parameters,
    serverSource: serverSource ?? this.serverSource,
    tmdbQuery: tmdbQuery ?? this.tmdbQuery,
    tmdbMediaType: tmdbMediaType ?? this.tmdbMediaType,
    serverId: clearServerId ? null : serverId ?? this.serverId,
    filterId: clearFilterId ? null : filterId ?? this.filterId,
    filterName: clearFilterName ? null : filterName ?? this.filterName,
    watchRegion: watchRegion ?? this.watchRegion,
    originCountry: clearOriginCountry
        ? null
        : originCountry ?? this.originCountry,
    sortBy: clearSortBy ? null : sortBy ?? this.sortBy,
    language: language ?? this.language,
    page: page ?? this.page,
    itemCount: itemCount ?? this.itemCount,
  );

  Map<String, Object> toJson() => {
    'provider': provider.name,
    if (provider == CupertinoHomeDataProvider.script) ...{
      'widgetId': widgetId!,
      'functionName': functionName!,
      'parameters': parameters,
    },
    'serverSource': serverSource.name,
    'tmdbQuery': tmdbQuery.name,
    'tmdbMediaType': tmdbMediaType.name,
    if (watchRegion != 'CN') 'watchRegion': watchRegion,
    'originCountry': ?originCountry,
    'sortBy': ?sortBy,
    'language': language,
    'page': page,
    'itemCount': itemCount,
    'serverId': ?serverId,
    'filterId': ?filterId,
    'filterName': ?filterName,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CupertinoHomeDataSourceConfiguration &&
          canonicalJson(toJson()) == canonicalJson(other.toJson());

  @override
  int get hashCode => canonicalJson(toJson()).hashCode;

  static CupertinoHomeDataSourceConfiguration? fromJson(Object? value) {
    if (value is! Map) return null;
    final provider = _enumByName(
      CupertinoHomeDataProvider.values,
      value['provider'],
    );
    final serverSource =
        _enumByName(
          CupertinoHomeComponentSource.values,
          value['serverSource'],
        ) ??
        CupertinoHomeComponentSource.featured;
    final tmdbQuery =
        _enumByName(CupertinoHomeTmdbQuery.values, value['tmdbQuery']) ??
        CupertinoHomeTmdbQuery.trending;
    final tmdbMediaType = value.containsKey('tmdbMediaType')
        ? _enumByName(CupertinoHomeTmdbMediaType.values, value['tmdbMediaType'])
        : CupertinoHomeTmdbMediaType.movie;
    final serverId = _optionalText(value['serverId'], 128);
    final filterId = _optionalText(value['filterId'], 128);
    final filterName = _optionalText(value['filterName'], 80);
    final watchRegion = value['watchRegion'] ?? 'CN';
    final origin = value['originCountry'];
    final sort = value['sortBy'];
    if (origin != null &&
        (origin is! String || !RegExp(r'^[A-Z]{2}$').hasMatch(origin))) {
      return null;
    }
    if (sort != null &&
        !const {
          'popularity.desc',
          'vote_average.desc',
          'primary_release_date.desc',
          'first_air_date.desc',
          'revenue.desc',
        }.contains(sort)) {
      return null;
    }
    if (tmdbQuery == CupertinoHomeTmdbQuery.animationDay &&
        (filterId is! String || !RegExp(r'^[1-7]$').hasMatch(filterId))) {
      return null;
    }
    if (tmdbQuery == CupertinoHomeTmdbQuery.decade &&
        (filterId is! String || !RegExp(r'^[0-9]{3}0$').hasMatch(filterId))) {
      return null;
    }
    final language = value['language'];
    final page = value['page'];
    final itemCount = value['itemCount'] ?? 20;
    if (provider == CupertinoHomeDataProvider.script &&
        (value['widgetId'] is! String ||
            value['functionName'] is! String ||
            value['parameters'] is! Map<String, dynamic>)) {
      return null;
    }
    if (provider == null ||
        serverId == _invalidText ||
        filterId == _invalidText ||
        filterName == _invalidText ||
        watchRegion is! String ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(watchRegion) ||
        language is! String ||
        language.trim().isEmpty ||
        language.length > 20 ||
        page is! int ||
        page < 1 ||
        page > 500 ||
        tmdbMediaType == null ||
        itemCount is! int ||
        itemCount < 1 ||
        itemCount > 40) {
      return null;
    }
    return CupertinoHomeDataSourceConfiguration(
      provider: provider,
      widgetId: provider == CupertinoHomeDataProvider.script
          ? value['widgetId']
          : null,
      functionName: provider == CupertinoHomeDataProvider.script
          ? value['functionName']
          : null,
      parameters: provider == CupertinoHomeDataProvider.script
          ? value['parameters']
          : const {},
      serverSource: serverSource,
      watchRegion: watchRegion,
      originCountry: origin as String?,
      sortBy: sort as String?,
      tmdbQuery: tmdbQuery,
      tmdbMediaType: tmdbMediaType,
      serverId: serverId as String?,
      filterId: filterId as String?,
      filterName: filterName as String?,
      language: language.trim(),
      page: page,
      itemCount: itemCount,
    );
  }
}
