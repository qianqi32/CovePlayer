part of 'media_detail_page.dart';

enum _DetailLoadState { loading, error, ready }

enum _SeasonEpisodeLayout { list, grid }

enum _CupertinoDetailMenuAction {
  animeTracking,
  switchRoute,
  playerEngineMenu,
  engineAutomatic,
  engineMpv,
  engineMdk,
  engineExo,
  restart,
  refresh,
  externalPlayer,
  cast,
  download,
  hideFromResume,
  audio,
  subtitle,
  secondarySubtitle,
  openSelectedEpisode,
}

const _materialLandscapeDetailMinWidth = 720.0;

bool _isAndroidMaterialDetail(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3;

bool _isMaterialLandscapeDetailLayout(BuildContext context) {
  if (CoveDesignSystemScope.of(context) != CoveInterfaceStyle.material3) {
    return false;
  }
  final size = MediaQuery.sizeOf(context);
  // 720 logical px leaves room for a readable summary beside the 320 px action panel.
  return MediaQuery.orientationOf(context) == Orientation.landscape &&
      size.width >= _materialLandscapeDetailMinWidth;
}

class _SeriesDownloadButton extends StatelessWidget {
  const _SeriesDownloadButton({required this.id});
  final String id;

  Future<void> _edit(BuildContext context) async {
    final downloads = SeriesDownloads.shared;
    final rule = downloads.rule(id);
    var count = rule?.count ?? 3;
    var specials = rule?.specials ?? false;
    var cleanPlayed = rule?.cleanPlayed ?? false;
    final result = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('订阅自动下载'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('按季集顺序补充未看分集，遵循下载设置中的网络和空间限制。'),
              DropdownButton<int>(
                value: count,
                items: [
                  for (final n in [1, 3, 5])
                    DropdownMenuItem(value: n, child: Text('准备 $n 集未看内容')),
                ],
                onChanged: (value) => update(() => count = value!),
              ),
              SwitchListTile(
                title: const Text('包含特别篇'),
                value: specials,
                onChanged: (value) => update(() => specials = value),
              ),
              SwitchListTile(
                title: const Text('自动清理已看分集'),
                subtitle: const Text('仅清理本订阅下载且服务器已确认看完的分集'),
                value: cleanPlayed,
                onChanged: (value) => update(() => cleanPlayed = value),
              ),
            ],
          ),
          actions: [
            if (rule != null)
              TextButton(
                onPressed: () => Navigator.pop(context, 0),
                child: const Text('取消订阅'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('返回'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, count),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await downloads.save(
        id,
        result == 0
            ? null
            : (count: result, specials: specials, cleanPlayed: cleanPlayed),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '无法保存下载订阅',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloads = SeriesDownloads.shared;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final rule = downloads.rule(id);
        final error = downloads.error(id);
        if (downloads.loadFailed) {
          return TextButton(
            onPressed: () => downloads.refresh(),
            child: const Text('下载订阅读取失败，点击重试'),
          );
        }
        if (!downloads.ready) return const SizedBox.shrink();
        return Wrap(
          children: [
            TextButton.icon(
              onPressed: downloads.saving ? null : () => _edit(context),
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(rule == null ? '订阅自动下载' : '自动下载 · ${rule.count} 集未看'),
            ),
            if (error != null)
              TextButton(
                onPressed: () => downloads.refresh(only: id),
                child: Text('$error，重试'),
              ),
          ],
        );
      },
    );
  }
}

class _DetailWatchHistory extends StatefulWidget {
  const _DetailWatchHistory({required this.item, required this.preferences});

  final MediaDetail item;
  final AppPreferences preferences;

  @override
  State<_DetailWatchHistory> createState() => _DetailWatchHistoryState();
}

class _DetailWatchHistoryState extends State<_DetailWatchHistory> {
  Object? _identity;
  Future<DateTime?>? _request;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.preferences,
    builder: (context, _) {
      final preferences = widget.preferences;
      final service = preferences.syncServiceFor(
        preferences.syncDetailHistorySource,
      );
      final item = widget.item;
      if (service == null) {
        _identity = null;
        return _date(item.lastPlayedAt, '媒体服务器');
      }
      final ids = {
        'tmdb': item.tmdbId,
        'imdb': item.imdbId,
        'tvdb': item.tvdbId,
      };
      final match = ids.entries
          .where((entry) => entry.value != null)
          .firstOrNull;
      if (match == null) {
        return Text('缺少媒体 ID，无法匹配 ${service.displayName} 观看记录');
      }
      final identity = (
        service,
        service.accountRevision,
        item.type,
        match.key,
        match.value,
      );
      if (_identity != identity) {
        _identity = identity;
        _request = service.lastWatched(
          item.type,
          MapEntry(match.key, match.value!),
        );
      }
      return FutureBuilder<DateTime?>(
        key: ValueKey(identity),
        future: _request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          if (snapshot.hasError) {
            return TextButton(
              onPressed: () => setState(() => _identity = null),
              child: Text('${service.displayName} 观看记录匹配或读取失败，点击重试'),
            );
          }
          return _date(snapshot.data, service.displayName);
        },
      );
    },
  );

  Widget _date(DateTime? date, String source) {
    if (date == null) return const SizedBox.shrink();
    final local = date.toLocal().toString().substring(0, 16);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        '上次观看  $local · $source',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _DetailContent extends StatefulWidget {
  final AppPreferences preferences;
  final Widget activityPanel;
  final bool resourceBadges;
  const _DetailContent({
    required this.resourceBadges,
    required this.preferences,
    required this.activityPanel,
    required this.server,
    required this.initialItem,
    required this.detail,
    required this.contextDetail,
    required this.showDetailArtwork,
    required this.state,
    required this.failureMessage,
    required this.isStartingPlayback,
    required this.isFavorite,
    required this.isUpdatingFavorite,
    required this.isPlayed,
    required this.isUpdatingPlayed,
    required this.onSetPlayed,
    required this.isResumeHidden,
    required this.isUpdatingResume,
    required this.onHideFromResume,
    required this.onRetry,
    required this.hierarchy,
    required this.onRetryHierarchy,
    required this.similarItems,
    required this.ancestors,
    required this.localExtras,
    required this.onRetryLocalExtras,
    required this.onToggleFavorite,
    required this.offlineDownload,
    required this.isUpdatingOfflineDownload,
    required this.onOfflineDownload,
    required this.isPreparingOfflineDownloadPlan,
    required this.onDownloadSeason,
    required this.continueWatchingEpisodes,
    required this.onRetryContinueWatching,
    required this.useCupertinoInlineEpisodes,
    required this.onLoadSeasonEpisodes,
    required this.onLoadEpisodeDetail,
    required this.onSetCupertinoItemFavorite,
    required this.onSetCupertinoItemPlayed,
    required this.onBatchSetCupertinoPlayed,
    required this.playerEngine,
    required this.onSelectPlayerEngine,
    required this.onSwitchRoute,
    required this.onCupertinoPlaybackDetailChanged,
    required this.onPlayCupertinoDetail,
    required this.onPlay,
    required this.onExternalPlay,
    required this.onSearchOtherSources,
    required this.onOpenCupertinoSources,
    required this.otherSourceSearchResult,
    required this.otherSourceSearchFailed,
    required this.otherSourceSearchInProgress,
    required this.onSelectOtherSource,
    required this.onCast,
    required this.selectedMediaSourceId,
    required this.savedVersionId,
    required this.selectedAudioStreamIndex,
    required this.selectedSubtitleStreamIndex,
    required this.selectedSecondarySubtitleStreamIndex,
    required this.subtitleSelectionDisabled,
    required this.onSelectVersion,
    required this.onSelectAudioTrack,
    required this.onSelectSubtitleTrack,
    required this.onUseServerDefaultSubtitle,
    required this.onDisableSubtitle,
    required this.onSelectSecondarySubtitleTrack,
    required this.onEpisode,
    required this.onInstantMix,
    required this.onContinueEpisode,
    required this.episodeQueue,
    required this.onEpisodeJump,
    required this.onEpisodeNavigate,
    required this.onOpenChild,
    required this.onOpenPerson,
  });

  final Server server;
  final MediaItem initialItem;
  final MediaDetail? detail;
  final MediaDetail? contextDetail;
  final bool showDetailArtwork;
  final _DetailLoadState state;
  final String failureMessage;
  final bool isStartingPlayback;
  final bool isFavorite;
  final bool isUpdatingFavorite;
  final bool isPlayed;
  final bool isUpdatingPlayed;
  final Future<void> Function(bool played)? onSetPlayed;
  final bool isResumeHidden;
  final bool isUpdatingResume;
  final Future<void> Function()? onHideFromResume;
  final VoidCallback onRetry;
  final Future<MediaDetail>? hierarchy;
  final VoidCallback onRetryHierarchy;
  final MediaSwrController<List<MediaItem>>? similarItems;
  final Future<List<MediaItem>>? ancestors;
  final Future<List<MediaItem>>? localExtras;
  final VoidCallback onRetryLocalExtras;
  final Future<void> Function() onToggleFavorite;
  final OfflineDownload? offlineDownload;
  final bool isUpdatingOfflineDownload;
  final Future<void> Function()? onOfflineDownload;
  final bool isPreparingOfflineDownloadPlan;
  final Future<void> Function(List<MediaItem> episodes)? onDownloadSeason;
  final Future<List<MediaItem>>? continueWatchingEpisodes;
  final VoidCallback onRetryContinueWatching;
  final bool useCupertinoInlineEpisodes;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final Future<MediaDetail> Function(MediaItem episode) onLoadEpisodeDetail;
  final Future<bool> Function(MediaItem item, bool favorite)
  onSetCupertinoItemFavorite;
  final Future<bool> Function(MediaItem item, bool played)
  onSetCupertinoItemPlayed;
  final Future<({int succeeded, int failed, Set<String> failedIds})> Function(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  })
  onBatchSetCupertinoPlayed;
  final PlayerEnginePreference playerEngine;
  final Future<void> Function(PlayerEnginePreference engine)
  onSelectPlayerEngine;
  final Future<void> Function()? onSwitchRoute;
  final ValueChanged<MediaDetail> onCupertinoPlaybackDetailChanged;
  final Future<void> Function(MediaDetail detail, bool fromBeginning)
  onPlayCupertinoDetail;
  final ValueChanged<bool>? onPlay;
  final Future<void> Function()? onExternalPlay;
  final Future<void> Function()? onSearchOtherSources;
  final Future<void> Function(MediaDetail detail)? onOpenCupertinoSources;
  final OtherPlaybackSourceSearchResult? otherSourceSearchResult;
  final bool otherSourceSearchFailed;
  final bool otherSourceSearchInProgress;
  final Future<void> Function(_OtherPlaybackSourceSelection selection)
  onSelectOtherSource;
  final Future<void> Function()? onCast;
  final String? selectedMediaSourceId;
  final String? Function(MediaDetail) savedVersionId;
  final int? selectedAudioStreamIndex;
  final int? selectedSubtitleStreamIndex;
  final int? selectedSecondarySubtitleStreamIndex;
  final bool subtitleSelectionDisabled;
  final ValueChanged<PlaybackMediaSource>? onSelectVersion;
  final ValueChanged<PlaybackMediaStream?> onSelectAudioTrack;
  final ValueChanged<PlaybackMediaStream?> onSelectSubtitleTrack;
  final VoidCallback onUseServerDefaultSubtitle;
  final VoidCallback onDisableSubtitle;
  final ValueChanged<PlaybackMediaStream?> onSelectSecondarySubtitleTrack;
  final ValueChanged<MediaItem>? onEpisode;
  final VoidCallback? onInstantMix;
  final _PlayEpisodeQueue? onContinueEpisode;
  final List<MediaItem> episodeQueue;
  final Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  onEpisodeJump;
  final void Function(MediaItem episode, List<MediaItem> episodes)?
  onEpisodeNavigate;
  final _OpenMediaChild? onOpenChild;
  final ValueChanged<MediaPerson>? onOpenPerson;

  @override
  State<_DetailContent> createState() => _DetailContentState();
}

class _DetailContentState extends State<_DetailContent> {
  void _refreshView(VoidCallback change) => setState(change);

  var _seasonEpisodeLayout = _SeasonEpisodeLayout.list;
  var _cupertinoEpisodeGroupIndex = 0;
  String? _cupertinoEpisodeGroupScopeId;
  String? _cupertinoDetailId;
  String? _cupertinoSelectedSeasonId;
  String? _cupertinoPreferredEpisodeId;
  Future<List<MediaItem>>? _cupertinoSeasonEpisodes;
  final Map<String, Future<List<MediaItem>>> _cupertinoSeasonEpisodeRequests =
      {};
  MediaItem? _cupertinoSelectedEpisode;
  MediaDetail? _cupertinoSelectedEpisodeDetail;
  var _cupertinoEpisodeDetailLoading = false;
  var _cupertinoEpisodeDetailFailed = false;
  var _cupertinoEpisodeSelectionScheduled = false;
  var _cupertinoEpisodeRequestGeneration = 0;
  var _cupertinoContextGeneration = 0;
  final Map<String, bool> _cupertinoFavoriteOverrides = {};
  final Map<String, bool> _cupertinoPlayedOverrides = {};
  final ValueNotifier<int> _cupertinoPlayedRevision = ValueNotifier<int>(0);
  String? _cupertinoUpdatingFavoriteItemId;
  String? _cupertinoUpdatingPlayedItemId;
  final _cupertinoScrollController = CupertinoDetailScrollController();
  var _showCupertinoNavigationTitle = false;
  List<AnimeService> _animeAccounts = const [];
  String get _trackingLabel => _animeAccounts.isEmpty ? '观影与追番同步' : '关联追番条目';

  Future<void> _loadAnimeAccounts() async {
    try {
      final accounts = await AnimeAccount.connected();
      if (mounted) setState(() => _animeAccounts = accounts);
    } catch (_) {
      if (!mounted) return;
      setState(() => _animeAccounts = const []);
      showCoveFeedback(context, '无法读取追番账号');
    }
  }

  Future<void> _openTracking(MediaItem item) async {
    await _loadAnimeAccounts();
    if (!mounted) return;
    if (_animeAccounts.isNotEmpty) {
      await showAnimeTrackingSheet(context, server, item, _animeAccounts);
      return;
    }
    await Navigator.of(context).push(
      covePageRoute<void>(
        preferences: widget.preferences,
        builder: (_) => SyncSettingsPage(preferences: widget.preferences),
      ),
    );
    if (mounted) await _loadAnimeAccounts();
  }

  Color? _artworkSurfaceColor;
  Color? _cinemaSurfaceColor;
  String? _artworkColorKey;
  bool _artworkColorRequested = false;
  ImageProvider? _cupertinoArtworkImage;
  bool _cupertinoHeroHasImage = false;
  int _cupertinoArtworkGeneration = 0;

  @override
  void initState() {
    super.initState();
    _cupertinoScrollController.addListener(_handleCupertinoScroll);
    if (canTrackAnime(widget.initialItem)) _loadAnimeAccounts();
    _synchronizeCupertinoEpisodeBrowser();
  }

  @override
  void didUpdateWidget(_DetailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    _synchronizeCupertinoEpisodeBrowser();
  }

  @override
  void dispose() {
    _cupertinoPlayedRevision.dispose();
    _cupertinoScrollController
      ..removeListener(_handleCupertinoScroll)
      ..dispose();
    super.dispose();
  }

  void _synchronizeCupertinoEpisodeBrowser() {
    if (!widget.useCupertinoInlineEpisodes) return;
    final resolvedDetail = widget.detail;
    final resolvedContext = widget.contextDetail ?? resolvedDetail;
    final contextKey = resolvedContext == null
        ? null
        : [
            widget.server.id,
            widget.server.url,
            widget.server.userId,
            widget.server.token.hashCode,
            resolvedContext.type,
            resolvedContext.id,
            resolvedDetail?.type,
            resolvedDetail?.id,
          ].join('\u0000');
    if (_cupertinoDetailId != contextKey) {
      _cupertinoDetailId = contextKey;
      _cupertinoPreferredEpisodeId = resolvedDetail?.type == 'Episode'
          ? resolvedDetail!.id
          : null;
      _cupertinoSelectedSeasonId = null;
      _cupertinoSeasonEpisodes = null;
      _cupertinoSeasonEpisodeRequests.clear();
      _cupertinoSelectedEpisode = null;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = false;
      _cupertinoEpisodeDetailFailed = false;
      _cupertinoEpisodeSelectionScheduled = false;
      _cupertinoEpisodeGroupIndex = 0;
      _cupertinoEpisodeGroupScopeId = null;
      _cupertinoFavoriteOverrides.clear();
      _cupertinoPlayedOverrides.clear();
      _cupertinoPlayedRevision.value++;
      _cupertinoUpdatingFavoriteItemId = null;
      _cupertinoUpdatingPlayedItemId = null;
      _cupertinoEpisodeRequestGeneration++;
      _cupertinoContextGeneration++;
    }
    if (resolvedDetail == null || resolvedContext == null) return;
    if (!resolvedContext.isSeries && !resolvedContext.isSeason) return;
    if (resolvedContext.seasons.isNotEmpty) {
      final selectedSeasonExists = resolvedContext.seasons.any(
        (season) => season.id == _cupertinoSelectedSeasonId,
      );
      if (!selectedSeasonExists) {
        final currentSeasonId = resolvedDetail.type == 'Episode'
            ? resolvedDetail.seasonId
            : null;
        _setCupertinoSeason(
          resolvedContext.seasons
                  .where((season) => season.id == currentSeasonId)
                  .firstOrNull ??
              _preferredCupertinoSeason(resolvedContext.seasons),
          rebuild: false,
        );
      }
      return;
    }
    _cupertinoSelectedSeasonId = null;
    _cupertinoSeasonEpisodes = null;
  }

  MediaItem _preferredCupertinoSeason(List<MediaItem> seasons) =>
      seasons.where((season) => season.indexNumber == 1).firstOrNull ??
      seasons.where((season) => (season.indexNumber ?? 0) > 0).firstOrNull ??
      seasons.first;

  void _setCupertinoSeason(
    MediaItem season, {
    required bool rebuild,
    bool refresh = false,
  }) {
    if (refresh) _cupertinoSeasonEpisodeRequests.remove(season.id);
    final request = _cupertinoSeasonEpisodeRequests.putIfAbsent(
      season.id,
      () => widget.onLoadSeasonEpisodes(season),
    );
    void update() {
      _cupertinoSelectedSeasonId = season.id;
      _cupertinoSeasonEpisodes = request;
      _cupertinoSelectedEpisode = null;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = false;
      _cupertinoEpisodeDetailFailed = false;
      _cupertinoEpisodeSelectionScheduled = false;
      _cupertinoEpisodeGroupIndex = 0;
      _cupertinoEpisodeGroupScopeId = null;
      _cupertinoEpisodeRequestGeneration++;
    }

    if (rebuild) {
      setState(update);
    } else {
      update();
    }
  }

  void _ensureCupertinoEpisodeSelection(List<MediaItem> episodes) {
    if (episodes.isEmpty ||
        episodes.any((item) => item.id == _cupertinoSelectedEpisode?.id) ||
        _cupertinoEpisodeSelectionScheduled) {
      return;
    }
    final preferred =
        episodes
            .where((item) => item.id == _cupertinoPreferredEpisodeId)
            .firstOrNull ??
        MediaDetail.lastWatchedEpisodeFor(episodes) ??
        episodes.first;
    final generation = _cupertinoEpisodeRequestGeneration;
    _cupertinoEpisodeSelectionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation != _cupertinoEpisodeRequestGeneration) return;
      _cupertinoEpisodeSelectionScheduled = false;
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          episodes.every((item) => item.id != preferred.id)) {
        return;
      }
      _selectCupertinoEpisode(preferred);
    });
  }

  void _selectCupertinoEpisode(MediaItem episode) {
    if (_cupertinoSelectedEpisode?.id == episode.id &&
        _cupertinoSelectedEpisodeDetail != null) {
      return;
    }
    final generation = ++_cupertinoEpisodeRequestGeneration;
    _cupertinoPreferredEpisodeId = episode.id;
    setState(() {
      _cupertinoSelectedEpisode = episode;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = true;
      _cupertinoEpisodeDetailFailed = false;
    });
    unawaited(_loadCupertinoEpisodeDetail(episode, generation));
  }

  Future<void> _loadCupertinoEpisodeDetail(
    MediaItem episode,
    int generation,
  ) async {
    try {
      final resolved = await widget.onLoadEpisodeDetail(episode);
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          generation != _cupertinoEpisodeRequestGeneration ||
          _cupertinoSelectedEpisode?.id != episode.id) {
        return;
      }
      setState(() {
        _cupertinoSelectedEpisodeDetail = resolved;
        _cupertinoEpisodeDetailLoading = false;
        _cupertinoEpisodeDetailFailed = false;
      });
      widget.onCupertinoPlaybackDetailChanged(resolved);
    } on Object {
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          generation != _cupertinoEpisodeRequestGeneration) {
        return;
      }
      setState(() {
        _cupertinoEpisodeDetailLoading = false;
        _cupertinoEpisodeDetailFailed = true;
      });
    }
  }

  Future<void> _setCupertinoFavorite(MediaItem item, bool favorite) async {
    if (_cupertinoUpdatingFavoriteItemId != null) return;
    CoveHaptics.light();
    final contextGeneration = _cupertinoContextGeneration;
    final hadOverride = _cupertinoFavoriteOverrides.containsKey(item.id);
    final previous = _cupertinoFavoriteOverrides[item.id];
    setState(() {
      _cupertinoUpdatingFavoriteItemId = item.id;
      _cupertinoFavoriteOverrides[item.id] = favorite;
    });
    final succeeded = await widget.onSetCupertinoItemFavorite(item, favorite);
    if (!mounted || contextGeneration != _cupertinoContextGeneration) return;
    setState(() {
      _cupertinoUpdatingFavoriteItemId = null;
      if (!succeeded) {
        if (hadOverride) {
          _cupertinoFavoriteOverrides[item.id] = previous!;
        } else {
          _cupertinoFavoriteOverrides.remove(item.id);
        }
      }
    });
  }

  Future<void> _setCupertinoPlayed(MediaItem item, bool played) async {
    if (_cupertinoUpdatingPlayedItemId != null) return;
    CoveHaptics.light();
    final contextGeneration = _cupertinoContextGeneration;
    final hadOverride = _cupertinoPlayedOverrides.containsKey(item.id);
    final previous = _cupertinoPlayedOverrides[item.id];
    setState(() {
      _cupertinoUpdatingPlayedItemId = item.id;
      _cupertinoPlayedOverrides[item.id] = played;
      _cupertinoPlayedRevision.value++;
    });
    final succeeded = await widget.onSetCupertinoItemPlayed(item, played);
    if (!mounted || contextGeneration != _cupertinoContextGeneration) return;
    setState(() {
      _cupertinoUpdatingPlayedItemId = null;
      if (!succeeded) {
        if (hadOverride) {
          _cupertinoPlayedOverrides[item.id] = previous!;
        } else {
          _cupertinoPlayedOverrides.remove(item.id);
        }
        _cupertinoPlayedRevision.value++;
      }
    });
  }

  void _handleCupertinoScroll() {
    final showTitle = _cupertinoScrollController.titleProgress >= .5;
    if (showTitle == _showCupertinoNavigationTitle) return;
    setState(() => _showCupertinoNavigationTitle = showTitle);
  }

  Future<void> _resolveArtworkSurfaceColor(
    String key,
    ImageProvider provider,
    Color baseColor,
  ) async {
    if (_artworkColorKey != key || _artworkColorRequested) return;
    _artworkColorRequested = true;
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted) return;
      final scheme = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Theme.of(context).brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted || _artworkColorKey != key) return;
      setState(() {
        _artworkSurfaceColor = Color.lerp(
          baseColor,
          scheme.surfaceContainer,
          .6,
        );
      });
      CoveCupertinoGeneralScope.updateArtwork(
        context,
        provider,
        _artworkSurfaceColor!,
      );
    } on Object {
      // 图片无法取色时沿用当前页面背景。
    }
  }

  Future<void> _resolveWindowsAmbientColor(
    String key,
    ImageProvider provider,
  ) async {
    if (_artworkColorKey != key || _artworkColorRequested) return;
    _artworkColorRequested = true;
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted || _artworkColorKey != key) return;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final hsl = HSLColor.fromColor(seedColor);
      final ambient = hsl
          .withSaturation(hsl.saturation.clamp(0.16, 0.38))
          .withLightness(
            isDark
                ? hsl.lightness.clamp(0.26, 0.38)
                : hsl.lightness.clamp(0.55, 0.72),
          )
          .toColor();
      setState(() => _cinemaSurfaceColor = ambient);
    } on Object {
      // Keep clean default surface if artwork sampling fails.
    }
  }

  static Color _cinemaBackdropFromSeed(Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final saturation = hsl.saturation < 0.08
        ? hsl.saturation
        : (hsl.saturation * 0.88).clamp(0.24, 0.50);
    final lightness = hsl.lightness.clamp(0.14, 0.20);
    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  void _acceptCupertinoArtwork(
    String key,
    ImageProvider provider, {
    required Color baseColor,
    required Brightness brightness,
  }) {
    if (!mounted || _artworkColorKey != key) return;
    if (_cupertinoArtworkImage != provider || !_cupertinoHeroHasImage) {
      setState(() {
        _cupertinoArtworkImage = provider;
        _cupertinoHeroHasImage = true;
        _artworkSurfaceColor = null;
        _cinemaSurfaceColor = null;
        _artworkColorRequested = false;
        _cupertinoArtworkGeneration++;
      });
    }
    if (_artworkColorRequested) {
      return;
    }
    _artworkColorRequested = true;
    final generation = _cupertinoArtworkGeneration;
    unawaited(() async {
      try {
        final seed = await artworkAverageColor(provider);
        final scheme = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        );
        final cinemaColor = _cinemaBackdropFromSeed(seed);
        if (!mounted ||
            _artworkColorKey != key ||
            _cupertinoArtworkGeneration != generation ||
            _cupertinoArtworkImage != provider) {
          return;
        }
        setState(() {
          _cinemaSurfaceColor = cinemaColor;
          _artworkSurfaceColor = Color.lerp(
            baseColor,
            scheme.surfaceContainer,
            .6,
          );
        });
      } on Object {
        // Keep the theme background if this particular image cannot be sampled.
      }
    }());
  }

  void _clearCupertinoArtwork(String key) {
    if (!mounted || _artworkColorKey != key) return;
    if (_cupertinoArtworkImage == null && !_cupertinoHeroHasImage) return;
    setState(() {
      _cupertinoArtworkImage = null;
      _cupertinoHeroHasImage = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
      _artworkColorRequested = false;
      _cupertinoArtworkGeneration++;
    });
  }

  Server get server => widget.server;
  MediaDetail? get detail => widget.detail;
  MediaDetail? get contextDetail => widget.contextDetail;
  _DetailLoadState get state => widget.state;
  bool get isStartingPlayback => widget.isStartingPlayback;
  bool get isFavorite => widget.isFavorite;
  bool get isUpdatingFavorite => widget.isUpdatingFavorite;
  bool get isPlayed => widget.isPlayed;
  bool get isUpdatingPlayed => widget.isUpdatingPlayed;
  Future<void> Function(bool played)? get onSetPlayed => widget.onSetPlayed;
  bool get isResumeHidden => widget.isResumeHidden;
  bool get isUpdatingResume => widget.isUpdatingResume;
  Future<void> Function()? get onHideFromResume => widget.onHideFromResume;
  VoidCallback get onRetry => widget.onRetry;
  Future<MediaDetail>? get hierarchy => widget.hierarchy;
  VoidCallback get onRetryHierarchy => widget.onRetryHierarchy;
  MediaSwrController<List<MediaItem>>? get similarItems => widget.similarItems;
  Future<List<MediaItem>>? get ancestors => widget.ancestors;
  Future<List<MediaItem>>? get localExtras => widget.localExtras;
  VoidCallback get onRetryLocalExtras => widget.onRetryLocalExtras;
  Future<void> Function() get onToggleFavorite => widget.onToggleFavorite;
  OfflineDownload? get offlineDownload => widget.offlineDownload;
  bool get isUpdatingOfflineDownload => widget.isUpdatingOfflineDownload;
  Future<void> Function()? get onOfflineDownload => widget.onOfflineDownload;
  bool get isPreparingOfflineDownloadPlan =>
      widget.isPreparingOfflineDownloadPlan;
  Future<void> Function(List<MediaItem> episodes)? get onDownloadSeason =>
      widget.onDownloadSeason;
  Future<List<MediaItem>>? get continueWatchingEpisodes =>
      widget.continueWatchingEpisodes;
  VoidCallback get onRetryContinueWatching => widget.onRetryContinueWatching;
  Future<void> Function(MediaDetail detail, bool fromBeginning)
  get onPlayCupertinoDetail => widget.onPlayCupertinoDetail;
  ValueChanged<bool>? get onPlay => widget.onPlay;
  Future<void> Function()? get onExternalPlay => widget.onExternalPlay;
  Future<void> Function()? get onSearchOtherSources =>
      widget.onSearchOtherSources;
  Future<void> Function(MediaDetail detail)? get onOpenCupertinoSources =>
      widget.onOpenCupertinoSources;
  OtherPlaybackSourceSearchResult? get otherSourceSearchResult =>
      widget.otherSourceSearchResult;
  bool get otherSourceSearchFailed => widget.otherSourceSearchFailed;
  bool get otherSourceSearchInProgress => widget.otherSourceSearchInProgress;
  Future<void> Function(_OtherPlaybackSourceSelection selection)
  get onSelectOtherSource => widget.onSelectOtherSource;
  Future<void> Function()? get onCast => widget.onCast;
  String? get selectedMediaSourceId {
    final current = _cupertinoSelectedEpisodeDetail ?? detail;
    return widget.selectedMediaSourceId ??
        (current == null ? null : widget.savedVersionId(current));
  }

  int? get selectedAudioStreamIndex => widget.selectedAudioStreamIndex;
  int? get selectedSubtitleStreamIndex => widget.selectedSubtitleStreamIndex;
  int? get selectedSecondarySubtitleStreamIndex =>
      widget.selectedSecondarySubtitleStreamIndex;
  bool get subtitleSelectionDisabled => widget.subtitleSelectionDisabled;
  ValueChanged<PlaybackMediaSource>? get onSelectVersion =>
      widget.onSelectVersion;
  ValueChanged<PlaybackMediaStream?> get onSelectAudioTrack =>
      widget.onSelectAudioTrack;
  ValueChanged<PlaybackMediaStream?> get onSelectSubtitleTrack =>
      widget.onSelectSubtitleTrack;
  VoidCallback get onUseServerDefaultSubtitle =>
      widget.onUseServerDefaultSubtitle;
  VoidCallback get onDisableSubtitle => widget.onDisableSubtitle;
  ValueChanged<PlaybackMediaStream?> get onSelectSecondarySubtitleTrack =>
      widget.onSelectSecondarySubtitleTrack;
  ValueChanged<MediaItem>? get onEpisode => widget.onEpisode;
  _PlayEpisodeQueue? get onContinueEpisode => widget.onContinueEpisode;
  List<MediaItem> get episodeQueue => widget.episodeQueue;
  Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  get onEpisodeJump => widget.onEpisodeJump;
  void Function(MediaItem episode, List<MediaItem> episodes)?
  get onEpisodeNavigate => widget.onEpisodeNavigate;
  _OpenMediaChild? get onOpenChild => widget.onOpenChild;
  ValueChanged<MediaPerson>? get onOpenPerson => widget.onOpenPerson;

  static String _compactFpsLabel(double fps) {
    final rounded = fps.roundToDouble();
    if ((fps - rounded).abs() < 0.01) {
      return '${rounded.toInt()}FPS';
    }
    return '${fps.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}FPS';
  }

  static String? _paddedResumeClock(MediaItem item) {
    final ticks = item.resumeTicks;
    if (ticks == null || ticks <= 0) return null;
    final totalSeconds = ticks ~/ 10000000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  static const _railHeight =
      CoveCupertinoTokens.posterCardWidth /
          CoveCupertinoTokens.posterAspectRatio +
      48;

  @override
  Widget build(BuildContext context) => _detailBody(context);
  void _toggleSeasonEpisodeLayout() {
    setState(() {
      _seasonEpisodeLayout = _seasonEpisodeLayout == _SeasonEpisodeLayout.grid
          ? _SeasonEpisodeLayout.list
          : _SeasonEpisodeLayout.grid;
    });
  }
}
