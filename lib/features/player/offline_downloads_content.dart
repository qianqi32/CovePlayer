part of 'offline_downloads_page.dart';

extension _DownloadContent on _OfflineDownloadsPageState {
  Widget _tools(_OfflineDownloadsData? data, bool ios) {
    final rows = data == null ? <OfflineDownload>[] : _visible(data);
    final all =
        rows.isNotEmpty && rows.every((row) => _selected.contains(row.id));
    Widget button(String label, IconData icon, VoidCallback action) => ios
        ? CoveCupertinoGlassIconButton(
            icon: icon,
            label: label,
            onPressed: action,
          )
        : IconButton(tooltip: label, icon: Icon(icon), onPressed: action);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (_selecting) ...[
          TextButton(
            onPressed: () => _updateView(() {
              _selected.clear();
              if (!all) _selected.addAll(rows.map((row) => row.id));
            }),
            child: Text(all ? '取消全选' : '全选'),
          ),
          IconButton(
            tooltip: '删除',
            color: Theme.of(context).colorScheme.error,
            onPressed: _selected.isEmpty
                ? null
                : () => _batch(
                    rows.where((row) => _selected.contains(row.id)).toList(),
                    remove: true,
                  ),
            icon: const Icon(cupertino.CupertinoIcons.trash),
          ),
          TextButton(
            onPressed: () => _updateView(() {
              _selecting = false;
              _selected.clear();
            }),
            child: const Text('完成'),
          ),
        ] else ...[
          button(
            '追剧自动缓存',
            Icons.subscriptions_outlined,
            () => showSeriesSubscriptions(context),
          ),
          button(
            '搜索',
            cupertino.CupertinoIcons.search,
            () => _updateView(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
          button(
            '多选',
            cupertino.CupertinoIcons.checkmark_circle,
            () => _updateView(() => _selecting = true),
          ),
          if (ios)
            CoveCupertinoGlassIconButton(
              icon: cupertino.CupertinoIcons.gear_solid,
              label: '下载设置',
              onPressed: _openSettings,
            )
          else
            button('下载设置', Icons.settings_rounded, _openSettings),
        ],
      ],
    );
  }

  List<Widget> _body(_OfflineDownloadsData data, bool ios) {
    final pending = data.downloads.where(_isPendingDownload).toList();
    _active ??= pending.isNotEmpty;
    final rows = _visible(data);
    final segments = [
      (true, pending.isEmpty ? '正在下载' : '正在下载 (${pending.length})'),
      (false, '已下载 (${data.downloads.length - pending.length})'),
    ];
    void switchTab(bool active) => _updateView(() {
      _active = active;
      _selected.clear();
    });
    void search(String value) => _updateView(() {
      _query = value.trim().toLowerCase();
      _selected.clear();
    });
    final tiles = _downloadTiles(data, ios, rows);
    return [
      if (_searching)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ios
              ? prism.SearchField(
                  autofocus: true,
                  hintText: '搜索标题或剧名',
                  onChanged: search,
                )
              : TextField(
                  autofocus: true,
                  decoration: const InputDecoration(hintText: '搜索标题或剧名'),
                  onChanged: search,
                ),
        ),
      if (ios)
        prism.SegmentedControl<bool>(
          segments: segments,
          value: _active!,
          onChanged: switchTab,
        )
      else
        SegmentedButton<bool>(
          segments: [
            for (final s in segments)
              ButtonSegment(value: s.$1, label: Text(s.$2)),
          ],
          selected: {_active!},
          onSelectionChanged: (value) => switchTab(value.first),
        ),
      ..._downloadSummary(data, pending, rows, tiles),
    ];
  }

  List<Widget> _downloadTiles(
    _OfflineDownloadsData data,
    bool ios,
    List<OfflineDownload> rows,
  ) {
    final groups = <Object, List<OfflineDownload>>{};
    for (final task in rows) {
      final entry = data.manifest.entries[task.id];
      final item = entry?.item;
      final series = item?.seriesId ?? item?.seriesName;
      final key =
          !_active! &&
              !_selecting &&
              item?.type == 'Episode' &&
              series != null &&
              series.isNotEmpty
          ? (entry!.serverId, entry.userId, series)
          : task.id;
      (groups[key] ??= []).add(task);
    }
    final tiles = <Widget>[];
    for (final group in groups.values) {
      if (group.length > 1) {
        int order(OfflineDownload row) {
          final number = data.manifest.entries[row.id]!.item.numbering;
          return (number.season ?? 0) * 100000 + (number.episode ?? 0);
        }

        group.sort((a, b) => order(a).compareTo(order(b)));
        final id = group.first.id;
        final item = data.manifest.entries[id]!.item;
        final size = group.fold<int>(0, (sum, e) => sum + e.bytesDownloaded);
        tiles.add(
          _card(
            group.first,
            data,
            ios,
            collection: item.seriesName ?? item.title,
            subtitle: '已缓存 ${group.length} 集 · ${_sizeLabel(size)}',
          ),
        );
        if (!_expanded.contains(id)) continue;
      }
      for (final row in group) {
        if (!row.isDownloaded) {
          final progress = _progress.putIfAbsent(
            row.id,
            () => ValueNotifier((row, 0)),
          );
          tiles.add(
            ValueListenableBuilder(
              key: ValueKey(row.id),
              valueListenable: progress,
              builder: (_, value, _) =>
                  _card(value.$1, data, ios, speed: value.$2),
            ),
          );
        } else {
          tiles.add(_card(row, data, ios));
        }
      }
    }
    return tiles;
  }

  List<Widget> _downloadSummary(
    _OfflineDownloadsData data,
    List<OfflineDownload> pending,
    List<OfflineDownload> rows,
    List<Widget> tiles,
  ) {
    final ids = data.downloads.map((e) => e.id).toSet();
    return [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: ValueListenableBuilder(
          valueListenable: _bytes,
          builder: (_, bytes, _) => Text(
            [
              '已用 ${_sizeLabel(bytes)}',
              if (data.pending.isNotEmpty) '${data.pending.length} 条进度待同步',
              if (_selecting) '已选 ${_selected.length}',
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
      if (_active! && pending.length > 1 && !_selecting)
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: pending.any((e) => e.isActive)
                  ? () => _batch(pending.where((e) => e.isActive).toList())
                  : null,
              child: const Text('全部暂停'),
            ),
            TextButton(
              onPressed:
                  pending.any((e) => e.state == OfflineDownloadState.paused)
                  ? () => _batch(
                      pending
                          .where((e) => e.state == OfflineDownloadState.paused)
                          .toList(),
                    )
                  : null,
              child: const Text('全部继续'),
            ),
          ],
        ),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 70),
          child: Column(
            children: [
              Icon(
                _active!
                    ? cupertino.CupertinoIcons.arrow_down_circle
                    : cupertino.CupertinoIcons.tray,
                color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(
                  context,
                ),
                size: 52,
              ),
              const SizedBox(height: 12),
              Text(
                _query.isNotEmpty
                    ? '没有匹配的下载'
                    : _active!
                    ? '暂无下载任务'
                    : '还没有离线媒体',
              ),
            ],
          ),
        ),
      ...tiles,
      if (!_active! && _query.isEmpty)
        for (final entry
            in data.manifest.entries.values
                .where(
                  (entry) =>
                      !ids.contains(entry.downloadId) &&
                      _serverFor(entry) != null,
                )
                .take(20))
          Text('${entry.item.title} · 仅有离线资料'),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '在影片详情页选择下载。离线文件仅限原账号使用，删除后需重新下载。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }

  Widget _card(
    OfflineDownload task,
    _OfflineDownloadsData data,
    bool ios, {
    int speed = 0,
    String? collection,
    String? subtitle,
  }) {
    final id = task.id;
    final entry = data.manifest.entries[id];
    final item = entry?.item;
    final done = task.isDownloaded;
    final busy = _busyDownloads.contains(id);
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.onSurfaceVariant);
    final error =
        _failureReasonLabel(context.l10n, task) ??
        _playbackUnavailableReason(task, data.manifest);
    final selected = _selected.contains(id);
    final episode = item?.numbering.episode;
    final season = item?.numbering.season;
    final info = [
      if (episode != null)
        'S${(season ?? 1).toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}',
      ?item?.seriesName,
    ].join(' · ');
    void remove() => _batch([task], remove: true);
    final VoidCallback? tap = _selecting
        ? () => _updateView(() {
            if (!selected) {
              _selected.add(id);
            } else {
              _selected.remove(id);
            }
          })
        : collection != null
        ? () => _updateView(() {
            if (!_expanded.add(id)) _expanded.remove(id);
          })
        : done
        ? _playAction(task, data.manifest)
        : () => _batch([task]);
    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: busy ? null : tap,
      child: Row(
        children: [
          SizedBox(
            width: (MediaQuery.sizeOf(context).width * .34).clamp(96, 144),
            child: Builder(
              builder: (_) => _cover(
                task,
                entry,
                collection == null ? data.positions[id] : null,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  collection ?? item?.title ?? task.title,
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(subtitle, style: small)
                else ...[
                  if (info.isNotEmpty)
                    Text(
                      info,
                      style: small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (done) ...[
                    Text(
                      [
                        _sizeLabel(task.bytesDownloaded),
                        if (entry != null) ?_serverFor(entry)?.displayName,
                      ].join(' · '),
                      style: small,
                    ),
                    if (data.pending.contains(id))
                      Text(
                        '进度待同步',
                        style: small?.copyWith(color: colors.primary),
                      ),
                  ] else ...[
                    Text(
                      [
                        _stateLabel(context.l10n, task.state),
                        if (speed > 0) '${_sizeLabel(speed)}/s',
                      ].join(' · '),
                      style: small?.copyWith(
                        color: error == null ? colors.primary : colors.error,
                      ),
                    ),
                    LinearProgressIndicator(
                      value: task.contentLength > 0
                          ? (task.bytesDownloaded / task.contentLength).clamp(
                              0,
                              1,
                            )
                          : 0,
                      minHeight: 3,
                    ),
                    Text(
                      '${_sizeLabel(task.bytesDownloaded)} / ${task.contentLength > 0 ? _sizeLabel(task.contentLength) : '未知'}',
                      style: small,
                    ),
                  ],
                  if (error != null)
                    Text(error, style: small?.copyWith(color: colors.error)),
                ],
              ],
            ),
          ),
          if (busy)
            const cupertino.CupertinoActivityIndicator()
          else if (_selecting)
            Icon(
              selected
                  ? cupertino.CupertinoIcons.checkmark_circle_fill
                  : cupertino.CupertinoIcons.circle,
              color: colors.primary,
            )
          else if (collection != null)
            Icon(
              _expanded.contains(id)
                  ? cupertino.CupertinoIcons.chevron_down
                  : cupertino.CupertinoIcons.chevron_right,
              size: 16,
            )
          else if (!done)
            IconButton(
              onPressed: remove,
              tooltip: '取消下载',
              icon: const Icon(cupertino.CupertinoIcons.xmark_circle, size: 20),
            )
          else
            CoveMenuButton(
              actions: [
                if (entry != null)
                  CoveMenuAction(
                    label: '离线详情',
                    onPressed: () => _details(task, entry),
                  ),
                CoveMenuAction(
                  label: '校验文件',
                  onPressed: () => _runRowAction(task, () async {
                    final status = await OfflineDownloads.integrity(id);
                    if (mounted) {
                      showCoveFeedback(context, _integrityLabel(status));
                    }
                  }, failureMessage: '无法校验离线文件'),
                ),
                CoveMenuAction(
                  label: '删除离线文件',
                  destructive: true,
                  onPressed: remove,
                ),
              ],
              builder: (_, open, _) => IconButton(
                onPressed: open,
                tooltip: '更多',
                icon: const Icon(cupertino.CupertinoIcons.ellipsis),
              ),
            ),
        ],
      ),
    );
    const padding = EdgeInsets.fromLTRB(10, 10, 2, 10);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ios
          ? CoveCupertinoGroupedSurface(
              child: Padding(padding: padding, child: body),
            )
          : CoveCard(padding: padding, child: body),
    );
  }

  Widget _cover(
    OfflineDownload task,
    OfflineDownloadManifestEntry? entry,
    Duration? position,
  ) {
    final color = Theme.of(context).colorScheme.primary;
    final duration = _duration(entry);
    final quality =
        RegExp(
              r'4K|[0-9]{3,4}p|HDR10\+?|HDR|Dolby Vision',
              caseSensitive: false,
            )
            .firstMatch(
              [?entry?.version, ...?entry?.item.technicalTags].join(' '),
            )
            ?.group(0);
    final id = task.id;
    final art = entry == null
        ? null
        : _art.remove(id) ??
              OfflineDownloadManifestStore.shared
                  .artwork(id, coverOnly: true)
                  .then((images) => images.firstOrNull);
    if (art != null) _art[id] = art;
    if (_art.length > 32) _art.remove(_art.keys.first);
    Widget badge(String value) => DecoratedBox(
      decoration: ShapeDecoration(
        color: Colors.black54,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return AspectRatio(
      aspectRatio: 1.6,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [
                    color.withValues(alpha: .08),
                    color.withValues(alpha: .25),
                  ],
                ),
              ),
            ),
            if (art != null)
              FutureBuilder(
                key: ValueKey(id),
                future: art,
                builder: (_, result) => result.data == null
                    ? const SizedBox.shrink()
                    : Image.memory(
                        result.data!,
                        cacheWidth: 420,
                        gaplessPlayback: true,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
              ),
            if (quality != null)
              Positioned(right: 5, top: 5, child: badge(quality.toUpperCase())),
            if (duration.inSeconds > 0) ...[
              Positioned(
                right: 5,
                bottom: 5,
                child: badge(
                  [
                    if (position != null && position.inSeconds > 0)
                      _time(position),
                    _time(duration),
                  ].join('/'),
                ),
              ),
              if (task.isDownloaded && position != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    minHeight: 2.5,
                    value: (position.inSeconds / duration.inSeconds).clamp(
                      0,
                      1,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Duration _duration(OfflineDownloadManifestEntry? entry) =>
      Duration(microseconds: (entry?.item.runtimeTicks ?? 0) ~/ 10);
  String _time(Duration value) =>
      value.toString().split('.').first.replaceFirst(RegExp('^0:'), '');
}
