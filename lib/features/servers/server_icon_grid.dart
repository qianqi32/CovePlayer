part of 'server_icon_page.dart';

class _IconGrid extends StatelessWidget {
  const _IconGrid({
    required this.icons,
    required this.selectedIcon,
    required this.query,
    this.onSelected,
  });

  final List<ServerIconEntry> icons;
  final String? selectedIcon;
  final String query;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final visible = normalizedQuery.isEmpty
        ? icons
        : icons
              .where(
                (icon) => icon.name.toLowerCase().contains(normalizedQuery),
              )
              .toList(growable: false);
    if (visible.isEmpty) {
      return Center(child: Text(context.l10n.text('没有匹配的图标')));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = isWindowsDesktop
            ? (constraints.maxWidth / 116).floor().clamp(4, 6)
            : 3;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
            isWindowsDesktop ? 0 : 20,
            8,
            isWindowsDesktop ? 0 : 20,
            20,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: isWindowsDesktop ? .9 : .82,
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final icon = visible[index];
            return _IconGridTile(
              icon: icon,
              selected: icon.url == selectedIcon,
              onPressed: () => onSelected == null
                  ? Navigator.pop(context, icon.url)
                  : onSelected!(icon.url),
            );
          },
        );
      },
    );
  }
}

class _IconGridTile extends StatelessWidget {
  const _IconGridTile({
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final ServerIconEntry icon;
  final bool selected;
  final VoidCallback onPressed;

  Widget _content() => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(child: _IconImage(url: icon.url)),
            const SizedBox(height: 8),
            Text(icon.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
      if (selected)
        const Positioned(
          top: 6,
          right: 6,
          child: Icon(Icons.check_circle_rounded),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.fluent) {
      return CoveWindowsFluentTheme(
        child: selected
            ? CoveDesktopPill(
                selected: true,
                onPressed: onPressed,
                child: _content(),
              )
            : CoveDesktopPill(onPressed: onPressed, child: _content()),
      );
    }
    if (style == CoveInterfaceStyle.cupertino) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        color: selected
            ? CoveCupertinoColors.selectionAccent(context)
            : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
                context,
              ),
        onPressed: onPressed,
        child: _content(),
      );
    }
    return CoveInteractiveSurface(
      semanticLabel: icon.name,
      borderRadius: BorderRadius.circular(8),
      onTap: onPressed,
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.secondaryContainer
            : Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        child: _content(),
      ),
    );
  }
}

class _IconImage extends StatelessWidget {
  const _IconImage({required this.url, this.fit = BoxFit.contain});
  final BoxFit fit;
  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('asset:')) {
      return Image.asset(url.substring('asset:'.length), fit: fit);
    }
    return CovePosterImage(
      imageUrl: url,
      cacheKey: ServerIconCache.keyFor(url),
      cacheManager: CoveImageCacheManager.instance,
      fit: fit,
      errorWidget: (_, _, _) => const Icon(Icons.broken_image_outlined),
    );
  }
}
