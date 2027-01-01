part of 'apple_home_scene.dart';

({MediaImageRequest backdrop, MediaImageRequest? poster}) appleServerHeroImages(
  BuildContext context,
  Server server,
  MediaItem item,
) {
  final quality = AppDisplayLayoutScope.imageQualityOf(context);
  final hasPoster =
      item.primaryImageTag?.trim().isNotEmpty == true ||
      (item.seriesId?.trim().isNotEmpty == true &&
          item.seriesPrimaryImageTag?.trim().isNotEmpty == true);
  final hasBackdrop =
      item.backdropImageTag?.trim().isNotEmpty == true ||
      (item.parentBackdropItemId?.trim().isNotEmpty == true &&
          item.parentBackdropImageTag?.trim().isNotEmpty == true);
  return (
    backdrop: MediaImageRequest.bestAvailable(
      server,
      item,
      landscape: true,
      role: MediaImageRole.featuredHero,
      quality: quality,
    ),
    poster:
        AppleHomeCanvas.usesPhoneLayout(context) &&
            (!AppleHomeCanvas.usesPortraitPhoneLayout(context) ||
                hasPoster ||
                !hasBackdrop)
        ? MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: false,
            role: MediaImageRole.featuredHero,
            quality: quality,
          )
        : null,
  );
}

Widget _homeTextTitle(String title, TextStyle style) => Text(
  title,
  maxLines: 2,
  textAlign: TextAlign.center,
  overflow: TextOverflow.ellipsis,
  style: style,
);

/// 低对比度片名图使用局部渐变衬底。
class AppleHomeTitleArtwork extends StatefulWidget {
  const AppleHomeTitleArtwork({
    super.key,
    required this.title,
    required this.style,
    required this.request,
    required this.backgroundColor,
    this.minimumHeight = 62,
  });

  final String title;
  final TextStyle style;
  final MediaImageRequest request;
  final Color backgroundColor;
  final double minimumHeight;

  @override
  State<AppleHomeTitleArtwork> createState() => AppleHomeTitleArtworkState();
}

class AppleHomeTitleArtworkState extends State<AppleHomeTitleArtwork> {
  String? _checkedKey;
  String? _pendingKey;
  bool? _logoReadable;

  String get _identity =>
      '${widget.request.cacheKey}|${widget.backgroundColor.toARGB32()}';

  @override
  void didUpdateWidget(AppleHomeTitleArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIdentity =
        '${oldWidget.request.cacheKey}|${oldWidget.backgroundColor.toARGB32()}';
    if (oldIdentity != _identity) {
      _checkedKey = null;
      _pendingKey = null;
      _logoReadable = null;
    }
  }

  void _checkContrast(String key, ImageProvider provider) {
    if (_checkedKey == key || _pendingKey == key) return;
    _pendingKey = key;
    unawaited(() async {
      var readable = false;
      try {
        final logoColor = await artworkAverageColor(provider);
        readable = _contrastRatio(logoColor, widget.backgroundColor) >= 3;
      } on Object {
        // 取色失败时也为片名图提供衬底。
      }
      if (!mounted || key != _identity) return;
      setState(() {
        _checkedKey = key;
        _pendingKey = null;
        _logoReadable = readable;
      });
    }());
  }

  void _recordLogoPhase(HomeArtworkPhase phase) =>
      AppleHomeArtworkDiagnostics.record(
        phase: phase,
        role: 'logo',
        requestIdentity: _identity,
        requestUri: widget.request.uri,
        hasBackdropTag: false,
        hasPrimaryTag: false,
        hasLogoTag: true,
      );

  double _titleSlotHeight(BuildContext context) => math.max(
    widget.minimumHeight,
    MediaQuery.textScalerOf(context).scale(22) * (28 / 22) * 2,
  );

  Widget _textFallback(double height) => SizedBox(
    height: height,
    child: Align(
      alignment: Alignment.center,
      child: _homeTextTitle(widget.title, widget.style),
    ),
  );

  Widget _titleImage(double height) {
    final provider = CachedNetworkImageProvider(
      widget.request.uri.toString(),
      headers: widget.request.headers,
      cacheKey: widget.request.cacheKey,
      cacheManager: CoveImageCacheManager.instance,
    );
    return Image(
      key: ValueKey(widget.request.cacheKey),
      image: ResizeImage.resizeIfNeeded(
        null,
        (height * MediaQuery.devicePixelRatioOf(context)).ceil(),
        provider,
      ),
      height: height,
      fit: BoxFit.contain,
      // 透明片名图不能和占位文字交叉淡入淡出。
      frameBuilder: (context, child, frame, _) {
        if (frame == null) {
          _recordLogoPhase(HomeArtworkPhase.waiting);
          return _textFallback(height);
        }
        _recordLogoPhase(HomeArtworkPhase.rendered);
        _checkContrast(_identity, provider);
        final lowContrast = _checkedKey == _identity && _logoReadable == false;
        return SizedBox(
          height: height,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: lowContrast
                  ? RadialGradient(
                      radius: .85,
                      colors: [
                        widget.backgroundColor.computeLuminance() > .4
                            ? Colors.black54
                            : Colors.white54,
                        Colors.transparent,
                      ],
                    )
                  : null,
            ),
            child: child,
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        _recordLogoPhase(HomeArtworkPhase.imageError);
        return _textFallback(height);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final minHeight = _titleSlotHeight(context);
    if (!AppleHomeCanvas.usesPhoneLayout(context)) {
      return _titleImage(minHeight);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final defaultStyle = DefaultTextStyle.of(context);
        final painter = TextPainter(
          text: TextSpan(
            text: widget.title,
            style: defaultStyle.style.merge(widget.style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          textHeightBehavior: defaultStyle.textHeightBehavior,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: constraints.maxWidth);
        final height = math.max(minHeight, painter.height.ceilToDouble());
        painter.dispose();
        return _titleImage(height);
      },
    );
  }
}

double _contrastRatio(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  final brighter = math.max(firstLuminance, secondLuminance);
  final darker = math.min(firstLuminance, secondLuminance);
  return (brighter + .05) / (darker + .05);
}

extension _ServerHeroArtwork on AppleHomeScene {
  Widget _titleArtwork(
    BuildContext context,
    MediaItem item,
    ImageQuality quality,
    Color background,
  ) {
    final style = AppleHomeTypography.title(context, background);
    if (item.logoImageTag?.trim().isNotEmpty != true) {
      AppleHomeArtworkDiagnostics.logoTagAbsent();
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: _homeTextTitle(item.name, style),
      );
    }
    final request = MediaImageRequest.logo(server, item, quality: quality);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: AppleHomeTitleArtwork(
        title: item.name,
        style: style,
        request: request,
        backgroundColor: background,
      ),
    );
  }

  Widget _metadata(BuildContext context, MediaItem item, Color background) {
    final genre =
        item.genres.firstOrNull ??
        switch (item.type) {
          'Movie' => context.l10n.text('电影'),
          'Series' => context.l10n.text('剧集'),
          _ => null,
        };
    return AppleHeroMetadata(
      background: background,
      year: item.year == null ? null : '${item.year}',
      category: genre,
      classification: item.officialRating,
    );
  }
}
