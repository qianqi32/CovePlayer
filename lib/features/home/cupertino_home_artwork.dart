part of 'cupertino_home_components.dart';

class CupertinoArtworkPlaceholder extends StatelessWidget {
  const CupertinoArtworkPlaceholder({super.key, this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final base = CupertinoColors.tertiarySystemFill.resolveFrom(context);
    final highlight = CupertinoColors.secondarySystemFill.resolveFrom(context);
    if (icon != null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.onSurfaceVariant
                  .withValues(alpha: .12),
              highlight,
              Theme.of(context).colorScheme.onSurfaceVariant
                  .withValues(alpha: .06),
            ],
          ),
        ),
        child: const SizedBox.expand(),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1.0, end: 1.0),
      duration: DeviceCapabilities.prefersReducedEffects
          ? Duration.zero
          : CoveMotion.duration(
              context,
              standard: const Duration(milliseconds: 950),
              reduced: Duration.zero,
            ),
      builder: (context, offset, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(offset - 1, -.25),
            end: Alignment(offset + 1, .25),
            colors: [base, highlight, base],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class CoveCupertinoMediaImage extends StatelessWidget {
  const CoveCupertinoMediaImage({
    super.key,
    required this.server,
    required this.item,
    this.landscape = false,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.posterRadius),
    ),
    this.onImageProvider,
  });
  final Server server;
  final MediaItem item;
  final bool landscape;
  final BorderRadius borderRadius;
  final ValueChanged<ImageProvider>? onImageProvider;
  @override
  Widget build(BuildContext context) {
    final unplayedCount =
        item.isSeries &&
            AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context)
        ? item.unplayedItemCount
        : null;
    final playedSeries =
        item.isSeries &&
        AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context) &&
        item.isPlayed &&
        (unplayedCount == null || unplayedCount == 0);
    final rating =
        !landscape && AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? item.rating
        : null;
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final image = MediaImageRequest.bestAvailable(
      server,
      item,
      landscape: landscape,
      role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
      quality: quality,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final logicalWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : (landscape ? 320.0 : CoveCupertinoTokens.posterCardWidth);
        final cacheWidth =
            (logicalWidth * MediaQuery.devicePixelRatioOf(context))
                .ceil()
                .clamp(128, landscape ? 960 : 540);
        return ClipRSuperellipse(
          borderRadius: borderRadius,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              CovePosterImage(
                imageUrl: image.uri.toString(),
                memCacheWidth: cacheWidth,
                httpHeaders: image.headers,
                cacheKey: image.cacheKey,
                cacheManager: CoveImageCacheManager.instance,
                fit: BoxFit.cover,
                fadeOutDuration: Duration.zero,
                imageBuilder: (context, provider) {
                  onImageProvider?.call(provider);
                  return Image(
                    image: provider,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  );
                },
                placeholder: (_, _) => const CupertinoArtworkPlaceholder(),
                errorWidget: (_, _, _) => CupertinoArtworkPlaceholder(
                  icon: item.isFolder
                      ? CupertinoIcons.folder_fill
                      : CupertinoIcons.photo,
                ),
              ),
              if (!landscape && unplayedCount != null && unplayedCount > 0)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: _CupertinoPosterBadge(
                    label: '未看 $unplayedCount 集',
                    value: '$unplayedCount',
                  ),
                )
              else if (!landscape && playedSeries)
                const PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: _CupertinoPosterBadge(label: '已看', value: '✓'),
                ),
              if (rating != null)
                PositionedDirectional(
                  bottom: 8,
                  end: 6,
                  child: _CupertinoPosterBadge(
                    label: '评分 ${rating.toStringAsFixed(1)}',
                    value: rating.toStringAsFixed(1),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String? resumeLastPlayedLabel(
  CoveLocalizations l10n,
  DateTime? played, {
  DateTime? now,
}) {
  if (played == null) return null;
  final date = played.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final age = current.difference(date);
  if (age.inMinutes < 1) return l10n.text('刚刚');
  if (age.inHours < 1) return l10n.format('{n} 分钟前', {'n': age.inMinutes});
  if (age.inHours < 24) return l10n.format('{n} 小时前', {'n': age.inHours});
  final days = DateTime.utc(
    current.year,
    current.month,
    current.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  if (days <= 1) return l10n.text('昨天');
  if (days < 7) return l10n.format('{n} 天前', {'n': days});
  if (date.year != current.year) {
    return '${date.year}/${date.month}/${date.day}';
  }
  return l10n.isEnglish
      ? '${date.month}/${date.day}'
      : '${date.month}月${date.day}日';
}

class CoveResumeTime extends StatelessWidget {
  const CoveResumeTime({super.key, required this.item, required this.onResume});

  final MediaItem item;
  final VoidCallback? onResume;

  String _time(int ticks) {
    final seconds = ticks > 0 ? ticks ~/ 10000000 : 0;
    final hours = seconds ~/ 3600;
    final minutes = (seconds ~/ 60 % 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return hours > 0
        ? '$hours:$minutes:$remainder'
        : '${seconds ~/ 60}:$remainder';
  }

  @override
  Widget build(BuildContext context) {
    final duration = item.runtimeTicks ?? 0;
    final position = _time(item.resumeTicks ?? 0);
    final last = resumeLastPlayedLabel(context.l10n, item.lastPlayedAt);
    return Positioned.fill(
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: FractionallySizedBox(
                alignment: Alignment.bottomCenter,
                heightFactor: .43,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xB8000000)],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 8,
            child: DefaultTextStyle(
              style: const TextStyle(
                fontSize: 11,
                height: 1.1,
                color: CupertinoColors.white,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onResume,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(
                            children: [
                              const Icon(
                                CupertinoIcons.play_fill,
                                size: 10,
                                color: CupertinoColors.white,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: LinearProgressIndicator(
                                  minHeight: 3.5,
                                  borderRadius: BorderRadius.circular(999),
                                  value: duration > 0
                                      ? ((item.resumeTicks ?? 0) / duration)
                                            .clamp(0.0, 1.0)
                                      : 0,
                                  color: CupertinoColors.white,
                                  backgroundColor: const Color(0x59FFFFFF),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      box.maxWidth *
                                      (last == null ? 0.55 : 0.32),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(position, maxLines: 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (last != null) ...[
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * .39,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(last, maxLines: 1),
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
    );
  }
}

class CoveCupertinoResumeArtwork extends StatelessWidget {
  const CoveCupertinoResumeArtwork({
    super.key,
    required this.server,
    required this.item,
    this.onResume,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CoveCupertinoMediaImage(server: server, item: item, landscape: true),
        CoveResumeTime(item: item, onResume: onResume),
      ],
    );
  }
}

class _CupertinoPosterBadge extends StatelessWidget {
  const _CupertinoPosterBadge({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.text(label),
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: const Color(0x8A000000),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(
            value,
            style: const TextStyle(
              color: CupertinoColors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              height: 1.1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ),
  );
}
