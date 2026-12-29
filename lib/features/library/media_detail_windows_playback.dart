part of 'media_detail_page.dart';

class _WindowsDetailPlaybackControls extends StatelessWidget {
  const _WindowsDetailPlaybackControls({
    required this.sources,
    required this.engine,
    required this.selectEngine,
    required this.external,
    required this.actions,
    required this.match,
    required this.cast,
    required this.selectedSource,
    required this.selectedAudioStreamIndex,
    required this.selectedSubtitleStreamIndex,
    required this.selectedSecondarySubtitleStreamIndex,
    required this.subtitleSelectionDisabled,
    required this.isStartingPlayback,
    required this.hasResume,
    required this.onPlay,
    required this.onSelectSource,
    required this.onSelectAudioTrack,
    required this.onSelectSubtitleTrack,
    required this.onUseServerDefaultSubtitle,
    required this.onDisableSubtitle,
    required this.onSelectSecondarySubtitleTrack,
  });

  final List<PlaybackMediaSource> sources;
  final PlayerEnginePreference engine;
  final Future<void> Function(PlayerEnginePreference) selectEngine;
  final VoidCallback? external, match, cast;
  final Widget? actions;
  final PlaybackMediaSource? selectedSource;
  final int? selectedAudioStreamIndex;
  final int? selectedSubtitleStreamIndex;
  final int? selectedSecondarySubtitleStreamIndex;
  final bool subtitleSelectionDisabled;
  final bool isStartingPlayback;
  final bool hasResume;
  final ValueChanged<bool>? onPlay;
  final ValueChanged<PlaybackMediaSource>? onSelectSource;
  final ValueChanged<PlaybackMediaStream?> onSelectAudioTrack;
  final ValueChanged<PlaybackMediaStream?> onSelectSubtitleTrack;
  final VoidCallback onUseServerDefaultSubtitle;
  final VoidCallback onDisableSubtitle;
  final ValueChanged<PlaybackMediaStream?> onSelectSecondarySubtitleTrack;

  PlaybackMediaStream? _trackAt(List<PlaybackMediaStream> tracks, int? index) =>
      tracks.where((track) => track.index == index).firstOrNull;

  PlaybackMediaStream? _defaultTrack(List<PlaybackMediaStream> tracks) =>
      tracks.where((track) => track.isDefault).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final source = selectedSource;
    final audioTracks = source?.selectableAudioTracks ?? const [];
    final subtitleTracks = source?.selectableSubtitleTracks ?? const [];
    final audio = source == null
        ? null
        : _trackAt(audioTracks, selectedAudioStreamIndex) ??
              _defaultTrack(audioTracks);
    final subtitle = source == null || subtitleSelectionDisabled
        ? null
        : _trackAt(subtitleTracks, selectedSubtitleStreamIndex) ??
              _defaultTrack(subtitleTracks);
    final secondarySubtitle = source == null
        ? null
        : _trackAt(subtitleTracks, selectedSecondarySubtitleStreamIndex);
    final hasSecondarySubtitle = subtitleTracks.length > 1;
    final menuMaximumHeight = (MediaQuery.heightOf(context) * .6)
        .clamp(240.0, 520.0)
        .toDouble();
    final sourceLabel = source?.versionMenuLabel.title ?? text.text('自动选择');
    final sourceDetail = source == null
        ? text.text('播放时协商')
        : source.versionMenuLabel.detail ?? _sourceVideoSubtitle(source);

    final fluentTheme = fluent.FluentTheme.of(context);
    const primaryFill = Colors.white;
    const primaryHoverFill = Color(0xffeeeeee);
    const primarySecondaryFill = Colors.white;
    const primaryForeground = Colors.black;
    const primarySecondary = Colors.black54;
    return Column(
      mainAxisSize: MainAxisSize.min,
      key: const ValueKey('windows-detail-playback-controls'),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: fluent.SplitButton(
            key: const ValueKey('playback-source-choice'),
            enabled: onPlay != null && !isStartingPlayback,
            onInvoked: onPlay == null || isStartingPlayback
                ? null
                : () => onPlay!(false),
            secondaryBuilder: (context, showFlyout, flyoutController) =>
                fluent.HoverButton(
                  onPressed: onPlay == null || isStartingPlayback
                      ? null
                      : showFlyout,
                  builder: (context, states) => fluent.FlyoutTarget(
                    controller: flyoutController,
                    child: Container(
                      color: states.isHovered || flyoutController.isOpen
                          ? primaryHoverFill
                          : primarySecondaryFill,
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 10,
                      ),
                      alignment: Alignment.center,
                      child: AnimatedOpacity(
                        duration: fluentTheme.fastAnimationDuration,
                        opacity: flyoutController.isOpen ? 0.5 : 1,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: primaryForeground,
                        ),
                      ),
                    ),
                  ),
                ),
            flyout: CoveWindowsFluentTheme(
              child: fluent.MenuFlyout(
                items: [
                  fluent.MenuFlyoutItem(
                    text: const Text('从头播放'),
                    onPressed: () => onPlay?.call(true),
                  ),
                  for (final option in [
                    PlayerEnginePreference.mpv,
                    PlayerEnginePreference.mdk,
                  ])
                    fluent.MenuFlyoutItem(
                      text: Text(option.name.toUpperCase()),
                      selected: engine == option,
                      onPressed: () => selectEngine(option),
                    ),
                  if (external != null)
                    fluent.MenuFlyoutItem(
                      text: const Text('外部播放器'),
                      onPressed: external,
                    ),
                  if (cast != null)
                    fluent.MenuFlyoutItem(
                      text: const Text('投屏'),
                      onPressed: cast,
                    ),
                  for (final option in sources)
                    fluent.MenuFlyoutItem(
                      key: ValueKey('playback-source-choice-${option.id}'),
                      leading: const Icon(Icons.movie_outlined, size: 17),
                      text: Text(
                        [
                          option.versionMenuLabel.title,
                          ?option.versionMenuLabel.detail,
                        ].join('\n'),
                      ),
                      selected: option.id == source?.id,
                      onPressed: onSelectSource == null
                          ? null
                          : () => onSelectSource!(option),
                    ),
                ],
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: primaryFill),
              child: SizedBox(
                width: 196,
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      if (isStartingPlayback)
                        SizedBox.square(
                          dimension: 16,
                          child: fluent.ProgressRing(
                            strokeWidth: 2,
                            activeColor: primaryForeground,
                          ),
                        )
                      else
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 20,
                          color: primaryForeground,
                        ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              text.text(hasResume ? '继续播放' : '开始播放'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: fluentTheme.typography.bodyStrong
                                  ?.copyWith(color: primaryForeground),
                            ),
                            Text(
                              sourceDetail.isEmpty
                                  ? sourceLabel
                                  : '$sourceLabel · $sourceDetail',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: fluentTheme.typography.caption?.copyWith(
                                color: primarySecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        CoveDesktopGlassPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CinemaButton(
                Icons.history,
                '从头播放',
                isStartingPlayback ? null : () => onPlay?.call(true),
              ),
              ?actions,
              CoveMenuButton(
                maximumHeight: menuMaximumHeight,
                actions: [
                  for (final option in sources)
                    CoveMenuAction(
                      label: [
                        option.versionMenuLabel.title,
                        ?option.versionMenuLabel.detail,
                      ].join(' · '),
                      selected: option.id == source?.id,
                      onPressed: onSelectSource == null
                          ? null
                          : () => onSelectSource!(option),
                    ),
                ],
                builder: (context, open, active) => CinemaButton(
                  Icons.playlist_play_rounded,
                  '播放版本清单',
                  sources.isEmpty ? null : open,
                  selected: active,
                ),
              ),
              CinemaButton(Icons.manage_search, '匹配其他播放源', match),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveMenuButton(
              key: const ValueKey('windows-detail-tracks'),
              minimumWidth: 260,
              maximumHeight: menuMaximumHeight,
              actions: [
                CoveMenuAction(
                  label: '音轨 · 服务端默认',
                  selected: selectedAudioStreamIndex == null,
                  onPressed: () => onSelectAudioTrack(null),
                ),
                for (final option in audioTracks)
                  CoveMenuAction(
                    key: ValueKey('playback-audio-choice-${option.index}'),
                    label: option.label,
                    selected: option.index == selectedAudioStreamIndex,
                    onPressed: () => onSelectAudioTrack(option),
                  ),
                CoveMenuAction(
                  separatorBefore: true,
                  label: '字幕 · 服务端默认',
                  selected:
                      !subtitleSelectionDisabled &&
                      selectedSubtitleStreamIndex == null,
                  onPressed: onUseServerDefaultSubtitle,
                ),
                CoveMenuAction(
                  label: text.text('关闭'),
                  selected: subtitleSelectionDisabled,
                  onPressed: onDisableSubtitle,
                ),
                for (final option in subtitleTracks)
                  CoveMenuAction(
                    key: ValueKey('playback-subtitle-choice-${option.index}'),
                    label: option.label,
                    selected: option.index == selectedSubtitleStreamIndex,
                    onPressed: () => onSelectSubtitleTrack(option),
                  ),
                if (hasSecondarySubtitle) ...[
                  CoveMenuAction(
                    separatorBefore: true,
                    label: '副字幕 · 关闭',
                    selected: selectedSecondarySubtitleStreamIndex == null,
                    onPressed: () => onSelectSecondarySubtitleTrack(null),
                  ),
                  for (final option in subtitleTracks)
                    CoveMenuAction(
                      key: ValueKey(
                        'playback-secondary-subtitle-choice-${option.index}',
                      ),
                      label: option.label,
                      selected:
                          option.index == selectedSecondarySubtitleStreamIndex,
                      onPressed: option.index == subtitle?.index
                          ? null
                          : () => onSelectSecondarySubtitleTrack(option),
                    ),
                ],
              ],
              builder: (context, open, active) => Material(
                color: desktopSoftFill(context),
                borderRadius: BorderRadius.circular(28),
                child: InkWell(
                  onTap: open,
                  borderRadius: BorderRadius.circular(28),
                  child: SizedBox(
                    width: 208,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 3,
                              children: [
                                _trackSummary(
                                  'playback-audio-choice',
                                  Icons.headphones_rounded,
                                  audio?.label ?? text.text('服务端默认'),
                                ),
                                _trackSummary(
                                  'playback-subtitle-choice',
                                  Icons.closed_caption_outlined,
                                  subtitleSelectionDisabled
                                      ? text.text('关闭')
                                      : [
                                          subtitle?.label ??
                                              text.text(
                                                subtitleTracks.isEmpty
                                                    ? '无字幕'
                                                    : '服务端默认',
                                              ),
                                          ?secondarySubtitle?.label,
                                        ].join(' + '),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.expand_more, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            CinemaButton(
              Icons.info_outline,
              '媒体信息',
              () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(sourceLabel),
                  content: Text(
                    source == null
                        ? sourceDetail
                        : _sourceVideoSubtitle(source),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _trackSummary(String key, IconData icon, String label) => Row(
    key: ValueKey(key),
    children: [
      Icon(icon, size: 14),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    ],
  );
}
