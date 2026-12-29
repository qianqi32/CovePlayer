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
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _WindowsPlaybackSelector(
                  selectorKey: const ValueKey('playback-audio-choice'),
                  icon: Icons.headphones_rounded,
                  label: audio?.label ?? text.text('服务端默认'),
                  detail: audio?.description ?? text.text('音轨'),
                  enabled: audioTracks.isNotEmpty,
                  menuMaximumHeight: menuMaximumHeight,
                  actions: [
                    CoveMenuAction(
                      label: text.text('服务端默认'),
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
                  ],
                ),
                _WindowsPlaybackSelector(
                  selectorKey: const ValueKey('playback-subtitle-choice'),
                  icon: Icons.closed_caption_outlined,
                  label: subtitleSelectionDisabled
                      ? text.text('关闭')
                      : subtitle?.label ??
                            (subtitleTracks.isEmpty
                                ? text.text('无字幕')
                                : text.text('服务端默认')),
                  detail: subtitle?.description ?? text.text('字幕'),
                  enabled: subtitleTracks.isNotEmpty,
                  menuMaximumHeight: menuMaximumHeight,
                  actions: [
                    CoveMenuAction(
                      label: text.text('服务端默认'),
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
                        key: ValueKey(
                          'playback-subtitle-choice-${option.index}',
                        ),
                        label: option.label,
                        selected: option.index == selectedSubtitleStreamIndex,
                        onPressed: () => onSelectSubtitleTrack(option),
                      ),
                  ],
                ),
                if (hasSecondarySubtitle)
                  _WindowsPlaybackSelector(
                    selectorKey: const ValueKey(
                      'playback-secondary-subtitle-choice',
                    ),
                    icon: Icons.subtitles_outlined,
                    label: secondarySubtitle?.label ?? text.text('不启用副字幕'),
                    detail: text.text('副字幕'),
                    enabled: true,
                    menuMaximumHeight: menuMaximumHeight,
                    actions: [
                      CoveMenuAction(
                        label: text.text('不启用副字幕'),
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
                              option.index ==
                              selectedSecondarySubtitleStreamIndex,
                          onPressed: option.index == subtitle?.index
                              ? null
                              : () => onSelectSecondarySubtitleTrack(option),
                        ),
                    ],
                  ),
              ],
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
}

class _WindowsPlaybackSelector extends StatelessWidget {
  const _WindowsPlaybackSelector({
    required this.selectorKey,
    required this.icon,
    required this.label,
    required this.detail,
    required this.enabled,
    required this.menuMaximumHeight,
    required this.actions,
  });

  final Key selectorKey;
  final IconData icon;
  final String label;
  final String detail;
  final bool enabled;
  final double menuMaximumHeight;
  final List<CoveMenuAction> actions;

  @override
  Widget build(BuildContext context) => CoveMenuButton(
    key: selectorKey,
    minimumWidth: 280,
    maximumHeight: menuMaximumHeight,
    actions: actions,
    builder: (context, open, active) => Tooltip(
      message: detail,
      child: InkWell(
        onTap: enabled ? open : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 208,
          height: 34,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: CoveWindowsFluentTokens.glassSurface(
              Theme.of(context).brightness,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            spacing: 8,
            children: [
              Icon(icon, size: 16),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (enabled) const Icon(Icons.expand_more, size: 16),
            ],
          ),
        ),
      ),
    ),
  );
}
