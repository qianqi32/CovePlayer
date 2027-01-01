part of 'media_detail_page.dart';

extension _MediaDetailTechnical on _DetailContentState {
  Widget _cupertinoTechnicalSection(
    BuildContext context,
    MediaDetailInfoModel info,
  ) {
    if (info.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    final secondaryText = CoveCupertinoColors.secondaryText(context);
    final cardColor = dark
        ? Colors.black.withValues(alpha: 0.22)
        : Colors.black.withValues(alpha: 0.045);
    IconData iconForKind(MediaDetailInfoCardKind kind) => switch (kind) {
      MediaDetailInfoCardKind.video => cupertino.CupertinoIcons.videocam,
      MediaDetailInfoCardKind.audio => cupertino.CupertinoIcons.volume_up,
      MediaDetailInfoCardKind.subtitle =>
        cupertino.CupertinoIcons.captions_bubble,
    };

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      title: _cupertinoDetailSectionTitle(context, '媒体信息'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        if (info.cards.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < info.cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    SizedBox(
                      width: 236,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: cardColor,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    iconForKind(info.cards[i].kind),
                                    size: 16,
                                    color: primaryText.withValues(alpha: 0.88),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      info.cards[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: primaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (final field in info.cards[i].fields)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        field.$1,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: secondaryText,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          field.$2,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: primaryText.withValues(
                                              alpha: 0.88,
                                            ),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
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
                  ],
                ],
              ),
            ),
          ),
        if (info.footerLines.isNotEmpty) ...[
          if (info.cards.isNotEmpty) const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: cardColor,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(
                  info.footerLines.join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: primaryText.withValues(alpha: 0.86),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _cupertinoRemoteImage(BuildContext context, MediaImageRequest image) =>
      CovePosterImage(
        imageUrl: image.uri.toString(),
        httpHeaders: image.headers,
        cacheKey: image.cacheKey,
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.cover,
        placeholder: (_, _) =>
            ColoredBox(color: Colors.white.withValues(alpha: 0.06)),
        errorWidget: (_, _, _) => ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
          child: Icon(
            cupertino.CupertinoIcons.film,
            color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
        ),
      );

  List<CoveCupertinoAnchoredMenuItem<_CupertinoDetailMenuAction>>
  _cupertinoDetailMenuItems({
    String? searchLabel,
    required Future<void> Function()? downloadAction,
    required bool isBatchDownload,
    required PlaybackMediaSource? source,
  }) {
    final selectedEpisode = _cupertinoSelectedEpisode;
    final pendingEpisode =
        selectedEpisode != null && _cupertinoSelectedEpisodeDetail == null;
    final originalActionTarget =
        selectedEpisode == null || selectedEpisode.id == widget.detail?.id;
    final currentEngine = widget.playerEngine;
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final engineChildren = [
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineAutomatic,
        label: context.l10n.text('自动'),
        selected: currentEngine == PlayerEnginePreference.automatic,
        useCircleCheckmark: true,
      ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineMpv,
        label: 'MPV',
        selected: currentEngine == PlayerEnginePreference.mpv,
        useCircleCheckmark: true,
      ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineMdk,
        label: 'MDK',
        selected: currentEngine == PlayerEnginePreference.mdk,
        useCircleCheckmark: true,
      ),
      if (isAndroid)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.engineExo,
          label: 'EXO',
          selected: currentEngine == PlayerEnginePreference.exoPlayer,
          useCircleCheckmark: true,
        ),
    ];
    final hasRestart =
        !pendingEpisode &&
        (_cupertinoSelectedEpisodeDetail != null || onPlay != null);
    final hasTracks =
        source != null &&
        (source.selectableAudioTracks.length > 1 ||
            source.selectableSubtitleTracks.isNotEmpty);
    var separatedSecondarySection = false;
    bool nextNeedsSeparator() {
      if (separatedSecondarySection) return false;
      separatedSecondarySection = true;
      return true;
    }

    return [
      if (searchLabel != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.quickSearch,
          label: context.l10n.text(searchLabel),
          icon: cupertino.CupertinoIcons.search,
        ),
      if (widget.onSwitchRoute != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.switchRoute,
          label: context.l10n.text('切换线路'),
          icon: cupertino.CupertinoIcons.arrow_branch,
        ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.playerEngineMenu,
        label: context.l10n.text('播放引擎'),
        icon: cupertino.CupertinoIcons.gear,
        submenuTitle: context.l10n.text('播放引擎'),
        children: engineChildren,
      ),
      if (canTrackAnime(selectedEpisode ?? detail ?? widget.initialItem))
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.animeTracking,
          label: _trackingLabel,
          icon: cupertino.CupertinoIcons.arrow_2_circlepath,
        ),
      if (originalActionTarget && onCast != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.cast,
          label: context.l10n.text('投屏'),
          icon: cupertino.CupertinoIcons.tv,
        ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.refresh,
        label: context.l10n.text('刷新'),
        icon: cupertino.CupertinoIcons.refresh,
      ),
      if (hasRestart)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.restart,
          label: context.l10n.text('从头播放'),
          icon: cupertino.CupertinoIcons.arrow_counterclockwise,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (source != null && source.selectableAudioTracks.length > 1)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.audio,
          label: context.l10n.text('音轨'),
          icon: cupertino.CupertinoIcons.waveform,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (source != null && source.selectableSubtitleTracks.isNotEmpty)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.subtitle,
          label: context.l10n.text('字幕'),
          icon: cupertino.CupertinoIcons.captions_bubble,
          separatorBefore:
              !hasRestart && source.selectableAudioTracks.length <= 1
              ? nextNeedsSeparator()
              : false,
        ),
      if (source != null && source.selectableSubtitleTracks.length > 1)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.secondarySubtitle,
          label: context.l10n.text('副字幕'),
          icon: cupertino.CupertinoIcons.text_bubble,
        ),
      if (originalActionTarget && onExternalPlay != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.externalPlayer,
          label: context.l10n.text('外部播放器播放'),
          icon: cupertino.CupertinoIcons.play_rectangle,
          separatorBefore: hasTracks ? true : nextNeedsSeparator(),
        ),
      if (downloadAction != null &&
          (originalActionTarget || isBatchDownload) &&
          !isUpdatingOfflineDownload &&
          !isPreparingOfflineDownloadPlan)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.download,
          label: _offlineActionLabel(
            context.l10n,
            offlineDownload,
            isBatchDownload: isBatchDownload,
          ),
          icon: cupertino.CupertinoIcons.arrow_down_circle,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (!originalActionTarget && onOpenChild != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.openSelectedEpisode,
          label: context.l10n.text('打开所选分集详情'),
          icon: cupertino.CupertinoIcons.arrow_right_square,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (onHideFromResume != null && !isResumeHidden)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.hideFromResume,
          label: context.l10n.text('从继续观看中移除'),
          icon: cupertino.CupertinoIcons.clear_circled,
          separatorBefore: nextNeedsSeparator(),
        ),
    ];
  }

  Future<void> _showCupertinoDetailMenu(
    BuildContext anchorContext,
    List<CoveCupertinoAnchoredMenuItem<_CupertinoDetailMenuAction>> items,
    Future<void> Function()? downloadAction,
    PlaybackMediaSource? source,
    Future<void> Function() onQuickSearch,
  ) async {
    final targetId = _cupertinoSelectedEpisode?.id ?? widget.detail?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    final action =
        await showCoveCupertinoAnchoredMenu<_CupertinoDetailMenuAction>(
          context,
          anchorContext: anchorContext,
          barrierLabel: context.l10n.text('关闭更多操作'),
          items: items,
        );
    if (!mounted ||
        action == null ||
        server.id != serverId ||
        server.url != serverUrl ||
        (_cupertinoSelectedEpisode?.id ?? widget.detail?.id) != targetId) {
      return;
    }
    switch (action) {
      case _CupertinoDetailMenuAction.quickSearch:
        await onQuickSearch();
        break;
      case _CupertinoDetailMenuAction.animeTracking:
        await _openTracking(
          _cupertinoSelectedEpisode ?? detail ?? widget.initialItem,
        );
        break;
      case _CupertinoDetailMenuAction.switchRoute:
        await widget.onSwitchRoute?.call();
        break;
      case _CupertinoDetailMenuAction.playerEngineMenu:
        break;
      case _CupertinoDetailMenuAction.engineAutomatic:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.automatic);
        break;
      case _CupertinoDetailMenuAction.engineMpv:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.mpv);
        break;
      case _CupertinoDetailMenuAction.engineMdk:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.mdk);
        break;
      case _CupertinoDetailMenuAction.engineExo:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.exoPlayer);
        break;
      case _CupertinoDetailMenuAction.restart:
        final episode = _cupertinoSelectedEpisodeDetail;
        if (episode == null) {
          onPlay?.call(true);
        } else {
          await onPlayCupertinoDetail(episode, true);
        }
        break;
      case _CupertinoDetailMenuAction.refresh:
        onRetry();
        break;
      case _CupertinoDetailMenuAction.externalPlayer:
        await onExternalPlay?.call();
        break;
      case _CupertinoDetailMenuAction.cast:
        await onCast?.call();
        break;
      case _CupertinoDetailMenuAction.download:
        if (downloadAction != null) await downloadAction();
        break;
      case _CupertinoDetailMenuAction.hideFromResume:
        await onHideFromResume?.call();
        break;
      case _CupertinoDetailMenuAction.audio:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoAudioPicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.subtitle:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoSubtitlePicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.secondarySubtitle:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoSecondarySubtitlePicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.openSelectedEpisode:
        final episode = _cupertinoSelectedEpisode;
        if (episode != null && onOpenChild != null) {
          onOpenChild!(
            episode,
            playbackQueue: episodeQueue.isEmpty ? null : episodeQueue,
          );
        }
        break;
    }
  }
}
