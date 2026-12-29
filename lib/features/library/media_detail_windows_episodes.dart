part of 'media_detail_page.dart';

class _WindowsSeasonEpisodeBrowser extends StatefulWidget {
  const _WindowsSeasonEpisodeBrowser({
    required this.server,
    required this.seasons,
    required this.initialEpisodes,
    required this.isSingleSeason,
    required this.layout,
    required this.onLoadSeasonEpisodes,
    required this.onOpenEpisode,
    required this.onPlayEpisode,
    required this.onBatchSetPlayed,
  });

  final Server server;
  final List<MediaItem> seasons;
  final List<MediaItem> initialEpisodes;
  final bool isSingleSeason;
  final _SeasonEpisodeLayout layout;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final _OpenMediaChild onOpenEpisode;
  final ValueChanged<MediaItem>? onPlayEpisode;
  final Future<({int succeeded, int failed, Set<String> failedIds})> Function(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  })?
  onBatchSetPlayed;

  @override
  State<_WindowsSeasonEpisodeBrowser> createState() =>
      _WindowsSeasonEpisodeBrowserState();
}

class _WindowsSeasonEpisodeBrowserState
    extends State<_WindowsSeasonEpisodeBrowser> {
  String? _selectedSeasonId;
  final Map<String, List<MediaItem>> _seasonCache = {};
  final Map<String, bool> _playedOverrides = {};
  var _loadingSeason = false;
  String? _seasonError;
  var _batchUpdating = false;
  var _batchCompleted = 0;
  var _batchTotal = 0;
  var _immersiveCards = true;

  @override
  void initState() {
    super.initState();
    _initSelectedSeason();
  }

  @override
  void didUpdateWidget(covariant _WindowsSeasonEpisodeBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isSingleSeason &&
        widget.seasons.isNotEmpty &&
        !widget.seasons.any((s) => s.id == _selectedSeasonId)) {
      _initSelectedSeason();
    }
  }

  void _initSelectedSeason() {
    if (widget.isSingleSeason || widget.seasons.isEmpty) {
      _selectedSeasonId = null;
      return;
    }
    final lastWatched = MediaDetail.lastWatchedEpisodeFor(
      widget.initialEpisodes,
    );
    final preferred =
        widget.seasons
            .where((s) => s.id == lastWatched?.seasonId)
            .firstOrNull ??
        widget.seasons.first;
    _selectedSeasonId = preferred.id;
    final inlineForSeason = widget.initialEpisodes
        .where((ep) => ep.seasonId == preferred.id)
        .toList(growable: false);
    if (inlineForSeason.isNotEmpty) {
      _seasonCache[preferred.id] = inlineForSeason;
    } else {
      unawaited(_loadSeason(preferred));
    }
  }

  MediaItem? get _activeSeason => widget.isSingleSeason
      ? null
      : widget.seasons
            .where((season) => season.id == _selectedSeasonId)
            .firstOrNull;

  List<MediaItem> get _activeEpisodes {
    if (widget.isSingleSeason) return widget.initialEpisodes;
    final seasonId = _selectedSeasonId;
    if (seasonId == null) return widget.initialEpisodes;
    return _seasonCache[seasonId] ??
        widget.initialEpisodes
            .where((ep) => ep.seasonId == seasonId)
            .toList(growable: false);
  }

  Future<void> _loadSeason(MediaItem season) async {
    setState(() {
      _selectedSeasonId = season.id;
      _loadingSeason = true;
      _seasonError = null;
    });
    try {
      final loaded = await widget.onLoadSeasonEpisodes(season);
      if (!mounted) return;
      setState(() {
        _seasonCache[season.id] = loaded;
        _loadingSeason = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loadingSeason = false;
        _seasonError = '分集加载失败';
      });
    }
  }

  bool _isEpisodePlayed(MediaItem episode) =>
      _playedOverrides[episode.id] ?? episode.isPlayed;

  Future<void> _toggleSeasonPlayed(List<MediaItem> episodes) async {
    final handler = widget.onBatchSetPlayed;
    if (handler == null || _batchUpdating || episodes.isEmpty) return;
    final allPlayed = episodes.every(_isEpisodePlayed);
    final targetPlayed = !allPlayed;
    setState(() {
      _batchUpdating = true;
      _batchCompleted = 0;
      _batchTotal = episodes.length;
    });
    final result = await handler(
      episodes,
      targetPlayed,
      onProgress: (completed, total) {
        if (!mounted) return;
        setState(() {
          _batchCompleted = completed;
          _batchTotal = total;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _batchUpdating = false;
      for (final ep in episodes) {
        if (!result.failedIds.contains(ep.id)) {
          _playedOverrides[ep.id] = targetPlayed;
        }
      }
      final seasonId = _selectedSeasonId;
      if (seasonId != null && _seasonCache.containsKey(seasonId)) {
        _seasonCache[seasonId] = [
          for (final cached in _seasonCache[seasonId]!)
            _playedOverrides.containsKey(cached.id)
                ? _mediaItemWithPlayed(cached, _playedOverrides[cached.id]!)
                : cached,
        ];
      }
    });
    final text = context.l10n;
    showCoveFeedback(
      context,
      result.failed == 0
          ? text.format(
              targetPlayed ? '已标记整季为已观看（{count} 集）' : '已取消整季已观看（{count} 集）',
              {'count': result.succeeded},
            )
          : text.format('已更新 {ok} 集，{fail} 集失败', {
              'ok': result.succeeded,
              'fail': result.failed,
            }),
      severity: result.failed == 0
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _jumpToEpisode(List<MediaItem> episodes) async {
    if (episodes.length < 2) return;
    final controller = TextEditingController(text: '1');
    final target = await showCoveDialog<int>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('快速选集')),
        content: CoveTextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: context.l10n.format('输入集数 (1-{total})', {
            'total': episodes.length,
          }),
          onSubmitted: (_) {
            final value = int.tryParse(controller.text);
            if (value != null && value >= 1 && value <= episodes.length) {
              Navigator.of(context).pop(value - 1);
            }
          },
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(),
          ),
          CoveDialogAction(
            label: context.l10n.text('打开'),
            tone: CoveButtonTone.filled,
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value != null && value >= 1 && value <= episodes.length) {
                Navigator.of(context).pop(value - 1);
              }
            },
          ),
        ],
      ),
    );
    controller.dispose();
    if (target == null || !mounted) return;
    widget.onOpenEpisode(episodes[target], playbackQueue: episodes);
  }

  String _seasonLabel(BuildContext context, MediaItem season) {
    final name = season.name.trim();
    if (name.isNotEmpty) return name;
    return context.l10n.format('第 {season} 季', {
      'season': season.indexNumber ?? '—',
    });
  }

  MediaItem _mediaItemWithPlayed(MediaItem item, bool isPlayed) => MediaItem(
    id: item.id,
    name: item.name,
    type: item.type,
    isFolder: item.isFolder,
    year: item.year,
    premiereDate: item.premiereDate,
    overview: item.overview,
    runtimeTicks: item.runtimeTicks,
    resumeTicks: item.resumeTicks,
    lastPlayedAt: item.lastPlayedAt,
    seriesName: item.seriesName,
    seriesId: item.seriesId,
    seasonId: item.seasonId,
    indexNumber: item.indexNumber,
    indexNumberEnd: item.indexNumberEnd,
    parentIndexNumber: item.parentIndexNumber,
    isFavorite: item.isFavorite,
    isPlayed: isPlayed,
    isMissing: item.isMissing,
    isVirtual: item.isVirtual,
    canDownload: item.canDownload,
    primaryImageTag: item.primaryImageTag,
    seriesPrimaryImageTag: item.seriesPrimaryImageTag,
    backdropImageTag: item.backdropImageTag,
    parentBackdropItemId: item.parentBackdropItemId,
    parentBackdropImageTag: item.parentBackdropImageTag,
    logoImageTag: item.logoImageTag,
    collectionType: item.collectionType,
    album: item.album,
    albumArtist: item.albumArtist,
    path: item.path,
    imageBaseUrl: item.imageBaseUrl,
    primaryImageAspectRatio: item.primaryImageAspectRatio,
    genres: item.genres,
    rating: item.rating,
    criticRating: item.criticRating,
    officialRating: item.officialRating,
    recursiveItemCount: item.recursiveItemCount,
    unplayedItemCount: item.unplayedItemCount,
    providerIds: item.providerIds,
    technicalTags: item.technicalTags,
  );

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final text = context.l10n;
    final episodes = _activeEpisodes;
    final allPlayed = episodes.isNotEmpty && episodes.every(_isEpisodePlayed);
    final displayEpisodes = [
      for (final ep in episodes)
        _playedOverrides.containsKey(ep.id)
            ? _mediaItemWithPlayed(ep, _playedOverrides[ep.id]!)
            : ep,
    ];

    return Column(
      key: const ValueKey('windows-season-episode-browser'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('选集', style: fluentTheme.typography.subtitle),
            if (episodes.isNotEmpty)
              CoveDesktopGlassPill(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  text.format('共 {count} 集', {'count': episodes.length}),
                ),
              ),
            if (!widget.isSingleSeason && widget.seasons.isNotEmpty)
              CoveMenuButton(
                key: const ValueKey('windows-season-dropdown'),
                actions: [
                  for (final season in widget.seasons)
                    CoveMenuAction(
                      label: _seasonLabel(context, season),
                      selected: season.id == _selectedSeasonId,
                      onPressed: () {
                        if (season.id == _selectedSeasonId) return;
                        if (_seasonCache.containsKey(season.id)) {
                          setState(() {
                            _selectedSeasonId = season.id;
                            _seasonError = null;
                          });
                        } else {
                          unawaited(_loadSeason(season));
                        }
                      },
                    ),
                ],
                builder: (_, open, _) => CoveDesktopPill(
                  onPressed: open,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _seasonLabel(
                          context,
                          _activeSeason ?? widget.seasons.first,
                        ),
                      ),
                      const Icon(Icons.expand_more, size: 16),
                    ],
                  ),
                ),
              ),
            if (episodes.length > 1)
              CoveDesktopPill(
                key: const ValueKey('windows-season-quick-jump'),
                onPressed: () => unawaited(_jumpToEpisode(displayEpisodes)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.pin_outlined, size: 15),
                    const SizedBox(width: 6),
                    Text(text.text('快捷选集')),
                  ],
                ),
              ),
            if (widget.onBatchSetPlayed != null && episodes.isNotEmpty)
              CoveDesktopPill(
                key: const ValueKey('windows-season-batch-played'),
                onPressed: _batchUpdating
                    ? null
                    : () => unawaited(_toggleSeasonPlayed(displayEpisodes)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_batchUpdating) ...[
                      const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 6),
                      Text('$_batchCompleted/$_batchTotal'),
                    ] else ...[
                      Icon(
                        allPlayed
                            ? Icons.check_circle_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(text.text(allPlayed ? '取消整季已观看' : '整季标记已观看')),
                    ],
                  ],
                ),
              ),
            if (displayEpisodes.isNotEmpty)
              Tooltip(
                message: text.text(_immersiveCards ? '切换为紧凑列表' : '切换为剧照卡片'),
                child: CoveDesktopPill(
                  key: const ValueKey('windows-season-density-toggle'),
                  onPressed: () =>
                      setState(() => _immersiveCards = !_immersiveCards),
                  child: Icon(
                    _immersiveCards
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                    size: 16,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_loadingSeason)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_seasonError != null)
          Row(
            children: [
              Text(text.text(_seasonError!)),
              const SizedBox(width: 10),
              CoveDesktopPill(
                onPressed: _activeSeason == null
                    ? null
                    : () => unawaited(_loadSeason(_activeSeason!)),
                child: Text(text.text('重试')),
              ),
            ],
          )
        else if (displayEpisodes.isNotEmpty &&
            _immersiveCards &&
            widget.layout != _SeasonEpisodeLayout.grid)
          _WindowsImmersiveEpisodeGrid(
            server: widget.server,
            episodes: displayEpisodes,
            onOpen: (ep) =>
                widget.onOpenEpisode(ep, playbackQueue: displayEpisodes),
            onPlay: widget.onPlayEpisode,
          )
        else if (displayEpisodes.isNotEmpty)
          _SeasonEpisodeList(
            server: widget.server,
            episodes: displayEpisodes,
            onOpen: widget.onOpenEpisode,
            onPlay: widget.onPlayEpisode,
            layout: widget.layout,
          )
        else
          Text(
            text.text('该季暂无剧集'),
            style: fluentTheme.typography.body?.copyWith(
              color: fluentTheme.resources.textFillColorSecondary,
            ),
          ),
      ],
    );
  }
}

class _WindowsImmersiveEpisodeGrid extends StatelessWidget {
  const _WindowsImmersiveEpisodeGrid({
    required this.server,
    required this.episodes,
    required this.onOpen,
    this.onPlay,
  });

  final Server server;
  final List<MediaItem> episodes;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem>? onPlay;

  @override
  Widget build(BuildContext context) {
    final current =
        MediaDetail.lastWatchedEpisodeFor(episodes) ??
        episodes.where((e) => !e.isPlayed).firstOrNull;
    return SizedBox(
      height: 212,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: episodes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) => SizedBox(
          width: 230,
          child: _WindowsImmersiveEpisodeCard(
            current: episodes[index].id == current?.id,
            server: server,
            episode: episodes[index],
            onOpen: () => onOpen(episodes[index]),
            onPlay: onPlay == null ? null : () => onPlay!(episodes[index]),
          ),
        ),
      ),
    );
  }
}

class _WindowsImmersiveEpisodeCard extends StatefulWidget {
  const _WindowsImmersiveEpisodeCard({
    required this.server,
    required this.episode,
    required this.current,
    required this.onOpen,
    this.onPlay,
  });

  final Server server;
  final MediaItem episode;
  final bool current;
  final VoidCallback onOpen;
  final VoidCallback? onPlay;

  @override
  State<_WindowsImmersiveEpisodeCard> createState() =>
      _WindowsImmersiveEpisodeCardState();
}

class _WindowsImmersiveEpisodeCardState
    extends State<_WindowsImmersiveEpisodeCard> {
  var _hovered = false;

  String? _durationText() {
    final ticks = widget.episode.runtimeTicks;
    if (ticks == null || ticks <= 0) return null;
    final minutes = (ticks / 600000000).round();
    if (minutes <= 0) return null;
    return '${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final ep = widget.episode;
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final accent = fluentTheme.accentColor.defaultBrushFor(brightness);
    final duration = ep.runtimeTicks ?? 0;
    final progress = duration > 0
        ? ((ep.resumeTicks ?? 0) / duration).clamp(0.0, 1.0)
        : 0.0;
    final image = MediaImageRequest.bestAvailable(
      widget.server,
      ep,
      landscape: true,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final epTag = ep.indexNumber == null
        ? null
        : 'E${ep.indexNumber!.toString().padLeft(2, '0')}';
    final durationText = _durationText();
    final overview = ep.overview?.trim();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay ?? widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: _hovered
                ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                : CoveWindowsFluentTokens.contentSurface(brightness),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.current
                  ? (brightness == Brightness.dark
                        ? Colors.white
                        : Colors.black)
                  : Colors.transparent,
              width: 1,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.34),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: _hovered ? 1.04 : 1.0,
                        duration: const Duration(milliseconds: 220),
                        child: CovePosterImage(
                          imageUrl: image.uri.toString(),
                          httpHeaders: image.headers,
                          cacheKey: image.cacheKey,
                          cacheManager: CoveImageCacheManager.instance,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => ColoredBox(
                            color:
                                CoveWindowsFluentTokens.contentSurfaceSecondary(
                                  brightness,
                                ),
                          ),
                          errorWidget: (_, _, _) => ColoredBox(
                            color:
                                CoveWindowsFluentTokens.contentSurfaceSecondary(
                                  brightness,
                                ),
                            child: const Center(
                              child: Icon(Icons.play_circle_outline, size: 28),
                            ),
                          ),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.45, 1.0],
                            colors: [Color(0x00000000), Color(0x9A000000)],
                          ),
                        ),
                      ),
                      if (epTag != null)
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              epTag,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      if (ep.isPlayed)
                        PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: Color(0xFF37B24D),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (durationText != null)
                        PositionedDirectional(
                          bottom: progress > 0 ? 8 : 6,
                          end: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.64),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      Center(
                        child: AnimatedOpacity(
                          opacity: _hovered ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 140),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                      if (progress > 0)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: Colors.white24,
                            color: accent,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          ep.name.trim().isEmpty ? (epTag ?? '') : ep.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentTheme.typography.bodyStrong?.copyWith(
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          (overview != null && overview.isNotEmpty)
                              ? overview
                              : (epTag ?? ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: fluentTheme.typography.caption?.copyWith(
                            fontSize: 11.5,
                            color: fluentTheme.resources.textFillColorSecondary,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
