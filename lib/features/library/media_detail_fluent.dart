part of 'media_detail_page.dart';

extension _MediaDetailFluent on _DetailContentState {
  Widget _buildFluentWindowsDetail(
    BuildContext context, {
    required MediaDetail? resolvedDetail,
    required Widget detailBody,
    required Widget? heroActions,
    required bool hasSeasonEpisodeBrowser,
    required Color backgroundColor,
    required String? ambientColorKey,
  }) => CoveWindowsFluentTheme(
    child: Builder(
      builder: (context) {
        final selectedSource = resolvedDetail?.mediaVersions
            .where((source) => source.id == selectedMediaSourceId)
            .firstOrNull;
        final effectiveSource =
            selectedSource ?? resolvedDetail?.mediaVersions.firstOrNull;
        final overview = resolvedDetail?.overview?.trim();
        final hasResume =
            resolvedDetail != null &&
            !isResumeHidden &&
            (resolvedDetail.hasResume ||
                resolvedDetail.playableItem?.hasResume == true);
        final compactHero = MediaQuery.heightOf(context) < 760;
        final heroHeight = (MediaQuery.heightOf(context) * .57)
            .clamp(380.0, 540.0)
            .toDouble();
        final ratingBadges = resolvedDetail == null
            ? const <CupertinoDetailRatingBadge>[]
            : _buildDetailRatingBadges(resolvedDetail);
        final brightness = Theme.of(context).brightness;
        final isDark = brightness == Brightness.dark;
        final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
        final ambientColor = _cinemaSurfaceColor;
        return ColoredBox(
          color: backgroundColor,
          child: CustomScrollView(
            key: const ValueKey('windows-detail-scroll'),
            slivers: [
              SliverToBoxAdapter(
                child: ConstrainedBox(
                  key: const ValueKey('windows-detail-hero'),
                  constraints: BoxConstraints(minHeight: heroHeight),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Positioned.fill(
                        child: resolvedDetail == null
                            ? _DetailHeroPlaceholder(
                                loading: state == _DetailLoadState.loading,
                              )
                            : _DetailHero(
                                server: server,
                                detail: resolvedDetail,
                                showLogo: false,
                                backgroundColor: backgroundColor,
                                onImageReady: ambientColorKey == null
                                    ? null
                                    : (provider) => unawaited(
                                        _resolveWindowsAmbientColor(
                                          ambientColorKey,
                                          provider,
                                        ),
                                      ),
                              ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.0, 0.24, 0.56, 0.86, 1.0],
                              colors: isDark
                                  ? [
                                      const Color(0x36000000),
                                      Colors.transparent,
                                      backgroundColor.withValues(alpha: .46),
                                      backgroundColor.withValues(alpha: .94),
                                      backgroundColor,
                                    ]
                                  : [
                                      backgroundColor.withValues(alpha: .20),
                                      backgroundColor.withValues(alpha: .68),
                                      backgroundColor.withValues(alpha: .88),
                                      backgroundColor.withValues(alpha: .94),
                                      backgroundColor,
                                    ],
                            ),
                          ),
                        ),
                      ),
                      if (ambientColor != null)
                        Positioned.fill(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(-0.78, -0.42),
                                radius: 1.15,
                                colors: [
                                  ambientColor.withValues(
                                    alpha: isDark ? 0.24 : 0.14,
                                  ),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (isDark)
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                stops: [0.0, 0.50, 1.0],
                                colors: [
                                  Color(0x88000000),
                                  Color(0x28000000),
                                  Color(0x00000000),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (context
                              .findAncestorWidgetOfExactType<
                                CoveWindowsContentNavigator
                              >() ==
                          null)
                        PositionedDirectional(
                          start: 24,
                          top: 16,
                          child: CoveWindowsGlassSurface(
                            borderRadius: BorderRadius.circular(999),
                            color: CoveWindowsFluentTokens.glassSurface(
                              Theme.of(context).brightness,
                            ),
                            borderColor:
                                CoveWindowsFluentTokens.cardBorderColor(
                                  Theme.of(context).brightness,
                                ),
                            blur: 16,
                            child: IconTheme.merge(
                              data: IconThemeData(
                                color:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? Colors.white
                                    : const Color(0xFF202020),
                              ),
                              child: _HeroActionButton(
                                key: const ValueKey('windows-detail-back'),
                                tooltip: context.l10n.text('返回'),
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                icon: const Icon(Icons.arrow_back_rounded),
                              ),
                            ),
                          ),
                        ),
                      PositionedDirectional(
                        end: 24,
                        top: 16,
                        child: CoveWindowsGlassSurface(
                          borderRadius: BorderRadius.circular(999),
                          color: CoveWindowsFluentTokens.glassSurface(
                            Theme.of(context).brightness,
                          ),
                          borderColor: CoveWindowsFluentTokens.cardBorderColor(
                            Theme.of(context).brightness,
                          ),
                          blur: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: IconTheme.merge(
                            data: IconThemeData(
                              color:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF202020),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasSeasonEpisodeBrowser) ...[
                                  _HeroActionButton(
                                    tooltip: _seasonEpisodeLayoutTooltip(
                                      context,
                                      isGrid:
                                          _seasonEpisodeLayout ==
                                          _SeasonEpisodeLayout.grid,
                                    ),
                                    onPressed: _toggleSeasonEpisodeLayout,
                                    icon: Icon(
                                      _seasonEpisodeLayout ==
                                              _SeasonEpisodeLayout.grid
                                          ? Icons.format_list_bulleted_rounded
                                          : Icons.grid_view_rounded,
                                    ),
                                  ),
                                ],
                                if (widget.onSwitchRoute != null) ...[
                                  _HeroActionButton(
                                    key: const ValueKey(
                                      'windows-detail-switch-route',
                                    ),
                                    tooltip: context.l10n.text('切换线路'),
                                    onPressed: () =>
                                        unawaited(widget.onSwitchRoute!()),
                                    icon: const Icon(Icons.alt_route_rounded),
                                  ),
                                ],
                                _WindowsDetailEngineMenuButton(
                                  selectedEngine: widget.playerEngine,
                                  onSelectEngine: widget.onSelectPlayerEngine,
                                ),
                                _HeroActionButton(
                                  key: const ValueKey('windows-detail-refresh'),
                                  tooltip: context.l10n.text('刷新'),
                                  onPressed: onRetry,
                                  icon: const Icon(Icons.refresh_rounded),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (resolvedDetail == null) SizedBox(height: heroHeight),
                      if (resolvedDetail == null &&
                          state == _DetailLoadState.loading)
                        PositionedDirectional(
                          start: 32,
                          end: 32,
                          bottom: 24,
                          child: Align(
                            alignment: AlignmentDirectional.bottomCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: _WindowsDetailHeroSkeleton(
                                fallbackColor: pageBg,
                              ),
                            ),
                          ),
                        )
                      else if (resolvedDetail != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(32, 64, 32, 24),
                          child: Align(
                            alignment: AlignmentDirectional.bottomCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final wideHero = constraints.maxWidth >= 680;
                                  final detailsColumn = Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _WindowsDetailLogoOrTitle(
                                        server: server,
                                        detail: resolvedDetail,
                                      ),
                                      if (ratingBadges.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        _WindowsDetailRatingsRow(
                                          badges: ratingBadges,
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      _WindowsDetailMetadata(
                                        detail: resolvedDetail,
                                        selectedSource: effectiveSource,
                                      ),
                                      if (!compactHero &&
                                          resolvedDetail
                                              .studios
                                              .isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${context.l10n.text('工作室')} · '
                                          '${resolvedDetail.studios.take(4).join(' · ')}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: fluent.FluentTheme.of(context)
                                              .typography
                                              .caption
                                              ?.copyWith(
                                                color:
                                                    fluent.FluentTheme.of(
                                                          context,
                                                        )
                                                        .resources
                                                        .textFillColorSecondary,
                                              ),
                                        ),
                                      ],
                                      if (overview != null &&
                                          overview.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          overview,
                                          maxLines: compactHero ? 2 : 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: fluent.FluentTheme.of(context)
                                              .typography
                                              .body
                                              ?.copyWith(
                                                color:
                                                    fluent.FluentTheme.of(
                                                          context,
                                                        )
                                                        .resources
                                                        .textFillColorSecondary,
                                              ),
                                        ),
                                      ],
                                      if (onPlay != null) ...[
                                        const SizedBox(height: 16),
                                        _WindowsDetailPlaybackControls(
                                          sources: resolvedDetail.mediaVersions,
                                          selectedSource: effectiveSource,
                                          selectedAudioStreamIndex:
                                              selectedAudioStreamIndex,
                                          selectedSubtitleStreamIndex:
                                              selectedSubtitleStreamIndex,
                                          selectedSecondarySubtitleStreamIndex:
                                              selectedSecondarySubtitleStreamIndex,
                                          subtitleSelectionDisabled:
                                              subtitleSelectionDisabled,
                                          isStartingPlayback:
                                              isStartingPlayback,
                                          hasResume: hasResume,
                                          onPlay: onPlay,
                                          onSelectSource: onSelectVersion,
                                          onSelectAudioTrack:
                                              onSelectAudioTrack,
                                          onSelectSubtitleTrack:
                                              onSelectSubtitleTrack,
                                          onUseServerDefaultSubtitle:
                                              onUseServerDefaultSubtitle,
                                          onDisableSubtitle: onDisableSubtitle,
                                          onSelectSecondarySubtitleTrack:
                                              onSelectSecondarySubtitleTrack,
                                        ),
                                      ],
                                      if (heroActions != null) ...[
                                        const SizedBox(height: 12),
                                        heroActions,
                                      ],
                                    ],
                                  );
                                  return wideHero
                                      ? Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            _WindowsDetailPosterCard(
                                              server: server,
                                              detail: resolvedDetail,
                                            ),
                                            const SizedBox(width: 24),
                                            Expanded(child: detailsColumn),
                                          ],
                                        )
                                      : detailsColumn;
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
                sliver: SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: detailBody,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
