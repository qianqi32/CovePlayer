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
  const CoveResumeTime({
    super.key,
    this.server,
    required this.item,
    required this.onResume,
  });
  final Server? server;
  final MediaItem item;
  final VoidCallback? onResume;

  static const _timeStyle = TextStyle(
    fontSize: 11.5,
    height: 1.1,
    color: CupertinoColors.white,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
  );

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
    final source = server;
    final logo = source == null
        ? null
        : MediaImageRequest.bestLogo(
            source,
            item,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    final last = resumeLastPlayedLabel(context.l10n, item.lastPlayedAt);
    return Positioned.fill(
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: FractionallySizedBox(
                alignment: Alignment.bottomCenter,
                heightFactor: .58,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, .45, 1],
                      colors: [
                        Color(0x00000000),
                        Color(0x38000000),
                        Color(0xCC000000),
                      ],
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
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (logo != null)
                      IgnorePointer(
                        child: SizedBox(
                          width: (width + 20) * .56,
                          height: CoveCupertinoLayout.isAndroidPad(context)
                              ? 32
                              : 28,
                          child: CovePosterImage(
                            imageUrl: logo.uri.toString(),
                            httpHeaders: logo.headers,
                            cacheKey: logo.cacheKey,
                            cacheManager: CoveImageCacheManager.instance,
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomLeft,
                            placeholder: (_, _) => const SizedBox.shrink(),
                            errorWidget: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    _progressRow(width, last),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressRow(double width, String? last) {
    final duration = item.runtimeTicks ?? 0;
    if (width < 140) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(width: 140, child: _progressRow(140, last)),
      );
    }
    final barWidth = (width * .28).clamp(44.0, 62.0).toDouble();
    final clockWidth =
        width - 23 - barWidth - (last == null ? 0 : width * .38 + 6);
    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onResume,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  CupertinoIcons.play_fill,
                  size: 11,
                  color: CupertinoColors.white,
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: barWidth,
                  height: 4.5,
                  child: LinearProgressIndicator(
                    borderRadius: BorderRadius.circular(999),
                    value: duration > 0
                        ? ((item.resumeTicks ?? 0) / duration).clamp(0.0, 1.0)
                        : 0,
                    color: CupertinoColors.white,
                    backgroundColor: const Color(0x59FFFFFF),
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: clockWidth),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _time(item.resumeTicks ?? 0),
                      style: _timeStyle,
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        if (last != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width * .38),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  last,
                  maxLines: 1,
                  style: _timeStyle.copyWith(
                    color: const Color(0xEBFFFFFF),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
      ],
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
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoMediaImage(
            server: server,
            item: item,
            landscape: true,
            borderRadius: BorderRadius.zero,
          ),
          CoveResumeTime(server: server, item: item, onResume: onResume),
        ],
      ),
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
