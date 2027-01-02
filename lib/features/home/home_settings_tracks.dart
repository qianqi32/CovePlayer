part of 'home_page.dart';

extension _HomeSettingsTracks on _SettingsTabState {
  List<Widget> _trackTiles(BuildContext context) => [
    ..._audioTiles(context),
    ..._subtitleTiles(context),
  ];

  Widget _trackLanguageTile(BuildContext context, {required bool audio}) =>
      CoveSettingsTile(
        icon: audio ? Icons.audiotrack_outlined : Icons.subtitles_outlined,
        title: context.l10n.text(audio ? '默认音频语言' : '默认字幕语言'),
        subtitle: context.l10n.text(
          _trackLanguageLabel(
            audio ? preferences.audioLanguage : preferences.subtitleLanguage,
          ),
        ),
        onTap: () =>
            _showTrackLanguagePicker(context, preferences, audio: audio),
      );

  List<Widget> _audioTiles(BuildContext context) => [
    if (OfflineDownloads.isSupported)
      CoveSettingsTile(
        icon: Icons.library_music_outlined,
        title: context.l10n.text('边听边存'),
        description: context.l10n.text('仅 Media3 播放服务器音乐时保存完整歌曲'),
        value: preferences.musicCacheEnabled
            ? context.l10n.text('已开启')
            : context.l10n.text('已关闭'),
        onTap: () => Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => MusicCacheSettingsPage(preferences: preferences),
          ),
        ),
      ),
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.windows))
      CoveSettingsTile(
        icon: Icons.graphic_eq_outlined,
        title: context.l10n.text('音乐音效'),
        description: context.l10n.text('仅 Media3 和 MPV 播放音乐时生效'),
        value:
            preferences.musicSoundPreferences.equalizerEnabled ||
                preferences.musicSoundPreferences.preampDb != 0 ||
                preferences.musicSoundPreferences.skipSilence ||
                preferences.musicSoundPreferences.bassBoost != 0 ||
                preferences.musicSoundPreferences.balance != 0 ||
                preferences.musicSoundPreferences.channelMode !=
                    MusicChannelMode.stereo ||
                preferences.musicSoundPreferences.spatialAudioEnabled
            ? context.l10n.text('已开启')
            : context.l10n.text('已关闭'),
        enabled: preferences.playerEngine != PlayerEnginePreference.mdk,
        onTap: () => Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => MusicSoundSettingsPage(preferences: preferences),
          ),
        ),
      ),
    CoveSettingsChoiceTile<MusicReplayGainMode>(
      icon: Icons.library_music_outlined,
      title: context.l10n.text('音乐 ReplayGain'),
      subtitle: context.l10n.text('仅 MPV 播放音频时使用文件内的响度标签'),
      value: preferences.musicReplayGainMode,
      choices: const [
        CoveSettingsChoice(value: MusicReplayGainMode.off, label: '关闭'),
        CoveSettingsChoice(value: MusicReplayGainMode.track, label: '按曲目'),
        CoveSettingsChoice(value: MusicReplayGainMode.album, label: '按专辑'),
      ],
      onSelected: preferences.setMusicReplayGainMode,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.audiotrack_outlined,
      title: context.l10n.text('记住音轨'),
      value: preferences.rememberAudioTrack,
      onChanged: preferences.setRememberAudioTrack,
    ),
    CoveSettingsChoiceTile<VideoAudioMode>(
      icon: Icons.graphic_eq_outlined,
      title: context.l10n.text('视频音效（仅 MPV）'),
      subtitle: context.l10n.text('仅 MPV 生效；默认原始，不影响音乐音效'),
      value: preferences.playerUiPreferences.videoAudioMode,
      choices: [
        for (final mode in VideoAudioMode.values)
          CoveSettingsChoice(value: mode, label: context.l10n.text(mode.label)),
      ],
      onSelected: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(videoAudioMode: value),
      ),
    ),
    CoveSettingsChoiceTile<AudioOutputMode>(
      icon: Icons.speaker_outlined,
      title: context.l10n.text('音频输出'),
      value: preferences.audioOutputMode,
      choices: [
        CoveSettingsChoice(
          value: AudioOutputMode.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: AudioOutputMode.stereo,
          label: context.l10n.text('立体声'),
        ),
      ],
      onSelected: preferences.setAudioOutputMode,
    ),
    _trackLanguageTile(context, audio: true),
  ];

  Future<void> _configureOpenSubtitles(BuildContext context) async {
    var apiKey = '';
    var username = '';
    var password = '';
    try {
      final configured = (await OpenSubtitlesService.read()).isNotEmpty;
      if (!context.mounted) return;
      final save = await showCoveDialog<bool>(
        context,
        builder: (dialog) => CoveDialog(
          title: Text(configured ? 'OpenSubtitles · 已配置' : 'OpenSubtitles'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('填写个人 API Key。登录下载可选，额度由服务提供方决定。保存会替换原配置。'),
                CoveTextField(
                  onChanged: (value) => apiKey = value.trim(),
                  label: 'API Key',
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                ),
                CoveTextField(
                  onChanged: (value) => username = value.trim(),
                  label: '用户名（可选）',
                  autocorrect: false,
                ),
                CoveTextField(
                  onChanged: (value) => password = value,
                  label: '密码（可选）',
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                ),
              ],
            ),
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialog),
            ),
            if (configured)
              CoveDialogAction(
                label: '移除',
                onPressed: () => Navigator.pop(dialog, false),
              ),
            CoveDialogAction(
              label: '保存',
              onPressed: () {
                if (apiKey.isEmpty || username.isEmpty != password.isEmpty) {
                  showCoveFeedback(dialog, '请填写 API Key，用户名与密码需同时填写或留空');
                  return;
                }
                Navigator.pop(dialog, true);
              },
            ),
          ],
        ),
      );
      if (save == null) return;
      await OpenSubtitlesService.save({
        if (save) 'key': apiKey,
        if (save && username.isNotEmpty) ...{
          'username': username,
          'password': password,
        },
      });
      if (context.mounted) showCoveFeedback(context, save ? '配置已保存' : '配置已移除');
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '无法读写 OpenSubtitles 配置',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  List<Widget> _subtitleTiles(BuildContext context) => [
    SubtitleStylePreviewCard(preferences: preferences),
    if (!kIsWeb)
      CoveSettingsTile(
        icon: Icons.subtitles_outlined,
        title: 'OpenSubtitles',
        subtitle: '配置 API Key 与可选下载账号',
        onTap: () => _configureOpenSubtitles(context),
      ),
    if (!kIsWeb)
      CoveSettingsTile(
        icon: Icons.search_rounded,
        title: '射手网字幕',
        subtitle: '配置独立在线字幕来源',
        onTap: () => Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => const AssrtSubtitleSettingsPage(),
          ),
        ),
      ),
    CoveSettingsSwitchTile(
      icon: Icons.subtitles_outlined,
      title: context.l10n.text('记住字幕'),
      value: preferences.rememberSubtitleTrack,
      onChanged: preferences.setRememberSubtitleTrack,
    ),
    _trackLanguageTile(context, audio: false),
    CoveSettingsSwitchTile(
      icon: Icons.translate_rounded,
      title: context.l10n.text('仅外语自动开启字幕'),
      value: preferences.playerUiPreferences.foreignSubtitlesOnly,
      onChanged: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(foreignSubtitlesOnly: value),
      ),
    ),
    if (!kIsWeb)
      CoveSettingsChoiceTile<SubtitleChineseConversionPreference>(
        icon: Icons.translate_rounded,
        title: context.l10n.text('自动字幕简繁转换'),
        description: context.l10n.text('仅转换可读取的 UTF-8 文本字幕；图片和烧录字幕不支持。'),
        value: preferences.subtitleChineseConversion,
        choices: [
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.off,
            label: context.l10n.text('关闭'),
          ),
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.simplified,
            label: context.l10n.text('转换为简体'),
          ),
          CoveSettingsChoice(
            value: SubtitleChineseConversionPreference.traditional,
            label: context.l10n.text('转换为繁体'),
          ),
        ],
        onSelected: preferences.setSubtitleChineseConversion,
      ),
    CoveSettingsChoiceTile<TrackLanguagePreference>(
      icon: Icons.closed_caption_outlined,
      title: context.l10n.text('默认次字幕语言'),
      subtitle: context.l10n.text('仅 MPV 双字幕可用；已记住的手动选择优先'),
      value: preferences.secondarySubtitleLanguage,
      choices: [
        CoveSettingsChoice(
          value: TrackLanguagePreference.system,
          label: context.l10n.text('关闭'),
        ),
        for (final language in TrackLanguagePreference.values.skip(1))
          CoveSettingsChoice(
            value: language,
            label: context.l10n.text(_trackLanguageLabel(language)),
          ),
      ],
      onSelected: preferences.setSecondarySubtitleLanguage,
    ),
    CoveSettingsSliderTile(
      icon: Icons.format_size_outlined,
      title: context.l10n.text('字幕大小'),
      value: preferences.subtitleScale,
      min: .5,
      max: 2,
      divisions: 30,
      valueLabel: '${(preferences.subtitleScale * 100).round()}%',
      onChanged: preferences.setSubtitleScale,
    ),
    CoveSettingsSliderTile(
      icon: Icons.format_size_outlined,
      title: context.l10n.text('次字幕字号'),
      value: preferences.secondarySubtitleScale,
      min: .5,
      max: 2,
      divisions: 30,
      valueLabel: '${(preferences.secondarySubtitleScale * 100).round()}%',
      onChanged: preferences.setSecondarySubtitleScale,
    ),
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
      CoveSettingsChoiceTile<ExoAssRenderMode>(
        icon: Icons.subtitles_outlined,
        title: 'Exo 特效字幕渲染模式',
        subtitle: 'OpenGL 默认加速，遇到显示异常可改用 Canvas。重新打开视频生效。',
        value: preferences.exoAssRenderMode,
        choices: const [
          CoveSettingsChoice(value: ExoAssRenderMode.openGl, label: 'OpenGL'),
          CoveSettingsChoice(value: ExoAssRenderMode.canvas, label: 'Canvas'),
        ],
        onSelected: preferences.setExoAssRenderMode,
      ),
      CoveSettingsChoiceTile<int>(
        icon: Icons.aspect_ratio,
        title: '特效字幕渲染上限',
        subtitle: '限制高分屏上的字幕绘制开销，重新打开视频生效。',
        value: preferences.exoAssMaxRenderPixels,
        choices: const [
          CoveSettingsChoice(value: 0, label: '不限制'),
          CoveSettingsChoice(value: 2073600, label: '1080p'),
          CoveSettingsChoice(value: 921600, label: '720p'),
        ],
        onSelected: preferences.setExoAssMaxRenderPixels,
      ),
    ],
    CoveSettingsTile(
      icon: Icons.font_download_outlined,
      title: context.l10n.text('自定义字幕字体'),
      subtitle: context.l10n.text('支持 TTF 和 OTF，重新打开视频后生效。'),
      value: preferences.subtitleFontFileName ?? context.l10n.text('内置字体'),
      onTap: () => _selectSubtitleFont(context),
    ),
    if (preferences.subtitleFontPath != null) ...[
      CoveSettingsTile(
        icon: Icons.preview_outlined,
        title: context.l10n.text('预览字幕字体'),
        onTap: () => _previewSubtitleFont(context),
      ),
      CoveSettingsTile(
        icon: Icons.restore_outlined,
        title: context.l10n.text('恢复内置字幕字体'),
        subtitle: context.l10n.text('移除当前字幕字体设置，保留原始字体文件。'),
        onTap: preferences.clearSubtitleFont,
      ),
    ],
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_bottom_outlined,
      title: context.l10n.text('字幕位置'),
      value: 1 - preferences.subtitleBottomPadding,
      min: 0,
      max: 1,
      divisions: 100,
      valueLabel: '${((1 - preferences.subtitleBottomPadding) * 100).round()}%',
      onChanged: (value) => preferences.setSubtitleBottomPadding(1 - value),
    ),
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_top_outlined,
      title: context.l10n.text('字幕顶部边距'),
      value: preferences.subtitleTopPadding,
      min: 0,
      max: .3,
      divisions: 30,
      valueLabel: '${(preferences.subtitleTopPadding * 100).round()}%',
      onChanged: preferences.setSubtitleTopPadding,
    ),
    CoveSettingsTile(
      icon: Icons.color_lens_outlined,
      title: context.l10n.text('字幕颜色'),
      trailing: SizedBox(
        width: 116,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                _subtitleColorLabel(preferences.subtitleColor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
              ),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: Color(preferences.subtitleColor),
                shape: CircleBorder(
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: const SizedBox.square(dimension: 22),
            ),
          ],
        ),
      ),
      onTap: () => _showSubtitleColorPicker(context, preferences),
    ),
    CoveSettingsTile(
      icon: Icons.format_color_fill_outlined,
      title: context.l10n.text('字幕背景颜色'),
      trailing: DecoratedBox(
        decoration: BoxDecoration(
          color: Color(preferences.subtitleBackgroundColor),
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: const SizedBox.square(dimension: 22),
      ),
      onTap: () => _showSubtitleBackgroundColorPicker(context, preferences),
    ),
    CoveSettingsSliderTile(
      icon: Icons.opacity_outlined,
      title: context.l10n.text('字幕背景透明度'),
      value: preferences.subtitleBackgroundOpacity,
      min: 0,
      max: 1,
      divisions: 20,
      valueLabel: '${(preferences.subtitleBackgroundOpacity * 100).round()}%',
      onChanged: preferences.setSubtitleBackgroundOpacity,
    ),
    CoveSettingsSliderTile(
      icon: Icons.opacity_outlined,
      title: context.l10n.text('字幕透明度'),
      value: preferences.subtitleOpacity,
      min: .2,
      max: 1,
      divisions: 80,
      valueLabel: '${(preferences.subtitleOpacity * 100).round()}%',
      onChanged: preferences.setSubtitleOpacity,
    ),
    CoveSettingsSliderTile(
      icon: Icons.border_style_outlined,
      title: context.l10n.text('字幕描边'),
      value: preferences.subtitleOutlineSize,
      min: 0,
      max: 8,
      divisions: 32,
      valueLabel: preferences.subtitleOutlineSize.toStringAsFixed(1),
      onChanged: preferences.setSubtitleOutlineSize,
    ),
    CoveSettingsSliderTile(
      icon: Icons.blur_on_outlined,
      title: context.l10n.text('字幕阴影'),
      value: preferences.subtitleShadowOffset,
      min: 0,
      max: 8,
      divisions: 32,
      valueLabel: preferences.subtitleShadowOffset.toStringAsFixed(1),
      onChanged: preferences.setSubtitleShadowOffset,
    ),
    CoveSettingsTile(
      icon: Icons.restart_alt_outlined,
      title: context.l10n.text('恢复字幕样式'),
      subtitle: context.l10n.text('恢复字幕字号、位置和基础样式，并立即应用到当前播放。'),
      onTap: preferences.resetSubtitleStyle,
    ),
  ];

  Future<void> _previewSubtitleFont(BuildContext context) async {
    try {
      final loaded = await SubtitleFontRuntime.load(
        preferences.subtitleFontPath,
      );
      if (!context.mounted) return;
      if (!loaded) throw StateError('字幕字体不可用');
      await showCoveDialog<void>(
        context,
        builder: (dialog) => CoveDialog(
          title: Text(preferences.subtitleFontFamily ?? '字幕字体'),
          content: Text(
            '夜色落在海面上。\nLights on the sea. 0123',
            style: TextStyle(
              fontFamily: SubtitleFontRuntime.family,
              fontSize: 18 * preferences.subtitleScale,
              height: 1.5,
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('关闭'),
              onPressed: () => Navigator.pop(dialog),
            ),
          ],
        ),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法加载字幕字体，请重新导入'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _selectSubtitleFont(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
        ],
      );
      if (selected == null) return;
      final font = await const SubtitleFontStore().import(selected);
      if (!await SubtitleFontRuntime.load(font.path)) {
        throw const FormatException('无法加载字幕字体，请重新导入');
      }
      await preferences.setSubtitleFont(
        path: font.path,
        family: font.family,
        fileName: font.fileName,
      );
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.format('已应用字体：{name}', {'name': font.family}),
        severity: CoveFeedbackSeverity.success,
      );
    } on FormatException catch (error) {
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!context.mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法导入字幕字体'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}
