part of 'media_detail_page.dart';

class _WindowsResources extends StatefulWidget {
  const _WindowsResources({
    super.key,
    required this.actions,
    required this.server,
    required this.detail,
    required this.selected,
    required this.audio,
    required this.subtitle,
    required this.disabled,
    required this.others,
    required this.select,
    required this.playOther,
    required this.search,
    required this.searching,
    required this.failed,
  });
  final Widget actions;
  final Server server;
  final MediaDetail detail;
  final PlaybackMediaSource? selected;
  final int? audio, subtitle;
  final bool disabled;
  final List<OtherPlaybackSource> others;
  final ValueChanged<PlaybackMediaSource>? select;
  final ValueChanged<_OtherPlaybackSourceSelection> playOther;
  final VoidCallback? search;
  final bool searching, failed;
  @override
  State<_WindowsResources> createState() => _WindowsResourcesState();
}

class _WindowsResourcesState extends State<_WindowsResources> {
  String? _resolution;
  String? _quality(PlaybackMediaSource? source) =>
      _sourceTechnicalBadges(source)
          .where((b) => const {'4K', '2K', '1080P', '720P'}.contains(b))
          .firstOrNull;
  @override
  Widget build(BuildContext context) {
    final own = OtherPlaybackSource(
      server: widget.server,
      item: widget.detail.playableItem ?? widget.detail,
      mediaSources: widget.detail.mediaVersions,
    );
    final options = <_VisibleOtherSource>[
      for (final entry in [own, ...widget.others])
        if (entry == own ||
            entry.server.id != own.server.id ||
            entry.item.id != own.item.id) ...[
          if (entry.mediaSources.isEmpty) (entry: entry, source: null),
          for (final source in entry.mediaSources)
            (entry: entry, source: source),
        ],
    ];
    options.sort((a, b) {
      if (a.source == null) return b.source == null ? 0 : 1;
      if (b.source == null) return -1;
      return comparePlaybackMediaSourceQuality(a.source!, b.source!);
    });
    final qualities = options
        .map((v) => _quality(v.source))
        .whereType<String>()
        .toSet();
    final filter = qualities.contains(_resolution) ? _resolution : null;
    final visible = options
        .where((v) => filter == null || filter == _quality(v.source))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('资源', style: Theme.of(context).textTheme.titleLarge),
                  for (final value in [null, ...qualities])
                    CoveDesktopPill(
                      selected: filter == value,
                      onPressed: () => setState(() => _resolution = value),
                      child: Text(value ?? '全部'),
                    ),
                  if (widget.searching)
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (widget.search != null)
                    TextButton(
                      onPressed: widget.search,
                      child: Text(widget.failed ? '匹配失败，重新搜索' : '查找其他来源'),
                    ),
                ],
              ),
            ),
            widget.actions,
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 126,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: visible.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _card(
              visible[i],
              visible[i].entry == own,
              visible[i] == options.first,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (widget.selected case final source?)
          CoveDesktopSurface(
            child: Wrap(
              spacing: 22,
              runSpacing: 8,
              children: [
                Text('当前版本 · ${source.label}'),
                if (widget.detail.genres.isNotEmpty)
                  Text(widget.detail.genres.join(' / ')),
                if (widget.detail.officialRating case final rating?
                    when rating.isNotEmpty)
                  Text(rating),
                Wrap(
                  key: const ValueKey('windows-detail-tech-badges'),
                  spacing: 8,
                  children: [
                    for (final badge in _sourceTechnicalBadges(source))
                      Text(badge),
                  ],
                ),
                Text(
                  '音轨 · ${_track(source.selectableAudioTracks, widget.audio)}',
                ),
                Text(
                  '字幕 · ${widget.disabled ? '关闭' : _track(source.selectableSubtitleTracks, widget.subtitle)}',
                ),
                if (widget.detail.dateCreated case final date?)
                  Text('入库 · ${date.toLocal().toString().split(' ').first}'),
              ],
            ),
          ),
        const SizedBox(height: 18),
      ],
    );
  }

  String _track(List<PlaybackMediaStream> tracks, int? id) =>
      tracks
          .where((t) => id == null ? t.isDefault : t.index == id)
          .firstOrNull
          ?.label ??
      '服务端默认';
  Widget _card(_VisibleOtherSource option, bool local, bool best) {
    final source = option.source;
    final entry = option.entry;
    final active = local && source?.id == widget.selected?.id;
    return SizedBox(
      width: 286,
      child: CoveDesktopSurface(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: local
                ? (source == null ? null : () => widget.select?.call(source))
                : () => widget.playOther(
                    _OtherPlaybackSourceSelection(
                      entry: entry,
                      mediaSource: source,
                    ),
                  ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      if (best)
                        const Icon(Icons.workspace_premium_outlined, size: 18),
                      Expanded(
                        child: Text(
                          entry.server.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (entry.mediaSources.length > 1) ...[
                        const Icon(Icons.layers_outlined, size: 16),
                        Text(entry.mediaSources.length.toString()),
                      ],
                      if (active) const Icon(Icons.check_circle, size: 17),
                    ],
                  ),
                  Text(
                    [
                      ..._sourceTechnicalBadges(source),
                      ?source?.container?.toUpperCase(),
                    ].join('  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    source == null
                        ? entry.item.title
                        : [
                            if (source.bitrate != null)
                              ?_bitrateLabel(source.bitrate),
                            if (source.videoFrameRate != null)
                              '${source.videoFrameRate} fps',
                            if (source.sizeBytes != null)
                              _mediaSourceSizeLabel(source.sizeBytes!),
                            source.versionMenuLabel.title,
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
