part of 'watching_page.dart';

class _WatchingLandscapeRow extends StatelessWidget {
  const _WatchingLandscapeRow({
    this.featured = false,
    required this.server,
    required this.item,
    required this.showResumePosition,
    this.onResume,
    required this.onOpen,
    this.showLastPlayed = false,
    this.onLongPress,
  });

  final bool featured;
  final Server server;
  final MediaItem item;
  final bool showResumePosition;
  final VoidCallback? onResume;
  final bool showLastPlayed;
  final VoidCallback onOpen;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final series = item.seriesName?.trim();
    final title = series == null || series.isEmpty ? item.name : series;
    if (featured) {
      return GestureDetector(
        onLongPress: onLongPress,
        child: cupertino.CupertinoButton(
          padding: const EdgeInsets.only(bottom: 20),
          onPressed: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .38,
                ),
                child: AspectRatio(
                  aspectRatio: CoveCupertinoTokens.landscapeAspectRatio,
                  child: _artwork(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.sectionTitle(context),
              ),
              const SizedBox(height: 4),
              _metadata(context),
            ],
          ),
        ),
      );
    }
    final summary = [
      if (series != null &&
          series.isNotEmpty &&
          item.name.trim().isNotEmpty &&
          item.name.trim() != series)
        item.name.trim(),
      if ((!showResumePosition ||
              !CoveCupertinoLayout.usesAndroidPhoneLayout(context)) &&
          item.overview?.trim().isNotEmpty == true)
        item.overview!.trim(),
    ].join(' · ');
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageWidth = (constraints.maxWidth * .38)
            .clamp(
              0.0,
              CoveCupertinoLayout.isAndroidPad(context)
                  ? 168.0
                  : CoveCupertinoTokens.landscapeCardWidth,
            )
            .toDouble();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: onLongPress,
            child: cupertino.CupertinoButton(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              onPressed: onOpen,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: imageWidth,
                    height:
                        imageWidth / CoveCupertinoTokens.landscapeAspectRatio,
                    child: _artwork(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoLayout.usesAndroidStyle(context)
                              ? CoveTextStyle.subheadline
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      color: CoveCupertinoColors.primaryText(
                                        context,
                                      ),
                                    )
                              : TextStyle(
                                  color: cupertino.CupertinoColors.label
                                      .resolveFrom(context),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                        ),
                        const SizedBox(height: 4),
                        _metadata(context),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  CoveCupertinoLayout.isAndroidPad(context)
                                  ? 680
                                  : double.infinity,
                            ),
                            child: Text(
                              summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  CoveCupertinoLayout.usesAndroidStyle(context)
                                  ? CoveCupertinoTypography.metadata(context)
                                  : TextStyle(
                                      fontSize: 12,
                                      height: 1.3,
                                      color: cupertino
                                          .CupertinoColors
                                          .secondaryLabel
                                          .resolveFrom(context),
                                    ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _metadata(BuildContext context) {
    final spans = <InlineSpan>[];
    void addText(String value) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: ' · '));
      spans.add(TextSpan(text: value));
    }

    final episode = _watchingEpisodeLabel(item);
    if (episode != null) addText(episode);
    final position = item.resumeTicks ?? 0;
    final remaining = (item.runtimeTicks ?? 0) - position;
    if (showResumePosition &&
        position > 0 &&
        remaining > 0 &&
        CoveCupertinoLayout.usesAndroidStyle(context)) {
      addText(
        context.l10n.format('剩余 {minutes} 分钟', {
          'minutes': (remaining / 600000000).ceil(),
        }),
      );
      return Text.rich(
        TextSpan(children: spans),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: CoveCupertinoTypography.metadata(context),
      );
    }
    if (showLastPlayed && item.lastPlayedAt != null) {
      addText(_watchingHistoryDateLabel(item.lastPlayedAt));
    }
    if (item.year != null) addText('${item.year}');
    if (item.rating != null && item.rating! > 0) {
      spans.add(const TextSpan(text: ' · '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(
            cupertino.CupertinoIcons.star_fill,
            size: 12,
            color: cupertino.CupertinoColors.systemOrange.resolveFrom(context),
          ),
        ),
      );
      spans.add(TextSpan(text: ' ${item.rating!.toStringAsFixed(1)}'));
    }
    final duration = _watchingDurationLabel(item.runtimeTicks);
    if (duration.isNotEmpty) {
      spans.add(const TextSpan(text: ' · '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(
            cupertino.CupertinoIcons.clock,
            size: 12,
            color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
              context,
            ),
          ),
        ),
      );
      spans.add(TextSpan(text: ' $duration'));
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: CoveCupertinoLayout.usesAndroidStyle(context)
          ? CoveTextStyle.caption1
                .of(context)
                .copyWith(color: CoveCupertinoColors.primaryText(context))
          : TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
    );
  }

  Widget _artwork(BuildContext context) {
    final positionTicks = item.resumeTicks ?? 0;
    final showPosition = showResumePosition && positionTicks > 0;
    final hasDuration = (item.runtimeTicks ?? 0) > 0;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(CoveCupertinoTokens.thumbnailRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoMediaImage(
            server: server,
            item: item,
            landscape: true,
            borderRadius: BorderRadius.zero,
          ),
          if (onResume != null || showPosition)
            CoveResumeTime(item: item, onResume: onResume),
          if (showPosition && hasDuration)
            Positioned(
              left: 8,
              right: 8,
              bottom: 6,
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: _watchingProgress(item),
                  color: Theme.of(context).colorScheme.primary,
                  backgroundColor: Theme.of(context).colorScheme.onPrimary
                      .withValues(alpha: .45),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WatchingHistoryEntry {
  const _WatchingHistoryEntry({required this.server, required this.item});

  final Server server;
  final MediaItem item;
}

enum _WatchingHistoryTypeFilter { all, movies, series }

class _WatchingHistoryBrowsePage extends StatefulWidget {
  const _WatchingHistoryBrowsePage({
    required this.entries,
    required this.failedSources,
  });

  final List<_WatchingHistoryEntry> entries;
  final List<String> failedSources;

  @override
  State<_WatchingHistoryBrowsePage> createState() =>
      _WatchingHistoryBrowsePageState();
}

class _WatchingHistoryBrowsePageState
    extends State<_WatchingHistoryBrowsePage> {
  var _type = _WatchingHistoryTypeFilter.all;
  String? _serverId;

  List<_WatchingHistoryEntry> get _filteredEntries => widget.entries
      .where(
        (entry) =>
            (_serverId == null || entry.server.id == _serverId) &&
            switch (_type) {
              _WatchingHistoryTypeFilter.all => true,
              _WatchingHistoryTypeFilter.movies => entry.item.type == 'Movie',
              _WatchingHistoryTypeFilter.series =>
                entry.item.type == 'Series' || entry.item.type == 'Episode',
            },
      )
      .toList(growable: false);

  List<Server> get _servers {
    final values = <String, Server>{};
    for (final entry in widget.entries) {
      values[entry.server.id] = entry.server;
    }
    return values.values.toList(growable: false);
  }

  Future<void> _selectType(BuildContext anchorContext) async {
    final selected = await showCoveCupertinoPicker<_WatchingHistoryTypeFilter>(
      context,
      title: '筛选内容类型',
      options: const {
        _WatchingHistoryTypeFilter.all: '全部内容',
        _WatchingHistoryTypeFilter.movies: '电影',
        _WatchingHistoryTypeFilter.series: '剧集',
      },
      selected: _type,
      anchorContext: anchorContext,
    );
    if (!mounted || selected == null) return;
    setState(() => _type = selected);
  }

  Future<void> _selectServer(BuildContext anchorContext) async {
    final options = <String, String>{'': '全部服务器'};
    for (final server in _servers) {
      options[server.id] = server.displayName;
    }
    final selected = await showCoveCupertinoPicker<String>(
      context,
      title: '筛选服务器',
      options: options,
      selected: _serverId ?? '',
      anchorContext: anchorContext,
    );
    if (!mounted || selected == null) return;
    setState(() => _serverId = selected.isEmpty ? null : selected);
  }

  String get _typeLabel => switch (_type) {
    _WatchingHistoryTypeFilter.all => '全部内容',
    _WatchingHistoryTypeFilter.movies => '电影',
    _WatchingHistoryTypeFilter.series => '剧集',
  };

  String get _serverLabel => _serverId == null
      ? '全部服务器'
      : _servers
                .where((server) => server.id == _serverId)
                .firstOrNull
                ?.displayName ??
            '全部服务器';

  @override
  Widget build(BuildContext context) {
    final entries = _filteredEntries;
    return cupertino.CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CoveCupertinoBackdrop(),
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _header(context)),
              SliverToBoxAdapter(child: _filters(context, entries.length)),
              if (widget.failedSources.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CoveCupertinoTokens.pageHorizontalInset,
                    ),
                    child: CoveCupertinoStatus(
                      message:
                          '部分来源记录加载失败，请返回统计重试：${widget.failedSources.join('、')}',
                    ),
                  ),
                ),
              if (entries.isEmpty)
                const SliverToBoxAdapter(
                  child: CoveCupertinoStatus(message: '没有符合筛选条件的观看记录'),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    8,
                    CoveCupertinoTokens.pageHorizontalInset,
                    CoveCupertinoTokens.pageBottomInset +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = 10.0;
                      final columns =
                          ((constraints.crossAxisExtent + spacing) /
                                  (108 + spacing))
                              .floor()
                              .clamp(3, 7);
                      final width =
                          (constraints.crossAxisExtent -
                              (columns - 1) * spacing) /
                          columns;
                      final height =
                          width / CoveCupertinoTokens.posterAspectRatio +
                          MediaQuery.textScalerOf(context).scale(20) * 2 +
                          12;
                      return SliverGrid.builder(
                        itemCount: entries.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: spacing,
                          mainAxisSpacing: 16,
                          childAspectRatio: width / height,
                        ),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          return _WatchingHistoryCard(
                            entry: entry,
                            width: width,
                            onOpen: () => Navigator.of(context).pushNamed(
                              AppRoutes.detail,
                              arguments: ServerMediaItemArguments(
                                server: entry.server,
                                item: entry.item,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.pageHorizontalInset,
        CoveCupertinoTokens.pageTopInset,
        CoveCupertinoTokens.pageHorizontalInset,
        8,
      ),
      child: SizedBox(
        height: CoveCupertinoTypography.navigationBarHeight(context),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Text(
                '最近观看',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.navigationTitle(context),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: CoveCupertinoGlassIconButton(
                icon: cupertino.CupertinoIcons.back,
                label: '返回',
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _filters(BuildContext context, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(
      CoveCupertinoTokens.pageHorizontalInset,
      8,
      CoveCupertinoTokens.pageHorizontalInset,
      10,
    ),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CoveCupertinoMenuAnchor(
          enabled: CoveCupertinoLayout.usesAndroidStyle(context),
          onPointerOpen: _selectType,
          builder: (anchorContext) => _filterButton(
            context,
            icon: cupertino.CupertinoIcons.line_horizontal_3_decrease,
            label: _typeLabel,
            onPressed: () => _selectType(anchorContext),
          ),
        ),
        CoveCupertinoMenuAnchor(
          enabled: CoveCupertinoLayout.usesAndroidStyle(context),
          onPointerOpen: _servers.length <= 3 ? _selectServer : null,
          builder: (anchorContext) => _filterButton(
            context,
            icon: cupertino.CupertinoIcons.cloud,
            label: _serverLabel,
            onPressed: () => _selectServer(anchorContext),
          ),
        ),
        Text('$count 条', style: CoveCupertinoTypography.metadata(context)),
      ],
    ),
  );

  Widget _filterButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 36),
    padding: const EdgeInsets.symmetric(horizontal: 11),
    color: cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context),
    foregroundColor: CoveCupertinoColors.primaryText(context),
    borderRadius: BorderRadius.circular(18),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : CoveCupertinoTypography.body(context).copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(width: 4),
        const Icon(cupertino.CupertinoIcons.chevron_down, size: 12),
      ],
    ),
  );
}

class _WatchingHistoryCard extends StatelessWidget {
  const _WatchingHistoryCard({
    required this.entry,
    required this.width,
    required this.onOpen,
  });

  final _WatchingHistoryEntry entry;
  final double width;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: cupertino.CupertinoButton(
      minimumSize: Size.zero,
      pressedOpacity: .72,
      alignment: Alignment.topLeft,
      padding: EdgeInsets.zero,
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: CoveCupertinoMediaImage(
              server: entry.server,
              item: entry.item,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            entry.item.seriesName ?? entry.item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : CoveCupertinoTypography.body(context).copyWith(fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            _watchingHistoryMetadata(entry.item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
      ),
    ),
  );
}

double _watchingProgress(MediaItem item) {
  final duration = item.runtimeTicks ?? 0;
  if (duration <= 0) return 0;
  return ((item.resumeTicks ?? 0) / duration).clamp(0.0, 1.0);
}

String _watchingDurationLabel(int? ticks) {
  if (ticks == null || ticks <= 0) return '';
  final seconds = ticks ~/ 10000000;
  if (seconds < 60) return seconds == 0 ? '<1s' : '${seconds}s';
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours == 0) return '${minutes}m';
  return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
}

String? _watchingEpisodeLabel(MediaItem item) {
  final episode = item.indexNumber;
  if (item.type != 'Episode' || episode == null) return null;
  final season = item.parentIndexNumber;
  return '${season == null ? '' : 'S${season.toString().padLeft(2, '0')}'}E${episode.toString().padLeft(2, '0')}';
}

String _watchingHistoryMetadata(MediaItem item) {
  final dateLabel = item.lastPlayedAt == null && (item.resumeTicks ?? 0) > 0
      ? '继续观看'
      : _watchingHistoryDateLabel(item.lastPlayedAt);
  return [?_watchingEpisodeLabel(item), dateLabel].join(' · ');
}

String _watchingHistoryDateLabel(DateTime? value) {
  if (value == null) return '时间未知';
  final local = value.toLocal();
  return '${local.month}月${local.day}日 ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
