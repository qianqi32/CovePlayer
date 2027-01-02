part of 'media_detail_page.dart';

extension _CupertinoSourcePlayback on _MediaDetailPageState {
  Future<void> _playCupertinoSource(
    _OtherPlaybackSourceSelection selection,
  ) async {
    if (_isStartingPlayback || _isResolvingPlayback) return;
    _updateState(() => _isStartingPlayback = true);
    final entry = selection.entry;
    final session = widget.sessionController;
    try {
      await startServerMediaPlayback(
        context,
        repository: _repository,
        preferences: widget.preferences,
        targetServer: entry.server,
        item: entry.item,
        mediaSourceId: selection.mediaSource?.id,
        session: session,
        onNegotiated: session == null
            ? null
            : (_) => unawaited(session.markOpened(entry.server)),
        onError: (message) {
          if (mounted) _showError(message);
        },
      );
    } finally {
      if (mounted) _updateState(() => _isStartingPlayback = false);
    }
  }
}

extension _MediaDetailSources on _DetailContentState {
  Widget _cupertinoSourceSection(
    BuildContext context,
    MediaDetail detail,
    PlaybackMediaSource? selectedSource,
  ) {
    final canOpenOtherSources =
        detail.isPlayable && onOpenCupertinoSources != null;
    final otherSources = <_VisibleOtherSource>[
      for (final entry
          in otherSourceSearchResult?.entries ?? const <OtherPlaybackSource>[])
        for (final source in entry.mediaSources)
          if (entry.server.id != server.id ||
              entry.item.id != detail.id ||
              detail.mediaVersions.every((version) => version.id != source.id))
            (entry: entry, source: source),
    ];
    final cards =
        <
          ({
            PlaybackMediaSource source,
            OtherPlaybackSource? otherSource,
            bool isCurrentServer,
            bool selected,
          })
        >[
          for (final version in detail.mediaVersions)
            (
              source: version,
              otherSource: null,
              isCurrentServer: true,
              selected: version.id == selectedSource?.id,
            ),
          for (final item in otherSources)
            (
              source: item.source!,
              otherSource: item.entry,
              isCurrentServer: false,
              selected: false,
            ),
        ];
    cards.sort((left, right) {
      if (left.selected != right.selected) return left.selected ? -1 : 1;
      final order =
          widget.preferences.playerUiPreferences.externalSearchServerIds;
      if (order.isNotEmpty) {
        final priority = order
            .indexOf(left.otherSource?.server.id ?? server.id)
            .compareTo(
              order.indexOf(right.otherSource?.server.id ?? server.id),
            );
        if (priority != 0) return priority;
      }
      final quality = comparePlaybackMediaSourceQuality(
        left.source,
        right.source,
      );
      if (quality != 0) return quality;
      if (left.isCurrentServer != right.isCurrentServer) {
        return left.isCurrentServer ? -1 : 1;
      }
      final leftServer =
          left.otherSource?.server.displayName ?? server.displayName;
      final rightServer =
          right.otherSource?.server.displayName ?? server.displayName;
      return leftServer.toLowerCase().compareTo(rightServer.toLowerCase());
    });
    final bestIndex = findBestPlaybackSourceIndex([
      for (final card in cards) card.source,
    ]);
    final searching = otherSourceSearchInProgress;
    final textScale = (MediaQuery.textScalerOf(context).scale(15) / 15).clamp(
      1.0,
      double.infinity,
    );
    final sourceCardHeight = 126.0 * textScale;
    final totalCount = cards.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _cupertinoDetailSectionTitle(context, '资源')),
            if (detail.mediaVersions.isNotEmpty || canOpenOtherSources)
              cupertino.CupertinoButton(
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                onPressed: onOpenCupertinoSources == null
                    ? null
                    : () => unawaited(onOpenCupertinoSources!.call(detail)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      totalCount > 1
                          ? '${context.l10n.text('查看全部')} ($totalCount)'
                          : context.l10n.text('筛选资源'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: CoveCupertinoColors.primaryText(context)
                            .withValues(alpha: 0.82),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      cupertino.CupertinoIcons.chevron_right,
                      size: 14,
                      color: CoveCupertinoColors.primaryText(context)
                          .withValues(alpha: 0.65),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (totalCount > 0)
          SizedBox(
            height: sourceCardHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gap = 12.0;
                final width = constraints.maxWidth;
                final columns = ((width + gap) / (154 * textScale + gap))
                    .floor()
                    .clamp(1, totalCount);
                final cardWidth = ((width + gap) / columns - gap).clamp(
                  0.0,
                  236.0 * textScale,
                );
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: totalCount,
                  separatorBuilder: (_, _) => const SizedBox(width: gap),
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    final source = card.source;
                    final isCurrentServer = card.isCurrentServer;
                    final otherSource = card.otherSource;
                    return SizedBox(
                      width: cardWidth,
                      child: cupertinoSourceCard(
                        context,
                        source,
                        resolvedServer: otherSource?.server ?? server,
                        resourceBadges: widget.resourceBadges,
                        isBest: bestIndex == index,
                        selected: card.selected,
                        onPressed: isStartingPlayback
                            ? null
                            : () {
                                if (isCurrentServer) {
                                  if (!card.selected) {
                                    onSelectVersion?.call(source);
                                  }
                                  unawaited(
                                    onPlayCupertinoDetail(detail, false),
                                  );
                                  return;
                                }
                                unawaited(
                                  onSelectOtherSource(
                                    _OtherPlaybackSourceSelection(
                                      entry: otherSource!,
                                      mediaSource: source,
                                    ),
                                  ),
                                );
                              },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        if (searching && otherSources.isEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const cupertino.CupertinoActivityIndicator(radius: 8),
              const SizedBox(width: 8),
              Text(
                '正在查找其他来源',
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ],
        if (otherSourceSearchFailed && otherSources.isEmpty) ...[
          const SizedBox(height: 10),
          Text('暂时无法查找其他来源', style: CoveCupertinoTypography.metadata(context)),
        ],
        const CoveCupertinoStatus(message: '当前版本暂无资源信息'),
      ],
    );
  }

  bool _isCurrentCupertinoSource(
    PlaybackMediaSource source,
    String? detailId,
    String serverId,
    String serverUrl,
  ) {
    if (!mounted ||
        server.id != serverId ||
        server.url != serverUrl ||
        (_cupertinoSelectedEpisode != null &&
            _cupertinoSelectedEpisodeDetail == null)) {
      return false;
    }
    final current = _cupertinoSelectedEpisodeDetail ?? detail;
    if (current?.id != detailId) return false;
    final versionId = selectedMediaSourceId;
    final activeSource =
        current?.mediaVersions
            .where((candidate) => candidate.id == versionId)
            .firstOrNull ??
        current?.mediaVersions.firstOrNull;
    return activeSource?.id == source.id;
  }

  Future<void> _showCupertinoVideoPicker(
    PlaybackMediaSource source,
    List<PlaybackMediaSource> versions,
    BuildContext anchor,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    final selected = await showPlaybackVersionMenu(anchor, versions, source.id);
    if (selected == null ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl) ||
        selected.id == selectedMediaSourceId) {
      return;
    }
    onSelectVersion?.call(selected);
  }

  Future<int?> _showTrackMenu(
    BuildContext anchor, {
    required Map<int, String> options,
    required int selected,
  }) => showCoveCupertinoAnchoredMenu<int>(
    context,
    anchorContext: anchor,
    barrierLabel: context.l10n.text('关闭选项'),
    items: [
      for (final option in options.entries)
        CoveCupertinoAnchoredMenuItem(
          value: option.key,
          label: option.value,
          labelLines: 3,
          selected: option.key == selected,
        ),
    ],
  );

  Future<void> _showCupertinoAudioPicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableAudioTracks;
    if (tracks.isEmpty && source.audioTracks.isEmpty) return;
    final options = <int, String>{
      -1: tracks.length == 1 ? '默认 · ${tracks.first.label}' : '服务端默认',
      if (tracks.length > 1)
        for (final track in tracks) track.index!: track.label
      else if (tracks.isEmpty)
        for (var i = 0; i < source.audioTracks.length; i++)
          -(10 + i): source.audioTracks[i].label,
    };
    final selected = await _showTrackMenu(
      anchorContext,
      options: options,
      selected: selectedAudioStreamIndex ?? -1,
    );
    if (selected == null ||
        selected < -1 ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    onSelectAudioTrack(
      selected == -1
          ? null
          : tracks.where((track) => track.index == selected).firstOrNull,
    );
  }

  Future<void> _showCupertinoSubtitlePicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableSubtitleTracks;
    final options = <int, String>{
      -1: tracks.isEmpty ? '无内嵌或外挂字幕' : '服务端默认',
      -2: '关闭字幕',
      for (final track in tracks) track.index!: track.label,
      if (tracks.length > 1) -99: '设置副字幕…',
    };
    final selected = await _showTrackMenu(
      anchorContext,
      options: options,
      selected: subtitleSelectionDisabled
          ? -2
          : selectedSubtitleStreamIndex ?? -1,
    );
    if (selected == null ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    if (selected == -99) {
      if (anchorContext.mounted) {
        await _showCupertinoSecondarySubtitlePicker(source, anchorContext);
      }
      return;
    }
    if (selected == -1) {
      onUseServerDefaultSubtitle();
    } else if (selected == -2) {
      onDisableSubtitle();
    } else {
      onSelectSubtitleTrack(
        tracks.where((track) => track.index == selected).firstOrNull,
      );
    }
  }

  Future<void> _showCupertinoSecondarySubtitlePicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableSubtitleTracks
        .where((track) => track.index != selectedSubtitleStreamIndex)
        .toList(growable: false);
    if (tracks.isEmpty) return;
    final options = <int, String>{
      -1: '不启用副字幕',
      for (final track in tracks) track.index!: track.label,
    };
    final selected = await _showTrackMenu(
      anchorContext,
      options: options,
      selected: selectedSecondarySubtitleStreamIndex ?? -1,
    );
    if (selected == null ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    onSelectSecondarySubtitleTrack(
      selected == -1
          ? null
          : tracks.where((track) => track.index == selected).firstOrNull,
    );
  }
}

Widget cupertinoSourceCard(
  BuildContext context,
  PlaybackMediaSource source, {
  required bool selected,
  required VoidCallback? onPressed,
  required Server resolvedServer,
  required bool resourceBadges,
  bool isBest = false,
  bool compact = false,
}) {
  final primaryText = CoveCupertinoColors.primaryText(context);
  final secondaryText = CoveCupertinoColors.secondaryText(context);

  final microTags = source.specificationLabels;
  if (source.audioTracks.firstOrNull?.codec?.trim().isNotEmpty != true &&
      source.container?.trim().isNotEmpty == true) {
    microTags.add(source.container!.trim().toUpperCase());
  }

  final sizeLabel = (source.sizeBytes ?? 0) > 0
      ? _mediaSourceSizeLabel(source.sizeBytes!)
      : null;
  final bitrateLabel = (source.bitrate ?? 0) > 0
      ? _technicalBitrateLabel(source.bitrate!)
      : null;
  final normalizedFps = normalizeVideoFrameRate(source.videoFrameRate);
  final fpsLabel = normalizedFps != null
      ? _DetailContentState._compactFpsLabel(normalizedFps)
      : null;

  return cupertinoResourceCard(
    context,
    selected: selected,
    compact: compact,
    onPressed: onPressed,
    label: microTags.isNotEmpty ? source.label : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Row(
          children: [
            _OtherSourceServerIcon(server: resolvedServer, size: 24),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                resolvedServer.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: primaryText,
                ),
              ),
            ),
            if (isBest) ...[
              const SizedBox(width: 6),
              DecoratedBox(
                decoration: const ShapeDecoration(
                  color: Color(0x2EFFC857),
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                  child: Text(
                    '★ 最佳',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      color: Color(0xFFFFD166),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 9),
        MediaBadgeStrip(
          source: source,
          enabled: resourceBadges,
          fadeTrailing: true,
          fallback: Text(
            [
              if (microTags.isEmpty && source.label.trim().isNotEmpty)
                source.label.trim(),
              ...microTags,
              ?fpsLabel,
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.caption2
                .of(context)
                .copyWith(color: primaryText),
          ),
        ),
        if (!compact) const Spacer(),
        if (compact) const SizedBox(height: 8),
        if (sizeLabel != null || bitrateLabel != null)
          Row(
            children: [
              if (sizeLabel != null) ...[
                Icon(
                  cupertino.CupertinoIcons.archivebox,
                  size: 12.5,
                  color: secondaryText,
                ),
                const SizedBox(width: 3.5),
                Text(
                  sizeLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: secondaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (sizeLabel != null && bitrateLabel != null)
                const SizedBox(width: 10),
              if (bitrateLabel != null) ...[
                Icon(
                  cupertino.CupertinoIcons.waveform,
                  size: 12.5,
                  color: secondaryText,
                ),
                const SizedBox(width: 3.5),
                Flexible(
                  child: Text(
                    bitrateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: secondaryText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    ),
  );
}
