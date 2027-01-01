part of 'player_page.dart';

class _PlayerEpisodeStrip extends StatefulWidget {
  const _PlayerEpisodeStrip({
    required this.server,
    required this.repository,
    required this.items,
    required this.selectedIndex,
    required this.loadSeasons,
  });

  final Server server;
  final MediaServerRepository repository;
  final List<MediaItem> items;
  final int selectedIndex;
  final bool loadSeasons;

  @override
  State<_PlayerEpisodeStrip> createState() => _PlayerEpisodeStripState();
}

class _PlayerEpisodeStripState extends State<_PlayerEpisodeStrip> {
  late final ScrollController _scrollController;
  late List<MediaItem> _visibleItems;
  List<MediaItem> _seasons = const [];
  MediaItem? _pendingSeason;
  Object? _seasonError;
  Object? _episodeError;
  bool _loadingSeasons = false;
  bool _loadingEpisodes = false;
  String? _selectedSeasonId;
  late double _tileWidth;
  bool _initialized = false;
  int _seasonLoadGeneration = 0;
  int _episodeLoadGeneration = 0;

  MediaItem? get _currentItem =>
      widget.selectedIndex < 0 || widget.selectedIndex >= widget.items.length
      ? null
      : widget.items[widget.selectedIndex];

  @override
  void initState() {
    super.initState();
    _visibleItems = widget.items;
    _selectedSeasonId = _currentItem?.seasonId;
    if (widget.loadSeasons && _currentItem?.seriesId != null) {
      _loadingSeasons = true;
      unawaited(_loadSeasons());
    }
  }

  @override
  void didUpdateWidget(covariant _PlayerEpisodeStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items)) {
      _seasonLoadGeneration++;
      _episodeLoadGeneration++;
      _visibleItems = widget.items;
      _seasons = const [];
      _selectedSeasonId = _currentItem?.seasonId;
      _seasonError = null;
      _episodeError = null;
      _loadingSeasons = false;
      _loadingEpisodes = false;
      _pendingSeason = null;
      if (widget.loadSeasons && _currentItem?.seriesId != null) {
        _loadingSeasons = true;
        unawaited(_loadSeasons());
      }
      _scrollToCurrentItem();
    } else if (oldWidget.selectedIndex != widget.selectedIndex) {
      final previousItem =
          oldWidget.selectedIndex < 0 ||
              oldWidget.selectedIndex >= oldWidget.items.length
          ? null
          : oldWidget.items[oldWidget.selectedIndex];
      final currentItem = _currentItem;
      final currentSeasonId = currentItem?.seasonId;
      if (_selectedSeasonId == previousItem?.seasonId &&
          currentSeasonId != previousItem?.seasonId &&
          currentSeasonId != null) {
        final season = _seasons
            .where((entry) => entry.id == currentSeasonId)
            .firstOrNull;
        if (season != null) {
          unawaited(_loadSeason(season, revealItem: currentItem));
        }
      }
      _scrollToCurrentItem(currentItem);
    }
  }

  void _scrollToCurrentItem([MediaItem? item]) {
    final current = item ?? _currentItem;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final index = _visibleItems.indexWhere(
        (entry) => entry.id == current?.id,
      );
      if (index >= 0) {
        final position = _scrollController.position;
        final target = math.max(0, index - 2) * _tileWidth;
        position.jumpTo(target.clamp(0.0, position.maxScrollExtent).toDouble());
      }
    });
  }

  Future<void> _loadSeasons() async {
    final generation = ++_seasonLoadGeneration;
    final seriesId = _currentItem?.seriesId;
    if (seriesId == null) return;
    try {
      final detail = await widget.repository.detail(widget.server, seriesId);
      final hierarchy = await widget.repository.detailHierarchy(
        widget.server,
        detail,
      );
      if (!mounted || generation != _seasonLoadGeneration) return;
      setState(() {
        _seasons = hierarchy.seasons;
        _loadingSeasons = false;
        _seasonError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _seasonLoadGeneration) return;
      setState(() {
        _loadingSeasons = false;
        _seasonError = error;
      });
    }
  }

  Future<void> _loadSeason(MediaItem season, {MediaItem? revealItem}) async {
    if (_loadingEpisodes) return;
    final generation = ++_episodeLoadGeneration;
    setState(() {
      _pendingSeason = season;
      _loadingEpisodes = true;
      _episodeError = null;
    });
    try {
      final episodes = await widget.repository.playableEpisodesFor(
        widget.server,
        season,
      );
      if (!mounted || generation != _episodeLoadGeneration) return;
      setState(() {
        _visibleItems = List.unmodifiable(episodes);
        _selectedSeasonId = season.id;
        _loadingEpisodes = false;
        _pendingSeason = null;
      });
      if (revealItem != null) {
        _scrollToCurrentItem(revealItem);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            _scrollController.jumpTo(0);
          }
        });
      }
    } on Object catch (error) {
      if (!mounted || generation != _episodeLoadGeneration) return;
      setState(() {
        _loadingEpisodes = false;
        _episodeError = error;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final tileWidth =
        CoveCupertinoLayout.isAndroidPad(context) && size.width > size.height
        ? ((size.width - 24) / 6.5).clamp(124.0, 212.0)
        : (size.width * .19).clamp(112.0, 176.0).toDouble();
    if (!_initialized) {
      _tileWidth = tileWidth;
      _scrollController = ScrollController();
      _initialized = true;
      _scrollToCurrentItem();
    } else if (_tileWidth != tileWidth) {
      _tileWidth = tileWidth;
      _scrollToCurrentItem();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Widget _seasonBar(double seasonBarHeight, bool apple) {
    final titleStyle = apple
        ? CoveTextStyle.subheadline.of(context).copyWith(color: Colors.white)
        : const TextStyle(color: Colors.white);
    final selected = _seasons
        .where((season) => season.id == _selectedSeasonId)
        .firstOrNull;
    return SizedBox(
      height: seasonBarHeight,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              _currentItem?.seriesName ?? context.l10n.text('选季'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
          const SizedBox(width: 8),
          if (_loadingSeasons)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (_seasonError != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .4,
              ),
              child: TextButton(
                onPressed: () {
                  setState(() {
                    _loadingSeasons = true;
                    _seasonError = null;
                  });
                  unawaited(_loadSeasons());
                },
                child: Text(
                  context.l10n.text('选季加载失败，重试'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          else if (_seasons.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .4,
              ),
              child: PopupMenuButton<MediaItem>(
                enabled: !_loadingEpisodes,
                tooltip: context.l10n.text('选季'),
                onSelected: (season) => unawaited(_loadSeason(season)),
                itemBuilder: (context) => [
                  for (final season in _seasons)
                    PopupMenuItem(value: season, child: Text(season.name)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          selected?.name ?? context.l10n.text('选季'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _episodes(bool apple, bool padRail) {
    return Expanded(
      child: _loadingEpisodes
          ? const Center(child: CircularProgressIndicator())
          : _episodeError != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _episodeError.toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_loadSeason(_pendingSeason!)),
                    child: Text(context.l10n.text('剧集加载失败，重试')),
                  ),
                ],
              ),
            )
          : _visibleItems.isEmpty
          ? Center(
              child: Text(
                context.l10n.text('当前季没有可播放剧集'),
                style: const TextStyle(color: Colors.white70),
              ),
            )
          : ListView.builder(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _visibleItems.length,
              itemBuilder: (context, index) {
                final item = _visibleItems[index];
                return SizedBox(
                  width: _tileWidth,
                  child: _EpisodeStripTile(
                    server: widget.server,
                    item: item,
                    index: index,
                    selected: item.id == _currentItem?.id,
                    apple: apple,
                    padRail: padRail,
                    onTap: () => Navigator.of(
                      context,
                      rootNavigator: true,
                    ).pop((index: index, queue: _visibleItems)),
                  ),
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final apple = _isCupertinoAndroidPlayer(context);
    final showSeasonSelector =
        widget.loadSeasons &&
        _currentItem?.seriesId != null &&
        (_loadingSeasons || _seasonError != null || _seasons.length > 1);
    final normalSeasonBarHeight = viewportHeight < 400 ? 36.0 : 44.0;
    final seasonBarHeight = apple
        ? math.max(
            _seasonError != null ? 48.0 : normalSeasonBarHeight,
            MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.subheadline.size) *
                    CoveTextStyle.subheadline.leading /
                    CoveTextStyle.subheadline.size +
                16,
          )
        : normalSeasonBarHeight;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final padRail =
        CoveCupertinoLayout.isAndroidPad(context) &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final stripHeight = padRail
        ? math.max(
            80.0,
            viewportHeight * .25 -
                MediaQuery.viewPaddingOf(context).bottom -
                (showSeasonSelector ? seasonBarHeight : 0),
          )
        : apple
        ? (viewportHeight * .34 + math.max(0.0, textScale - 1) * 30)
              .clamp(100.0, 210.0)
              .toDouble()
        : (viewportHeight * .34).clamp(100.0, 182.0).toDouble();
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Container(
          height: stripHeight + (showSeasonSelector ? seasonBarHeight : 0),
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: apple
                  ? const [Color(0x99101012), Color(0xF20F1012)]
                  : const [Colors.transparent, Color(0xD9000000)],
            ),
          ),
          child: Column(
            children: [
              if (showSeasonSelector) _seasonBar(seasonBarHeight, apple),
              if (_seasonError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _seasonError.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              _episodes(apple, padRail),
            ],
          ),
        ),
      ),
    );
  }
}

class _EpisodeStripTile extends StatelessWidget {
  const _EpisodeStripTile({
    required this.server,
    required this.item,
    required this.index,
    required this.selected,
    required this.apple,
    required this.padRail,
    required this.onTap,
  });

  final Server server;
  final MediaItem item;
  final int index;
  final bool selected;
  final bool apple;
  final bool padRail;
  final VoidCallback onTap;

  Widget _fallback() => ColoredBox(
    color: const Color(0xFF303034),
    child: Center(
      child: apple && item.indexNumber == null
          ? const Icon(Icons.movie_outlined, color: Colors.white38, size: 22)
          : Text(
              '${item.indexNumber ?? index + 1}',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
    ),
  );

  Widget _thumbnail(BuildContext context) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final hasArtwork =
        item.primaryImageTag?.isNotEmpty == true ||
        item.backdropImageTag?.isNotEmpty == true ||
        item.parentBackdropImageTag?.isNotEmpty == true ||
        item.seriesPrimaryImageTag?.isNotEmpty == true;
    final image = hasArtwork
        ? MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: true,
            role: MediaImageRole.episode,
            quality: quality,
          )
        : null;
    // 选中白框画在前景层，避免被满幅缩略图盖住。
    return Expanded(
      child: Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(CoveCorner.xs),
                side: BorderSide(
                  color: selected ? Colors.white : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(CoveCorner.xs),
              child: image == null
                  ? _fallback()
                  : CovePosterImage(
                      imageUrl: image.uri.toString(),
                      httpHeaders: image.headers,
                      cacheKey: image.cacheKey,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      placeholder: (_, _) =>
                          const ColoredBox(color: Color(0xFF303034)),
                      errorWidget: (_, _, _) => _fallback(),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _thumbnail(context),
          const SizedBox(height: 5),
          Text(
            item.indexNumber == null
                ? apple
                      ? item.name
                      : '${index + 1}. ${item.name}'
                : '${context.l10n.text('第')} ${item.indexNumber} ${context.l10n.text('集')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: apple
                ? CoveTextStyle.subheadline
                      .of(context, emphasized: true)
                      .copyWith(color: Colors.white)
                : const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
          ),
          if (!padRail && (!apple || item.indexNumber != null))
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: apple
                  ? CoveTextStyle.caption1
                        .of(context)
                        .copyWith(color: Colors.white70)
                  : const TextStyle(color: Colors.white70, fontSize: 12),
            ),
        ],
      ),
    ),
  );
}
