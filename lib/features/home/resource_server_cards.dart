part of 'cupertino_resources_page.dart';

class _ResourceServerSummary extends ChangeNotifier {
  _ResourceServerSummary(this.server) {
    _repository = MediaServerRepository();
    controller = ServerLibrarySummaryController(
      server,
      () => _fetch(),
      abortableFetch: (abortTrigger) => _fetch(abortTrigger: abortTrigger),
    );
    controller.addListener(notifyListeners);
    unawaited(controller.load());
  }

  final Server server;
  late final MediaServerRepository _repository;
  late final ServerLibrarySummaryController controller;
  Duration? duration;
  var _disposed = false;

  bool matches(Server other) =>
      server.kind == other.kind &&
      server.url == other.url &&
      server.token == other.token &&
      server.userId == other.userId &&
      server.deviceId == other.deviceId;

  Future<ServerLibrarySummary> _fetch({Future<void>? abortTrigger}) async {
    final stopwatch = Stopwatch()..start();
    var succeeded = false;
    try {
      final summary = await _repository.librarySummary(
        server,
        abortTrigger: abortTrigger,
      );
      succeeded = summary.isReachable;
      return summary;
    } finally {
      stopwatch.stop();
      if (!_disposed) {
        duration = succeeded ? stopwatch.elapsed : null;
        notifyListeners();
      }
    }
  }

  void refresh() {
    duration = null;
    unawaited(controller.refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    controller.removeListener(notifyListeners);
    controller.dispose();
    _repository.dispose();
    super.dispose();
  }
}

class _CupertinoResourceCard extends StatefulWidget {
  const _CupertinoResourceCard({
    required this.maskedLabel,
    required this.server,
    required this.selected,
    required this.grid,
    required this.summary,
    required this.reachability,
    required this.loginExpired,
    required this.refreshing,
    required this.showStatistics,
    required this.showLastOpened,
    required this.showUserName,
    required this.onOpen,
    required this.onMore,
  });

  final String? maskedLabel;
  final Server server;
  final bool selected;
  final bool grid;
  final _ResourceServerSummary summary;
  final bool? reachability;
  final bool loginExpired;
  final bool refreshing;
  final bool showStatistics;
  final bool showLastOpened;
  final bool showUserName;
  final VoidCallback onOpen;
  final Future<void> Function(Rect anchor) onMore;

  @override
  State<_CupertinoResourceCard> createState() => _CupertinoResourceCardState();
}

class _CupertinoResourceCardState extends State<_CupertinoResourceCard> {
  static final Map<String, Color> _iconColorCache = {};

  late Color _iconColor = _initialIconColor(widget.server);

  @override
  void initState() {
    super.initState();
    unawaited(_loadIconColor());
  }

  @override
  void didUpdateWidget(covariant _CupertinoResourceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.icon != widget.server.icon ||
        oldWidget.server.kind != widget.server.kind) {
      _iconColor = _initialIconColor(widget.server);
      unawaited(_loadIconColor());
    }
    if (widget.reachability == false && oldWidget.reachability != false) {
      widget.summary.duration = null;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.summary,
    builder: (context, _) {
      final accent = _cardAccent(CupertinoTheme.brightnessOf(context));
      final cardRadius = BorderRadius.circular(widget.grid ? 16 : 20);
      return AnimatedContainer(
        duration: CoveMotion.duration(
          context,
          standard: CoveCupertinoTokens.stateDuration,
          reduced: const Duration(milliseconds: 80),
        ),
        height: widget.grid
            ? null
            : _resourceServerListHeight(context, widget.server),
        decoration: ShapeDecoration(
          gradient: _resourceCardGradient(
            context,
            accent: accent,
            grid: widget.grid,
          ),
          shape: CoveShape.of(cardRadius),
        ),
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.maskedLabel ?? _cardSemanticLabel(context),
          hint: '打开媒体库',
          onTap: widget.onOpen,
          child: ClipRSuperellipse(
            borderRadius: cardRadius,
            child: material.Material(
              color: const Color(0x00000000),
              child: material.InkWell(
                onTap: widget.onOpen,
                child: widget.maskedLabel != null
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Expanded(child: Text(widget.maskedLabel!)),
                            _moreButton(context),
                          ],
                        ),
                      )
                    : widget.grid
                    ? _gridContent(context)
                    : _listContent(context),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _moreButton(BuildContext context) => Builder(
    builder: (anchorContext) => CupertinoButton(
      minimumSize: Size.square(
        CoveCupertinoLayout.usesAndroidStyle(context) ? 36 : 28,
      ),
      padding: EdgeInsets.zero,
      onPressed: () {
        final box = anchorContext.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          unawaited(widget.onMore(box.localToGlobal(Offset.zero) & box.size));
        }
      },
      child: Icon(
        CupertinoIcons.ellipsis,
        size: 16,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _gridContent(BuildContext context) {
    final hasNote = widget.server.note.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _serverName(context, 14),
                    if (hasNote) ...[
                      const SizedBox(height: 3),
                      _note(context, 11.5),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Builder(
                builder: (anchor) => CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size.square(36),
                  onPressed: () {
                    final box = anchor.findRenderObject();
                    if (box is! RenderBox || !box.hasSize) return;
                    unawaited(
                      widget.onMore(box.localToGlobal(Offset.zero) & box.size),
                    );
                  },
                  child: _serverAvatar(context, 34),
                ),
              ),
            ],
          ),
          const Spacer(),
          if (widget.showStatistics) ...[
            _statistics(context, grid: true),
            const SizedBox(height: 4),
          ],
          _metadataRow(context),
        ],
      ),
    );
  }

  Widget _listContent(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    child: Row(
      children: [
        _serverAvatar(context, 40),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _serverName(context, 16),
              const SizedBox(height: 3),
              _metadataRow(context),
              if (widget.server.note.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                _note(context, 12),
              ],
            ],
          ),
        ),
        if (widget.showStatistics) ...[
          const SizedBox(width: 8),
          SizedBox(width: 72, child: _statistics(context, grid: false)),
        ],
        const SizedBox(width: 2),
        _moreButton(context),
      ],
    ),
  );

  Widget _metadataRow(BuildContext context) {
    final latency = _latencyBadge();
    final days = widget.server.remainingDays(DateTime.now());
    final warning = days == null || days > 3
        ? null
        : days <= 0
        ? CupertinoColors.systemRed.resolveFrom(context)
        : CupertinoColors.systemOrange.resolveFrom(context);
    final opened = (widget.server.keepAliveDays ?? 0) > 0
        ? widget.server.retentionLabel
        : widget.showLastOpened
        ? _lastOpenedLabel(context, widget.server.lastOpenedAt)
        : null;
    final route = widget.server.routeName.trim();
    final customRoute = route.isNotEmpty && route != '主线路';
    if (widget.grid) {
      final style = TextStyle(
        fontSize: 11.5,
        height: 1.2,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      );
      final showRoute =
          customRoute &&
          widget.reachability != false &&
          !widget.loginExpired &&
          !widget.refreshing;
      return Row(
        children: [
          Expanded(
            child: Text(
              showRoute ? route : latency?.$1 ?? route,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: showRoute ? style : style.copyWith(color: latency?.$2),
            ),
          ),
          if (opened != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                opened,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(color: warning),
              ),
            ),
          ],
        ],
      );
    }
    final parts = <String>[if (customRoute) route, ?opened];
    if (latency == null && parts.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(
        children: [
          if (latency != null)
            TextSpan(
              text: latency.$1,
              style: TextStyle(color: latency.$2),
            ),
          if (latency != null && parts.isNotEmpty) const TextSpan(text: ' · '),
          TextSpan(
            text: parts.join(' · '),
            style: TextStyle(color: warning),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        height: 1.2,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    );
  }

  (String, Color)? _latencyBadge() {
    if (widget.refreshing) {
      return ('刷新中', CupertinoColors.secondaryLabel.resolveFrom(context));
    }
    final summary = widget.summary.controller;
    if (widget.loginExpired) {
      return ('需重新登录', CupertinoColors.systemRed.resolveFrom(context));
    }
    if (widget.reachability == false) {
      return ('连接不可用', CupertinoColors.systemRed.resolveFrom(context));
    }
    if (summary.error != null || summary.refreshError != null) {
      return ('统计暂不可用', CupertinoColors.secondaryLabel.resolveFrom(context));
    }
    final duration = widget.summary.duration;
    if (duration == null) {
      return summary.isLoading
          ? ('加载中', CupertinoColors.secondaryLabel.resolveFrom(context))
          : null;
    }
    final ms = duration.inMilliseconds;
    final label = ms < 1000 ? '${ms}ms' : '${(ms / 1000).toStringAsFixed(1)}s';
    return (label, CupertinoColors.secondaryLabel.resolveFrom(context));
  }

  Widget _serverName(
    BuildContext context,
    double fontSize, {
    int maxLines = 1,
  }) => Text(
    widget.showUserName && widget.server.userName.isNotEmpty
        ? '${widget.server.displayName} · ${widget.server.userName}'
        : widget.server.displayName,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.18,
      fontWeight: FontWeight.w600,
      color: CupertinoColors.label.resolveFrom(context),
    ),
  );

  Widget _note(BuildContext context, double fontSize) => Text(
    widget.server.note.trim(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.2,
      color: CupertinoColors.secondaryLabel.resolveFrom(context),
    ),
  );

  Widget _statistics(BuildContext context, {required bool grid}) {
    final summary = widget.summary.controller.data;
    final color = CupertinoColors.secondaryLabel.resolveFrom(context);
    if (grid) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          '电影 ${summary?.movies ?? '--'}   剧集 ${summary?.series ?? '--'}',
          maxLines: 1,
          style: TextStyle(fontSize: 11.5, height: 1.2, color: color),
        ),
      );
    }
    const fontSize = 12.0;
    final movie = _count(
      CupertinoIcons.film,
      summary?.movies,
      color,
      fontSize,
      alignEnd: true,
    );
    final series = _count(
      CupertinoIcons.tv,
      summary?.series,
      color,
      fontSize,
      alignEnd: true,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [movie, const SizedBox(height: 6), series],
    );
  }

  Widget _count(
    IconData icon,
    int? value,
    Color color,
    double fontSize, {
    bool alignEnd = false,
  }) => Row(
    mainAxisAlignment: alignEnd
        ? MainAxisAlignment.end
        : MainAxisAlignment.start,
    children: [
      Icon(icon, size: fontSize + 2.5, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value == null ? '--' : '$value',
            maxLines: 1,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.2,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
              color: color,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _serverAvatar(BuildContext context, double size) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: widget.server.icon?.trim().isNotEmpty == true
              ? const Color(0x00000000)
              : serverIconBackground.resolveFrom(context),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(size * .24),
          ),
        ),
        child: _serverIcon(size),
      ),
      if (widget.selected)
        Positioned(
          right: -4,
          bottom: -2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              CupertinoIcons.check_mark_circled_solid,
              color: CoveCupertinoColors.selectionAccent(context),
              size: 18,
            ),
          ),
        ),
    ],
  );

  Widget _serverIcon(double size) {
    final icon = widget.server.icon;
    if (icon == null || icon.isEmpty) return _defaultServerIcon(size);
    if (icon.startsWith('asset:')) {
      return Image.asset(
        icon.substring('asset:'.length),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _defaultServerIcon(size),
      );
    }
    return CovePosterImage(
      imageUrl: icon,
      httpHeaders: ServerIconCache.headersFor(widget.server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) => _defaultServerIcon(size),
      errorWidget: (_, _, _) => _defaultServerIcon(size),
    );
  }

  Widget _defaultServerIcon(double size) => Padding(
    padding: EdgeInsets.all(size * .18),
    child: _resourceDefaultIcon(widget.server),
  );

  Future<void> _loadIconColor() async {
    final key = _iconColorKey();
    if (key == _defaultIconAsset() || key == 'asset:${_defaultIconAsset()}') {
      return;
    }
    final cached = _iconColorCache[key];
    if (cached != null) {
      if (mounted && _iconColor != cached) setState(() => _iconColor = cached);
      return;
    }
    final provider = _iconProvider();
    final stream = provider.resolve(
      const ImageConfiguration(size: Size.square(64)),
    );
    final completer = Completer<ui.Image?>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (completer.isCompleted) {
          info.dispose();
        } else {
          completer.complete(info.image);
        }
      },
      onError: (Object _, StackTrace? _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    final image = await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
    if (image == null) {
      if (mounted && key == _iconColorKey()) {
        setState(() => _iconColor = _fallbackIconColor(widget.server.kind));
      }
      return;
    }
    final color = await _dominantIconColor(image).whenComplete(image.dispose);
    if (color == null) return;
    _iconColorCache[key] = color;
    if (mounted && key == _iconColorKey()) setState(() => _iconColor = color);
  }

  ImageProvider _iconProvider() {
    final icon = widget.server.icon;
    if (icon == null || icon.isEmpty) {
      return ResizeImage.resizeIfNeeded(
        64,
        64,
        AssetImage(_defaultIconAsset()),
      );
    }
    if (icon.startsWith('asset:')) {
      return ResizeImage.resizeIfNeeded(
        64,
        64,
        AssetImage(icon.substring('asset:'.length)),
      );
    }
    return CachedNetworkImageProvider(
      icon,
      maxWidth: 64,
      maxHeight: 64,
      headers: ServerIconCache.headersFor(widget.server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
    );
  }

  String _iconColorKey() => widget.server.icon?.trim().isNotEmpty == true
      ? widget.server.icon!.trim()
      : _defaultIconAsset();

  String _defaultIconAsset() =>
      'assets/images/servers/${widget.server.kind.name}.png';

  Future<Color?> _dominantIconColor(ui.Image image) async {
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) return null;
    const binCount = 24;
    final weights = List<double>.filled(binCount, 0);
    final red = List<double>.filled(binCount, 0);
    final green = List<double>.filled(binCount, 0);
    final blue = List<double>.filled(binCount, 0);
    final bytes = data.buffer.asUint8List();
    final pixelStride = math
        .sqrt((image.width * image.height) / 4096)
        .floor()
        .clamp(1, 16)
        .toInt();
    for (var y = 0; y < image.height; y += pixelStride) {
      for (var x = 0; x < image.width; x += pixelStride) {
        final offset = (y * image.width + x) * 4;
        final alpha = bytes[offset + 3] / 255;
        if (alpha < .45) continue;
        final r = bytes[offset] / 255;
        final g = bytes[offset + 1] / 255;
        final b = bytes[offset + 2] / 255;
        final maximum = math.max(r, math.max(g, b));
        final minimum = math.min(r, math.min(g, b));
        final delta = maximum - minimum;
        final saturation = maximum == 0 ? 0.0 : delta / maximum;
        // 高亮的粉色、杏色常有一个通道满值，用饱和度排除白底。
        if (saturation < .10 || maximum < .18) continue;
        final pixelWeight = alpha * saturation * (.45 + maximum);
        final hue = switch (maximum) {
          _ when delta == 0 => 0.0,
          _ when maximum == r => ((g - b) / delta) % 6,
          _ when maximum == g => ((b - r) / delta) + 2,
          _ => ((r - g) / delta) + 4,
        };
        final normalizedHue = ((hue * 60) + 360) % 360;
        final bin = (normalizedHue / 360 * binCount).floor() % binCount;
        weights[bin] += pixelWeight;
        red[bin] += r * pixelWeight;
        green[bin] += g * pixelWeight;
        blue[bin] += b * pixelWeight;
      }
    }
    var strongest = 0;
    for (var index = 1; index < binCount; index++) {
      if (weights[index] > weights[strongest]) strongest = index;
    }
    if (weights[strongest] > 0) {
      return Color.fromARGB(
        255,
        (red[strongest] / weights[strongest] * 255).round(),
        (green[strongest] / weights[strongest] * 255).round(),
        (blue[strongest] / weights[strongest] * 255).round(),
      );
    }
    return null;
  }

  static Color _fallbackIconColor(ServerKind kind) => switch (kind) {
    ServerKind.emby => const Color(0xFF52B54B),
    ServerKind.jellyfin => const Color(0xFF7563C8),
    ServerKind.plex => const Color(0xFFE5A00D),
    ServerKind.fnos => const Color(0xFF32ADE6),
  };

  static Color _initialIconColor(Server server) {
    final key = server.icon?.trim();
    return _iconColorCache[key] ?? _fallbackIconColor(server.kind);
  }

  Color _cardAccent(Brightness brightness) {
    final hsl = HSLColor.fromColor(_iconColor);
    return hsl
        .withSaturation(hsl.saturation.clamp(.52, .76))
        .withLightness(brightness == Brightness.dark ? .52 : .64)
        .toColor();
  }

  String _cardSemanticLabel(BuildContext context) {
    final summary = widget.summary.controller.data;
    final opened = widget.server.lastOpenedAt == null
        ? _lastOpenedLabel(context, null)
        : '最近访问 ${_lastOpenedLabel(context, widget.server.lastOpenedAt)}';
    final counts = summary == null
        ? '电影和剧集统计暂无数据'
        : '电影 ${summary.movies}，剧集 ${summary.series}';
    final note = widget.server.note.trim();
    return '${widget.server.displayName}，${widget.server.routeName}，$opened，$counts'
        '${note.isEmpty ? '' : '，备注 $note'}';
  }
}

String _lastOpenedLabel(BuildContext context, DateTime? value) {
  if (value == null) return context.l10n.text('从未访问');
  final elapsed = DateTime.now().difference(value);
  if (elapsed.inMinutes < 1) return context.l10n.text('刚刚访问');
  if (elapsed.inHours < 1) {
    return context.l10n.format('{minutes} 分钟前', {'minutes': elapsed.inMinutes});
  }
  if (elapsed.inDays < 1) {
    return context.l10n.format('{hours} 小时前', {'hours': elapsed.inHours});
  }
  return context.l10n.format('{days} 天前', {'days': elapsed.inDays});
}
