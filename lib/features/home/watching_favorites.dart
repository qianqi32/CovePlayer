part of 'watching_page.dart';

extension _WatchingFavorites on _CupertinoWatchingPageState {
  Widget _favoriteGroups(
    BuildContext context,
    Server server,
    List<MediaItem> items,
  ) {
    const labels = {
      'Movie': '电影',
      'Series': '剧集',
      'Episode': '节目',
      'Video': '视频',
    };
    final groups = <String, List<MediaItem>>{};
    for (final item in items) {
      final label = labels[item.type] ?? '其他';
      groups.putIfAbsent(label, () => []).add(item);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Row(
              children: [
                Icon(
                  switch (entry.key) {
                    '电影' => cupertino.CupertinoIcons.film,
                    '剧集' => cupertino.CupertinoIcons.tv,
                    '节目' ||
                    '视频' => cupertino.CupertinoIcons.play_rectangle_fill,
                    _ => cupertino.CupertinoIcons.folder,
                  },
                  size: 18,
                  color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                    context,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  entry.key,
                  style: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveTextStyle.subheadline
                            .of(context, emphasized: true)
                            .copyWith(
                              color: CoveCupertinoColors.primaryText(context),
                            )
                      : TextStyle(
                          color: cupertino.CupertinoColors.label.resolveFrom(
                            context,
                          ),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                ),
                const SizedBox(width: 7),
                Text(
                  '(${entry.value.length})',
                  style: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveCupertinoTypography.settingsDescription(context)
                      : TextStyle(
                          color: cupertino.CupertinoColors.secondaryLabel
                              .resolveFrom(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                ),
              ],
            ),
          ),
          _posterGrid(server, entry.value),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _posterGrid(Server server, List<MediaItem> items) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 10.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale = textScaler.scale(14) / 14;
      final columns = ((constraints.maxWidth + spacing) / (108 * scale))
          .floor()
          .clamp(2, 7)
          .toInt();
      final itemWidth =
          (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final captionHeight =
          6 + textScaler.scale(14) * 1.2 + textScaler.scale(12) * 1.2;
      final itemHeight = itemWidth * 1.5 + captionHeight;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 14,
          childAspectRatio: itemWidth / itemHeight,
        ),
        itemBuilder: (context, index) => _posterGridItem(server, items[index]),
      );
    },
  );

  Widget _posterGridItem(Server server, MediaItem item) => CupertinoMediaMenu(
    server: server,
    item: item,
    resume:
        _section == _CupertinoWatchingSection.continueWatching &&
        widget.preferences.syncContinueSource == 'mediaServer',
    onPlay: _section == _CupertinoWatchingSection.continueWatching
        ? () => _open(server, item, resume: true)
        : null,
    onChanged: () => _refreshAfterAction(server),
    onOtherPlatformLongPress: () => _showItemActions(server, item),
    child: cupertino.CupertinoButton(
      padding: EdgeInsets.zero,
      alignment: Alignment.topLeft,
      onPressed: () => _open(server, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoveCupertinoMediaImage(server: server, item: item),
                if (_section == _CupertinoWatchingSection.continueWatching &&
                    item.isPlayable)
                  CoveResumeTime(
                    server: server,
                    item: item,
                    onResume: () => _open(server, item, resume: true),
                  )
                else if (_section != _CupertinoWatchingSection.following &&
                    item.hasResume &&
                    (item.runtimeTicks ?? 0) > 0)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: _watchingProgress(item),
                      color: Colors.white,
                      backgroundColor: const Color(0x66000000),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.seriesName ?? item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.sectionTitle(context)
                : TextStyle(
                    color: cupertino.CupertinoColors.label.resolveFrom(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
          ),
          Text(
            item.seriesName == null ? _itemMeta(item) : item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.metadata(context)
                : TextStyle(
                    color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                      context,
                    ),
                    fontSize: 12,
                  ),
          ),
        ],
      ),
    ),
  );

  String _itemMeta(MediaItem item) =>
      [if (item.year != null) '${item.year}', item.type].join(' · ');

  Widget _landscapeRow(
    Server server,
    MediaItem item, {
    bool featured = false,
  }) => CupertinoMediaMenu(
    server: server,
    item: item,
    resume:
        _section == _CupertinoWatchingSection.continueWatching &&
        widget.preferences.syncContinueSource == 'mediaServer',
    onPlay: _section == _CupertinoWatchingSection.continueWatching
        ? () => _open(server, item, resume: true)
        : null,
    onChanged: () => _refreshAfterAction(server),
    child: Builder(
      builder: (cardContext) => _WatchingLandscapeRow(
        featured: featured,
        onLongPress: CoveCupertinoLayout.usesAndroidStyle(context)
            ? null
            : () => _showItemActions(server, item),
        server: server,
        item: item,
        showResumePosition:
            _section == _CupertinoWatchingSection.continueWatching,
        onResume:
            _section == _CupertinoWatchingSection.continueWatching &&
                item.isPlayable
            ? () => _open(server, item, resume: true)
            : null,
        onOpen: () {
          final box = cardContext.findRenderObject();
          final origin = box is RenderBox && box.hasSize
              ? box.localToGlobal(Offset.zero) & box.size
              : null;
          _open(server, item, origin: origin);
        },
      ),
    ),
  );

  void _refreshAfterAction(Server server) {
    if (!mounted) return;
    _startSourceLoad(_CupertinoWatchingSection.continueWatching, server);
    _startSourceLoad(_CupertinoWatchingSection.favorites, server);
    final abort = _requestAbort;
    if (_section == _CupertinoWatchingSection.statistics && abort != null) {
      _refreshView(() {
        _statistics = _loadStatistics(
          List<Server>.of(widget.session.servers),
          abort.future,
        );
        _statisticsDirty = false;
      });
    }
  }

  Future<void> _showItemActions(Server server, MediaItem item) async {
    if (_section == _CupertinoWatchingSection.continueWatching &&
        item.externalProgress) {
      showCoveFeedback(context, '请在所选同步服务中管理这条续播记录');
      return;
    }
    final action = await showCoveAdaptiveSheet<_WatchingItemAction>(
      context,
      barrierLabel: '关闭媒体操作',
      builder: (sheetContext) => CoveModalSheetContent(
        title: item.seriesName ?? item.name,
        subtitle: item.seriesName == null ? null : item.name,
        showDragHandle: true,
        contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        content: Column(
          children: [
            if (_section != _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: item.isFavorite
                    ? cupertino.CupertinoIcons.heart_slash
                    : cupertino.CupertinoIcons.heart,
                label: item.isFavorite ? '取消收藏' : '收藏',
                last: false,
                onPressed: () =>
                    Navigator.pop(sheetContext, _WatchingItemAction.favorite),
              ),
            if (_section != _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: item.isPlayed
                    ? cupertino.CupertinoIcons.arrow_counterclockwise
                    : cupertino.CupertinoIcons.check_mark_circled,
                label: item.isPlayed ? '标为未看' : '标为已看',
                first: false,
                onPressed: () =>
                    Navigator.pop(sheetContext, _WatchingItemAction.played),
              ),
            if (_section == _CupertinoWatchingSection.continueWatching)
              _actionRow(
                sheetContext,
                icon: cupertino.CupertinoIcons.clear_circled,
                label: '移出继续观看',
                destructive: true,
                onPressed: () => Navigator.pop(
                  sheetContext,
                  _WatchingItemAction.removeResume,
                ),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    await _applyItemAction(server, item, action);
  }

  Widget _actionRow(
    BuildContext context, {
    bool first = true,
    bool last = true,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    final color = destructive
        ? cupertino.CupertinoColors.systemRed.resolveFrom(context)
        : Theme.of(context).colorScheme.primary;
    return CoveCupertinoGroupedRow(
      first: first,
      last: last,
      child: cupertino.CupertinoButton(
        minimumSize: const Size(double.infinity, 50),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        onPressed: onPressed,
        child: Row(
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveTextStyle.subheadline
                          .of(context, emphasized: true)
                          .copyWith(color: color)
                    : TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyItemAction(
    Server server,
    MediaItem item,
    _WatchingItemAction action,
  ) async {
    try {
      final message = switch (action) {
        _WatchingItemAction.favorite => item.isFavorite ? '已取消收藏' : '已收藏',
        _WatchingItemAction.played => item.isPlayed ? '已标为未看' : '已标为已看',
        _WatchingItemAction.removeResume => '已移出继续观看',
      };
      switch (action) {
        case _WatchingItemAction.favorite:
          await _repository.setFavorite(server, item.id, !item.isFavorite);
        case _WatchingItemAction.played:
          await _repository.setPlayed(server, item.id, !item.isPlayed);
        case _WatchingItemAction.removeResume:
          await _repository.hideFromResume(server, item.id);
      }
      if (!mounted) return;
      showCoveFeedback(
        context,
        message,
        severity: CoveFeedbackSeverity.success,
      );
      _refreshAfterAction(server);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        error.message,
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        '操作失败，请稍后重试',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}
