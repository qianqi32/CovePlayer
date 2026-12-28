part of 'watching_page.dart';

extension _WatchingStatistics on _CupertinoWatchingPageState {
  Widget _header(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: CoveCupertinoLayout.isAndroidPad(context) ? 0 : 10,
    ),
    child: Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: CoveCupertinoLayout.isAndroidPad(context)
                    ? CoveCupertinoLayout.headerSideWidth(context)
                    : double.infinity,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: _modeBar(context),
              ),
            ),
          ),
        ),
        if (_section == _CupertinoWatchingSection.continueWatching) ...[
          const SizedBox(width: 8),
          if (CoveCupertinoLayout.isAndroidPad(context))
            CoveCupertinoGlassIconButton(
              icon: _padGrid
                  ? cupertino.CupertinoIcons.list_bullet
                  : cupertino.CupertinoIcons.square_grid_2x2,
              label: context.l10n.text(_padGrid ? '列表' : '网格'),
              onPressed: () => _refreshView(() => _padGrid = !_padGrid),
            )
          else
            CoveCupertinoGlassIconButton(
              icon: _grouped
                  ? cupertino.CupertinoIcons.list_bullet
                  : cupertino.CupertinoIcons.square_grid_2x2,
              label: _grouped ? '合并为列表' : '按服务器分组',
              onPressed: () => _refreshView(() => _groupByServer = !_grouped),
            ),
        ] else if (_section == _CupertinoWatchingSection.favorites) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: CoveCupertinoLayout.isAndroidPad(context)
                  ? CoveCupertinoLayout.headerSideWidth(context)
                  : double.infinity,
            ),
            child: _serverPickerButton(context),
          ),
        ],
      ],
    ),
  );

  Widget _modeBar(BuildContext context) {
    const options = <(_CupertinoWatchingSection, IconData, String)>[
      (
        _CupertinoWatchingSection.continueWatching,
        cupertino.CupertinoIcons.clock,
        '继续观看',
      ),
      (
        _CupertinoWatchingSection.favorites,
        cupertino.CupertinoIcons.heart,
        '收藏',
      ),
      (
        _CupertinoWatchingSection.following,
        cupertino.CupertinoIcons.arrow_clockwise,
        '追更',
      ),
      (
        _CupertinoWatchingSection.statistics,
        cupertino.CupertinoIcons.chart_bar,
        '统计',
      ),
    ];
    final active = options.firstWhere((item) => item.$1 == _section);
    final ink = CoveCupertinoColors.primaryText(context);
    void selectSection(_CupertinoWatchingSection selected) {
      _refreshView(() {
        _section = selected;
        final abort = _requestAbort;
        if (selected == _CupertinoWatchingSection.statistics &&
            _statisticsDirty &&
            abort != null) {
          _statistics = _loadStatistics(
            List<Server>.of(widget.session.servers),
            abort.future,
          );
          _statisticsDirty = false;
        }
      });
    }

    if (CoveCupertinoLayout.isAndroidPad(context) &&
        CoveCupertinoLayout.isTabletLandscape(context)) {
      final available = CoveCupertinoLayout.headerSideWidth(context);
      return CoveCupertinoFloatingSurface(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final option in options)
                Semantics(
                  selected: option.$1 == _section,
                  label: context.l10n.text(option.$3),
                  child: cupertino.CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(42, 42),
                    onPressed: () => selectSection(option.$1),
                    child: Container(
                      height: 42,
                      width: option.$1 == _section
                          ? (available - 132).clamp(42.0, 120.0)
                          : 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(21),
                        color: option.$1 == _section
                            ? ink.withValues(alpha: .11)
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            option.$2,
                            size: 19,
                            color: option.$1 == _section
                                ? ink
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                          ),
                          if (option.$1 == _section && available >= 212) ...[
                            const SizedBox(width: 5),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  context.l10n.text(option.$3),
                                  style: TextStyle(
                                    color: ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    Future<void> showSectionMenu(BuildContext anchorContext) async {
      final selected =
          await showCoveCupertinoAnchoredMenu<_CupertinoWatchingSection>(
            context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭选项'),
            items: [
              for (final item in options)
                CoveCupertinoAnchoredMenuItem(
                  value: item.$1,
                  icon: item.$2,
                  label: context.l10n.text(item.$3),
                  selected: item.$1 == _section,
                ),
            ],
          );
      if (!mounted || selected == null) return;
      selectSection(selected);
    }

    return CoveCupertinoMenuAnchor(
      enabled: CoveCupertinoLayout.usesAndroidStyle(context),
      onPointerOpen: showSectionMenu,
      builder: (anchorContext) => Semantics(
        label: context.l10n.text('切换观看分类'),
        value: context.l10n.text(active.$3),
        child: CoveCupertinoFloatingSurface(
          borderRadius: BorderRadius.circular(22),
          child: cupertino.CupertinoButton(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            onPressed: () => showSectionMenu(anchorContext),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(active.$2, size: 20, color: ink),
                const SizedBox(width: 8),
                Text(
                  context.l10n.text(active.$3),
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  cupertino.CupertinoIcons.chevron_down,
                  size: 14,
                  color: ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statisticsView(
    BuildContext context,
  ) => FutureBuilder<List<_WatchingStatisticsSource>>(
    future: _statistics,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: cupertino.CupertinoActivityIndicator(),
        );
      }
      if (snapshot.hasError) {
        return CoveCupertinoStatus(
          message: '暂时无法加载观看统计',
          onRetry: () => _refreshView(_reload),
        );
      }
      final sources = (snapshot.data ?? const <_WatchingStatisticsSource>[])
          .where(
            (entry) => widget.session.servers.any(
              (s) => s.id == entry.server.id && s.userId == entry.server.userId,
            ),
          )
          .toList();
      if (sources.isEmpty) {
        return const CoveCupertinoStatus(message: '添加媒体来源后，这里会显示观看统计');
      }
      final failedSources = sources.where((source) => source.failed).toList();
      // Server history only exposes last-played timestamps, not elapsed
      // playback time. Count only timestamped activity; never infer minutes
      // from the media runtime metadata.
      final entries =
          [
            for (final source in sources)
              for (final item in source.items)
                if (item.lastPlayedAt != null)
                  _WatchingHistoryEntry(server: source.server, item: item),
          ]..sort(
            (left, right) =>
                right.item.lastPlayedAt!.compareTo(left.item.lastPlayedAt!),
          );
      if (entries.isEmpty) {
        return Column(
          children: [
            if (failedSources.isNotEmpty)
              _statisticsFailureStatus(failedSources),
            if (failedSources.length < sources.length)
              CoveCupertinoStatus(
                message: failedSources.isEmpty
                    ? '暂无可统计的观看记录'
                    : '已完整加载的来源暂无可统计的观看记录',
              ),
          ],
        );
      }
      final activeDays = entries
          .map((entry) => entry.item.lastPlayedAt!.toLocal())
          .map((value) => DateTime(value.year, value.month, value.day))
          .toSet()
          .length;
      // Keep counts grouped by source and title; don't merge bare IDs or
      // equal titles across servers into a single item identity.
      final top = <(String, String), (String, int)>{};
      for (final entry in entries) {
        final item = entry.item;
        final title = item.seriesName?.trim().isNotEmpty == true
            ? item.seriesName!.trim()
            : item.name;
        final key = (entry.server.id, title);
        final sourceTitle = '${entry.server.displayName} · $title';
        top[key] = (sourceTitle, (top[key]?.$2 ?? 0) + 1);
      }
      final topEntries =
          top.values.map((value) => MapEntry(value.$1, value.$2)).toList()
            ..sort((left, right) => right.value.compareTo(left.value));
      final availableSources = sources.where((source) => !source.failed).length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (failedSources.isNotEmpty) _statisticsFailureStatus(failedSources),
          _statisticsOverview(
            context,
            entryCount: entries.length,
            activeDays: activeDays,
            availableSources: availableSources,
            sourceCount: sources.length,
          ),
          CoveCupertinoSectionTitle('来源媒体条目计数'),
          _topContentRanking(context, topEntries.take(5).toList()),
          const SizedBox(height: 22),
          _recentStatisticsList(context, entries, sources),
        ],
      );
    },
  );

  Widget _statisticsFailureStatus(
    List<_WatchingStatisticsSource> sources,
  ) => CoveCupertinoStatus(
    message:
        '以下来源的观看记录部分或全部加载失败：${sources.map((source) => source.server.displayName).join('、')}',
    onRetry: () => _refreshView(_reload),
  );

  Widget _statisticsOverview(
    BuildContext context, {
    required int entryCount,
    required int activeDays,
    required int availableSources,
    required int sourceCount,
  }) => CoveCupertinoGroupedSurface(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cupertino.CupertinoColors.tertiarySystemFill
                      .resolveFrom(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  cupertino.CupertinoIcons.chart_bar,
                  size: 19,
                  color: cupertino.CupertinoColors.label.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 10),
              Text('观看概览', style: CoveCupertinoTypography.body(context)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$entryCount',
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '条近期媒体记录 · 基于服务器最近观看时间，不代表完整播放次数或实际时长',
            style: CoveCupertinoTypography.metadata(context),
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _statisticsMetric(context, '$entryCount', '记录条目'),
              ),
              _statisticsMetricDivider(context),
              Expanded(
                child: _statisticsMetric(context, '$activeDays', '活跃天数'),
              ),
              _statisticsMetricDivider(context),
              Expanded(
                child: _statisticsMetric(
                  context,
                  availableSources == sourceCount
                      ? '$availableSources'
                      : '$availableSources/$sourceCount',
                  availableSources == sourceCount ? '统计来源' : '完整来源',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _statisticsMetric(BuildContext context, String value, String label) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: cupertino.CupertinoColors.label.resolveFrom(context),
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: CoveCupertinoTypography.metadata(context)),
        ],
      );

  Widget _statisticsMetricDivider(BuildContext context) => Container(
    width: .5,
    height: 38,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: cupertino.CupertinoColors.separator.resolveFrom(context),
  );

  Widget _topContentRanking(
    BuildContext context,
    List<MapEntry<String, int>> entries,
  ) {
    final highest = entries.first.value;
    return CoveCupertinoGroupedSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        child: Column(
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              if (index > 0) const SizedBox(height: 15),
              Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: index == 0
                            ? CoveCupertinoColors.primaryText(context)
                            : cupertino.CupertinoColors.secondaryLabel
                                  .resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entries[index].key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.body(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${entries[index].value} 条',
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.only(left: 24),
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: cupertino.CupertinoColors.systemGrey5
                              .resolveFrom(context),
                        ),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: entries[index].value / highest,
                          child: ColoredBox(
                            color: CoveCupertinoColors.secondaryText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _viewAllHistoryButton(
    BuildContext context,
    List<_WatchingStatisticsSource> sources,
  ) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 32),
    padding: const EdgeInsets.only(left: 8),
    onPressed: () => Navigator.of(context).push(
      cupertino.CupertinoPageRoute<void>(
        builder: (_) => _WatchingHistoryBrowsePage(
          entries: _historyEntries(sources),
          failedSources: [
            for (final source in sources)
              if (source.failed) source.server.displayName,
          ],
        ),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '查看全部',
          style: TextStyle(
            color: cupertino.CupertinoColors.label.resolveFrom(context),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(width: 2),
        Icon(
          cupertino.CupertinoIcons.chevron_forward,
          size: 13,
          color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ],
    ),
  );

  List<_WatchingHistoryEntry> _historyEntries(
    List<_WatchingStatisticsSource> sources,
  ) {
    final entries = [
      for (final source in sources)
        for (final item in source.items)
          _WatchingHistoryEntry(server: source.server, item: item),
    ];
    entries.sort(
      (left, right) => (right.item.lastPlayedAt ?? DateTime(0)).compareTo(
        left.item.lastPlayedAt ?? DateTime(0),
      ),
    );
    return entries;
  }

  Widget _recentStatisticsList(
    BuildContext context,
    List<_WatchingHistoryEntry> entries,
    List<_WatchingStatisticsSource> sources,
  ) => CoveCupertinoGroupedSurface(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '最近观看',
                  style: CoveCupertinoTypography.body(context)
                      .copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              _viewAllHistoryButton(context, sources),
            ],
          ),
          const SizedBox(height: 4),
          for (final entry in entries.take(4))
            _recentStatisticsItem(context, entry),
        ],
      ),
    ),
  );

  Widget _recentStatisticsItem(
    BuildContext context,
    _WatchingHistoryEntry entry,
  ) {
    final item = entry.item;
    final series = item.seriesName?.trim();
    final title = series == null || series.isEmpty ? item.name : series;
    final episode = _watchingEpisodeLabel(item);
    return CupertinoMediaMenu(
      server: entry.server,
      item: item,
      onChanged: () => _refreshAfterAction(entry.server),
      onOtherPlatformLongPress: () => _showItemActions(entry.server, item),
      child: cupertino.CupertinoButton(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.centerLeft,
        onPressed: () => _open(entry.server, item),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 62,
              child: CoveCupertinoMediaImage(
                server: entry.server,
                item: item,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [title, ?episode].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.body(context)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${entry.server.displayName} · ${_watchingHistoryDateLabel(item.lastPlayedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
