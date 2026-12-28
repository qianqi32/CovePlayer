part of 'media_detail_page.dart';

extension _MediaDetailPrimaryActions on _DetailContentState {
  Widget _cupertinoNavigationAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool onMedia,
    required VoidCallback? onPressed,
  }) {
    final foreground = onMedia
        ? cupertino.CupertinoColors.white
        : cupertino.CupertinoColors.label.resolveFrom(context);
    return CoveCupertinoFloatingSurface(
      shape: BoxShape.circle,
      style: onMedia
          ? CoveCupertinoFloatingSurfaceStyle.onMedia
          : CoveCupertinoFloatingSurfaceStyle.neutral,
      child: SizedBox.square(
        dimension: CoveCupertinoTokens.controlSize,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            padding: EdgeInsets.zero,
            color: foreground,
            disabledColor: foreground.withValues(alpha: .35),
            icon: Icon(icon, size: 19),
          ),
        ),
      ),
    );
  }

  Widget _cupertinoDetailIdentity(
    BuildContext context,
    MediaItem detail, {
    MediaItem? activeItem,
    String? fallbackTitle,
    bool showTitleWhileLogoLoads = false,
  }) {
    final imageServer = detail.imageBaseUrl == null
        ? server
        : server.copyWith(url: detail.imageBaseUrl);
    final style = CoveCupertinoGeneralScope.maybeOf(context)?.detailTitleStyle;
    final both = style == DetailTitleStyle.textAndLogo;
    final logo =
        style == DetailTitleStyle.textOnly ||
            detail.logoImageTag?.trim().isNotEmpty != true
        ? null
        : MediaImageRequest.logo(
            imageServer,
            detail,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    final displayTitle =
        detail.type == 'Episode' && fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : detail.name;
    final foreground = CoveCupertinoColors.primaryText(context);
    final titleStyle = CoveTextStyle.pageTitle
        .of(context, emphasized: true)
        .copyWith(color: foreground);
    Widget title() => Semantics(
      header: true,
      child: Text(
        displayTitle,
        maxLines: 2,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: titleStyle,
      ),
    );

    final durationTarget = activeItem ?? detail;
    final dateStr = detail.premiereDate ?? activeItem?.premiereDate;
    final releaseDate = DateTime.tryParse(dateStr ?? '');

    final secondaryText = CoveCupertinoColors.secondaryText(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    return CupertinoDetailIdentity(
      key: _cupertinoScrollController.identityKey,
      title: displayTitle,
      titleStyle: titleStyle,
      metadataStyle: CoveTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(
            color: foreground.withValues(alpha: .92),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
      genreStyle: CoveTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: secondaryText),
      year: (detail.year ?? releaseDate?.year ?? activeItem?.year)?.toString(),
      duration:
          _mediaDurationLabel(durationTarget) ?? _mediaDurationLabel(detail),
      officialRating: detail.officialRating,
      genres: detail.genres.where((genre) => genre.trim().isNotEmpty).toList(),
      titleWidget: logo == null
          ? title()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: !both,
                  label: both ? null : displayTitle,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      height: 86,
                      width: (screenWidth * 0.78).clamp(220.0, 340.0),
                      child: CovePosterImage(
                        imageUrl: logo.uri.toString(),
                        httpHeaders: logo.headers,
                        cacheKey: logo.cacheKey,
                        cacheManager: CoveImageCacheManager.instance,
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        fadeOutDuration: Duration.zero,
                        placeholder: (context, url) =>
                            !both && showTitleWhileLogoLoads
                            ? Center(child: title())
                            : const SizedBox.shrink(),
                        errorWidget: (context, url, error) => both
                            ? const SizedBox.shrink()
                            : Center(child: title()),
                      ),
                    ),
                  ),
                ),
                if (both) title(),
              ],
            ),
    );
  }

  Color _cupertinoCinemaBackground(
    BuildContext context,
    CupertinoBackgroundStyle style,
  ) {
    if (CoveCupertinoLayout.usesAndroidStyle(context) &&
        style == CupertinoBackgroundStyle.defaultColor) {
      return const Color(0xFF17181A);
    }
    return _cinemaSurfaceColor ?? const Color(0xFF15181E);
  }

  Widget _cupertinoPlaybackButton(
    BuildContext context, {
    required MediaItem playableItem,
    required bool hasResume,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    final label = hasResume ? '继续播放' : '播放';
    // Always preserve the crisp pure-white cinema Play pill.
    const buttonColor = Colors.white;
    const foreground = Colors.black;
    final progress =
        hasResume &&
            (playableItem.resumeTicks ?? 0) > 0 &&
            (playableItem.runtimeTicks ?? 0) > 0
        ? (playableItem.resumeTicks! / playableItem.runtimeTicks!).clamp(
            0.0,
            1.0,
          )
        : null;
    final episodeCode = playableItem.type == 'Episode'
        ? _episodeCode(context, playableItem).replaceAllMapped(
            RegExp(r'S(\d+)E(\d+)'),
            (match) => 'S${match.group(1)} E${match.group(2)}',
          )
        : null;
    final resumeClock = hasResume
        ? _DetailContentState._paddedResumeClock(playableItem)
        : null;
    final isDefaultFirstEpisode =
        playableItem.type == 'Episode' &&
        (playableItem.parentIndexNumber ?? 1) == 1 &&
        (playableItem.indexNumber ?? 1) == 1;
    final String? target = hasResume
        ? (playableItem.type == 'Episode' &&
                  episodeCode != null &&
                  !isDefaultFirstEpisode &&
                  resumeClock != null
              ? '$episodeCode · $resumeClock'
              : (resumeClock ?? episodeCode))
        : (episodeCode != null && !isDefaultFirstEpisode ? episodeCode : null);

    return Semantics(
      button: true,
      label: context.l10n.text(label),
      child: CovePressable(
        enabled: !loading && onPressed != null,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(26),
            ),
            shadows: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: buttonColor,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(26),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              enableFeedback: false,
              onTap: loading || onPressed == null
                  ? null
                  : () {
                      CoveHaptics.light();
                      onPressed();
                    },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (progress != null)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            heightFactor: 1,
                            child: const ColoredBox(color: Color(0x16000000)),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 11,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (loading)
                            const cupertino.CupertinoActivityIndicator(
                              color: foreground,
                            )
                          else
                            const Icon(
                              cupertino.CupertinoIcons.play_fill,
                              size: 20,
                              color: foreground,
                            ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Text(
                              context.l10n.text(label),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: foreground,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          if (target != null) ...[
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                target,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  color: foreground.withValues(alpha: 0.65),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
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
    );
  }

  Widget _cupertinoDetailActions(
    BuildContext context,
    MediaDetail detail, {
    required PlaybackMediaSource? source,
    required bool hasResume,
  }) {
    final inlineEpisode =
        _cupertinoSelectedEpisodeDetail ??
        _cupertinoSelectedEpisode ??
        (detail.type == 'Episode' ? detail : null);
    final favorite = inlineEpisode == null
        ? isFavorite
        : _cupertinoFavoriteOverrides[inlineEpisode.id] ??
              inlineEpisode.isFavorite;
    final played = inlineEpisode == null
        ? isPlayed
        : _cupertinoPlayedOverrides[inlineEpisode.id] ?? inlineEpisode.isPlayed;
    final favoriteUpdating = inlineEpisode == null
        ? isUpdatingFavorite
        : _cupertinoUpdatingFavoriteItemId == inlineEpisode.id;
    final playedUpdating = inlineEpisode == null
        ? isUpdatingPlayed
        : _cupertinoUpdatingPlayedItemId == inlineEpisode.id;

    final canRestart =
        hasResume &&
        (_cupertinoSelectedEpisode == null ||
            _cupertinoSelectedEpisodeDetail != null) &&
        (_cupertinoSelectedEpisodeDetail != null || onPlay != null);

    final versions = (_cupertinoSelectedEpisodeDetail ?? detail).mediaVersions;
    final hasVideoPicker =
        source != null &&
        onSelectVersion != null &&
        versions.any((version) => version.id.isNotEmpty);
    final hasAudioPicker = source != null && source.audioTracks.isNotEmpty;
    final hasSubtitlePicker = source != null;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        if (canRestart)
          _cupertinoBareAction(
            context,
            icon: cupertino.CupertinoIcons.arrow_counterclockwise,
            label: '从头播放',
            onPressed: isStartingPlayback
                ? null
                : () {
                    final episode = _cupertinoSelectedEpisodeDetail;
                    if (episode == null) {
                      onPlay?.call(true);
                    } else {
                      unawaited(onPlayCupertinoDetail(episode, true));
                    }
                  },
          ),
        if (onSetPlayed != null || inlineEpisode != null)
          _cupertinoBareAction(
            context,
            icon: played
                ? cupertino.CupertinoIcons.checkmark_circle_fill
                : cupertino.CupertinoIcons.check_mark_circled,
            label: played ? '已看' : '标为已看',
            semanticLabel: inlineEpisode == null
                ? (played ? '标为未看' : '标为已看')
                : (played ? '将所选分集标为未看' : '将所选分集标为已看'),
            selected: played,
            selectedColor: const Color(0xFF34C759),
            onPressed: playedUpdating
                ? null
                : inlineEpisode == null
                ? () => unawaited(onSetPlayed!(!played))
                : () => unawaited(_setCupertinoPlayed(inlineEpisode, !played)),
          ),
        if (server.kind.hasFavorites)
          _cupertinoBareAction(
            context,
            icon: favorite
                ? cupertino.CupertinoIcons.heart_fill
                : cupertino.CupertinoIcons.heart,
            label: favorite ? '已收藏' : '收藏',
            semanticLabel: inlineEpisode == null
                ? (favorite ? '取消收藏' : '收藏')
                : (favorite ? '取消收藏所选分集' : '收藏所选分集'),
            selected: favorite,
            selectedColor: const Color(0xFFFF453A),
            onPressed: favoriteUpdating
                ? null
                : inlineEpisode == null
                ? () => unawaited(onToggleFavorite())
                : () => unawaited(
                    _setCupertinoFavorite(inlineEpisode, !favorite),
                  ),
          ),
        if (hasVideoPicker)
          CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: (anchor) =>
                unawaited(_showCupertinoVideoPicker(source, versions, anchor)),
            builder: (anchor) => _cupertinoBareAction(
              context,
              icon: cupertino.CupertinoIcons.video_camera,
              label: '视频',
              onPressed: () => unawaited(
                _showCupertinoVideoPicker(source, versions, anchor),
              ),
            ),
          ),
        if (hasAudioPicker)
          CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: (anchorContext) =>
                unawaited(_showCupertinoAudioPicker(source, anchorContext)),
            builder: (anchorContext) => _cupertinoBareAction(
              context,
              icon: cupertino.CupertinoIcons.headphones,
              label: '音轨',
              selected: selectedAudioStreamIndex != null,
              selectedColor: const Color(0xFF64D2FF),
              onPressed: () =>
                  unawaited(_showCupertinoAudioPicker(source, anchorContext)),
            ),
          ),
        if (hasSubtitlePicker)
          CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: (anchorContext) =>
                unawaited(_showCupertinoSubtitlePicker(source, anchorContext)),
            builder: (anchorContext) => _cupertinoBareAction(
              context,
              icon: cupertino.CupertinoIcons.captions_bubble,
              label: '字幕',
              selected:
                  selectedSubtitleStreamIndex != null &&
                  !subtitleSelectionDisabled,
              selectedColor: const Color(0xFF64D2FF),
              onPressed: () => unawaited(
                _showCupertinoSubtitlePicker(source, anchorContext),
              ),
            ),
          ),
      ],
    );
  }

  Widget _cupertinoBareAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    String? semanticLabel,
    bool selected = false,
    Color? selectedColor,
  }) {
    final baseColor = CoveCupertinoColors.primaryText(context)
        .withValues(alpha: 0.80);
    final color = selected
        ? selectedColor ?? Theme.of(context).colorScheme.primary
        : baseColor;
    return Tooltip(
      message: context.l10n.text(semanticLabel ?? label),
      child: Semantics(
        button: true,
        selected: selected,
        enabled: onPressed != null,
        label: context.l10n.text(semanticLabel ?? label),
        onTap: onPressed,
        child: ExcludeSemantics(
          child: CovePressable(
            enabled: onPressed != null,
            child: cupertino.CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
              onPressed: onPressed,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: color.withValues(alpha: .10),
                    child: AnimatedSwitcher(
                      duration: CoveMotion.duration(
                        context,
                        standard: const Duration(milliseconds: 200),
                        reduced: Duration.zero,
                      ),
                      switchInCurve: CoveMotion.feedbackCurve,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(
                            begin: .88,
                            end: 1,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Icon(
                        icon,
                        key: ValueKey(selected),
                        size: 18,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.l10n.text(label),
                    style: CoveTextStyle.caption2
                        .of(context)
                        .copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
