part of 'player_page.dart';

class _WindowsPlayerInteractiveTimeline extends StatefulWidget {
  const _WindowsPlayerInteractiveTimeline({
    required this.position,
    required this.maximum,
    required this.bufferedPosition,
    required this.canSeek,
    required this.clock,
    required this.danmakuHeatmap,
    required this.danmakuHeatmapStyle,
    required this.timelineChapters,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onSelectTimelinePosition,
    this.onLoadHoverThumbnail,
  });

  final double position;
  final double maximum;
  final double bufferedPosition;
  final bool canSeek;
  final String Function(Duration) clock;
  final List<double> danmakuHeatmap;
  final DanmakuHeatmapStyle danmakuHeatmapStyle;
  final List<PlayerTimelineChapter> timelineChapters;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final ValueChanged<Duration> onSelectTimelinePosition;
  final Future<Uint8List?> Function(Duration, bool Function())?
  onLoadHoverThumbnail;

  @override
  State<_WindowsPlayerInteractiveTimeline> createState() =>
      _WindowsPlayerInteractiveTimelineState();
}

class _WindowsPlayerInteractiveTimelineState
    extends State<_WindowsPlayerInteractiveTimeline> {
  double? _hoverLocalX;
  Timer? _thumbnailTimer;
  Uint8List? _hoverThumbnail;
  int _hoverGeneration = 0;

  @override
  void didUpdateWidget(covariant _WindowsPlayerInteractiveTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onLoadHoverThumbnail == null) {
      _cancelHoverThumbnail();
      _hoverThumbnail = null;
    }
  }

  @override
  void dispose() {
    _cancelHoverThumbnail();
    super.dispose();
  }

  void _cancelHoverThumbnail() {
    _thumbnailTimer?.cancel();
    _thumbnailTimer = null;
    _hoverGeneration++;
  }

  void _scheduleHoverThumbnail(Duration hoverDuration) {
    final loader = widget.onLoadHoverThumbnail;
    _cancelHoverThumbnail();
    if (loader == null) return;
    final generation = _hoverGeneration;
    bool isCurrent() =>
        mounted && _hoverLocalX != null && generation == _hoverGeneration;
    _thumbnailTimer = Timer(const Duration(milliseconds: 80), () async {
      try {
        final bytes = await loader(hoverDuration, isCurrent);
        if (!isCurrent()) return;
        setState(() => _hoverThumbnail = bytes);
      } on Object {
        // Hover preview frames are optional enhancements.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hovered = _hoverLocalX != null && widget.maximum > 0;
    final trackHeight = hovered ? 4.0 : 2.0;
    final thumbRadius = hovered ? 7.0 : 5.5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const inset = 12.0;
        final usable = (width - inset * 2).clamp(1.0, double.infinity);
        Duration durationForLocalX(double localX) {
          final ratio = ((localX - inset) / usable).clamp(0.0, 1.0);
          return Duration(milliseconds: (widget.maximum * ratio).round());
        }

        final hoverDuration = _hoverLocalX == null
            ? Duration.zero
            : durationForLocalX(_hoverLocalX!);
        final hoverChapter = hovered
            ? activePlayerTimelineChapter(
                widget.timelineChapters,
                hoverDuration,
              )
            : null;
        final hasThumbnail = _hoverThumbnail != null;
        final halfWidth = hasThumbnail ? 90.0 : 72.0;
        final previewWidth = halfWidth * 2;
        final previewX = _hoverLocalX == null
            ? 0.0
            : (_hoverLocalX! - halfWidth).clamp(
                0.0,
                (width - previewWidth).clamp(0.0, width),
              );

        return MouseRegion(
          onHover: (event) {
            final localX = event.localPosition.dx;
            setState(() => _hoverLocalX = localX);
            if (widget.maximum > 0 && widget.onLoadHoverThumbnail != null) {
              _scheduleHoverThumbnail(durationForLocalX(localX));
            }
          },
          onExit: (_) {
            _cancelHoverThumbnail();
            setState(() {
              _hoverLocalX = null;
              _hoverThumbnail = null;
            });
          },
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: trackHeight,
              activeTrackColor: Theme.of(context).colorScheme.primary,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
              secondaryActiveTrackColor: Colors.white.withValues(alpha: 0.36),
              thumbColor: Theme.of(context).colorScheme.primary,
              thumbShape: RoundSliderThumbShape(
                enabledThumbRadius: thumbRadius,
              ),
              overlayColor: Colors.white24,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (hovered)
                  Positioned(
                    left: previewX,
                    top: hasThumbnail ? -142 : -42,
                    child: IgnorePointer(
                      child: CoveWindowsGlassSurface(
                        key: const ValueKey(
                          'windows-player-timeline-hover-preview',
                        ),
                        color: const Color(0xE818181B),
                        borderColor: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                        blur: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_hoverThumbnail != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.memory(
                                  _hoverThumbnail!,
                                  width: 160,
                                  height: 90,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hoverChapter != null) ...[
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 160,
                                    ),
                                    child: Text(
                                      hoverChapter.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  widget.clock(hoverDuration),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (widget.danmakuHeatmap.isNotEmpty)
                  Positioned.fill(
                    left: 12,
                    right: 12,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _DanmakuHeatmapPainter(
                          values: widget.danmakuHeatmap,
                          trackHeight: trackHeight,
                          style: widget.danmakuHeatmapStyle,
                        ),
                      ),
                    ),
                  ),
                Slider(
                  value: widget.position,
                  max: widget.maximum,
                  secondaryTrackValue: widget.bufferedPosition,
                  onChangeStart: widget.canSeek
                      ? (_) => widget.onSeekStart()
                      : null,
                  onChanged: widget.canSeek ? widget.onSeekChanged : null,
                  onChangeEnd: widget.canSeek ? widget.onSeekEnd : null,
                ),
                if (widget.timelineChapters.isNotEmpty)
                  Positioned.fill(
                    child: _TimelineChapterMarkers(
                      chapters: widget.timelineChapters,
                      position: widget.position,
                      maximum: widget.maximum,
                      onSelect: widget.onSelectTimelinePosition,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
