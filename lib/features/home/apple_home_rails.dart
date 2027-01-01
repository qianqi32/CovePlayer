part of 'apple_home_scene.dart';

class _HomeRail extends StatelessWidget {
  const _HomeRail({
    required this.onChanged,
    this.onResume,
    required this.items,
    required this.server,
    required this.landscape,
    required this.onOpen,
    required this.emptyOrLoading,
  });

  final List<MediaItem> items;
  final Server server;
  final bool landscape;
  final void Function(MediaItem, {Rect? origin}) onOpen;
  final Widget emptyOrLoading;
  final VoidCallback onChanged;
  final ValueChanged<MediaItem>? onResume;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return emptyOrLoading;
    final imageHeight =
        AppleHomeCanvas.railWidth(context, landscape: landscape) *
        (landscape ? 9 / 16 : 1.5);
    final height =
        imageHeight + 8 + AppleHomeTypography.cardLabelHeight(context) + 12;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollCacheExtent: CovePosterImage.railCacheExtent,
        padding: EdgeInsets.symmetric(
          horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
        ),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => CupertinoMediaMenu(
          server: server,
          item: items[index],
          resume: onResume != null,
          onChanged: onChanged,
          onOpen: () => onOpen(items[index]),
          onPlay: onResume == null ? null : () => onResume!(items[index]),
          child: Builder(
            builder: (cardContext) => _MediaCard(
              server: server,
              item: items[index],
              landscape: landscape,
              onResume: onResume == null ? null : () => onResume!(items[index]),
              onTap: () {
                final render = cardContext.findRenderObject();
                final origin = render is RenderBox && render.hasSize
                    ? render.localToGlobal(Offset.zero) & render.size
                    : null;
                onOpen(items[index], origin: origin);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.server,
    required this.item,
    required this.landscape,
    this.onResume,
    required this.onTap,
  });

  final Server server;
  final MediaItem item;
  final bool landscape;
  final VoidCallback onTap;
  final VoidCallback? onResume;

  bool get _isEpisode => item.type == 'Episode';
  bool get _hasSeries => item.seriesName?.trim().isNotEmpty == true;
  String get _mainTitle =>
      _isEpisode && _hasSeries ? item.seriesName!.trim() : item.name;
  String? get _auxiliaryTitle {
    if (_isEpisode) {
      final number = [
        if (item.parentIndexNumber != null) 'S${item.parentIndexNumber}',
        if (item.indexNumber != null) 'E${item.indexNumber}',
      ].join(':');
      final parts = [if (number.isNotEmpty) number, if (_hasSeries) item.name];
      if (parts.isNotEmpty) return parts.join(' · ');
    }
    return item.year == null ? null : '${item.year}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final request =
        landscape &&
            _isEpisode &&
            item.primaryImageTag?.trim().isNotEmpty == true
        ? MediaImageRequest.primary(
            server,
            item,
            role: MediaImageRole.episode,
            quality: quality,
          )
        : MediaImageRequest.bestAvailable(
            server,
            item,
            landscape: landscape,
            role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
            quality: quality,
          );
    final duration = item.runtimeTicks ?? 0;
    final position = item.resumeTicks ?? 0;
    final progress = landscape && duration > 0 && position > 0
        ? (position / duration).clamp(0.0, 1.0)
        : null;
    final width = AppleHomeCanvas.railWidth(context, landscape: landscape);
    final imageAspect = landscape ? 16 / 9 : 2 / 3;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: '打开 ${item.title}',
        child: AppleScopedCardButton(
          onPressed: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: imageAspect,
                child: ClipRSuperellipse(
                  borderRadius: landscape
                      ? BorderRadius.circular(14)
                      : CoveRadius.md,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: scheme.surfaceContainerHigh,
                        child: CovePosterImage(
                          imageUrl: request.uri.toString(),
                          httpHeaders: request.headers,
                          cacheKey: request.cacheKey,
                          cacheManager: CoveImageCacheManager.instance,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              ColoredBox(color: scheme.surfaceContainerHigh),
                          errorWidget: (_, _, _) => Center(
                            child: Icon(
                              CupertinoIcons.film,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      if (onResume != null)
                        CoveResumeTime(
                          server: server,
                          item: item,
                          onResume: onResume,
                        )
                      else if (progress != null)
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 7,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 3,
                              color: Colors.white,
                              backgroundColor: const Color(0x66000000),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _mainTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(
                      color: item.isPlayed
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                    ),
              ),
              if (_auxiliaryTitle != null)
                Text(
                  _auxiliaryTitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.server,
    required this.library,
    required this.total,
    required this.onTap,
  });

  final Server server;
  final MediaItem library;
  final int? total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final request = MediaImageRequest.bestAvailable(
      server,
      library,
      landscape: true,
      role: MediaImageRole.episode,
      quality: quality,
    );
    final width = AppleHomeCanvas.railWidth(
      context,
      landscape: true,
      library: true,
    );
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: '打开媒体库 ${library.name}',
        child: AppleScopedCardButton(
          onPressed: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: CoveCupertinoLayout.isAndroidPad(context)
                    ? width * 9 / 16
                    : 108,
                width: width,
                child: ClipRSuperellipse(
                  borderRadius: CoveRadius.lg,
                  child: CovePosterImage(
                    imageUrl: request.uri.toString(),
                    httpHeaders: request.headers,
                    cacheKey: request.cacheKey,
                    cacheManager: CoveImageCacheManager.instance,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        ColoredBox(color: scheme.surfaceContainerHigh),
                    errorWidget: (_, _, _) =>
                        ColoredBox(color: scheme.surfaceContainerHigh),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                library.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: scheme.onSurface),
              ),
              Text(
                total == null ? context.l10n.text('浏览媒体') : '$total 个项目',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceMenu extends StatelessWidget {
  const _SourceMenu({
    required this.activeServer,
    required this.sources,
    required this.onSelect,
    required this.onManageHome,
  });

  final Server activeServer;
  final List<Server> sources;
  final ValueChanged<Server> onSelect;
  final VoidCallback onManageHome;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 8),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: CoveRadius.xl),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
      menuChildren: [
        for (final source in sources)
          MenuItemButton(
            leadingIcon: CupertinoServerPageIcon(server: source, size: 24),
            trailingIcon: source.id == activeServer.id
                ? const Icon(CupertinoIcons.check_mark, size: 18)
                : null,
            onPressed: () => onSelect(source),
            child: Text(source.displayName),
          ),
        const Divider(height: 8),
        MenuItemButton(
          leadingIcon: const Icon(CupertinoIcons.slider_horizontal_3, size: 20),
          onPressed: onManageHome,
          child: Text(context.l10n.text('管理首页')),
        ),
      ],
      builder: (context, controller, child) => AppleHomeSourceControl(
        label: activeServer.displayName,
        leading: CupertinoServerPageIcon(server: activeServer, size: 28),
        onPressed: controller.isOpen ? controller.close : controller.open,
      ),
    );
  }
}
