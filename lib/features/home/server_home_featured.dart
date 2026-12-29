part of 'server_home_page.dart';

class _FluentFeaturedSkeleton extends StatelessWidget {
  const _FluentFeaturedSkeleton({this.gutter = 24});

  final double gutter;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final block = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFE6E6E6);
    final radius = BorderRadius.circular(CoveWindowsFluentTokens.heroRadius);
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
          ),
          child: SizedBox(
            height: (MediaQuery.sizeOf(context).height * .39).clamp(
              278.0,
              380.0,
            ),
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(color: block, borderRadius: radius),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeaturedCarousel extends StatefulWidget {
  const _FeaturedCarousel({
    required this.server,
    required this.items,
    required this.onTap,
    required this.onArtworkColorChanged,
    this.onQuickPlay,
    this.fluentWindows = false,
  });

  final Server server;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onTap;
  final ValueChanged<MediaItem>? onQuickPlay;
  final ValueChanged<Color?> onArtworkColorChanged;
  final bool fluentWindows;

  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel>
    with WidgetsBindingObserver {
  static const _desktopViewportFraction = .92;
  static const _mobileViewportFraction = 1.0;
  static const _autoAdvanceDelay = Duration(seconds: 7);
  static const _pageTransitionDuration = Duration(milliseconds: 520);
  static const _featuredAspectRatio = 300 / 213;
  // Keep enough of the first content rail visible below the hero on a phone.

  late PageController _pageController;
  late double _viewportFraction;
  var _isMobileHero = false;
  var _activeArtworkReady = false;
  final _readyArtworkIndexes = <int>{};
  Timer? _autoAdvanceTimer;
  var _page = 0;
  var _isHovered = false;
  var _isUserScrolling = false;
  var _isAppActive = true;
  final _artworkColors = <int, Color>{};
  final _artworkColorRequests = <int>{};
  var _artworkGeneration = 0;
  Color? _activeArtworkSurfaceColor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewportFraction = widget.fluentWindows
        ? _mobileViewportFraction
        : _desktopViewportFraction;
    _pageController = PageController(viewportFraction: _viewportFraction);
    _restartAutoAdvance();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isMobileHero = _isAndroidPhoneHomeLayout(context);
    _activeArtworkReady = _readyArtworkIndexes.contains(_page);
    final targetFraction = widget.fluentWindows
        ? _mobileViewportFraction
        : _isMobileHero
        ? _mobileViewportFraction
        : _desktopViewportFraction;
    if (targetFraction == _viewportFraction) {
      _restartAutoAdvance();
      return;
    }

    final previousController = _pageController;
    _viewportFraction = targetFraction;
    _pageController = PageController(
      initialPage: _page,
      viewportFraction: targetFraction,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previousController.dispose();
    });
    _restartAutoAdvance();
  }

  @override
  void didUpdateWidget(covariant _FeaturedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items ||
        oldWidget.server.id != widget.server.id) {
      final generation = ++_artworkGeneration;
      _artworkColors.clear();
      _artworkColorRequests.clear();
      _readyArtworkIndexes.clear();
      _activeArtworkReady = false;
      // Keep the previous surface as a transition fallback until the new
      // active artwork has finished loading and color extraction.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _artworkGeneration) {
          widget.onArtworkColorChanged(null);
        }
      });
    }
    if (oldWidget.fluentWindows != widget.fluentWindows) {
      final previousController = _pageController;
      _viewportFraction = widget.fluentWindows
          ? _mobileViewportFraction
          : _isMobileHero
          ? _mobileViewportFraction
          : _desktopViewportFraction;
      _pageController = PageController(
        initialPage: _page,
        viewportFraction: _viewportFraction,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousController.dispose();
      });
    }
    final count = widget.items.length;
    if (count == 0) {
      _cancelAutoAdvance();
      return;
    }
    final boundedPage = _page.clamp(0, count - 1).toInt();
    if (boundedPage != _page) {
      _page = boundedPage;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(boundedPage);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients) {
            _pageController.jumpToPage(boundedPage);
          }
        });
      }
    }
    _restartAutoAdvance();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
    if (_isAppActive) {
      _restartAutoAdvance();
    } else {
      _cancelAutoAdvance();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoAdvanceTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _cancelAutoAdvance() {
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = null;
  }

  void _restartAutoAdvance() {
    _cancelAutoAdvance();
    if (widget.items.length < 2 ||
        !_isAppActive ||
        _isHovered ||
        _isUserScrolling ||
        !_activeArtworkReady) {
      return;
    }
    _autoAdvanceTimer = Timer(_autoAdvanceDelay, () {
      _autoAdvanceTimer = null;
      if (!mounted ||
          widget.items.length < 2 ||
          !_isAppActive ||
          _isHovered ||
          _isUserScrolling ||
          !_pageController.hasClients) {
        return;
      }
      _goToPage((_currentPage + 1) % widget.items.length);
    });
  }

  void _handleArtworkLoaded(int index, int generation) {
    if (generation != _artworkGeneration) return;
    _readyArtworkIndexes.add(index);
    if (index != _page || _activeArtworkReady) return;
    _activeArtworkReady = true;
    _restartAutoAdvance();
  }

  int get _currentPage {
    if (widget.items.isEmpty || !_pageController.hasClients) return _page;
    final value = _pageController.page;
    if (value == null) return _page;
    return value.round().clamp(0, widget.items.length - 1).toInt();
  }

  void _handleArtworkProvider(
    int index,
    ImageProvider provider,
    int generation,
  ) {
    if (generation != _artworkGeneration) return;
    final cached = _artworkColors[index];
    if (cached != null) {
      if (index == _page) {
        _activeArtworkSurfaceColor = cached;
        widget.onArtworkColorChanged(cached);
      }
      return;
    }
    if (!_artworkColorRequests.add(index)) return;
    _extractArtworkColor(index, provider, generation);
  }

  Future<void> _extractArtworkColor(
    int index,
    ImageProvider provider,
    int generation,
  ) async {
    try {
      final theme = Theme.of(context);
      final seedColor = await artworkAverageColor(provider);
      final extracted = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: theme.brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted || generation != _artworkGeneration) return;
      final base = theme.colorScheme.surface;
      final color = Color.lerp(base, extracted.surfaceContainer, .72)!;
      _artworkColors[index] = color;
      if (index == _page) {
        setState(() {});
        _activeArtworkSurfaceColor = color;
        widget.onArtworkColorChanged(color);
      }
    } on Object {
      // 取色失败时仍完成当前项的视觉状态，图片和自动播放不受影响。
      if (!mounted || generation != _artworkGeneration) return;
      final fallback = Theme.of(context).colorScheme.surface;
      _artworkColors[index] = fallback;
      if (index == _page) {
        setState(() {});
        _activeArtworkSurfaceColor = fallback;
        widget.onArtworkColorChanged(fallback);
      }
    } finally {
      if (generation == _artworkGeneration) {
        _artworkColorRequests.remove(index);
      }
    }
  }

  void _setHovered(bool value) {
    if (_isHovered == value) return;
    setState(() => _isHovered = value);
    if (value) {
      _cancelAutoAdvance();
    } else {
      _restartAutoAdvance();
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _isUserScrolling = true;
      _cancelAutoAdvance();
    }
    if (notification is ScrollEndNotification) {
      _isUserScrolling = false;
      _restartAutoAdvance();
    }
    return false;
  }

  void _goToPage(int page) {
    if (!_pageController.hasClients) return;
    _cancelAutoAdvance();
    _pageController.animateToPage(
      page,
      duration: _pageTransitionDuration,
      curve: Curves.easeInOutCubic,
    );
  }

  Iterable<int> _indicatorIndexes(int page) sync* {
    const maximum = 5;
    final count = widget.items.length;
    final start = count <= maximum ? 0 : page.clamp(2, count - 3).toInt() - 2;
    final end = (start + maximum).clamp(0, count).toInt();
    for (var index = start; index < end; index++) {
      yield index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewportSize = MediaQuery.sizeOf(context);
    final width = viewportSize.width;
    final mobileHero = _isMobileHero;
    final isWide = DeviceLayout.isWideLayout(context);
    final windows = isWindowsDesktop;
    final fluentWindows = windows && widget.fluentWindows;
    if (fluentWindows) {
      return _buildWindowsCinemaSpotlight(context, viewportSize);
    }
    final pageSurfaceColor =
        _activeArtworkSurfaceColor ?? Theme.of(context).colorScheme.surface;
    final height = mobileHero
        ? (width * .94).clamp(0.0, viewportSize.height * .54)
        : (width * _viewportFraction / _featuredAspectRatio)
              .clamp(
                isWide ? (windows ? 240.0 : 300.0) : 238.0,
                isWide ? (windows ? 320.0 : 400.0) : 300.0,
              )
              .toDouble();
    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: Stack(
              alignment: Alignment.center,
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _handleScrollNotification,
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: widget.items.length,
                    onPageChanged: (value) {
                      setState(() {
                        _page = value;
                        _activeArtworkReady = _readyArtworkIndexes.contains(
                          value,
                        );
                      });
                      final color = _artworkColors[value];
                      if (color == null ||
                          !_readyArtworkIndexes.contains(value)) {
                        widget.onArtworkColorChanged(null);
                      } else {
                        _activeArtworkSurfaceColor = color;
                        widget.onArtworkColorChanged(color);
                      }
                      _restartAutoAdvance();
                    },
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      final generation = _artworkGeneration;
                      return AnimatedBuilder(
                        animation: _pageController,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: mobileHero || fluentWindows ? 0 : 5,
                          ),
                          child: mobileHero
                              ? _AndroidFeaturedMedia(
                                  key: ValueKey(
                                    '${widget.server.id}:${item.id}',
                                  ),
                                  server: widget.server,
                                  item: item,
                                  onTap: () => widget.onTap(item),
                                  onArtworkLoaded: () =>
                                      _handleArtworkLoaded(index, generation),
                                  onArtworkProvider: (provider) =>
                                      _handleArtworkProvider(
                                        index,
                                        provider,
                                        generation,
                                      ),
                                  // The extracted color is the page tail
                                  // that the Hero gradient resolves into.
                                  surfaceColor: pageSurfaceColor,
                                )
                              : _FeaturedMedia(
                                  server: widget.server,
                                  item: item,
                                  onTap: () => widget.onTap(item),
                                  onArtworkLoaded: () =>
                                      _handleArtworkLoaded(index, generation),
                                ),
                        ),
                        builder: (context, child) {
                          final page = _pageController.hasClients
                              ? _pageController.page ?? _page.toDouble()
                              : _page.toDouble();
                          final distance = (page - index)
                              .abs()
                              .clamp(0, 1)
                              .toDouble();
                          final scale = lerpDouble(
                            1,
                            mobileHero || fluentWindows ? .985 : .88,
                            distance,
                          )!;
                          final opacity = lerpDouble(
                            1,
                            mobileHero || fluentWindows ? .78 : .62,
                            distance,
                          )!;
                          return Opacity(
                            opacity: opacity,
                            child: Transform.scale(
                              scale: scale,
                              alignment: Alignment.center,
                              child: child,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                if (isWide && widget.items.length > 1)
                  Positioned.fill(
                    child: AnimatedOpacity(
                      opacity: _isHovered ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: IgnorePointer(
                        ignoring: !_isHovered,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 24),
                              child: IconButton.filledTonal(
                                onPressed: () => _goToPage(
                                  (_currentPage - 1 + widget.items.length) %
                                      widget.items.length,
                                ),
                                tooltip: context.l10n.text('上一项推荐'),
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 24),
                              child: IconButton.filledTonal(
                                onPressed: () => _goToPage(
                                  (_currentPage + 1) % widget.items.length,
                                ),
                                tooltip: context.l10n.text('下一项推荐'),
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (mobileHero && widget.items.isNotEmpty)
            _AndroidFeaturedCaption(
              server: widget.server,
              item: widget.items[_page],
              onTap: () => widget.onTap(widget.items[_page]),
              surfaceColor: pageSurfaceColor,
            ),
          if (!mobileHero || widget.items.length > 1) ...[
            const SizedBox(height: 8),
            AnimatedBuilder(
              animation: _pageController,
              builder: (context, _) {
                final page = _currentPage;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final index in _indicatorIndexes(page))
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: index == page ? 18 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: index == page
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          SizedBox(height: mobileHero ? 10 : 20),
        ],
      ),
    );
  }

  Widget _buildWindowsCinemaSpotlight(BuildContext context, Size viewportSize) {
    return SizedBox(
      key: const ValueKey('windows-spotlight-hero'),
      height: viewportSize.height * .65,
      child: MouseRegion(
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: PageView.builder(
                controller: _pageController,
                itemCount: widget.items.length,
                onPageChanged: (value) {
                  setState(() {
                    _page = value;
                    _activeArtworkReady = _readyArtworkIndexes.contains(value);
                  });
                  final color = _artworkColors[value];
                  if (color == null || !_readyArtworkIndexes.contains(value)) {
                    widget.onArtworkColorChanged(null);
                  } else {
                    _activeArtworkSurfaceColor = color;
                    widget.onArtworkColorChanged(color);
                  }
                  _restartAutoAdvance();
                },
                itemBuilder: (context, index) {
                  final item = widget.items[index];
                  final generation = _artworkGeneration;
                  return _WindowsSpotlightSlide(
                    key: ValueKey('windows-spotlight-slide-${item.id}'),
                    server: widget.server,
                    item: item,
                    onTap: () => widget.onTap(item),
                    onPlay: item.isPlayable && widget.onQuickPlay != null
                        ? () => widget.onQuickPlay!(item)
                        : null,
                    onArtworkLoaded: () =>
                        _handleArtworkLoaded(index, generation),
                    onArtworkProvider: (provider) =>
                        _handleArtworkProvider(index, provider, generation),
                  );
                },
              ),
            ),
            if (widget.items.length > 1)
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: _isHovered ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: IgnorePointer(
                    ignoring: !_isHovered,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _SpotlightNavArrowButton(
                            tooltip: context.l10n.text('上一项推荐'),
                            icon: Icons.chevron_left_rounded,
                            onPressed: () => _goToPage(
                              (_currentPage - 1 + widget.items.length) %
                                  widget.items.length,
                            ),
                          ),
                          _SpotlightNavArrowButton(
                            tooltip: context.l10n.text('下一项推荐'),
                            icon: Icons.chevron_right_rounded,
                            onPressed: () => _goToPage(
                              (_currentPage + 1) % widget.items.length,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.items.length > 1)
              Positioned(
                left: 92,
                right: 310,
                bottom: 14,
                child: AnimatedBuilder(
                  animation: _pageController,
                  builder: (context, _) {
                    final currentPage = _currentPage;
                    final dots = _indicatorIndexes(currentPage);
                    return Row(
                      key: const ValueKey('windows-spotlight-dots'),
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        for (final index in dots)
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _goToPage(index),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: index == currentPage ? 8 : 6,
                                  height: index == currentPage ? 8 : 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: index == currentPage
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.42),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightNavArrowButton extends StatelessWidget {
  const _SpotlightNavArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => CoveWindowsGlassSurface(
    borderRadius: BorderRadius.circular(999),
    color: const Color(0x8A0D1018),
    borderColor: Colors.white.withValues(alpha: 0.18),
    blur: 14,
    child: SizedBox.square(
      dimension: 34,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white, size: 20),
      ),
    ),
  );
}

class _WindowsSpotlightSlide extends StatefulWidget {
  const _WindowsSpotlightSlide({
    super.key,
    required this.server,
    required this.item,
    required this.onTap,
    required this.onArtworkLoaded,
    required this.onPlay,
    required this.onArtworkProvider,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback onArtworkLoaded;
  final VoidCallback? onPlay;
  final ValueChanged<ImageProvider> onArtworkProvider;

  @override
  State<_WindowsSpotlightSlide> createState() => _WindowsSpotlightSlideState();
}

class _WindowsSpotlightSlideState extends State<_WindowsSpotlightSlide> {
  bool? _favorite;
  Future<void> _toggleFavorite() async {
    final item = widget.item;
    final next = !(_favorite ?? item.isFavorite);
    final repository = MediaServerRepository();
    try {
      await repository.setFavorite(widget.server, item.id, next);
      if (mounted && widget.item.id == item.id) {
        setState(() => _favorite = next);
      }
      MediaChange(widget.server, libraryChanged: true).publish();
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('收藏失败 · $error')));
      }
    } finally {
      repository.dispose();
    }
  }

  Widget _actions() => Positioned(
    right: 26,
    bottom: 24,
    child: CoveDesktopGlassPill(
      key: const ValueKey('windows-spotlight-islands'),
      onMedia: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (widget.onPlay != null)
            FilledButton.icon(
              key: const ValueKey('windows-spotlight-play'),
              onPressed: widget.onPlay,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
              ),
              icon: const Icon(Icons.play_arrow),
              label: const Text('播放'),
            ),
          ValueListenableBuilder(
            valueListenable: CoveWindowsWindowControls.sessionMuted,
            builder: (_, muted, _) => CinemaButton(
              muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
              muted ? '取消应用静音' : '应用静音',
              () async {
                try {
                  await CoveWindowsWindowControls.toggleSessionMute();
                } on PlatformException {
                  if (mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('无法切换应用静音')));
                  }
                }
              },
            ),
          ),
          CinemaButton(
            (_favorite ?? widget.item.isFavorite)
                ? Icons.favorite
                : Icons.favorite_outline,
            '收藏',
            _toggleFavorite,
          ),
          CinemaButton(
            Icons.info_outline,
            '详情',
            widget.onTap,
            key: const ValueKey('windows-spotlight-detail'),
          ),
        ],
      ),
    ),
  );
  var _logoFailed = false;

  static const _fallbackDecoration = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF141B26), Color(0xFF1E293B), Color(0xFF0E131B)],
    ),
  );

  @override
  void didUpdateWidget(covariant _WindowsSpotlightSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.logoImageTag != widget.item.logoImageTag) {
      _logoFailed = false;
      _favorite = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = widget.item.overview?.trim();
    final image = widget.item.backdropImageTag == null
        ? MediaImageRequest.primary(
            widget.server,
            widget.item,
            role: MediaImageRole.featuredHero,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : MediaImageRequest.backdrop(
            widget.server,
            widget.item,
            role: MediaImageRole.featuredHero,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    final hasLogo =
        !_logoFailed && widget.item.logoImageTag?.trim().isNotEmpty == true;
    final logoRequest = hasLogo
        ? MediaImageRequest.logo(
            widget.server,
            widget.item,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CovePosterImage(
              imageUrl: image.uri.toString(),
              httpHeaders: image.headers,
              cacheKey: image.cacheKey,
              cacheManager: CoveImageCacheManager.instance,
              fit: BoxFit.cover,
              imageBuilder: (_, provider) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  widget.onArtworkLoaded();
                  widget.onArtworkProvider(provider);
                });
                return Image(
                  image: provider,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                );
              },
              placeholder: (_, _) =>
                  const DecoratedBox(decoration: _fallbackDecoration),
              errorWidget: (_, _, _) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  widget.onArtworkLoaded();
                });
                return const DecoratedBox(
                  decoration: _fallbackDecoration,
                  child: Center(
                    child: Icon(
                      Icons.movie_outlined,
                      size: 56,
                      color: Colors.white24,
                    ),
                  ),
                );
              },
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0.0, 0.48, 0.78, 1.0],
                  colors: [
                    Color(0xD80A1018),
                    Color(0x8A0A1018),
                    Color(0x220A1018),
                    Color(0x00000000),
                  ],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.12, 1.0],
                  colors: [Color(0x00000000), Color(0xED000000)],
                ),
              ),
            ),
            if (widget.item.rating != null)
              PositionedDirectional(
                top: 78,
                end: 18,
                child: _SpotlightMetaBadge(
                  key: ValueKey('windows-spotlight-rating-${widget.item.id}'),
                  icon: Icons.star_rounded,
                  iconColor: const Color(0xFFFFC145),
                  label: widget.item.rating!.toStringAsFixed(1),
                  strong: true,
                ),
              ),
            PositionedDirectional(
              start: 92,
              end: 290,
              bottom: 46,
              child: Align(
                alignment: AlignmentDirectional.bottomStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.item.year != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            '${widget.item.year}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (logoRequest != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: 68,
                            maxWidth: 300,
                          ),
                          child: CovePosterImage(
                            imageUrl: logoRequest.uri.toString(),
                            httpHeaders: logoRequest.headers,
                            cacheKey: logoRequest.cacheKey,
                            cacheManager: CoveImageCacheManager.instance,
                            fit: BoxFit.contain,
                            alignment: Alignment.centerLeft,
                            errorWidget: (_, _, _) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && !_logoFailed) {
                                  setState(() => _logoFailed = true);
                                }
                              });
                              return Text(
                                widget.item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black45,
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        )
                      else
                        Text(
                          widget.item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            shadows: [
                              Shadow(color: Colors.black45, blurRadius: 10),
                            ],
                          ),
                        ),
                      if (overview != null && overview.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.86),
                            fontSize: 13,
                            height: 1.5,
                            shadows: const [
                              Shadow(color: Colors.black, blurRadius: 6),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            _actions(),
          ],
        ),
      ),
    );
  }
}

class _SpotlightMetaBadge extends StatelessWidget {
  const _SpotlightMetaBadge({
    super.key,
    required this.label,
    this.icon,
    this.iconColor,
    this.strong = false,
  });

  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.44),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: iconColor ?? Colors.white),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.92),
            fontSize: 11.5,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

@visibleForTesting
class WindowsFeaturedCarouselPreview extends StatelessWidget {
  const WindowsFeaturedCarouselPreview({
    super.key,
    required this.server,
    required this.items,
    required this.onTap,
    this.onArtworkColorChanged,
  });

  final Server server;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onTap;
  final ValueChanged<Color?>? onArtworkColorChanged;

  @override
  Widget build(BuildContext context) => _FeaturedCarousel(
    server: server,
    items: items,
    onTap: onTap,
    onArtworkColorChanged: onArtworkColorChanged ?? (_) {},
    fluentWindows: true,
  );
}
