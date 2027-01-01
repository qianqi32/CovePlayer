part of 'cupertino_custom_home_page.dart';

extension _CustomHomeHeroArtwork on _CupertinoCustomHomePageState {
  String _paletteKey(BuildContext context, String imageIdentity) =>
      homeArtworkPaletteKey(
        requestCacheKey: imageIdentity,
        brightness: material.Theme.of(context).brightness,
        backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
      );

  String? _tmdbArtworkUrl(TmdbDiscoveryItem item, {bool landscape = true}) {
    final backdrop = landscape ? item.backdropPath : null;
    return tmdbImageUrl(
      backdrop ?? item.posterPath,
      size: backdrop != null ? 'w1280' : 'w780',
      preferences: widget.preferences,
    );
  }

  String? _currentHeroKey(BuildContext context) {
    final snapshot =
        _content.snapshots[CupertinoHomeContentController.carouselKey];
    if (snapshot == null || snapshot.error != null) return null;
    final media = _orderedHeroMedia(snapshot.mediaItems);
    if (media.isNotEmpty && snapshot.server != null) {
      final item = media[_heroIndex.clamp(0, media.length - 1)];
      final (:backdrop, :poster) = appleServerHeroImages(
        context,
        snapshot.server!,
        item,
      );
      final primary = AppleHomeCanvas.usesPortraitPhoneLayout(context)
          ? poster ?? backdrop
          : backdrop;
      return _paletteKey(context, primary.cacheKey);
    }
    final tmdb = snapshot.tmdbItems.take(6).toList(growable: false);
    if (tmdb.isEmpty) return null;
    final item = tmdb[_heroIndex.clamp(0, tmdb.length - 1)];
    final url = _tmdbHeroPoster(context, item) ?? _tmdbArtworkUrl(item);
    return url == null ? null : _paletteKey(context, url);
  }

  String? _tmdbHeroPoster(BuildContext context, TmdbDiscoveryItem item) =>
      AppleHomeCanvas.usesPortraitPhoneLayout(context) &&
          item.posterPath != null
      ? _tmdbArtworkUrl(item, landscape: false)
      : null;

  void _recordArtworkPhase(
    BuildContext context,
    HomeArtworkPhase phase,
    String imageIdentity,
    Uri uri, {
    MediaItem? item,
    required String featuredIdentity,
  }) {
    if (_currentHeroKey(context) != _paletteKey(context, featuredIdentity)) {
      return;
    }
    AppleHomeArtworkDiagnostics.record(
      phase: phase,
      role: 'featuredHero',
      requestIdentity: _paletteKey(context, imageIdentity),
      requestUri: uri,
      hasBackdropTag: item?.backdropImageTag?.trim().isNotEmpty == true,
      hasPrimaryTag: item?.primaryImageTag?.trim().isNotEmpty == true,
      hasLogoTag: item?.logoImageTag?.trim().isNotEmpty == true,
    );
  }

  Widget _mediaHero(
    BuildContext context,
    Server server,
    MediaItem item,
    Color background, {
    required bool immersivePhone,
  }) {
    final (:backdrop, :poster) = appleServerHeroImages(context, server, item);
    final primary = immersivePhone ? poster ?? backdrop : backdrop;
    return GestureDetector(
      onTap: () => widget.onOpen(server, item),
      child: appleHeroNetworkArtwork(
        url: backdrop.uri.toString(),
        headers: backdrop.headers,
        cacheKey: backdrop.cacheKey,
        posterUrl: poster?.uri.toString(),
        posterCacheKey: poster?.cacheKey,
        background: background,
        immersivePhone: immersivePhone,
        placeholder: _artworkFallback(
          context,
          background,
          immersivePhone: immersivePhone,
        ),
        onImage: (_, provider) => unawaited(
          _extractHeroSurfaceColor(
            context,
            _paletteKey(context, primary.cacheKey),
            provider,
          ),
        ),
        onPhase: (phase, identity, url) => _recordArtworkPhase(
          context,
          phase,
          identity,
          Uri.parse(url),
          item: item,
          featuredIdentity: primary.cacheKey,
        ),
      ),
    );
  }

  Widget _mediaTitle(
    BuildContext context,
    Server server,
    MediaItem item,
    Color background,
  ) {
    final style = AppleHomeTypography.title(context, background);
    if (item.logoImageTag?.trim().isNotEmpty != true) {
      AppleHomeArtworkDiagnostics.logoTagAbsent();
      return Text(
        item.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: style,
      );
    }
    return AppleHomeTitleArtwork(
      title: item.name,
      style: style,
      request: MediaImageRequest.logo(
        server,
        item,
        quality: AppDisplayLayoutScope.imageQualityOf(context),
      ),
      backgroundColor: background,
    );
  }

  Widget _mediaMetadata(MediaItem item, Color background) => AppleHeroMetadata(
    background: background,
    year: item.year == null ? null : '${item.year}',
    category: item.genres.firstOrNull,
    classification: item.officialRating,
  );

  Widget _artworkFallback(
    BuildContext context,
    Color background, {
    required bool immersivePhone,
  }) => ColoredBox(
    color: immersivePhone
        ? material.Colors.transparent
        : appleHeroPlaceholderColor(context, background),
    child: Center(
      child: Icon(
        material.Icons.movie_creation_outlined,
        size: 48,
        color: AppleHomeTypography.ink(
          appleHomeHeroForegroundBackground(
            context,
            appleHeroPlaceholderColor(context, background),
          ),
        ).withValues(alpha: .35),
      ),
    ),
  );

  Widget _tmdbHero(
    BuildContext context,
    TmdbDiscoveryItem item,
    Color background, {
    required bool immersivePhone,
  }) => Builder(
    builder: (cardContext) {
      final url = _tmdbArtworkUrl(item);
      if (url == null) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openTmdb(item),
          child: _artworkFallback(
            context,
            background,
            immersivePhone: immersivePhone,
          ),
        );
      }
      final poster = _tmdbHeroPoster(context, item);
      final featuredIdentity = poster ?? url;
      return GestureDetector(
        onTap: () {
          final box = cardContext.findRenderObject();
          final origin = box is RenderBox && box.hasSize
              ? box.localToGlobal(Offset.zero) & box.size
              : null;
          _openTmdb(item, origin);
        },
        child: appleHeroNetworkArtwork(
          url: url,
          posterUrl: poster,
          background: background,
          immersivePhone: immersivePhone,
          placeholder: _artworkFallback(
            context,
            background,
            immersivePhone: immersivePhone,
          ),
          onImage: (_, provider) => unawaited(
            _extractHeroSurfaceColor(
              context,
              _paletteKey(context, featuredIdentity),
              provider,
            ),
          ),
          onPhase: (phase, identity, imageUrl) => _recordArtworkPhase(
            context,
            phase,
            identity,
            Uri.parse(imageUrl),
            featuredIdentity: featuredIdentity,
          ),
        ),
      );
    },
  );

  Widget _tmdbHeroMetadata(TmdbDiscoveryItem item, Color background) =>
      AppleHeroMetadata(
        background: background,
        year: item.date?.isNotEmpty == true
            ? item.date!.split('-').first
            : null,
        category: item.isMovie ? '电影' : '剧集',
      );

  Widget _heroPlaceholder(BuildContext context, Widget child) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      AppleHomeCanvas.sourceClearance(context) + 2,
      20,
      8,
    ),
    child: child,
  );
}
