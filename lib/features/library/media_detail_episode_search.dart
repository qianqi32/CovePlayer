part of 'media_detail_page.dart';

class _CupertinoFallbackRemoteImage extends StatefulWidget {
  const _CupertinoFallbackRemoteImage({required this.candidates});

  final List<MediaImageRequest> candidates;

  @override
  State<_CupertinoFallbackRemoteImage> createState() =>
      _CupertinoFallbackRemoteImageState();
}

class _CupertinoFallbackRemoteImageState
    extends State<_CupertinoFallbackRemoteImage> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _CupertinoFallbackRemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFirst = oldWidget.candidates.firstOrNull?.cacheKey;
    final newFirst = widget.candidates.firstOrNull?.cacheKey;
    if (oldFirst != newFirst ||
        oldWidget.candidates.length != widget.candidates.length) {
      _index = 0;
    }
  }

  void _advance(int failedIndex) {
    if (!mounted || failedIndex != _index) return;
    if (_index + 1 < widget.candidates.length) {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.candidates.isEmpty) {
      return ColoredBox(
        color: Colors.white.withValues(alpha: 0.06),
        child: Icon(
          cupertino.CupertinoIcons.film,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      );
    }
    final activeIndex = _index.clamp(0, widget.candidates.length - 1);
    final request = widget.candidates[activeIndex];
    return CovePosterImage(
      key: ValueKey(request.cacheKey),
      imageUrl: request.uri.toString(),
      httpHeaders: request.headers,
      cacheKey: request.cacheKey,
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) =>
          ColoredBox(color: Colors.white.withValues(alpha: 0.06)),
      errorWidget: (_, _, _) {
        if (activeIndex + 1 < widget.candidates.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _advance(activeIndex);
          });
          return ColoredBox(color: Colors.white.withValues(alpha: 0.06));
        }
        return ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
          child: Icon(
            cupertino.CupertinoIcons.film,
            color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
        );
      },
    );
  }
}

class _CupertinoEpisodeQuickSearchSheet extends StatefulWidget {
  const _CupertinoEpisodeQuickSearchSheet({
    required this.useSharedSheet,
    required this.title,
    required this.episodes,
    required this.selectedEpisodeId,
    this.onOpenOtherSources,
  });

  final String title;
  final List<MediaItem> episodes;
  final String? selectedEpisodeId;
  final VoidCallback? onOpenOtherSources;
  final bool useSharedSheet;

  @override
  State<_CupertinoEpisodeQuickSearchSheet> createState() =>
      _CupertinoEpisodeQuickSearchSheetState();
}

class _CupertinoEpisodeQuickSearchSheetState
    extends State<_CupertinoEpisodeQuickSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<MediaItem> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.episodes;
    final numeric = q
        .replaceFirst(RegExp(r'^[e第]\s*'), '')
        .replaceFirst('集', '');
    return widget.episodes
        .where((ep) {
          final numStr = '${ep.indexNumber ?? ''}';
          final padded = ep.indexNumber?.toString().padLeft(2, '0') ?? '';
          return numStr == numeric ||
              padded == numeric ||
              numStr.contains(q) ||
              ep.name.toLowerCase().contains(q) ||
              (ep.overview?.toLowerCase().contains(q) ?? false);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final shared = widget.useSharedSheet;
    final results = _filtered;
    final text = context.l10n;
    final foreground = shared
        ? CoveCupertinoColors.primaryText(context)
        : Colors.white;
    final secondary = shared
        ? CoveCupertinoColors.secondaryText(context)
        : Colors.white.withValues(alpha: .65);
    final selectedColor = shared ? foreground : const Color(0xFF64D2FF);
    final safeBottom = shared ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (shared)
          CoveModalHeader(title: text.text('分集快搜'), subtitle: widget.title)
        else ...[
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '分集快搜 · ${widget.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (widget.onOpenOtherSources != null)
                  cupertino.CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    onPressed: widget.onOpenOtherSources,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Text(
                          '跨服搜源',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: prism.SearchField(
                  controller: _controller,
                  autofocus: true,
                  hintText: text.text('输入集号（如 5）或集名搜索…'),
                  fill: shared ? null : Colors.white.withValues(alpha: .12),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              if (shared && widget.onOpenOtherSources != null)
                cupertino.CupertinoButton(
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  onPressed: widget.onOpenOtherSources,
                  child: Text(
                    text.text('跨服搜源'),
                    style: TextStyle(fontSize: 13, color: foreground),
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: results.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    text.text('未找到匹配分集'),
                    style: TextStyle(fontSize: 14, color: secondary),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + safeBottom),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => Divider(
                    height: .5,
                    thickness: .5,
                    color: shared
                        ? Theme.of(context).colorScheme.outlineVariant
                        : Colors.white.withValues(alpha: .08),
                  ),
                  itemBuilder: (context, index) {
                    final episode = results[index];
                    final selected = episode.id == widget.selectedEpisodeId;
                    final episodeLabel = episode.indexNumber != null
                        ? 'E${episode.indexNumber!.toString().padLeft(2, '0')}'
                        : text.text('分集');
                    return Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            selected: selected,
                            child: cupertino.CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              alignment: Alignment.centerLeft,
                              onPressed: () =>
                                  Navigator.of(context)
                                      .pop((item: episode, play: false)),
                              child: Row(
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                    ),
                                    child: Text(
                                      episodeLabel,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? selectedColor
                                            : secondary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      episode.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selected
                                            ? selectedColor
                                            : foreground,
                                      ),
                                    ),
                                  ),
                                  if (shared && selected) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      cupertino.CupertinoIcons.check_mark,
                                      size: 18,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        Tooltip(
                          message: text.text('播放'),
                          child: cupertino.CupertinoButton(
                            padding: const EdgeInsets.all(8),
                            onPressed: () =>
                                Navigator.of(context)
                                    .pop((item: episode, play: true)),
                            child: Icon(
                              cupertino.CupertinoIcons.play_circle_fill,
                              size: 24,
                              color: foreground,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
    if (shared) return content;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ClipRSuperellipse(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xEB181B22),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.6,
                ),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: screenHeight * 0.72),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
