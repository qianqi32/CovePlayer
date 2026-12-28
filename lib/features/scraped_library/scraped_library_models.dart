enum ScrapedSourceKind { local, smb, webdav }

enum ScrapedContentType { auto, movie, series }

enum ScrapedKind { movie, series }

enum MatchStatus { matched, conflict, unmatched }

typedef Json = Map<String, dynamic>;

class ScrapedLibraryConfig {
  const ScrapedLibraryConfig({
    required this.id,
    required this.name,
    required this.rootPath,
    this.metadataLanguage = 'zh-CN',
    this.connectionId,
    this.sourceRoot,
    this.rootName,
    required this.sourceKind,
    this.contentType = ScrapedContentType.auto,
    this.recursive = true,
    this.preferLocalNfo = true,
    this.autoGroupVersions = true,
    this.autoUpdateOnOpen = true,
    this.lastScannedAt,
    this.itemCount = 0,
    this.unmatchedCount = 0,
    this.conflictCount = 0,
  });
  final String id;
  final String name;
  final String rootPath;
  final String metadataLanguage;
  final String? connectionId;
  final String? sourceRoot;
  final String? rootName;
  final ScrapedSourceKind sourceKind;
  final ScrapedContentType contentType;
  final bool recursive;
  final bool preferLocalNfo;
  final bool autoGroupVersions;
  final bool autoUpdateOnOpen;
  final DateTime? lastScannedAt;
  final int itemCount;
  final int unmatchedCount;
  final int conflictCount;
  String get sourceLabel => switch (sourceKind) {
    ScrapedSourceKind.local => '本地',
    ScrapedSourceKind.smb => 'SMB',
    ScrapedSourceKind.webdav => 'WebDAV',
  };
  Json toJson() => {
    'id': id,
    'name': name,
    'rootPath': rootPath,
    'metadataLanguage': metadataLanguage,
    'connectionId': connectionId,
    'sourceRoot': sourceRoot,
    'rootName': rootName,
    'sourceKind': sourceKind.name,
    'contentType': contentType.name,
    'recursive': recursive,
    'preferLocalNfo': preferLocalNfo,
    'autoGroupVersions': autoGroupVersions,
    'autoUpdateOnOpen': autoUpdateOnOpen,
    'lastScannedAt': lastScannedAt?.millisecondsSinceEpoch,
    'itemCount': itemCount,
    'unmatchedCount': unmatchedCount,
    'conflictCount': conflictCount,
  };
  factory ScrapedLibraryConfig.fromJson(Json json) => ScrapedLibraryConfig(
    id: json['id'],
    name: json['name'],
    rootPath: json['rootPath'],
    metadataLanguage: json['metadataLanguage'],
    connectionId: json['connectionId'],
    sourceRoot: json['sourceRoot'],
    rootName: json['rootName'],
    sourceKind: ScrapedSourceKind.values.byName(json['sourceKind']),
    contentType: ScrapedContentType.values.byName(json['contentType']),
    recursive: json['recursive'],
    preferLocalNfo: json['preferLocalNfo'],
    autoGroupVersions: json['autoGroupVersions'],
    autoUpdateOnOpen: json['autoUpdateOnOpen'],
    lastScannedAt: json['lastScannedAt'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(json['lastScannedAt']),
    itemCount: json['itemCount'],
    unmatchedCount: json['unmatchedCount'],
    conflictCount: json['conflictCount'],
  );
}

class ScrapedWork {
  const ScrapedWork({
    required this.id,
    required this.libraryId,
    required this.title,
    required this.kind,
    this.tmdbId,
    this.year,
    this.imdbId,
    this.originalTitle,
    this.overview,
    this.posterUrl,
    this.backdropUrl,
    this.localPosterPath,
    this.localBackdropPath,
    this.candidatesJson,
    this.rating,
    this.genres = const [],
    required this.matchStatus,
    required this.addedAt,
    required this.updatedAt,
  });
  final String id;
  final String libraryId;
  final String title;
  final ScrapedKind kind;
  final int? tmdbId;
  final int? year;
  final String? imdbId;
  final String? originalTitle;
  final String? overview;
  final String? posterUrl;
  final String? backdropUrl;
  final String? localPosterPath;
  final String? localBackdropPath;
  final String? candidatesJson;
  final double? rating;
  final List<String> genres;
  final MatchStatus matchStatus;
  final DateTime addedAt;
  final DateTime updatedAt;

  Json toJson() => {
    'id': id,
    'libraryId': libraryId,
    'title': title,
    'kind': kind.name,
    'tmdbId': tmdbId,
    'year': year,
    'imdbId': imdbId,
    'originalTitle': originalTitle,
    'overview': overview,
    'posterUrl': posterUrl,
    'backdropUrl': backdropUrl,
    'localPosterPath': localPosterPath,
    'localBackdropPath': localBackdropPath,
    'candidatesJson': candidatesJson,
    'rating': rating,
    'genres': genres,
    'matchStatus': matchStatus.name,
    'addedAt': addedAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };
  factory ScrapedWork.fromJson(Json json) => ScrapedWork(
    id: json['id'],
    libraryId: json['libraryId'],
    title: json['title'],
    kind: ScrapedKind.values.byName(json['kind']),
    tmdbId: json['tmdbId'],
    year: json['year'],
    imdbId: json['imdbId'],
    originalTitle: json['originalTitle'],
    overview: json['overview'],
    posterUrl: json['posterUrl'],
    backdropUrl: json['backdropUrl'],
    localPosterPath: json['localPosterPath'],
    localBackdropPath: json['localBackdropPath'],
    candidatesJson: json['candidatesJson'],
    rating: (json['rating'] as num?)?.toDouble(),
    genres: List<String>.from(json['genres']),
    matchStatus: MatchStatus.values.byName(json['matchStatus']),
    addedAt: DateTime.fromMillisecondsSinceEpoch(json['addedAt']),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt']),
  );
}

class ScrapedMediaFile {
  const ScrapedMediaFile({
    required this.id,
    required this.libraryId,
    required this.folderPath,
    required this.sourcePath,
    required this.fileName,
    this.workId,
    this.episodeTitle,
    this.episodeOverview,
    this.stillUrl,
    this.versionLabel,
    this.playPath,
    this.playFolder,
    this.metadataStamp,
    required this.fileSize,
    this.modifiedAt,
    this.isDiscFolder = false,
    this.manual = false,
    this.seasonNumber,
    this.episodeNumber,
    required this.matchStatus,
  });
  final String id;
  final String libraryId;
  final String folderPath;
  final String sourcePath;
  final String fileName;
  final String? workId;
  final String? episodeTitle;
  final String? episodeOverview;
  final String? stillUrl;
  final String? versionLabel;
  final String? playPath;
  final String? playFolder;
  final String? metadataStamp;
  final int fileSize;
  final DateTime? modifiedAt;
  final bool isDiscFolder;
  final bool manual;
  final int? seasonNumber;
  final int? episodeNumber;
  final MatchStatus matchStatus;

  Json toJson() => {
    'id': id,
    'libraryId': libraryId,
    'folderPath': folderPath,
    'sourcePath': sourcePath,
    'fileName': fileName,
    'workId': workId,
    'episodeTitle': episodeTitle,
    'episodeOverview': episodeOverview,
    'stillUrl': stillUrl,
    'versionLabel': versionLabel,
    'playPath': playPath,
    'playFolder': playFolder,
    'metadataStamp': metadataStamp,
    'fileSize': fileSize,
    'modifiedAt': modifiedAt?.millisecondsSinceEpoch,
    'isDiscFolder': isDiscFolder,
    'manual': manual,
    'seasonNumber': seasonNumber,
    'episodeNumber': episodeNumber,
    'matchStatus': matchStatus.name,
  };
  factory ScrapedMediaFile.fromJson(Json json) => ScrapedMediaFile(
    id: json['id'],
    libraryId: json['libraryId'],
    folderPath: json['folderPath'],
    sourcePath: json['sourcePath'],
    fileName: json['fileName'],
    workId: json['workId'],
    episodeTitle: json['episodeTitle'],
    episodeOverview: json['episodeOverview'],
    stillUrl: json['stillUrl'],
    versionLabel: json['versionLabel'],
    playPath: json['playPath'],
    playFolder: json['playFolder'],
    metadataStamp: json['metadataStamp'],
    fileSize: json['fileSize'],
    modifiedAt: json['modifiedAt'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(json['modifiedAt']),
    isDiscFolder: json['isDiscFolder'],
    manual: json['manual'],
    seasonNumber: json['seasonNumber'],
    episodeNumber: json['episodeNumber'],
    matchStatus: MatchStatus.values.byName(json['matchStatus']),
  );
}

class ScrapedFolderRule {
  const ScrapedFolderRule({
    required this.libraryId,
    required this.folderPath,
    required this.tmdbId,
    this.startSeason = 1,
    this.startEpisode = 1,
    this.episodeOffset = 0,
    this.workKind = ScrapedKind.series,
  });
  final String libraryId;
  final String folderPath;
  final int tmdbId;
  final int startSeason;
  final int startEpisode;
  final int episodeOffset;
  final ScrapedKind workKind;
  // 文件夹规则使用相对库根目录的位置跨设备传输，保留 WebDAV 目录末尾的斜杠。
  Json? portable(ScrapedLibraryConfig config) {
    final root = _root(config);
    final prefix = root.isEmpty || root.endsWith('/') ? root : '$root/';
    final path = folderPath == root
        ? ''
        : folderPath.startsWith(prefix)
        ? folderPath.substring(prefix.length)
        : null;
    if (path == null ||
        path.startsWith('/') ||
        path.contains(':') ||
        path.contains('\\') ||
        path.split('/').contains('..')) {
      return null;
    }
    return {...toJson(), 'folderPath': path};
  }

  static String _root(ScrapedLibraryConfig config) =>
      config.sourceRoot == '' ||
          config.sourceRoot == null &&
              config.sourceKind == ScrapedSourceKind.local
      ? ''
      : config.rootPath;
  factory ScrapedFolderRule.fromPortable(
    Json data,
    ScrapedLibraryConfig config,
  ) {
    final root = _root(config);
    final String relative = data['folderPath'];
    final prefix = root.isEmpty || root.endsWith('/') ? root : '$root/';
    return ScrapedFolderRule.fromJson({
      ...data,
      'folderPath': relative.isEmpty ? root : '$prefix$relative',
    });
  }
  int? mapEpisode(int? number) {
    if (number == null) return null;
    final result = startEpisode + number - 1 + episodeOffset;
    return result > 0 ? result : null;
  }

  Json toJson() => {
    'libraryId': libraryId,
    'folderPath': folderPath,
    'tmdbId': tmdbId,
    'startSeason': startSeason,
    'startEpisode': startEpisode,
    'episodeOffset': episodeOffset,
    'workKind': workKind.name,
  };
  factory ScrapedFolderRule.fromJson(Json json) => ScrapedFolderRule(
    libraryId: json['libraryId'],
    folderPath: json['folderPath'],
    tmdbId: json['tmdbId'],
    startSeason: json['startSeason'],
    startEpisode: json['startEpisode'],
    episodeOffset: json['episodeOffset'],
    workKind: ScrapedKind.values.byName(json['workKind']),
  );
}
