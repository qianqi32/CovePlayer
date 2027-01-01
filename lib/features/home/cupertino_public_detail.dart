import '../library/cupertino_artwork_viewer.dart';
import '../library/external_search_scope.dart';
import '../subscriptions/subscription_button.dart';
import '../../app/cove_motion.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;

import 'package:url_launcher/url_launcher.dart';

import '../library/media_detail_info_builder.dart';
import '../../ui/cove_poster_image.dart';
import '../../app/artwork_average_color.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import '../library/media_external_ratings.dart';
import '../library/episode_mapping.dart';
import '../../app/cove_feedback.dart';
import '../library/cupertino_detail_components.dart';
import '../library/cupertino_episode_browser.dart';
import '../../app/display_layout.dart';
import '../library/media_detail_page.dart';
import '../library/media_server_repository.dart';
import '../library/playback_media_source.dart';
import '../library/tmdb_api.dart';
import '../widgets/forward_widget_protocol.dart';
import '../widgets/forward_widget_resources.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_components.dart';

import 'cupertino_search_page.dart' show CupertinoPublicPersonDetail;
import 'cupertino_public_home.dart' show CupertinoPublicImage;

part 'cupertino_public_detail_sections.dart';
part 'cupertino_public_detail_episodes.dart';

class CupertinoPublicDetail extends StatefulWidget {
  const CupertinoPublicDetail({
    super.key,
    required this.item,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final TmdbDiscoveryItem item;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  State<CupertinoPublicDetail> createState() => _CupertinoPublicDetailState();
}

class _CupertinoPublicDetailState extends State<CupertinoPublicDetail> {
  final _repository = MediaServerRepository();
  final _scrollController = CupertinoDetailScrollController();
  late final _client = TmdbClient(
    token: widget.tmdbToken,
    preferences: widget.preferences,
  );
  StreamSubscription<OtherPlaybackSourceSearchResult>? _sourceSubscription;
  OtherPlaybackSourceSearchResult? _sourceResult;
  List<OtherPlaybackSource> get _sources => _sourceResult?.entries ?? const [];
  bool _startingPlayback = false;
  String? _playbackError;
  TmdbMediaDetail? _detail;
  List<TmdbEpisode>? _episodes;
  int? _seasonNumber;
  bool _episodeFailure = false;
  int _episodeRevision = 0;
  int _episodeGroupIndex = 0;
  int? _selectedEpisodeNumber;
  bool _episodeGrid = false;
  void _updateEpisode(VoidCallback update) => setState(update);
  // The detail owns its artwork instead of publishing it into the root scope.
  // Nested pages and a later return to the home page cannot inherit stale art.
  final ValueNotifier<CoveCupertinoArtwork> _artwork = ValueNotifier(
    const CoveCupertinoArtwork(null, null),
  );
  String? _colorRequestKey;
  Color? _cinemaColor;
  int _artworkRevision = 0;
  int _heroGeneration = 0;
  bool _heroFailed = false;
  bool _scrolledPastArtwork = false;
  bool _searching = false;
  bool _sourceFailure = false;
  bool _detailFailure = false;
  bool _detailLoading = true;
  int _revision = 0;
  int _detailRevision = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    unawaited(_loadDetail());
    _loadSources();
  }

  @override
  void didUpdateWidget(covariant CupertinoPublicDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.isMovie != widget.item.isMovie) {
      _detailRevision++;
      _episodeRevision++;
      _detail = null;
      _episodes = null;
      _seasonNumber = null;
      _selectedEpisodeNumber = null;
      _episodeGroupIndex = 0;
      _detailFailure = false;
      _detailLoading = true;
      _episodeFailure = false;
      _invalidateArtwork();
      unawaited(_loadDetail());
      _loadSources();
    } else if (oldWidget.item.backdropPath != widget.item.backdropPath ||
        oldWidget.item.posterPath != widget.item.posterPath) {
      _invalidateArtwork();
    }
  }

  @override
  void dispose() {
    _revision++;
    unawaited(_sourceSubscription?.cancel());
    _detailRevision++;
    _episodeRevision++;
    _artworkRevision++;
    _artwork.dispose();
    _scrollController.dispose();
    _client.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pastArtwork = _scrollController.titleProgress >= .5;
    if (pastArtwork != _scrolledPastArtwork) {
      setState(() => _scrolledPastArtwork = pastArtwork);
    }
  }

  void _invalidateArtwork() {
    _artworkRevision++;
    _heroGeneration++;
    _colorRequestKey = null;
    _heroFailed = false;
    _artwork.value = const CoveCupertinoArtwork(null, null);
  }

  Future<void> _loadDetail() async {
    final revision = ++_detailRevision;
    final item = widget.item;
    if (item.id <= 0) {
      _detailLoading = false;
      return;
    }
    try {
      final value = await _client.discoveryDetail(item);
      if (!mounted || revision != _detailRevision) return;
      final oldImage = _heroImagePaths.firstOrNull;
      final oldTitles = _sourceTitles;
      setState(() {
        _detail = value;
        _detailFailure = value == null;
        _detailLoading = false;
      });
      if (oldImage != _heroImagePaths.firstOrNull) _invalidateArtwork();
      if (item.isMovie &&
          !_startingPlayback &&
          !_sourceTitles.every(oldTitles.contains)) {
        _loadSources();
      }
      if (value?.seasons.isNotEmpty == true && _seasonNumber == null) {
        final season =
            value!.seasons.where((season) => season.number == 1).firstOrNull ??
            value.seasons.first;
        unawaited(_loadSeason(season.number));
      }
    } on Object {
      if (mounted && revision == _detailRevision) {
        setState(() {
          _detailFailure = true;
          _detailLoading = false;
        });
      }
    }
  }

  Future<void> _loadSeason(int number) async {
    if (_startingPlayback) return;
    final revision = ++_episodeRevision;
    setState(() {
      _seasonNumber = number;
      _episodes = null;
      _episodeFailure = false;
      _episodeGroupIndex = 0;
      _selectedEpisodeNumber = null;
    });
    _loadSources();
    try {
      final episodes = await _client.seasonEpisodes(widget.item.id, number);
      if (mounted && revision == _episodeRevision) {
        setState(() {
          _episodes = episodes;
          _selectedEpisodeNumber = episodes.firstOrNull?.number;
        });
        _loadSources();
      }
    } on Object {
      if (mounted && revision == _episodeRevision) {
        setState(() => _episodeFailure = true);
      }
    }
  }

  bool _mappingEpisode = false;

  Future<void> _rematchEpisode() async {
    final season = _seasonNumber;
    final number = _selectedEpisodeNumber;
    if (season == null || number == null || _mappingEpisode) return;
    final revision = _revision;
    final show = widget.item.id.toString();
    final text = context.l10n;
    final servers = widget.session.servers
        .where((server) => server.token.isNotEmpty)
        .toList();
    if (servers.isEmpty) return;
    setState(() => _mappingEpisode = true);
    try {
      final server = servers.length == 1
          ? servers.first
          : await showCoveChoiceDialog(
              context,
              title: text.text('选择播放来源'),
              value: null,
              choices: [
                for (final server in servers)
                  CoveChoiceOption(value: server, label: server.label),
              ],
            );
      if (server == null || !mounted || revision != _revision) return;
      final shows = <String, MediaItem>{};
      for (final term in _sourceTitles) {
        final results = await _repository.search(
          server,
          term,
          includeItemTypes: 'Series',
        );
        for (final result in results) {
          if (result.isSeries && result.tmdbId == show) {
            shows[result.id] = result;
          }
        }
        if (shows.isNotEmpty) break;
      }
      if (!mounted || revision != _revision) return;
      if (shows.isEmpty) {
        showCoveFeedback(context, text.text('媒体库中未找到本集'));
        return;
      }
      final series = shows.length == 1
          ? shows.values.single
          : await showCoveChoiceDialog<MediaItem>(
              context,
              title: text.text('选择剧集'),
              value: null,
              choices: [
                for (final row in shows.values)
                  CoveChoiceOption(
                    value: row,
                    label: row.title,
                    description: row.year?.toString(),
                  ),
              ],
            );
      if (series == null || !mounted || revision != _revision) return;
      final items = await _repository.playableEpisodesFor(server, series);
      if (!mounted || revision != _revision) return;
      final choice = await showCoveChoiceDialog<String>(
        context,
        title: '${text.text('重新匹配分集')} · S$season E$number',
        value: null,
        choices: [
          CoveChoiceOption(value: '', label: text.text('恢复自动匹配')),
          for (final item in items)
            if (item.isPlayable && item.seriesId == series.id)
              CoveChoiceOption(
                value: item.id,
                label: item.title,
                description: [
                  if (item.numbering.season != null)
                    'S${item.numbering.season}',
                  if (item.numbering.episode != null)
                    'E${item.numbering.episode}',
                  ?item.premiereDate,
                ].join(' · '),
              ),
        ],
      );
      if (choice == null ||
          !mounted ||
          revision != _revision ||
          !widget.session.servers.contains(server)) {
        return;
      }
      await EpisodeMapping(
        server,
        show,
      ).confirm(season, number, choice.isEmpty ? null : choice);
      if (mounted && revision == _revision) _loadSources();
    } on Object {
      if (mounted && revision == _revision) {
        showCoveFeedback(context, text.text('分集匹配失败'));
      }
    } finally {
      if (mounted) setState(() => _mappingEpisode = false);
    }
  }

  void _loadSources() {
    final revision = ++_revision;
    unawaited(_sourceSubscription?.cancel());

    final item = widget.item;
    final season = _seasonNumber;
    final episode = _selectedEpisodeNumber;
    final canSearch = item.isMovie || (season != null && episode != null);
    setState(() {
      _sourceResult = null;
      _sourceFailure = false;
      _playbackError = null;
      _searching = canSearch;
    });
    if (!canSearch) return;

    _sourceSubscription = _repository
        .searchOtherPlaybackSources(
          externalSearchScope(
            widget.session.servers,
            widget.preferences?.playerUiPreferences ??
                const PlayerUiPreferences(),
          ),
          reference: MediaItem(
            id: item.isMovie
                ? 'tmdb:${item.id}'
                : 'tmdb:${item.id}:$season:$episode',
            name: item.title,
            type: item.isMovie ? 'Movie' : 'Episode',
            isFolder: false,
            isVirtual: true,
            year: int.tryParse(
              (_detail?.releaseDate ?? item.date)?.split('-').first ?? '',
            ),
            providerIds: item.isMovie
                ? item.widgetProviderIds ?? {'Tmdb': '${item.id}'}
                : const {},
            seriesName: item.isMovie ? null : item.title,
            parentIndexNumber: season,
            indexNumber: episode,
          ),
          titleTerms: _sourceTitles,
          seriesTmdbId: item.isMovie ? null : '${item.id}',
          requireSeriesTmdbMatch: !item.isMovie,
        )
        .listen(
          (result) {
            if (!mounted || revision != _revision) return;
            setState(() {
              _sourceResult = result;
              _searching = !result.isComplete;
              _sourceFailure = result.unavailableServers > 0;
            });
          },
          onDone: () {
            if (mounted && revision == _revision && _searching) {
              setState(() => _searching = false);
            }
          },
        );
  }

  bool get _posterHero =>
      widget.preferences?.playerUiPreferences.detailHeroImageStyle ==
      DetailHeroImageStyle.poster;

  List<String> get _heroImagePaths {
    final poster = widget.item.posterPath?.trim();
    return <String>{
      if (_posterHero && poster?.isNotEmpty == true) poster!,
      if (widget.item.backdropPath?.trim().isNotEmpty == true)
        widget.item.backdropPath!.trim(),
      for (final path in _detail?.artwork ?? const <String>[])
        if (path.trim().isNotEmpty && path.trim() != poster) path.trim(),
      if (poster?.isNotEmpty == true) poster!,
    }.toList(growable: false);
  }

  String _heroIdentity(BuildContext context) =>
      '${widget.item.isMovie}:${widget.item.id}:${_heroImagePaths.join('|')}:'
      '${widget.preferences?.tmdbImageBaseUrl ?? ''}:'
      '${CupertinoTheme.brightnessOf(context)}:$_heroGeneration';

  Future<void> _setSurfaceColor(
    BuildContext sceneContext,
    ImageProvider provider,
    String identity,
    String path,
  ) async {
    if (!mounted ||
        !sceneContext.mounted ||
        identity != _heroIdentity(sceneContext)) {
      return;
    }
    final key = '$identity:$path';
    if (_colorRequestKey == key) return;
    _colorRequestKey = key;
    final revision = ++_artworkRevision;
    // Artwork mode can use the actual image even when color extraction fails.
    _cinemaColor = null;
    _artwork.value = CoveCupertinoArtwork(provider, null);
    final brightness = CupertinoTheme.brightnessOf(sceneContext);
    final base = CoveCupertinoColors.baseBackground(sceneContext);
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted ||
          !sceneContext.mounted ||
          revision != _artworkRevision ||
          identity != _heroIdentity(sceneContext)) {
        return;
      }
      _cinemaColor = cupertinoCinemaFromSeed(seedColor);
      final scheme = material.ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
        dynamicSchemeVariant: material.DynamicSchemeVariant.fidelity,
      );
      _artwork.value = CoveCupertinoArtwork(
        provider,
        Color.lerp(base, scheme.surfaceContainer, .6),
      );
    } on Object {
      // Keep the real image for artwork mode and the theme fallback otherwise.
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences =
        widget.preferences ?? CoveCupertinoGeneralScope.maybeOf(context);
    final scene = Builder(builder: _buildScene);
    if (preferences == null) return scene;
    return CoveCupertinoGeneralScope(
      preferences: preferences,
      notifier: _artwork,
      child: scene,
    );
  }

  Widget _buildScene(BuildContext context) {
    final item = widget.item;
    final rating = _detail?.voteAverage ?? item.rating;
    final overview = _detail?.overview?.trim().isNotEmpty == true
        ? _detail!.overview!.trim()
        : item.overview.trim();

    final title = _detail?.title.trim().isNotEmpty == true
        ? _detail!.title.trim()
        : item.title;
    final paths = _heroImagePaths;
    final artwork =
        CoveCupertinoGeneralScope.artworkOf(context) ?? _artwork.value;
    final thumb = item.posterPath?.trim().isNotEmpty == true
        ? item.posterPath
        : paths.firstOrNull;
    return CupertinoDetailShell(
      navigationThumbnail: thumb == null ? null : _publicImage(thumb, 'w185'),
      controller: _scrollController,
      title: title,
      hasImage: artwork.image != null,
      pastArtwork: _scrolledPastArtwork,
      image: artwork.image,
      surface: artwork.color,
      cinemaColor: artwork.image == null ? null : _cinemaColor,
      onMenu: _showMoreMenu,
      artwork: paths.isEmpty || _heroFailed
          ? null
          : _heroImage(context, paths, 0, _heroIdentity(context)),
      identity: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          cupertinoMediaIdentity(
            context,
            controller: _scrollController,
            displayTitle: title,
            logo: tmdbImageUrl(
              _detail?.logoPath,
              preferences: widget.preferences,
            ),
            year: (_detail?.releaseDate ?? item.date)?.split('-').first,
            duration: _detail?.runtimeMinutes == null
                ? null
                : '${_detail!.runtimeMinutes} 分钟',
            officialRating: _sources.firstOrNull?.item.officialRating,
            genres: _detail?.genres ?? const [],
          ),
          if (_heroFailed)
            CupertinoButton(
              onPressed: () => setState(_invalidateArtwork),
              child: const Text('图片加载失败，重试'),
            ),
        ],
      ),
      body: (context) => _body(context, overview, rating),
    );
  }

  Widget _body(BuildContext context, String overview, num? rating) {
    final item = widget.item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?_primaryPlayButton(context),
        ...cupertinoDetailSummary(overview: overview),
        MediaExternalRatings(
          item: MediaItem(
            id: widget.item.id.toString(),
            name: widget.item.title,
            type: widget.item.isMovie ? 'Movie' : 'Series',
            isFolder: !widget.item.isMovie,
            rating: rating?.toDouble(),
            providerIds: {
              'Tmdb': widget.item.id.toString(),
              'Imdb': ?_detail?.imdbId,
            },
          ),
        ),
        if (_detailLoading && _detail == null)
          const CoveCupertinoStatus(message: '正在加载详细资料')
        else if (_detailFailure)
          CoveCupertinoStatus(
            message: _client.isConfigured ? '详细资料暂时无法加载' : 'TMDB 未配置，无法加载详细资料',
            onRetry: () {
              setState(() {
                _detailFailure = false;
                _detailLoading = true;
              });
              unawaited(_loadDetail());
            },
          ),
        if (_detail?.seasons.isNotEmpty == true) ...[
          const SizedBox(height: 26),
          _episodeSection(context),
        ] else if (_detail != null && !item.isMovie) ...[
          const SizedBox(height: 18),
          const CoveCupertinoSectionTitle('剧集'),
          const CoveCupertinoStatus(message: '暂无分集'),
        ],
        ..._resources(context),
        ..._additionalSections(context),
        if (_detail?.genres.isNotEmpty == true) ...[
          const SizedBox(height: 26),
          const CoveCupertinoSectionTitle('分类'),
          Wrap(
            spacing: 10,
            runSpacing: 9,
            children: [
              for (final genre in _detail!.genres)
                CoveCupertinoLiquidSurface(
                  radius: 18,
                  elevated: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    child: Text(genre),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _heroImage(
    BuildContext sceneContext,
    List<String> paths,
    int index,
    String identity,
  ) {
    if (index >= paths.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !sceneContext.mounted ||
            _heroFailed ||
            identity != _heroIdentity(sceneContext)) {
          return;
        }
        _artworkRevision++;
        _colorRequestKey = null;
        _artwork.value = const CoveCupertinoArtwork(null, null);
        setState(() => _heroFailed = true);
      });
      return const SizedBox.expand();
    }
    final path = paths[index];
    return CovePosterImage(
      key: ValueKey('$identity:$path'),
      imageUrl: tmdbImageUrl(
        path,
        size: 'w780',
        preferences: widget.preferences,
      )!,
      fit: BoxFit.cover,
      placeholder: (_, _) => const SizedBox.expand(),
      errorWidget: (_, _, _) =>
          _heroImage(sceneContext, paths, index + 1, identity),
      imageBuilder: (_, provider) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_setSurfaceColor(sceneContext, provider, identity, path));
        });
        final image = Image(image: provider, fit: BoxFit.cover);
        if (!_posterHero) return image;
        return ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 12,
              sigmaY: 12,
              tileMode: ui.TileMode.clamp,
            ),
            child: image,
          ),
        );
      },
    );
  }

  ({OtherPlaybackSource entry, PlaybackMediaSource mediaSource})?
  get _directPlaybackSource {
    final result = _sourceResult;
    if (result == null || !result.isComplete || result.unavailableServers > 0) {
      return null;
    }
    final entry = result.entries.singleOrNull;
    final version = entry?.mediaSources.singleOrNull;
    if (entry == null || version == null) return null;
    if (widget.item.isMovie && entry.item.tmdbId != '${widget.item.id}') {
      return null;
    }
    return (entry: entry, mediaSource: version);
  }

  Future<void> _playSelectedSource([
    ({OtherPlaybackSource entry, PlaybackMediaSource mediaSource})? requested,
  ]) async {
    final result = _sourceResult;
    if (_startingPlayback || result == null || result.entries.isEmpty) return;
    final revision = _revision;
    setState(() {
      _startingPlayback = true;
      _playbackError = null;
    });
    try {
      final selection =
          requested ??
          _directPlaybackSource ??
          await chooseCupertinoPlaybackSource(
            context,
            result,
            serverPriority:
                widget
                    .preferences
                    ?.playerUiPreferences
                    .externalSearchServerIds ??
                const [],
            showBadges:
                widget.preferences?.playerUiPreferences.resourceBadges ?? true,
          );
      if (selection == null || !mounted || revision != _revision) return;
      final entry = selection.entry;
      final preferences = widget.preferences;
      if (preferences == null) {
        await Navigator.of(context).pushNamed(
          AppRoutes.detail,
          arguments: ServerMediaItemArguments(
            server: entry.server,
            item: entry.item,
            initialMediaSourceId: selection.mediaSource?.id,
          ),
        );
        return;
      }
      await startServerMediaPlayback(
        context,
        session: widget.session,
        repository: _repository,
        preferences: preferences,
        targetServer: entry.server,
        item: entry.item,
        mediaSourceId: selection.mediaSource?.id,
        onNegotiated: (_) => unawaited(
          widget.session.markOpened(entry.server).catchError((_) {}),
        ),
        onError: (message) {
          if (!mounted || revision != _revision) return;
          setState(() => _playbackError = context.l10n.text(message));
        },
      );
    } finally {
      if (mounted) setState(() => _startingPlayback = false);
    }
  }

  Widget? _primaryPlayButton(BuildContext context) {
    if (_sources.isEmpty) return null;
    final directSource = _directPlaybackSource;
    final resume =
        widget.preferences != null &&
        directSource?.entry.item.hasResume == true;
    final action = resume ? '继续播放' : '播放';
    final button = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: CoveCupertinoLayout.isTablet(context)
              ? 400
              : MediaQuery.sizeOf(context).width * .76,
        ),
        child: cupertinoDetailPlayButton(
          context,
          label: action,
          target: widget.item.isMovie
              ? null
              : 'S$_seasonNumber E$_selectedEpisodeNumber',
          loading: _startingPlayback,
          onPressed: () => unawaited(_playSelectedSource()),
        ),
      ),
    );
    final error = _playbackError;
    if (error == null) return button;
    return Column(
      children: [
        button,
        Semantics(liveRegion: true, child: CoveCupertinoStatus(message: error)),
      ],
    );
  }

  Future<void> _showMoreMenu(BuildContext anchorContext) async {
    final action = await showCoveCupertinoAnchoredMenu<int>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭更多操作',
      items: const [
        CoveCupertinoAnchoredMenuItem(
          value: 0,
          icon: CupertinoIcons.arrow_up_right_square,
          label: '在 TMDB 查看',
        ),
      ],
    );
    if (action == 0 && mounted) await _openTmdb();
  }

  Future<void> _openTmdb() => _openExternal(
    Uri.https(
      'www.themoviedb.org',
      '/${widget.item.isMovie ? 'movie' : 'tv'}/${widget.item.id}',
    ),
  );
}

/// Routes are hosted above the detail's inherited scope. Give the season page
/// its own snapshot so it cannot inherit unrelated root-page artwork.
class _PublicSeasonArtworkScope extends StatefulWidget {
  const _PublicSeasonArtworkScope({
    required this.preferences,
    required this.artwork,
    required this.child,
  });

  final AppPreferences preferences;
  final CoveCupertinoArtwork artwork;
  final Widget child;

  @override
  State<_PublicSeasonArtworkScope> createState() =>
      _PublicSeasonArtworkScopeState();
}

class _PublicSeasonArtworkScopeState extends State<_PublicSeasonArtworkScope> {
  late final ValueNotifier<CoveCupertinoArtwork> _artwork = ValueNotifier(
    widget.artwork,
  );

  @override
  void dispose() {
    _artwork.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoGeneralScope(
    preferences: widget.preferences,
    notifier: _artwork,
    child: widget.child,
  );
}
