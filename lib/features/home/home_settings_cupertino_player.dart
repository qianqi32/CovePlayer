part of 'home_page.dart';

extension _HomeSettingsCupertinoPlayer on _SettingsTabState {
  void _openCupertinoSubtitleSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '字幕',
      sections: (pageContext) {
        const selectionTitles = {
          '记住字幕',
          '仅外语自动开启字幕',
          '默认字幕语言',
          '默认次字幕语言',
          '自动字幕简繁转换',
          'OpenSubtitles',
          '射手网字幕',
        };
        final rows = _cupertinoTrailingValues(
          pageContext,
          _subtitleTiles(pageContext),
          {'默认字幕语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕选择'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, selectionTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕样式'),
            children: [
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, selectionTitles))
                  row,
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoAudioSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '音频',
      sections: (pageContext) {
        const trackTitles = {'记住音轨', '默认音频语言', '音频输出'};
        const musicTitles = {'边听边存', '音乐音效', '音乐 ReplayGain'};
        final rows = _cupertinoTrailingValues(
          pageContext,
          _audioTiles(pageContext),
          {'默认音频语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('音轨'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, trackTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('视频音效'),
            children: [
              ..._movieAudioTiles(),
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, trackTitles) &&
                    !_cupertinoSettingIs(pageContext, row, musicTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('音乐'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, musicTitles)) row,
            ],
          ),
        ];
      },
    );
  }

  void _openMpvPicture(BuildContext context) {
    final original = preferences.mpvCustomConfiguration;
    const controls = MpvCustomConfiguration.pictureControls;
    final values = {for (final name in controls.keys) name: 0};
    for (final option in MpvCustomConfiguration.parse(original).options) {
      if (controls.containsKey(option.name)) {
        values[option.name] = int.parse(option.value);
      }
    }
    _openCupertinoSettingsPage(
      context,
      title: 'MPV 画面调整',
      sections: (page) => [
        StatefulBuilder(
          builder: (context, update) => CoveSettingsSection(
            description: '保存到 mpv.conf，下次使用 MPV 播放时生效。',
            children: [
              for (final entry in controls.entries)
                CoveSettingsSliderTile(
                  icon: CupertinoIcons.slider_horizontal_3,
                  title: entry.value,
                  min: -100,
                  max: 100,
                  divisions: 200,
                  value: values[entry.key]!.toDouble(),
                  valueLabel: '${values[entry.key]}',
                  onChanged: (value) =>
                      update(() => values[entry.key] = value.round()),
                ),
              CoveSettingsTile(
                icon: CupertinoIcons.arrow_counterclockwise,
                title: '全部归零',
                onTap: () => update(() => values.updateAll((_, _) => 0)),
              ),
              CoveSettingsTile(
                icon: CupertinoIcons.check_mark,
                title: '保存画面参数',
                onTap: () async {
                  final lines = preferences.mpvCustomConfiguration
                      .split('\n')
                      .where((line) {
                        final key = line
                            .split('=')
                            .first
                            .trim()
                            .replaceFirst(RegExp(r'^--'), '');
                        return !controls.containsKey(key);
                      })
                      .toList();
                  for (final entry in values.entries) {
                    if (entry.value != 0) {
                      lines.add('${entry.key}=${entry.value}');
                    }
                  }
                  try {
                    await preferences.setMpvCustomConfiguration(
                      lines.join('\n'),
                    );
                    if (page.mounted) Navigator.pop(page);
                  } on Object {
                    if (page.mounted) {
                      showCoveFeedback(
                        page,
                        '保存失败，请检查 mpv.conf',
                        severity: CoveFeedbackSeverity.error,
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _playerToggle(
    String label,
    bool value,
    PlayerUiPreferences Function(bool) change,
  ) => CoveSettingsSwitchTile(
    icon: CupertinoIcons.slider_horizontal_3,
    title: label,
    value: value,
    onChanged: (enabled) => preferences.setPlayerUiPreferences(change(enabled)),
  );

  void _openCupertinoPlaybackSettings(
    BuildContext context, {
    _SettingsSearchEntry? result,
  }) {
    final expanded = <String>{
      if (result?.destination == _SettingsDestination.streaming) '缓冲及码率',
      if (result?.destination == _SettingsDestination.playback) '播放行为',
      if (result?.id != 'anime4k' &&
          (result?.destination == _SettingsDestination.mpv ||
              result?.destination == _SettingsDestination.exoPlayer))
        '内核参数',
    };
    Widget options(String title, List<Widget> rows, {String? footer}) {
      return StatefulBuilder(
        builder: (context, update) {
          final visible = expanded.contains(title);
          return CoveSettingsSection(
            description: visible ? footer : null,
            children: [
              CoveSettingsTile(
                icon: CupertinoIcons.slider_horizontal_3,
                title: context.l10n.text(title),
                trailing: Icon(
                  visible
                      ? CupertinoIcons.chevron_up
                      : CupertinoIcons.chevron_down,
                  size: 15,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
                onTap: () => update(() {
                  if (!expanded.remove(title)) expanded.add(title);
                }),
              ),
              if (visible) ...rows,
            ],
          );
        },
      );
    }

    _openCupertinoSettingsPage(
      context,
      title: '播放',
      sections: (pageContext) {
        final ui = preferences.playerUiPreferences;
        final android =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
        final engine =
            preferences.playerEngine == PlayerEnginePreference.exoPlayer &&
                !android
            ? PlayerEnginePreference.automatic
            : preferences.playerEngine;
        final active = engine == PlayerEnginePreference.automatic
            ? (android
                  ? PlayerEnginePreference.exoPlayer
                  : PlayerEnginePreference.mpv)
            : engine;
        return [
          _EngineSection(engine, android, preferences.setPlayerEngine),
          _startupSection(),
          CoveSettingsSection(
            title: '内核参数',
            children: [
              if (active == PlayerEnginePreference.mpv) ...[
                ..._mpvTiles(pageContext, grouped: true),
                _enhancementTile(pageContext),
                ..._refreshRateTiles(pageContext),
                if (!kIsWeb)
                  CoveSettingsTile(
                    icon: CupertinoIcons.sun_max,
                    title: 'MPV 画面调整',
                    onTap: () => _openMpvPicture(pageContext),
                  ),
                ...androidPlaybackPlatformSettings(
                  pageContext,
                  preferences,
                  network: false,
                ),
                CoveSettingsChoiceTile<BufferByteLimit>(
                  icon: CupertinoIcons.wifi,
                  title: 'Wi-Fi 预缓冲上限 · MPV',
                  value: preferences.mpvBufferByteLimit,
                  choices: _SettingsTabState._bufferByteLimitChoices,
                  onSelected: preferences.setMpvBufferByteLimit,
                ),
              ] else if (active == PlayerEnginePreference.exoPlayer) ...[
                ..._exoPlayerTiles(pageContext, grouped: true),
                CoveSettingsChoiceTile<BufferByteLimit>(
                  icon: CupertinoIcons.wifi,
                  title: 'Wi-Fi 预缓冲上限 · ExoPlayer',
                  value: preferences.exoBufferByteLimit,
                  choices: _SettingsTabState._bufferByteLimitChoices,
                  onSelected: preferences.setExoBufferByteLimit,
                ),
              ] else
                CoveSettingsChoiceTile<SeekMode>(
                  icon: CupertinoIcons.forward,
                  title: 'MDK 定位方式',
                  value: preferences.seekMode,
                  choices: _seekModeChoices(pageContext),
                  onSelected: preferences.setSeekMode,
                ),
            ],
          ),
          CoveSettingsSection(
            children: [
              CoveSettingsChoiceTile<PlaybackFallbackEngine>(
                icon: CupertinoIcons.arrow_2_circlepath,
                title: '自动切换内核',
                value: preferences.playbackFallbackEngine,
                choices: [
                  for (final v in PlaybackFallbackEngine.values)
                    CoveSettingsChoice(
                      value: v,
                      label: v == PlaybackFallbackEngine.off
                          ? '关闭'
                          : v.name.toUpperCase(),
                    ),
                ],
                onSelected: (v) => preferences.setPlayerUiPreferences(
                  ui.copyWith(
                    playbackFallbackEngine: v,
                  ),
                ),
              ),
              CoveSettingsChoiceTile<EpisodePanelStyle>(
                icon: CupertinoIcons.rectangle_stack,
                title: '选集展示方式',
                value:
                    preferences.episodePanelStyle ??
                    (MediaQuery.sizeOf(pageContext).shortestSide >= 600
                        ? EpisodePanelStyle.side
                        : EpisodePanelStyle.bottom),
                choices: const [
                  CoveSettingsChoice(
                    value: EpisodePanelStyle.bottom,
                    label: '底部弹出',
                  ),
                  CoveSettingsChoice(
                    value: EpisodePanelStyle.side,
                    label: '右侧滑出',
                  ),
                ],
                onSelected: (v) => preferences.setPlayerUiPreferences(
                  ui.copyWith(episodePanelStyle: v),
                ),
              ),
            ],
          ),
          options('缓冲及码率', [
            _cellularBufferTile(),
            ..._cupertinoTrailingValues(
              pageContext,
              _bitrateTiles(pageContext),
              {'Wi-Fi 最大码率', '移动网络最大码率'},
            ),
          ]),
          CoveSettingsSection(
            children: [
              _customButtonsTile(pageContext),
              CoveSettingsTile(
                icon: CupertinoIcons.hand_draw,
                title: '手势与操作',
                onTap: () => _openGestureSettings(pageContext),
              ),
            ],
          ),
          options('自动恢复', [
            _playerToggle(
              '尝试备用线路',
              ui.autoRoute,
              (value) => ui.copyWith(autoRoute: value),
            ),
            _playerToggle(
              '尝试其他媒体版本',
              ui.autoVersion,
              (value) => ui.copyWith(autoVersion: value),
            ),
          ], footer: '仅在启动失败时尝试备用线路或其他版本，手动选定的版本保持锁定。'),
          options('播放行为', [
            _playerToggle(
              '预取下一集章节及预览信息',
              ui.prefetchEpisode,
              (value) => ui.copyWith(prefetchEpisode: value),
            ),
            ..._playbackBehaviorTiles(pageContext),
          ]),
        ];
      },
    );
  }

  void _openGestureSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '手势与操作',
      sections: (pageContext) {
        final ui = preferences.playerUiPreferences;
        void open(Widget child) => Navigator.of(pageContext).push(
          covePageRoute<void>(preferences: preferences, builder: (_) => child),
        );
        const backgroundTitles = {'离开应用时自动进入画中画', '返回桌面时', '画中画显示快进/快退按钮'};
        const gestureTitles = {
          '快进灵敏度', '亮度/音量灵敏度',
          '显示快退和快进按钮',
          '快进秒数',
          '快退秒数',
          '两侧双击定位',
          '横向进度手势',
          '亮度手势',
          '音量手势',
          '双击快进/快退',

          '长按临时倍速',
          '长按倍速',
          '左侧长按慢放',
          '左侧长按倍率',
          '长按滑动调整倍速',
        };
        final interactionRows = _interactionTiles(
          pageContext,
          includeMediaOptions: false,
        );
        return [
          CoveSettingsSection(
            title: '手势操控',
            children: [
              _playerToggle(
                '屏幕中间上下滑动换集',
                ui.swipeEpisodes,
                (value) => ui.copyWith(swipeEpisodes: value),
              ),
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, {
                  '中心双击播放/暂停',
                  '拖动定位',
                  '快进灵敏度', '亮度/音量灵敏度',
                }))
                  row,
            ],
          ),
          ..._gestureSections(pageContext),
          CoveSettingsSection(
            title: '画中画',
            children: [
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, backgroundTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('画面方向'),
            children: _cupertinoTrailingValues(
              pageContext,
              _pictureTiles(pageContext),
              {'默认方向'},
            ),
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('控制栏'),
            children: [
              _customButtonsTile(pageContext),
              if (defaultTargetPlatform == TargetPlatform.android)
                CoveSettingsTile(
                  icon: CupertinoIcons.rectangle_grid_1x2,
                  title: '横屏播放器布局',
                  onTap: () =>
                      open(PlayerToolbarEditor(preferences: preferences)),
                ),
              _playerToggle(
                '播放技术摘要及徽章',
                ui.playerBadges,
                (value) => ui.copyWith(playerBadges: value),
              ),
              _playerToggle(
                '资源规格徽章',
                ui.resourceBadges,
                (value) => ui.copyWith(resourceBadges: value),
              ),
              for (final row in interactionRows)
                if (!_cupertinoSettingIs(pageContext, row, {
                      '中心双击播放/暂停',
                      '拖动定位',
                    }) &&
                    !_cupertinoSettingIs(pageContext, row, backgroundTitles) &&
                    !_cupertinoSettingIs(pageContext, row, gestureTitles))
                  row,
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoCacheSettings(BuildContext context) {
    _openSettingsContent(
      context,
      '缓存',
      (pageContext) => AnimatedBuilder(
        animation: preferences,
        builder: (_, _) => CoveSettingsPage(
          title: '缓存',
          children: [
            CoveSettingsSection(
              title: pageContext.l10n.text('图片缓存'),
              children: _imageCacheTiles(pageContext),
            ),
            CoveSettingsSection(
              title: pageContext.l10n.text('媒体数据缓存'),
              children: _mediaDataCacheTiles(pageContext),
            ),
            const _CacheSummarySection(),
          ].map(cupertinoSettingsSectionDensity).toList(),
        ),
      ),
    );
  }

  void _openDownloads(BuildContext context) {
    _openSettingsContent(
      context,
      '下载',
      (_) => OfflineDownloadsPage(
        sessionController: sessionController,
        preferences: preferences,
      ),
    );
  }
}
