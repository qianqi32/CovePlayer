part of 'media_detail_page.dart';

class _WindowsDetailHeroSkeleton extends StatelessWidget {
  const _WindowsDetailHeroSkeleton({required this.fallbackColor});

  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final block = CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 180,
          height: 270,
          decoration: BoxDecoration(
            color: block,
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 260,
                height: 36,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 320,
                height: 18,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 480,
                height: 44,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 196,
                    height: 52,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 180,
                    height: 52,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

List<String> _sourceTechnicalBadges(PlaybackMediaSource? source) {
  if (source == null) return const [];
  final badges = <String>[];

  final width = source.width ?? 0;
  final height = source.height ?? 0;
  if (width >= 3800 || height >= 2000) {
    badges.add('4K');
  } else if (width >= 2400 || height >= 1400) {
    badges.add('2K');
  } else if (width >= 1800 || height >= 1000) {
    badges.add('1080P');
  } else if (width >= 1200 || height >= 700) {
    badges.add('720P');
  }

  final hdrRaw = '${source.videoRangeType ?? ''} ${source.videoRange ?? ''}'
      .trim()
      .toLowerCase();
  if (hdrRaw.contains('dovi') || hdrRaw.contains('dolby')) {
    badges.add('Dolby Vision');
  } else if (hdrRaw.contains('hdr10+')) {
    badges.add('HDR10+');
  } else if (hdrRaw.contains('hdr10')) {
    badges.add('HDR10');
  } else if (hdrRaw.contains('hlg')) {
    badges.add('HLG');
  } else if (hdrRaw.contains('hdr')) {
    badges.add('HDR');
  }

  final codec = source.videoCodec?.trim().toUpperCase();
  if (codec != null && codec.isNotEmpty) {
    badges.add(codec == 'H265' ? 'HEVC' : codec);
  }
  return badges;
}

class _DetailBreadcrumbs extends StatelessWidget {
  const _DetailBreadcrumbs({required this.items, required this.onOpen});

  final List<MediaItem> items;
  final _OpenMediaChild? onOpen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          CoveButton(
            tone: CoveButtonTone.text,
            onPressed: onOpen == null ? null : () => onOpen!(items[index]),
            child: Text(
              items[index].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    ),
  );
}

class _WindowsDetailLogoOrTitle extends StatefulWidget {
  const _WindowsDetailLogoOrTitle({required this.server, required this.detail});

  final Server server;
  final MediaDetail detail;

  @override
  State<_WindowsDetailLogoOrTitle> createState() =>
      _WindowsDetailLogoOrTitleState();
}

class _WindowsDetailLogoOrTitleState extends State<_WindowsDetailLogoOrTitle> {
  var _logoFailed = false;

  @override
  void didUpdateWidget(covariant _WindowsDetailLogoOrTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.id != widget.detail.id ||
        oldWidget.detail.logoImageTag != widget.detail.logoImageTag) {
      _logoFailed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final style = CoveCupertinoGeneralScope.maybeOf(context)?.detailTitleStyle;
    final hasLogo =
        style != DetailTitleStyle.textOnly &&
        !_logoFailed &&
        widget.detail.logoImageTag != null &&
        widget.detail.logoImageTag!.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!hasLogo) {
      return Text(
        widget.detail.name,
        key: const ValueKey('windows-detail-title'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: fluentTheme.typography.titleLarge?.copyWith(
          fontSize: 42,
          height: 1.12,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          shadows: isDark
              ? const [
                  Shadow(
                    color: Color(0x70000000),
                    blurRadius: 14,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
      );
    }
    final imageServer = widget.detail.imageBaseUrl == null
        ? widget.server
        : widget.server.copyWith(url: widget.detail.imageBaseUrl);
    final logo = MediaImageRequest.logo(
      imageServer,
      widget.detail,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 74, maxWidth: 380),
          child: CovePosterImage(
            key: const ValueKey('windows-detail-logo'),
            imageUrl: logo.uri.toString(),
            httpHeaders: logo.headers,
            cacheKey: logo.cacheKey,
            cacheManager: CoveImageCacheManager.instance,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            errorWidget: (_, _, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_logoFailed) {
                  setState(() => _logoFailed = true);
                }
              });
              return const SizedBox.shrink();
            },
          ),
        ),
        if (style != DetailTitleStyle.logoOnly) const SizedBox(height: 6),
        if (style != DetailTitleStyle.logoOnly)
          Text(
            widget.detail.name,
            key: const ValueKey('windows-detail-title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: fluentTheme.typography.subtitle?.copyWith(
              color: fluentTheme.resources.textFillColorSecondary,
            ),
          ),
      ],
    );
  }
}

class _WindowsDetailRatingsRow extends StatelessWidget {
  const _WindowsDetailRatingsRow({required this.badges});

  final List<CupertinoDetailRatingBadge> badges;

  String _providerKey(CupertinoRatingSource source) => switch (source) {
    CupertinoRatingSource.tmdb => 'tmdb',
    CupertinoRatingSource.imdb => 'imdb',
    CupertinoRatingSource.rottenTomatoes => 'rottentomatoes',
    CupertinoRatingSource.douban => 'douban',
    CupertinoRatingSource.tvdb => 'tvdb',
    CupertinoRatingSource.trakt => 'trakt',
    CupertinoRatingSource.letterboxd => 'letterboxd',
  };

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    final fluentTheme = fluent.FluentTheme.of(context);
    return Wrap(
      key: const ValueKey('windows-detail-ratings'),
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final badge in badges)
          _WindowsDetailRatingChip(
            providerKey: _providerKey(badge.source),
            value: badge.value,
            onTap: badge.onTap,
            textStyle: fluentTheme.typography.bodyStrong?.copyWith(
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

class _WindowsDetailRatingChip extends StatelessWidget {
  const _WindowsDetailRatingChip({
    required this.providerKey,
    required this.value,
    required this.onTap,
    required this.textStyle,
  });

  final String providerKey;
  final String? value;
  final VoidCallback? onTap;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MediaBrandIcon(providerKey: providerKey, size: 16),
        if (value?.trim().isNotEmpty == true) ...[
          const SizedBox(width: 6),
          Text(value!.trim(), style: textStyle),
        ],
      ],
    );
    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: inner,
      );
    }
    return fluent.HoverButton(
      onPressed: onTap,
      builder: (context, states) => DecoratedBox(
        decoration: BoxDecoration(
          color: states.isHovered
              ? fluentTheme.resources.subtleFillColorSecondary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(
            CoveWindowsFluentTokens.controlRadius,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: inner,
        ),
      ),
    );
  }
}

class _WindowsDetailEngineMenuButton extends StatelessWidget {
  const _WindowsDetailEngineMenuButton({
    required this.selectedEngine,
    required this.onSelectEngine,
  });

  final PlayerEnginePreference selectedEngine;
  final Future<void> Function(PlayerEnginePreference engine) onSelectEngine;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final label = switch (selectedEngine) {
      PlayerEnginePreference.automatic => text.text('自动'),
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.exoPlayer => 'EXO',
    };
    return CoveMenuButton(
      key: const ValueKey('windows-detail-player-engine'),
      minimumWidth: 168,
      actions: [
        CoveMenuAction(
          label: text.text('自动'),
          selected: selectedEngine == PlayerEnginePreference.automatic,
          onPressed: () =>
              unawaited(onSelectEngine(PlayerEnginePreference.automatic)),
        ),
        CoveMenuAction(
          label: 'MPV',
          selected: selectedEngine == PlayerEnginePreference.mpv,
          onPressed: () =>
              unawaited(onSelectEngine(PlayerEnginePreference.mpv)),
        ),
        CoveMenuAction(
          label: 'MDK',
          selected: selectedEngine == PlayerEnginePreference.mdk,
          onPressed: () =>
              unawaited(onSelectEngine(PlayerEnginePreference.mdk)),
        ),
      ],
      builder: (context, open, _) => _HeroActionButton(
        tooltip: '${text.text('播放引擎')}：$label',
        onPressed: open,
        icon: const Icon(Icons.tune_rounded),
      ),
    );
  }
}

class _WindowsDetailLinksSection extends StatelessWidget {
  const _WindowsDetailLinksSection({required this.links});

  final List<MediaDetailLinkItem> links;

  @override
  Widget build(BuildContext context) {
    if (links.isEmpty) return const SizedBox.shrink();
    final fluentTheme = fluent.FluentTheme.of(context);
    return Column(
      key: const ValueKey('windows-detail-links'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.text('外部链接'), style: fluentTheme.typography.subtitle),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final link in links)
              CoveDesktopPill(
                key: ValueKey('windows-detail-link-${link.providerKey}'),
                onPressed: () => unawaited(
                  launchUrl(link.uri, mode: LaunchMode.externalApplication),
                ),
                child: Text(
                  link.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _WindowsDetailMediaInfoSection extends StatelessWidget {
  const _WindowsDetailMediaInfoSection({required this.info});

  final MediaDetailInfoModel info;

  @override
  Widget build(BuildContext context) {
    if (info.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('windows-detail-media-info'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.text('媒体信息'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        CoveDesktopSurface(
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final card in info.cards) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 100,
                        child: Text(
                          card.title,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Expanded(
                        child: Wrap(
                          spacing: 24,
                          runSpacing: 8,
                          children: [
                            for (final field in card.fields)
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${field.$1}  ',
                                      style: TextStyle(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    TextSpan(
                                      text: field.$2,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (card != info.cards.last || info.footerLines.isNotEmpty)
                  Divider(
                    height: 1,
                    thickness: .5,
                    color: desktopSoftFill(context),
                  ),
              ],
              for (final line in info.footerLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SelectableText(line, style: theme.textTheme.bodySmall),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
