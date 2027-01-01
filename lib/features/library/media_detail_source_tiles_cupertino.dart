part of 'media_detail_page.dart';

class _CupertinoSourceFilterButton extends StatelessWidget {
  const _CupertinoSourceFilterButton({
    required this.label,
    required this.active,
    required this.onPressed,
    this.toggle = false,
  });

  final String label;
  final bool active;
  final bool toggle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 34),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    color: active
        ? CoveCupertinoColors.selectionAccent(context)
        : cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context),
    borderRadius: BorderRadius.circular(19),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.text(label),
          style: CoveCupertinoTypography.body(context).copyWith(
            fontSize: 13,
            color: active
                ? Theme.of(context).colorScheme.onPrimary
                : CoveCupertinoColors.primaryText(context),
          ),
        ),
        if (!toggle) ...[
          const SizedBox(width: 4),
          Icon(
            cupertino.CupertinoIcons.chevron_down,
            size: 11,
            color: active
                ? Theme.of(context).colorScheme.onPrimary
                : CoveCupertinoColors.secondaryText(context),
          ),
        ],
      ],
    ),
  );
}

class _CupertinoOtherPlaybackSourceTile extends StatelessWidget {
  const _CupertinoOtherPlaybackSourceTile({
    required this.showBadges,
    required this.entry,
    required this.mediaSource,
    required this.isHighestBitrate,
    required this.isSelected,
    required this.onTap,
  });

  final OtherPlaybackSource entry;
  final PlaybackMediaSource? mediaSource;
  final bool showBadges;
  final bool isHighestBitrate;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final source = mediaSource;
    final sourceLabel = source?.label ?? context.l10n.text('自动协商');
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bestColor = dark ? const Color(0xFFFDE68A) : const Color(0xFF854D0E);
    final bestBackgroundColor = dark
        ? const Color(0xFF493411)
        : const Color(0xFFFEF3C7);
    final bitrateLabel = _bitrateLabel(source?.bitrate);
    final sizeLabel = source?.sizeBytes == null
        ? null
        : _mediaSourceSizeLabel(source!.sizeBytes!);
    final frameRate = source?.videoFrameRate;
    final metrics = <(IconData, String)>[
      if (source != null && !showBadges)
        (
          cupertino.CupertinoIcons.film,
          [_otherSourceResolution(source), ?source.videoCodec].join(' · '),
        ),
      if (bitrateLabel != null)
        (cupertino.CupertinoIcons.speedometer, bitrateLabel),
      if (frameRate != null && frameRate > 0 && frameRate.isFinite)
        (
          cupertino.CupertinoIcons.waveform_path_ecg,
          '${frameRate.toStringAsFixed(frameRate == frameRate.roundToDouble() ? 0 : 3)} fps',
        ),
      if (sizeLabel != null) (cupertino.CupertinoIcons.archivebox, sizeLabel),
    ];
    final semanticsLabel = [
      entry.server.displayName,
      sourceLabel,
      ...metrics.map((value) => value.$2),
      if (isSelected) context.l10n.text('当前'),
      if (isHighestBitrate) context.l10n.text('最高码率'),
    ].join(' · ');
    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel,
      child: cupertino.CupertinoButton(
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        pressedOpacity: .68,
        onPressed: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _OtherSourceServerIcon(server: entry.server, size: 24),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      entry.server.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.body(context)
                          .copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (isHighestBitrate) ...[
                    const SizedBox(width: 8),
                    _CupertinoSourceBadge(
                      label: context.l10n.text('最高码率'),
                      color: bestColor,
                      backgroundColor: bestBackgroundColor,
                    ),
                  ],
                  if (isSelected) ...[
                    const SizedBox(width: 8),
                    const CoveCupertinoSelectionBadge(size: 19),
                  ],
                ],
              ),
              if (showBadges && source != null) ...[
                const SizedBox(height: 6),
                MediaBadgeStrip(
                  source: source,
                  wrap: true,
                  height: 19,
                  fallback: Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      for (final label in source.specificationLabels)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: cupertino.CupertinoColors.tertiarySystemFill
                                .resolveFrom(context),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            label,
                            style: CoveCupertinoTypography.metadata(context),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (metrics.isNotEmpty) ...[
                const SizedBox(height: 7),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (final metric in metrics)
                      _CupertinoSourceMetric(icon: metric.$1, label: metric.$2),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Text(
                sourceLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CupertinoSourceMetric extends StatelessWidget {
  const _CupertinoSourceMetric({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 14,
        color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
      const SizedBox(width: 3),
      Text(label, style: CoveCupertinoTypography.metadata(context)),
    ],
  );
}

class _CupertinoSourceBadge extends StatelessWidget {
  const _CupertinoSourceBadge({
    required this.label,
    required this.color,
    this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: backgroundColor ?? color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: CoveCupertinoTypography.metadata(context)
            .copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
