part of 'media_detail_page.dart';

class _DetailHeroSource extends StatefulWidget {
  const _DetailHeroSource({
    super.key,
    required this.item,
    required this.tmdb,
    required this.preferences,
    required this.requests,
    required this.onImageReady,
    required this.onImagesUnavailable,
  });
  final MediaItem item;
  final TmdbClient tmdb;
  final AppPreferences preferences;
  final List<MediaImageRequest> requests;
  final ValueChanged<ImageProvider> onImageReady;
  final VoidCallback onImagesUnavailable;
  @override
  State<_DetailHeroSource> createState() => _DetailHeroSourceState();
}

class _DetailHeroSourceState extends State<_DetailHeroSource> {
  late final Future<TmdbMediaDetail?> lookup = _lookup();
  Future<TmdbMediaDetail?> _lookup() async {
    final item = widget.item;
    if (!widget.tmdb.isConfigured) return null;
    try {
      if (item.type == 'Episode' || item.isSeason) {
        final id = int.tryParse(
          item.seriesProviderIds.entries
                  .where((e) => e.key.toLowerCase() == 'tmdb')
                  .firstOrNull
                  ?.value ??
              '',
        );
        if (id == null) return null;
        return await widget.tmdb.discoveryDetail(
          TmdbDiscoveryItem(
            id: id,
            title: item.seriesName ?? item.name,
            overview: '',
            isMovie: false,
          ),
        );
      }
      return await widget.tmdb.media(item);
    } on Exception {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.preferences.playerUiPreferences;
    final poster = prefs.detailHeroImageStyle == DetailHeroImageStyle.poster;
    final item = widget.item;
    final missing = poster
        ? (item.primaryImageTag ?? '').isEmpty &&
              (item.seriesPrimaryImageTag ?? '').isEmpty
        : (item.backdropImageTag ?? '').isEmpty &&
              (item.parentBackdropImageTag ?? '').isEmpty;
    Widget artwork(TmdbMediaDetail? detail) {
      final path = poster ? detail?.posterPath : detail?.backdropPath;
      final url = tmdbImageUrl(
        path,
        size: poster ? 'w780' : 'w1280',
        preferences: widget.preferences,
      );
      final requests = <MediaImageRequest>[
        if (url != null)
          MediaImageRequest(
            uri: Uri.parse(url),
            headers: const {},
            cacheKey: 'tmdb-hero:$url',
          ),
        ...widget.requests,
      ];
      final image = _CupertinoDetailHero(
        key: ValueKey(requests.map((e) => e.cacheKey).join('|')),
        requests: requests,
        onImageReady: widget.onImageReady,
        onImagesUnavailable: widget.onImagesUnavailable,
      );
      if (!poster) return image;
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
    }

    if (!prefs.detailHeroPreferTmdb && !missing) return artwork(null);
    return FutureBuilder<TmdbMediaDetail?>(
      future: lookup,
      builder: (context, snapshot) => artwork(snapshot.data),
    );
  }
}
