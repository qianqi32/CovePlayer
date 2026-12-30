part of 'player_page.dart';

extension _PlayerPageMediaOptions on _PlayerControlLayer {
  Future<void> _showTouchSpeedMenu(BuildContext anchorContext) =>
      CoveCupertinoLayout.usesAndroidPhoneLayout(anchorContext) &&
          _isCupertinoAndroidPlayer(anchorContext)
      ? _showSpeedPicker(anchorContext, presets: _referenceSpeedPresets)
      : _withControlPanel(() async {
          final position = _playerMenuPosition(anchorContext);
          if (position == null) return;
          final activeColor = playerColorScheme(preferences).primary;
          final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
          final selected = await _showPlayerTouchMenu<String>(
            context: anchorContext,
            position: position,
            constraints: BoxConstraints(
              minWidth: 156,
              maxWidth: 200,
              maxHeight: MediaQuery.sizeOf(anchorContext).height * .68,
            ),
            builder: (menuContext) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final value in _referenceSpeedPresets)
                    CoveCupertinoGlassMenuRow(
                      onPressed: () =>
                          Navigator.of(menuContext).pop(value.toString()),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _speedLabel(value),
                                style: appleTouch
                                    ? _playerTouchMenuLabel(menuContext)
                                    : TextStyle(
                                        color: value == speed
                                            ? activeColor
                                            : Colors.white,
                                      ),
                              ),
                            ),
                            if (value == speed)
                              Icon(
                                Icons.check_rounded,
                                color: activeColor,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  const CoveCupertinoMenuDivider(),
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop('precise'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          anchorContext.l10n.text('精确输入'),
                          style: appleTouch
                              ? _playerTouchMenuLabel(menuContext)
                              : const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          if (selected == null || !anchorContext.mounted) return;
          if (selected == 'precise') {
            await _showPlayerPanel<void>(
              anchorContext,
              builder: (context) =>
                  _PreciseSpeedEditor(initialSpeed: speed, onSaved: onSetSpeed),
            );
          } else {
            onSetSpeed(double.parse(selected));
          }
        });

  Future<void> _showSpeedPicker(
    BuildContext context, {
    List<double> presets = playerSpeedPresets,
  }) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => _PlayerOverlayPanel(
        title: sheetContext.l10n.text('播放速度'),
        children: [
          for (final value in presets)
            _PlayerOverlayPanelAction(
              label: _speedLabel(value),
              selected: value == speed,
              onTap: () {
                onSetSpeed(value);
                _popPlayerPanel(sheetContext);
              },
            ),
          _PlayerOverlayPanelAction(
            icon: Icons.tune_rounded,
            label: sheetContext.l10n.text('精确输入'),
            detail: _speedLabel(speed),
            onTap: () {
              final nested =
                  _PlayerPanelNavigatorScope.maybeOf(sheetContext) != null;
              if (!nested) _popPlayerPanel(sheetContext);
              unawaited(
                _withControlPanel(
                  () => _showPlayerPanel<void>(
                    nested ? sheetContext : context,
                    builder: (context) => _PreciseSpeedEditor(
                      initialSpeed: speed,
                      onSaved: onSetSpeed,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    ),
  );

  Future<void> _showResizeModePicker(BuildContext context) {
    final text = context.l10n;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (context) => _PlayerOverlayPanel(
          title: text.text('画面比例'),
          children: [
            for (final mode in const ['fit', 'fill', 'stretch', 'original'])
              _PlayerOverlayPanelAction(
                label: switch (mode) {
                  'fill' => text.text('填充'),
                  'original' => text.text('原始比例'),
                  'stretch' => text.text('拉伸'),
                  _ => text.text('适应'),
                },
                selected: mode == resizeMode,
                onTap: () {
                  unawaited(onSetResizeMode(mode).then((_) {}));
                  _popPlayerPanel(context);
                },
              ),
            if (supportsDynamicBlackBarCrop &&
                onToggleDynamicBlackBarCrop != null)
              _PlayerOverlayPanelAction(
                label: text.text('动态去黑边（兼容硬解）'),
                detail: text.text(
                  dynamicBlackBarCropEnabled ? '已启用，自动裁切上下或左右黑边' : '自动检测并裁切黑边',
                ),
                selected: dynamicBlackBarCropEnabled,
                onTap: () {
                  unawaited(onToggleDynamicBlackBarCrop!());
                  _popPlayerPanel(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTouchAspectOverlay(BuildContext context) async {
    if (MediaQuery.orientationOf(context) != Orientation.landscape) {
      return _showResizeModePicker(context);
    }
    double zoomForSlider(double progress) =>
        progress <= 1 / 3 ? .5 + progress * 1.5 : 1 + (progress - 1 / 3) * 3;

    var selectedMode = resizeMode;
    var selectedZoom = videoZoom;
    final accent = _isCupertinoAndroidPlayer(context)
        ? _playerDarkColorScheme(context).primary
        : const Color(0xFF2995F5);
    await _withControlPanel(
      () => showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: context.l10n.text('关闭'),
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (overlayContext, _, _) => Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Color(0xB9000000)],
                      stops: [.35, 1],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 20),
                child: SizedBox(
                  width: (MediaQuery.sizeOf(overlayContext).width * .36).clamp(
                    220.0,
                    480.0,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: StatefulBuilder(
                      builder: (overlayContext, update) => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              for (final mode in const [
                                'fit',
                                'fill',
                                'stretch',
                              ])
                                TextButton(
                                  onPressed: () async {
                                    final applied = await onSetResizeMode(mode);
                                    if (!overlayContext.mounted || !applied) {
                                      return;
                                    }
                                    update(() {
                                      selectedMode = mode;
                                      selectedZoom = 1;
                                    });
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: selectedMode == mode
                                        ? accent
                                        : Colors.white,
                                  ),
                                  child: Text(switch (mode) {
                                    'fill' => overlayContext.l10n.text('填充'),
                                    'stretch' => overlayContext.l10n.text('拉伸'),
                                    _ => overlayContext.l10n.text('适应'),
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Text(
                                overlayContext.l10n.text('画面比例'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${selectedZoom.toStringAsFixed(2)}x',
                                style: TextStyle(color: accent),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final applied = await onSetResizeMode('fit');
                                  if (!overlayContext.mounted || !applied) {
                                    return;
                                  }
                                  update(() {
                                    selectedMode = 'fit';
                                    selectedZoom = 1;
                                  });
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(overlayContext.l10n.text('重置为默认')),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(overlayContext).copyWith(
                              trackHeight: 12,
                              activeTrackColor: accent,
                              inactiveTrackColor: Colors.white38,
                              thumbColor: accent,
                              thumbShape: const _PlayerAspectSliderThumb(),
                              overlayShape: SliderComponentShape.noOverlay,
                            ),
                            child: Slider(
                              value: selectedZoom <= 1
                                  ? (selectedZoom - .5) / 1.5
                                  : 1 / 3 + (selectedZoom - 1) / 3,
                              min: 0,
                              max: 1,
                              onChanged: (value) {
                                final zoom =
                                    (zoomForSlider(value) * 100).round() / 100;
                                onPreviewVideoZoom(zoom);
                                update(() => selectedZoom = zoom);
                              },
                              onChangeEnd: (value) => onSetVideoZoom(
                                (zoomForSlider(value) * 100).round() / 100,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showMediaSourcePicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (sheetContext) => _PlayerOverlayPanel(
            title: context.l10n.text('媒体源'),
            subtitle: context.l10n.text('只显示本次协商返回的版本'),
            children: [
              for (final source in mediaSources)
                KeyedSubtree(
                  key: ValueKey('player-media-source-${source.id}'),
                  child: _PlayerOverlayPanelAction(
                    icon: source.id == selectedMediaSourceId
                        ? Icons.check_circle_outline
                        : Icons.video_library_outlined,
                    label: source.versionMenuLabel.title,
                    detail: source.versionMenuLabel.detail,
                    selected: source.id == selectedMediaSourceId,
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      onSelectMediaSource(source);
                    },
                  ),
                ),
            ],
          ),
        ),
      );

  Future<void> _showTouchMediaSources(BuildContext anchor) =>
      _withControlPanel(() async {
        final sources = currentMediaSources();
        final selected = await showPlaybackVersionMenu(
          anchor,
          sources,
          currentSelectedMediaSourceId(),
          onMedia: true,
        );
        if (anchor.mounted &&
            selected != null &&
            currentMediaSources().contains(selected) &&
            selected.id != currentSelectedMediaSourceId()) {
          onSelectMediaSource(selected);
        }
      });

  Future<void> _showBitratePicker(BuildContext context) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) {
        final choices = <({int? value, String label})>[
          (value: null, label: context.l10n.text('自动')),
          (value: 2, label: '2 Mbps'),
          (value: 5, label: '5 Mbps'),
          (value: 10, label: '10 Mbps'),
          (value: 20, label: '20 Mbps'),
          (value: 40, label: '40 Mbps'),
          (value: 80, label: '80 Mbps'),
          (value: 120, label: '120 Mbps'),
        ];
        return _PlayerOverlayPanel(
          title: context.l10n.text('码率上限'),
          subtitle: context.l10n.text('可在播放设置中启用画质记忆'),
          children: [
            for (final choice in choices)
              KeyedSubtree(
                key: ValueKey(
                  'player-bitrate-choice-${choice.value ?? 'auto'}',
                ),
                child: _PlayerOverlayPanelAction(
                  icon: Icons.speed_outlined,
                  label: choice.label,
                  selected: choice.value == sessionMaxStreamingBitrateMbps,
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    onSelectBitrate(choice.value);
                  },
                ),
              ),
          ],
        );
      },
    ),
  );

  Future<void> _showTouchSubtitleMenu(BuildContext anchorContext) =>
      CoveCupertinoLayout.usesAndroidPhoneLayout(anchorContext) &&
          _isCupertinoAndroidPlayer(anchorContext)
      ? _showTrackPicker(
          anchorContext,
          icon: CupertinoIcons.captions_bubble,
          title: anchorContext.l10n.text('字幕轨道'),
          currentTracks: currentSubtitleTracks,
          allowNone: true,
          onSelect: onSelectSubtitle,
          includeSubtitleActions: true,
        )
      : _withControlPanel(() async {
        final position = _playerMenuPosition(anchorContext);
        if (position == null) return;
        final text = anchorContext.l10n;
        final activeColor = playerColorScheme(preferences).primary;
        final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
        final maxMenuHeight = MediaQuery.sizeOf(anchorContext).height * .75;
        var expanded = appleTouch;
        while (anchorContext.mounted) {
          final tracks = currentSubtitleTracks()
              .where((track) => !track.secondaryOnly)
              .toList(growable: false);
          final current = tracks.where((track) => track.selected).firstOrNull;
          if (!anchorContext.mounted) return;
          final selected = await _showPlayerTouchMenu<int>(
            context: anchorContext,
            position: position,
            constraints: BoxConstraints(
              minWidth: 220,
              maxWidth: appleTouch ? 250 : 290,
              maxHeight: maxMenuHeight,
            ),
            builder: (menuContext) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (appleTouch)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          text.text('字幕轨道'),
                          style: CoveTextStyle.footnote
                              .of(menuContext, emphasized: true)
                              .copyWith(color: Colors.white70),
                        ),
                      ),
                    ),
                  if (tracks.isNotEmpty && !appleTouch)
                    CoveCupertinoGlassMenuRow(
                      onPressed: () => Navigator.of(menuContext).pop(-4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                current?.label ?? text.text('选择字幕'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            Icon(
                              expanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (expanded)
                    for (var index = 0; index < tracks.length; index++)
                      CoveCupertinoGlassMenuRow(
                        enabled: tracks[index].selectable,
                        onPressed: () => Navigator.of(menuContext).pop(index),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: appleTouch ? 8 : 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      tracks[index].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: appleTouch
                                          ? _playerTouchMenuLabel(menuContext)
                                          : TextStyle(
                                              color: !tracks[index].selectable
                                                  ? Colors.white54
                                                  : tracks[index].selected
                                                  ? activeColor
                                                  : Colors.white,
                                            ),
                                    ),
                                    if (appleTouch &&
                                        tracks[index].language
                                                ?.trim()
                                                .isNotEmpty ==
                                            true)
                                      Text(
                                        tracks[index].language!
                                            .trim()
                                            .toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CoveTextStyle.caption2
                                            .of(menuContext)
                                            .copyWith(color: Colors.white54),
                                      ),
                                  ],
                                ),
                              ),
                              if (tracks[index].selected)
                                Icon(
                                  Icons.check_rounded,
                                  size: 20,
                                  color: activeColor,
                                ),
                            ],
                          ),
                        ),
                      ),
                  if (tracks.isNotEmpty) const CoveCupertinoMenuDivider(),
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop(-1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.visibility_off_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              text.text('关闭'),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : const TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!isLocalPlayback || !kIsWeb)
                    CoveCupertinoGlassMenuRow(
                      enabled: !subtitleOperationInProgress(),
                      onPressed: () => Navigator.of(menuContext).pop(-2),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: subtitleOperationInProgress()
                                  ? Colors.white54
                                  : Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                text.text('在线搜索字幕'),
                                style: appleTouch
                                    ? _playerTouchMenuLabel(menuContext)
                                    : TextStyle(
                                        color: subtitleOperationInProgress()
                                            ? Colors.white54
                                            : Colors.white,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop(-3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.settings_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              text.text('字幕设置'),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : const TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          if (selected == null || !anchorContext.mounted) return;
          if (selected == -4) {
            expanded = !expanded;
            continue;
          }
          if (selected >= 0) {
            final chosen = tracks[selected];
            final available = currentSubtitleTracks()
                .where(
                  (track) =>
                      !track.secondaryOnly &&
                      track.groupIndex == chosen.groupIndex &&
                      track.trackIndex == chosen.trackIndex &&
                      track.id == chosen.id &&
                      track.streamIndex == chosen.streamIndex &&
                      track.label == chosen.label &&
                      track.language == chosen.language,
                )
                .firstOrNull;
            if (available == null || !available.selectable) {
              showCoveFeedback(
                anchorContext,
                text.text('轨道列表已更新，请重新选择'),
                severity: CoveFeedbackSeverity.warning,
              );
              return;
            }
            onSelectSubtitle(available);
          } else if (selected == -1) {
            onSelectSubtitle(null);
          } else if (selected == -2) {
            await onSearchRemoteSubtitles();
          } else {
            await _showSubtitlePanel(anchorContext);
          }
          return;
        }
      });

  Future<void> _showSubtitleModePicker(
    BuildContext context,
  ) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => _PlayerOverlayPanel(
        title: context.l10n.text('字幕烧录'),
        subtitle: context.l10n.text('切换会重新协商媒体流'),
        children: [
          for (final mode in PlaybackSubtitleMode.values)
            _PlayerOverlayPanelAction(
              icon: switch (mode) {
                PlaybackSubtitleMode.automatic => Icons.auto_awesome_outlined,
                PlaybackSubtitleMode.external => Icons.subtitles_outlined,
                PlaybackSubtitleMode.burn =>
                  Icons.local_fire_department_outlined,
              },
              label: switch (mode) {
                PlaybackSubtitleMode.automatic => context.l10n.text('自动'),
                PlaybackSubtitleMode.external => context.l10n.text('外挂字幕'),
                PlaybackSubtitleMode.burn => context.l10n.text('烧录到视频'),
              },
              detail: switch (mode) {
                PlaybackSubtitleMode.automatic => context.l10n.text(
                  '由服务器和内核协商',
                ),
                PlaybackSubtitleMode.external => context.l10n.text(
                  '字幕作为独立轨道传递',
                ),
                PlaybackSubtitleMode.burn => context.l10n.text('需要服务器提供转码目标'),
              },
              selected: mode == subtitleMode,
              onTap: () {
                _popPlayerPanel(sheetContext);
                onSelectSubtitleMode(mode);
              },
            ),
        ],
      ),
    ),
  );

  Future<void> _showRuntimeAnime4kPicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) {
            final localizations = panelContext.l10n;
            final modeName = anime4kPlan?.effectiveMode.name ?? '未知';
            return _PlayerOverlayPanel(
              title: localizations.text('画质增强'),
              subtitle: localizations.format(
                '当前有效：{mode}；仅修改当前 MPV 会话，不切换视频渲染后端',
                {'mode': modeName},
              ),
              children: [
                for (final mode in {
                  Anime4kMode.off,
                  Anime4kMode.adaptiveSharpen,
                  Anime4kMode.fsr1,
                  Anime4kMode.balanced,
                  ...Anime4kMode.values,
                })
                  _PlayerOverlayPanelAction(
                    label: _anime4kModeLabel(panelContext, mode),
                    selected: anime4kPlan?.effectiveMode == mode,
                    detail: anime4kPlan?.fallbackReason?.name,
                    onTap: onApplyAnime4kPlan == null
                        ? null
                        : () async {
                            try {
                              await onApplyAnime4kPlan!(
                                Anime4kPolicy.resolve(mode),
                              );
                              if (panelContext.mounted) {
                                _popPlayerPanel(panelContext);
                              }
                            } on Object {
                              if (context.mounted) {
                                onRuntimeAnime4kFailure?.call();
                              }
                            }
                          },
                  ),
              ],
            );
          },
        ),
      );

  String _anime4kModeLabel(BuildContext context, Anime4kMode mode) =>
      switch (mode) {
        Anime4kMode.off => context.l10n.text('关闭'),
        Anime4kMode.adaptiveSharpen => context.l10n.text('轻度锐化'),
        Anime4kMode.fsr1 => '通用超分（FSR1）',
        Anime4kMode.artCnn => 'ArtCNN · 真人影视超分',
        Anime4kMode.nvScaler => 'NVScaler · 轻量缩放锐化',
        Anime4kMode.fast => context.l10n.text('快速（高光钳制）'),
        Anime4kMode.balanced => context.l10n.text('动漫增强（Anime4K 均衡）'),
        Anime4kMode.highQuality => context.l10n.text('高质量'),
        Anime4kMode.modeA => context.l10n.text('Anime4K 模式 A（标准）'),
        Anime4kMode.modeAHq => context.l10n.text('Anime4K 模式 A+A（高画质）'),
        Anime4kMode.modeB => context.l10n.text('Anime4K 模式 B（柔化）'),
        Anime4kMode.modeBHq => context.l10n.text('Anime4K 模式 B+B（高画质柔化）'),
        Anime4kMode.modeCHq => context.l10n.text('Anime4K 模式 C+A（原盘超分）'),
      };
}
