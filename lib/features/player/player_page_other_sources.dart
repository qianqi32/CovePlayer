part of 'player_page.dart';

typedef _PlayerOtherSourceChoice = ({
  OtherPlaybackSource entry,
  PlaybackMediaSource source,
});

typedef _PreviousPlaybackSource = ({
  Server server,
  List<MediaItem> queue,
  int index,
  Duration position,
  String mediaSourceId,
});

extension _PlayerPageOtherSources on _PlayerPageState {
  Future<void> _restorePreviousPlaybackSource() async {
    final previous = _previousPlaybackSource;
    if (previous == null) return;
    await _switchTo(
      previous.index,
      queue: previous.queue,
      server: previous.server,
      mediaSourceId: previous.mediaSourceId.isEmpty
          ? null
          : previous.mediaSourceId,
      startPosition: previous.position,
      recoveringSource: true,
    );
  }

  List<Server> get _otherPlaybackServers => externalSearchScope(
    (widget.sessionController?.servers ?? const <Server>[]).where(
      (server) => server.id != _activeServer.id,
    ),
    widget.preferences.playerUiPreferences,
  );

  Future<void> _showOtherPlaybackSources() async {
    final item = _currentItem;
    final servers = _otherPlaybackServers;
    if (item == null ||
        (servers.isEmpty && _target.mediaSources.length < 2) ||
        _switchingItem ||
        _refreshingStream) {
      return;
    }
    final run = _playbackRuns.run;
    final terms = item.type == 'Episode'
        ? [if (item.seriesName?.trim().isNotEmpty == true) item.seriesName!]
        : [item.name];
    final stream = _repository.searchOtherPlaybackSources(
      servers,
      reference: item,
      titleTerms: terms,
    );
    final selected = await _withPlayerControlPanel(
      () => showGeneralDialog<_PlayerOtherSourceChoice>(
        context: context,
        barrierDismissible: true,
        barrierLabel: context.l10n.text('关闭其他播放源'),
        barrierColor: const Color(0x66000000),
        pageBuilder: (dialogContext, _, _) => _PlayerOtherSourcesPanel(
          showBadges: widget.preferences.playerUiPreferences.resourceBadges,
          stream: stream,
          currentServer: _activeServer,
          currentItem: item,
          currentSources: _target.mediaSources,
          selectedSourceId: _target.mediaSourceId,
        ),
      ),
    );
    if (selected == null ||
        !mounted ||
        _isLeaving ||
        run != _playbackRuns.run) {
      return;
    }
    if (selected.entry.server.id == _activeServer.id &&
        selected.entry.item.id == _target.itemId) {
      await _selectPlaybackMediaSource(selected.source);
      return;
    }
    final destination = selected.entry.item;
    final position = await _versionPosition(
      selected.source.runtimeTicks ?? destination.runtimeTicks,
    );
    if (position == null || !mounted || run != _playbackRuns.run) return;
    var queue = [destination];
    if (destination.type == 'Episode') {
      try {
        final episodes = await _repository.episodeQueue(
          selected.entry.server,
          destination,
        );
        if (episodes.any((episode) => episode.id == destination.id)) {
          queue = episodes;
        }
      } on Object {
        if (!mounted || run != _playbackRuns.run) return;
        showCoveFeedback(context, context.l10n.text('无法加载分集列表，仅播放当前集'));
      }
    }
    if (!mounted || _isLeaving || run != _playbackRuns.run) return;
    await _switchTo(
      queue.indexWhere((episode) => episode.id == destination.id),
      queue: queue,
      server: selected.entry.server,
      mediaSourceId: selected.source.id,
      startPosition: position == Duration.zero ? position : _position,
    );
  }
}

class _PlayerOtherSourcesPanel extends StatelessWidget {
  const _PlayerOtherSourcesPanel({
    required this.showBadges,
    required this.stream,
    required this.currentServer,
    required this.currentItem,
    required this.currentSources,
    required this.selectedSourceId,
  });

  final bool showBadges;
  final Stream<OtherPlaybackSourceSearchResult> stream;
  final Server currentServer;
  final MediaItem currentItem;
  final List<PlaybackMediaSource> currentSources;
  final String selectedSourceId;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: StreamBuilder<OtherPlaybackSourceSearchResult>(
            stream: stream,
            builder: (context, snapshot) {
              final choices = <_PlayerOtherSourceChoice>[
                for (final source in currentSources)
                  (
                    entry: OtherPlaybackSource(
                      server: currentServer,
                      item: currentItem,
                      mediaSources: currentSources,
                    ),
                    source: source,
                  ),
              ];
              final seen = {
                for (final choice in choices)
                  '${choice.entry.server.id}:${choice.entry.item.id}:${choice.source.id}',
              };
              for (final entry
                  in snapshot.data?.entries ?? const <OtherPlaybackSource>[]) {
                for (final source in entry.mediaSources) {
                  if (seen.add(
                    '${entry.server.id}:${entry.item.id}:${source.id}',
                  )) {
                    choices.add((entry: entry, source: source));
                  }
                }
              }
              final searching =
                  snapshot.connectionState != ConnectionState.done &&
                  snapshot.data?.isComplete != true &&
                  !snapshot.hasError;
              final status = snapshot.hasError
                  ? context.l10n.text('搜索其他服务器失败')
                  : searching
                  ? context.l10n.text('正在查找其他服务器')
                  : snapshot.data?.totalServers == 0
                  ? context.l10n.text('当前服务器版本')
                  : snapshot.data?.unavailableServers ==
                            snapshot.data?.totalServers &&
                        snapshot.data?.totalServers != 0
                  ? context.l10n.text('其他服务器不可用')
                  : snapshot.data?.unavailableServers != 0
                  ? context.l10n.text('部分服务器不可用')
                  : choices.length == currentSources.length
                  ? context.l10n.text('未找到其他服务器版本')
                  : null;
              // PP2:底部源对比卡——每源一行,单源自然退化为单行卡,不造假多源。
              final viewport = MediaQuery.sizeOf(context);
              final apple = _isCupertinoAndroidPlayer(context);
              return ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: apple ? 720 : 640,
                  maxHeight:
                      viewport.height *
                      (apple && viewport.height > viewport.width ? .65 : .5),
                ),
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(CoveCorner.xl),
                  child: ColoredBox(
                    color: apple
                        ? const Color(0xF20F1012)
                        : const Color(0xF0151517),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (apple)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        context.l10n.text('其他服务器版本'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (status != null) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          status,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white60,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (searching)
                                  const SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.6,
                                      color: Colors.white70,
                                    ),
                                  ),
                                _PlayerOverlayIconButton(
                                  tooltip: context.l10n.text('关闭'),
                                  icon: Icons.close_rounded,
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ],
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    status ?? context.l10n.text('其他服务器版本'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (searching) ...[
                                  const SizedBox(width: 8),
                                  const SizedBox(
                                    width: 11,
                                    height: 11,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.6,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                            itemCount: choices.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final choice = choices[index];
                              final selected =
                                  choice.entry.server.id == currentServer.id &&
                                  choice.entry.item.id == currentItem.id &&
                                  choice.source.id == selectedSourceId;
                              return _PlayerOtherSourceRowCard(
                                showBadges: showBadges,
                                choice: choice,
                                selected: selected,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// PP2:单源行卡——源名(主文案)+动态范围徽章+音轨/字幕计数+体积+码率,
/// 左→右一行排布;当前源白框 2dp 高亮,同 PP3 当前集画法(前景层描边,
/// 否则会被卡底色盖住)。缺动态范围判定/体积/码率就留空对应位,不编造。
class _PlayerOtherSourceRowCard extends StatelessWidget {
  const _PlayerOtherSourceRowCard({
    required this.showBadges,
    required this.choice,
    required this.selected,
  });

  final bool showBadges;
  final _PlayerOtherSourceChoice choice;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final source = choice.source;
    final range = _playerDynamicRangeBadgeLabel(source.videoRange);
    if (_isCupertinoAndroidPlayer(context)) {
      return _buildCupertinoCard(
        context,
        showBadges ? source.specificationLabels : const [],
      );
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(CoveCorner.sm),
          side: BorderSide(
            color: selected ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(CoveCorner.sm),
        child: ColoredBox(
          color: Colors.white.withValues(alpha: selected ? .10 : .05),
          child: InkWell(
            borderRadius: BorderRadius.circular(CoveCorner.sm),
            onTap: () => Navigator.of(context).pop(choice),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  _PlayerSourceServerIcon(
                    server: choice.entry.server,
                    size: 20,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          source.label.startsWith('版本 ')
                              ? choice.entry.item.title
                              : source.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        if (showBadges)
                          MediaBadgeStrip(source: source, onDark: true),
                      ],
                    ),
                  ),
                  if (range != null) ...[
                    const SizedBox(width: 8),
                    _PlayerDynamicRangeBadge(label: range),
                  ],
                  const SizedBox(width: 10),
                  _PlayerOtherSourceTrackCount(
                    icon: Icons.audiotrack_rounded,
                    count: source.audioTracks.length,
                  ),
                  const SizedBox(width: 8),
                  _PlayerOtherSourceTrackCount(
                    icon: Icons.subtitles_outlined,
                    count: source.subtitleTracks.length,
                  ),
                  const SizedBox(width: 12),
                  // 固定宽右对齐的体积/码率列,各行横向可比;缺值留空。
                  _PlayerOtherSourceMetric(
                    text: _playerFileSizeLabel(source.sizeBytes),
                    width: 58,
                  ),
                  const SizedBox(width: 8),
                  _PlayerOtherSourceMetric(
                    text: _playerBitrateLabel(source.bitrate),
                    width: 74,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCupertinoCard(BuildContext context, List<String> labels) {
    final source = choice.source;
    final serverName = choice.entry.server.displayName.trim();
    final sourceLabel = source.label.trim();
    final title = sourceLabel.isEmpty || sourceLabel.startsWith('版本 ')
        ? choice.entry.item.title
        : sourceLabel;
    final size = _playerFileSizeLabel(source.sizeBytes);
    final bitrate = _playerBitrateLabel(source.bitrate);
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: selected ? .11 : .05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? Colors.white70
                : Colors.white.withValues(alpha: .06),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).pop(choice),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: _PlayerSourceServerIcon(
                          server: choice.entry.server,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (serverName.isNotEmpty) ...[
                              Text(
                                serverName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                            ],
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 8),
                        const CoveCupertinoSelectionBadge(size: 19),
                      ],
                    ],
                  ),
                  if (showBadges) ...[
                    const SizedBox(height: 7),
                    MediaBadgeStrip(
                      source: source,
                      height: 19,
                      onDark: true,
                      wrap: true,
                      fallback: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final label in labels)
                            _PlayerDynamicRangeBadge(label: label),
                        ],
                      ),
                    ),
                  ],
                  if (source.audioTracks.isNotEmpty ||
                      source.subtitleTracks.isNotEmpty ||
                      size != null ||
                      bitrate != null) ...[
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (source.audioTracks.isNotEmpty)
                          Semantics(
                            label:
                                '${context.l10n.text('音轨')} ${source.audioTracks.length}',
                            excludeSemantics: true,
                            child: _PlayerOtherSourceTrackCount(
                              icon: Icons.audiotrack_rounded,
                              count: source.audioTracks.length,
                            ),
                          ),
                        if (source.subtitleTracks.isNotEmpty)
                          Semantics(
                            label:
                                '${context.l10n.text('字幕')} ${source.subtitleTracks.length}',
                            excludeSemantics: true,
                            child: _PlayerOtherSourceTrackCount(
                              icon: Icons.subtitles_outlined,
                              count: source.subtitleTracks.length,
                            ),
                          ),
                        if (size != null) _cupertinoSourceMetric(size),
                        if (bitrate != null) _cupertinoSourceMetric(bitrate),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cupertinoSourceMetric(String value) => Text(
    value,
    style: const TextStyle(
      color: Colors.white70,
      fontSize: 11,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );
}

/// PP2:动态范围胶囊徽章,画法同 [_PlayerSourceBadge] 的超椭圆小 pill。
class _PlayerDynamicRangeBadge extends StatelessWidget {
  const _PlayerDynamicRangeBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: ShapeDecoration(
      color: Colors.white.withValues(alpha: .14),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(CoveCorner.full),
      ),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        height: 1,
        letterSpacing: .3,
      ),
    ),
  );
}

class _PlayerOtherSourceTrackCount extends StatelessWidget {
  const _PlayerOtherSourceTrackCount({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: Colors.white54),
      const SizedBox(width: 3),
      Text(
        '$count',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 11,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// 固定宽右对齐的度量列;缺值显示空,各行的体积/码率仍按列对齐。
class _PlayerOtherSourceMetric extends StatelessWidget {
  const _PlayerOtherSourceMetric({required this.text, required this.width});

  final String? text;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Text(
      text ?? '',
      maxLines: 1,
      textAlign: TextAlign.right,
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 11,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

/// PP2:动态范围徽章文案——只把服务器已给的 videoRange 判定归并成
/// SDR/HDR/DV 等短标签;缺判定或无法识别就返回 null 不显示,不编造。
String? _playerDynamicRangeBadgeLabel(String? videoRange) {
  final value = videoRange?.trim();
  if (value == null || value.isEmpty) return null;
  final normalized = value.toLowerCase();
  if (normalized == 'dv' ||
      normalized.contains('dovi') ||
      normalized.contains('dolby')) {
    return 'DV';
  }
  if (normalized.contains('hdr10+') || normalized.contains('hdr10plus')) {
    return 'HDR10+';
  }
  if (normalized.contains('hlg')) return 'HLG';
  if (normalized.contains('hdr10')) return 'HDR10';
  if (normalized.contains('hdr')) return 'HDR';
  if (normalized == 'sdr') return 'SDR';
  return null;
}

String? _playerFileSizeLabel(int? sizeBytes) {
  if (sizeBytes == null || sizeBytes <= 0) return null;
  if (sizeBytes >= 1024 * 1024 * 1024) {
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
  return '${(sizeBytes / (1024 * 1024)).round()} MB';
}

String? _playerBitrateLabel(int? bitrate) {
  if (bitrate == null || bitrate <= 0) return null;
  if (bitrate >= 1000000) {
    final megabits = bitrate / 1000000;
    final digits = megabits == megabits.roundToDouble() ? 0 : 1;
    return '${megabits.toStringAsFixed(digits)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

class _PlayerSourceServerIcon extends StatelessWidget {
  const _PlayerSourceServerIcon({required this.server, required this.size});

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim();
    final fallback = ServerKindIcon(server.kind, size: size, fit: BoxFit.cover);
    if (icon == null || icon.isEmpty) return fallback;
    final image = icon.startsWith('asset:')
        ? Image.asset(
            icon.substring('asset:'.length),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : CovePosterImage(
            imageUrl: icon,
            httpHeaders: ServerIconCache.headersFor(server, icon),
            cacheKey: ServerIconCache.keyFor(icon),
            cacheManager: CoveImageCacheManager.instance,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => fallback,
          );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(4),
      child: image,
    );
  }
}
