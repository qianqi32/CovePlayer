part of 'player_page.dart';

extension _PlayerPageTimeline on _PlayerControlLayer {
  Widget _timeLabel(String label, TextStyle style, {bool end = false}) =>
      RollingDurationText(
        label,
        style: style,
        enabled:
            visible &&
            preferences.playerUiPreferences.rollingDurationDigits &&
            preferences.motionPreference != AppMotionPreference.reduced,
        isSeeking: seeking,
        textAlign: end ? TextAlign.end : TextAlign.start,
      );

  Widget _buildTimeline(BuildContext context, {bool referenceTouch = false}) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _buildTouchTimeline(context);
    }
    const trackHeight = 3.5;
    final windows = isWindowsDesktop;
    final text = context.l10n;
    final currentLabel = clock(Duration(milliseconds: position.round()));
    final totalLabel = maximum > 0
        ? clock(Duration(milliseconds: maximum.round()))
        : text.text('总时长未知');
    final timeStyle = TextStyle(
      color: windows ? Colors.white.withValues(alpha: 0.90) : Colors.white,
      fontSize: referenceTouch ? 10 : 12,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        SizedBox(
          width: referenceTouch
              ? 32
              : windows
              ? 76
              : 50,
          child: _timeLabel(currentLabel, timeStyle),
        ),
        Expanded(
          child: maximum > 0
              ? Semantics(
                  label: text.text('播放进度'),
                  value: '$currentLabel / $totalLabel',
                  child: windows
                      ? _WindowsPlayerInteractiveTimeline(
                          position: position,
                          maximum: maximum,
                          bufferedPosition: bufferedPosition,
                          canSeek: canSeek,
                          clock: clock,
                          danmakuHeatmap: danmakuHeatmap,
                          danmakuHeatmapStyle: preferences
                              .playerUiPreferences
                              .danmakuHeatmapStyle,
                          timelineChapters: timelineChapters,
                          onSeekStart: onSeekStart,
                          onSeekChanged: onSeekChanged,
                          onSeekEnd: onSeekEnd,
                          onSelectTimelinePosition: onSelectTimelinePosition,
                          onLoadHoverThumbnail: onLoadHoverThumbnail,
                        )
                      : SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: trackHeight,
                            activeTrackColor: _videoAccent(context),
                            inactiveTrackColor: Colors.white.withValues(
                              alpha: 0.22,
                            ),
                            secondaryActiveTrackColor: Colors.white.withValues(
                              alpha: 0.36,
                            ),
                            thumbColor: _videoAccent(context),
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: referenceTouch ? 2 : 6,
                            ),
                            overlayColor: Colors.white24,
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                          ),
                          child: SizedBox(
                            height: referenceTouch ? 28 : null,
                            child: Stack(
                              fit: StackFit.passthrough,
                              children: [
                                if (danmakuHeatmap.isNotEmpty)
                                  Positioned.fill(
                                    left: 12,
                                    right: 12,
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _DanmakuHeatmapPainter(
                                          values: danmakuHeatmap,
                                          trackHeight: trackHeight,
                                          style: preferences
                                              .playerUiPreferences
                                              .danmakuHeatmapStyle,
                                        ),
                                      ),
                                    ),
                                  ),
                                Slider(
                                  value: position,
                                  max: maximum,
                                  secondaryTrackValue: bufferedPosition,
                                  onChangeStart: canSeek
                                      ? (_) => onSeekStart()
                                      : null,
                                  onChanged: canSeek ? onSeekChanged : null,
                                  onChangeEnd: canSeek ? onSeekEnd : null,
                                ),
                                if (timelineChapters.isNotEmpty)
                                  Positioned.fill(
                                    child: _TimelineChapterMarkers(
                                      chapters: timelineChapters,
                                      position: position,
                                      maximum: maximum,
                                      onSelect: onSelectTimelinePosition,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                )
              : Semantics(
                  label: text.text('播放进度'),
                  value: text.text('总时长未知，正在加载'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: LinearProgressIndicator(
                      color: Colors.white70,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
        ),
        SizedBox(
          width: referenceTouch
              ? 32
              : windows
              ? 76
              : 50,
          child: windows && maximum > 0
              ? _RemainingTime(
                  total: totalLabel,
                  remaining: clock(
                    Duration(
                      milliseconds: (maximum - position)
                          .clamp(0, maximum)
                          .round(),
                    ),
                  ),
                  style: timeStyle,
                )
              : _timeLabel(totalLabel, timeStyle, end: true),
        ),
      ],
    );
  }

  Widget _buildTouchTimeline(BuildContext context) {
    const trackHeight = 4.0;
    final text = context.l10n;
    final currentLabel = clock(Duration(milliseconds: position.round()));
    final totalLabel = maximum > 0
        ? clock(Duration(milliseconds: maximum.round()))
        : text.text('总时长未知');
    final timeStyle = CoveTextStyle.footnote
        .of(context)
        .copyWith(
          color: Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    final motionDuration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 600),
      reduced: Duration.zero,
    );
    final animate =
        motionDuration != Duration.zero && visible && playing && !seeking;
    return Row(
      children: [
        _timeLabel(currentLabel, timeStyle),
        const SizedBox(width: 4),
        Expanded(
          child: maximum > 0
              ? Semantics(
                  label: text.text('播放进度'),
                  value: '$currentLabel / $totalLabel',
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: trackHeight,
                      trackShape: const _PlayerTouchTimelineTrackShape(),
                      activeTrackColor: _videoAccent(context),
                      inactiveTrackColor: Colors.white24,
                      secondaryActiveTrackColor: Colors.white38,
                      disabledActiveTrackColor: Colors.white70,
                      disabledInactiveTrackColor: Colors.white24,
                      disabledSecondaryActiveTrackColor: Colors.white38,
                      thumbShape: SliderComponentShape.noThumb,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 16,
                      ),
                      overlayColor: Colors.white24,
                    ),
                    child: SizedBox(
                      height: 44,
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          if (danmakuHeatmap.isNotEmpty)
                            Positioned.fill(
                              left: 4,
                              right: 4,
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _DanmakuHeatmapPainter(
                                    values: danmakuHeatmap,
                                    trackHeight: trackHeight,
                                    style: preferences
                                        .playerUiPreferences
                                        .danmakuHeatmapStyle,
                                  ),
                                ),
                              ),
                            ),
                          _PlayerTouchSlider(
                            position: position,
                            maximum: maximum,
                            bufferedPosition: bufferedPosition,
                            speed: speed,
                            animate: animate,
                            duration: motionDuration,
                            onSeekStart: canSeek ? onSeekStart : null,
                            onSeekChanged: canSeek ? onSeekChanged : null,
                            onSeekEnd: canSeek ? onSeekEnd : null,
                          ),
                          if (timelineChapters.isNotEmpty)
                            Positioned.fill(
                              left: 4,
                              right: 4,
                              child: _TimelineChapterMarkers(
                                chapters: timelineChapters,
                                position: position,
                                maximum: maximum,
                                onSelect: onSelectTimelinePosition,
                                neutral: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : Semantics(
                  label: text.text('播放进度'),
                  value: text.text('总时长未知，正在加载'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: LinearProgressIndicator(
                      color: Colors.white70,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width * .22).clamp(
              56.0,
              120.0,
            ),
          ),
          child: _timeLabel(totalLabel, timeStyle, end: true),
        ),
      ],
    );
  }

  String _speedLabel(double value) =>
      '${value == value.roundToDouble() ? value.toStringAsFixed(0) : value}x';

  Future<T> _withControlPanel<T>(Future<T> Function() showPanel) async {
    onPanelVisibilityChanged(true);
    try {
      return await showPanel();
    } finally {
      onPanelVisibilityChanged(false);
    }
  }
}
