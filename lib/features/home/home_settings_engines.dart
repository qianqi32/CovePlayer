part of 'home_page.dart';

extension _HomeSettingsEngines on _SettingsTabState {
  Widget _cacheUsageTile(BuildContext context, {required bool mpv}) =>
      CoveSettingsTile(
        icon: Icons.storage_outlined,
        title: mpv ? 'MPV 在线缓存用量' : 'Media3 在线缓存用量',
        subtitle: mpv ? '支持 Range 且提供版本标识的直放文件，下次打开生效' : '查看磁盘占用',
        onTap: () async {
          try {
            final bytes = mpv
                ? await MpvOnlineCache.usage()
                : await Media3Video.control.invokeMethod<int>(
                    'streamingCacheUsage',
                  );
            if (!context.mounted || bytes == null) return;
            String size(int value) =>
                '${(value / 1048576).toStringAsFixed(1)} MiB';
            final details = [
              '已占用 ${size(bytes)}',
              if (mpv) ...[
                MpvOnlineCache.status,
                '本次运行预读写入 ${size(MpvOnlineCache.preloadBytes)}',
                '本次运行缓存读取 ${size(MpvOnlineCache.hitBytes)}',
              ],
            ];
            await showCoveDialog<void>(
              context,
              builder: (dialog) => CoveDialog(
                title: Text(mpv ? 'MPV 在线缓存' : 'Media3 在线缓存'),
                content: Text(details.join('\n')),
                actions: [
                  CoveDialogAction(
                    label: '关闭',
                    onPressed: () => Navigator.pop(dialog),
                  ),
                ],
              ),
            );
          } on Object {
            if (context.mounted) {
              showCoveFeedback(
                context,
                '读取缓存占用失败',
                severity: CoveFeedbackSeverity.error,
              );
            }
          }
        },
      );

  List<Widget> _mpvTiles(BuildContext context, {bool grouped = false}) => [
    if (!kIsWeb) ...[
      CoveSettingsChoiceTile<StreamingCacheSize>(
        icon: Icons.sd_storage_outlined,
        title: '在线磁盘缓存上限',
        value: preferences.mpvStreamingCacheSize,
        choices: [
          CoveSettingsChoice(
            value: StreamingCacheSize.wifi,
            label: isWindowsDesktop ? '自动 · 仅 Wi-Fi 2 GB' : '自动 · 仅 Wi-Fi 1 GB',
          ),
          const CoveSettingsChoice(value: StreamingCacheSize.off, label: '关闭'),
          const CoveSettingsChoice(value: StreamingCacheSize.mb256, label: '256 MB'),
          const CoveSettingsChoice(value: StreamingCacheSize.mb512, label: '512 MB'),
          const CoveSettingsChoice(value: StreamingCacheSize.gb1, label: '1 GB'),
          const CoveSettingsChoice(value: StreamingCacheSize.gb2, label: '2 GB'),
        ],
        onSelected: preferences.setMpvStreamingCacheSize,
      ),
      _cacheUsageTile(context, mpv: true),
      CoveSettingsTile(
        icon: Icons.delete_outline,
        title: '清空 MPV 在线缓存',
        onTap: () async {
          try {
            await MpvOnlineCache.clear();
            if (context.mounted) showCoveFeedback(context, 'MPV 在线缓存已清空');
          } on StateError {
            if (context.mounted) showCoveFeedback(context, '请先关闭播放器或等待清理完成');
          } on Object {
            if (context.mounted) {
              showCoveFeedback(
                context,
                '清理失败，请检查磁盘权限',
                severity: CoveFeedbackSeverity.error,
              );
            }
          }
        },
      ),
    ],
    CoveSettingsTile(
      icon: Icons.upload_file_outlined,
      title: context.l10n.text('导入 mpv.conf'),
      subtitle: preferences.mpvCustomConfiguration.isEmpty
          ? context.l10n.text('未导入自定义配置')
          : context.l10n.text('已保存；不兼容的旧配置将提示并跳过'),
      onTap: () => _importMpvConfiguration(context),
    ),
    CoveSettingsTile(
      icon: Icons.edit_note_outlined,
      title: context.l10n.text('编辑 mpv.conf'),
      subtitle: context.l10n.text('每行使用 option=value'),
      onTap: () => _editMpvConfiguration(context),
    ),
    CoveSettingsTile(
      icon: Icons.restore_outlined,
      title: context.l10n.text('恢复 MPV 默认设置'),
      trailing:
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
          ? Text(
              context.l10n.text('重置'),
              style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            )
          : null,
      onTap: () => _resetMpvAdvancedSettings(context),
    ),
    if (isWindowsDesktop) ...[
      CoveSettingsTile(
        icon: Icons.folder_open_outlined,
        title: context.l10n.text('外部 mpv 可执行文件'),
        subtitle: _externalMpvConfigStore.isConfigured
            ? _externalMpvConfigStore.config.executablePath
            : context.l10n.text('未配置'),
        onTap: () => _selectExternalMpvExecutable(context),
      ),
      CoveSettingsTile(
        icon: Icons.tune_outlined,
        title: context.l10n.text('外部 mpv 参数'),
        subtitle: _externalMpvConfigStore.config.arguments.isEmpty
            ? context.l10n.text('未设置自定义参数')
            : context.l10n.format('{count} 项参数', {
                'count': _externalMpvConfigStore.config.arguments.length,
              }),
        onTap: () => _editExternalMpvArguments(context),
      ),
    ],
    CoveSettingsChoiceTile<DecoderPreference>(
      icon: Icons.memory_outlined,
      title: context.l10n.text('解码策略'),
      value: preferences.mpvDecoderPreference,
      choices: [
        CoveSettingsChoice(
          value: DecoderPreference.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferHardware,
          label: context.l10n.text('硬件解码器'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.hardwareCopy,
          label: context.l10n.text('硬件解码器+'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferSoftware,
          label: context.l10n.text('软件解码器'),
        ),
      ],
      onSelected: preferences.setMpvDecoderPreference,
    ),
    if (!grouped) _cellularBufferTile(),
    CoveSettingsChoiceTile<BufferPreset>(
      icon: Icons.downloading_outlined,
      title: context.l10n.text('缓冲预设'),
      value: preferences.mpvBufferPreset,
      choices: _bufferPresetChoices(context),
      onSelected: preferences.setMpvBufferPreset,
    ),
    CoveSettingsChoiceTile<BufferTimeLimit>(
      icon: Icons.timer_outlined,
      title: context.l10n.text('缓冲时长上限'),
      value: preferences.mpvBufferTimeLimit,
      choices: _SettingsTabState._bufferTimeLimitChoices,
      onSelected: preferences.setMpvBufferTimeLimit,
    ),
    if (!grouped || isWindowsDesktop)
      CoveSettingsChoiceTile<BufferByteLimit>(
        icon: Icons.storage_outlined,
        title: context.l10n.text('缓冲容量上限'),
        value: preferences.mpvBufferByteLimit,
        choices: [
          ..._SettingsTabState._bufferByteLimitChoices,
          if (isWindowsDesktop)
            const CoveSettingsChoice(value: BufferByteLimit.mib256, label: '256 MiB'),
        ],
        onSelected: preferences.setMpvBufferByteLimit,
      ),
    if (!grouped) _enhancementTile(context),
    CoveSettingsSwitchTile(
      icon: Icons.auto_awesome_outlined,
      title: context.l10n.text('gpu-next 渲染'),
      subtitle: context.l10n.text('使用 libplacebo 新版 GPU 渲染路径'),
      value: preferences.mpvGpuNextEnabled,
      onChanged: preferences.setMpvGpuNextEnabled,
    ),
    if (isWindowsDesktop) ...[
      CoveSettingsChoiceTile<MpvHdrToneMapping>(
        icon: Icons.hdr_on_outlined,
        title: context.l10n.text('MPV HDR 色调映射'),
        subtitle: context.l10n.text('杜比视界自动修正开启时仍使用其专用设置'),
        value: preferences.playerUiPreferences.mpvHdrToneMapping,
        choices: const [
          CoveSettingsChoice(value: MpvHdrToneMapping.automatic, label: '自动'),
          CoveSettingsChoice(value: MpvHdrToneMapping.bt2390, label: 'BT.2390'),
          CoveSettingsChoice(value: MpvHdrToneMapping.spline, label: 'Spline'),
          CoveSettingsChoice(value: MpvHdrToneMapping.hable, label: 'Hable'),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          preferences.playerUiPreferences.copyWith(mpvHdrToneMapping: value),
        ),
      ),
      CoveSettingsChoiceTile<int>(
        icon: Icons.brightness_high_outlined,
        title: context.l10n.text('MPV HDR 目标峰值'),
        subtitle: context.l10n.text('请按 HDR 显示设备能力设置；SDR 输出也可能受影响'),
        value: preferences.playerUiPreferences.mpvHdrTargetPeakNits,
        choices: const [
          CoveSettingsChoice(value: 0, label: '自动'),
          CoveSettingsChoice(value: 203, label: '203 尼特'),
          CoveSettingsChoice(value: 300, label: '300 尼特'),
          CoveSettingsChoice(value: 400, label: '400 尼特'),
          CoveSettingsChoice(value: 600, label: '600 尼特'),
          CoveSettingsChoice(value: 1000, label: '1000 尼特'),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          preferences.playerUiPreferences.copyWith(mpvHdrTargetPeakNits: value),
        ),
      ),
    ],
    CoveSettingsSwitchTile(
      icon: Icons.speed_outlined,
      title: context.l10n.text('快速解码'),
      subtitle: context.l10n.text('降低软解负载，可能轻微影响画质'),
      value: preferences.mpvFastDecodeEnabled,
      onChanged: preferences.setMpvFastDecodeEnabled,
    ),
    CoveSettingsChoiceTile<MpvDolbyVisionMode>(
      icon: Icons.hdr_on_outlined,
      title: context.l10n.text('杜比视界修正'),
      value: preferences.mpvDolbyVisionMode,
      choices: const [
        CoveSettingsChoice(value: MpvDolbyVisionMode.off, label: '关闭'),
        CoveSettingsChoice(value: MpvDolbyVisionMode.hardware, label: '硬件修正'),
        CoveSettingsChoice(
          value: MpvDolbyVisionMode.software,
          label: '软件重映射（P5 偏色时尝试）',
        ),
      ],
      onSelected: preferences.setMpvDolbyVisionMode,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.sync_rounded,
      title: '弱网断流自动重连',
      subtitle: '仅适用于 HTTP 和 HTTPS 视频流',
      value: preferences.mpvReconnectEnabled,
      onChanged: preferences.setMpvReconnectEnabled,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.aspect_ratio_outlined,
      title: context.l10n.text('图形字幕拉伸到屏幕'),
      subtitle: context.l10n.text('将 PGS 等图形字幕按显示区域缩放'),
      value: preferences.mpvStretchImageSubtitlesEnabled,
      onChanged: preferences.setMpvStretchImageSubtitlesEnabled,
    ),
    CoveSettingsSliderTile(
      icon: Icons.vertical_align_top_outlined,
      title: context.l10n.text('次字幕位置'),
      value: preferences.secondarySubtitlePosition.toDouble(),
      min: 0,
      max: 150,
      divisions: 150,
      valueLabel: '${preferences.secondarySubtitlePosition}%',
      onChanged: (value) =>
          preferences.setSecondarySubtitlePosition(value.round()),
    ),
    CoveSettingsChoiceTile<SubtitleAssOverride>(
      icon: Icons.closed_caption_outlined,
      title: context.l10n.text('ASS 主字幕样式覆盖'),
      value: preferences.primaryAssOverride,
      choices: _assOverrideChoices(context),
      onSelected: preferences.setPrimaryAssOverride,
    ),
    CoveSettingsChoiceTile<SubtitleAssOverride>(
      icon: Icons.subtitles_outlined,
      title: context.l10n.text('ASS 次字幕样式覆盖'),
      value: preferences.secondaryAssOverride,
      choices: _assOverrideChoices(context),
      onSelected: preferences.setSecondaryAssOverride,
    ),
    CoveSettingsSliderTile(
      icon: Icons.sync_alt_outlined,
      title: context.l10n.text('字幕延迟'),
      value: preferences.subtitleDelayMilliseconds.toDouble(),
      min: -10000,
      max: 10000,
      divisions: 400,
      valueLabel: _subtitleDelayLabel(preferences.subtitleDelayMilliseconds),
      onChanged: (value) =>
          preferences.setSubtitleDelayMilliseconds(value.round()),
    ),
  ];

  Future<void> _importMpvConfiguration(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'mpv.conf', extensions: ['conf', 'txt']),
        ],
      );
      if (selected == null) return;
      final bytes = await selected.readAsBytes();
      if (bytes.length > 256 * 1024) {
        throw const FormatException('mpv.conf 不能超过 256 KB');
      }
      final text = utf8.decode(bytes, allowMalformed: false);
      await preferences.setMpvCustomConfiguration(text);
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('mpv.conf 已导入'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.format('无法导入 mpv.conf：{error}', {'error': '$error'}),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _editCarouselExclusionRules(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.carouselExclusionRules,
    );
    try {
      final value = await showCoveDialog<String>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: Text(context.l10n.text('轮播排除项')),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(
                    '只影响服务器媒体轮播。与条目的任一类型或分级完整匹配时排除，不区分大小写；每行一条，也可用逗号分隔。',
                  ),
                ),
                const SizedBox(height: 12),
                CoveTextField(
                  controller: input,
                  minLines: 5,
                  maxLines: 10,
                  placeholder: 'Horror\nR',
                ),
              ],
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: context.l10n.text('应用'),
              tone: CoveButtonTone.filled,
              onPressed: () {
                if (input.text.trim().length > 1024) {
                  showCoveFeedback(
                    dialogContext,
                    '轮播排除规则最多 1024 个字符',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, input.text);
              },
            ),
          ],
        ),
      );
      if (value == null) return;
      await preferences.setCarouselExclusionRules(value);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      input.dispose();
    }
  }

  Future<void> _editMpvConfiguration(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.mpvCustomConfiguration,
    );
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('编辑 mpv.conf')),
        constraints:
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent
            ? const BoxConstraints(maxWidth: 600)
            : null,
        content: SizedBox(
          width: 560,
          child: CoveTextField(
            controller: input,
            minLines: 10,
            maxLines: 18,
            placeholder: 'deband=yes\nscale=bilinear\n# 仅允许画质与同步参数',
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null) return;
    try {
      await preferences.setMpvCustomConfiguration(value);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _resetMpvAdvancedSettings(BuildContext context) async {
    await Future.wait([
      preferences.setMpvCustomConfiguration(''),
      preferences.setMpvGpuNextEnabled(false),
      preferences.setMpvFastDecodeEnabled(false),
      preferences.setMpvDolbyVisionFixEnabled(true),
      preferences.setMpvReconnectEnabled(true),
      preferences.setMpvStretchImageSubtitlesEnabled(false),
      preferences.setMpvDecoderPreference(DecoderPreference.automatic),
      preferences.setMpvBufferPreset(BufferPreset.balanced),
      preferences.setMpvBufferTimeLimit(BufferTimeLimit.seconds60),
      preferences.setMpvBufferByteLimit(BufferByteLimit.mib64),
      preferences.setAnime4kMode(Anime4kMode.off),
      preferences.setSecondarySubtitlePosition(0),
      preferences.setPrimaryAssOverride(SubtitleAssOverride.no),
      preferences.setSecondaryAssOverride(SubtitleAssOverride.strip),
    ]);
    if (context.mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('MPV 高级设置已恢复默认'),
        severity: CoveFeedbackSeverity.success,
      );
    }
  }

  Future<void> _selectExternalMpvExecutable(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'mpv', extensions: ['exe', 'com']),
        ],
      );
      if (selected == null) return;
      await _externalMpvConfigStore.setExecutablePath(selected.path);
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('外部 mpv 可执行文件已保存'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存外部 mpv 配置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _editExternalMpvArguments(BuildContext context) async {
    final input = TextEditingController(
      text: _externalMpvConfigStore.config.arguments.join('\n'),
    );
    final raw = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('外部 mpv 参数')),
        constraints:
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent
            ? const BoxConstraints(maxWidth: 560)
            : null,
        content: SizedBox(
          width: 520,
          child: CoveTextField(
            controller: input,
            minLines: 6,
            maxLines: 12,
            placeholder: '--profile=gpu-hq\n--volume=80',
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (raw == null) return;
    try {
      await _externalMpvConfigStore.setArguments(raw.split(RegExp(r'\r?\n')));
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('外部 mpv 参数已保存'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on FormatException catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存外部 mpv 参数'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<bool> _importInterpolationModel(BuildContext context) async {
    try {
      final size = await Media3Video.control.invokeMethod<String>(
        'importInterpolationModel',
      );
      if (size == null || !context.mounted) return false;
      showCoveFeedback(
        context,
        context.l10n.format('插帧模型已导入（{size}）', {
          'size': size == 'dynamic' ? context.l10n.text('动态尺寸') : size,
        }),
        severity: CoveFeedbackSeverity.success,
      );
      return true;
    } on PlatformException catch (error) {
      if (context.mounted) {
        final message = switch (error.code) {
          'busy' => '请先完成当前的文件选择',
          'picker_unavailable' => '无法打开文件选择器',
          'runtime_unavailable' => '当前设备无法加载推理引擎',
          _ => '无法导入，请检查模型格式、大小和存储空间',
        };
        showCoveFeedback(
          context,
          context.l10n.text(message),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    }
  }

  List<Widget> _exoPlayerTiles(
    BuildContext context, {
    bool grouped = false,
  }) => [
    _cacheUsageTile(context, mpv: false),
    CoveSettingsSwitchTile(
      icon: Icons.notifications_active_outlined,
      title: context.l10n.text('Media Session'),
      subtitle: context.l10n.text('启用系统媒体通知、锁屏控制和后台播放服务'),
      value: preferences.mediaSessionEnabled,
      onChanged: preferences.setMediaSessionEnabled,
    ),
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
      CoveSettingsChoiceTile<ExoVideoDecodeMode>(
        icon: Icons.memory_outlined,
        title: context.l10n.text('视频解码策略'),
        value: preferences.exoVideoDecodeMode,
        choices: const [
          CoveSettingsChoice(
            value: ExoVideoDecodeMode.automatic,
            label: '自动（硬解失败回退软解）',
          ),
          CoveSettingsChoice(
            value: ExoVideoDecodeMode.hardwareOnly,
            label: '仅硬件解码',
          ),
          CoveSettingsChoice(
            value: ExoVideoDecodeMode.preferSoftware,
            label: '优先软件解码',
          ),
        ],
        onSelected: preferences.setExoVideoDecodeMode,
      ),
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
      CoveSettingsChoiceTile<ExoHdrMode>(
        icon: Icons.hdr_on_outlined,
        title: context.l10n.text('合成杜比视界（实验）'),
        subtitle: context.l10n.text('仅支持兼容的 HEVC 10 位片源和 P8 设备，失败时恢复原始 HDR'),
        value: preferences.playerUiPreferences.exoHdrMode,
        choices: [
          CoveSettingsChoice(value: ExoHdrMode.original, label: context.l10n.text('保留原始 HDR')),
          const CoveSettingsChoice(value: ExoHdrMode.hdr10Plus, label: 'HDR10+ → P8.1'),
          const CoveSettingsChoice(value: ExoHdrMode.hdr10, label: 'HDR10 → P8.1'),
          const CoveSettingsChoice(value: ExoHdrMode.hlg, label: 'HLG → P8.4'),
          CoveSettingsChoice(value: ExoHdrMode.all, label: context.l10n.text('所有兼容的 HDR 片源')),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          preferences.playerUiPreferences.copyWith(exoHdrMode: value),
        ),
      ),
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
      CoveSettingsSwitchTile(
        icon: Icons.slow_motion_video_outlined,
        title: context.l10n.text('AI 插帧（实验）'),
        subtitle: context.l10n.text(
          preferences.exoVideoDecodeMode == ExoVideoDecodeMode.hardwareOnly
              ? '仅硬件解码时不可用，请先调整视频解码策略'
              : '使用 FFmpeg 软解，仅限 1080p、30 帧以内的 SDR 点播。过热或推理过慢时暂停插帧',
        ),
        value: preferences.playerUiPreferences.exoInterpolation,
        enabled: preferences.exoVideoDecodeMode != ExoVideoDecodeMode.hardwareOnly ||
            preferences.playerUiPreferences.exoInterpolation,
        onChanged: (enabled) async {
          if (enabled) {
            final installed = await Media3Video.control.invokeMethod<bool>(
              'hasInterpolationModel',
            );
            if (!context.mounted) return;
            if (installed != true && !await _importInterpolationModel(context)) {
              return;
            }
          }
          if (!context.mounted) return;
          await preferences.setPlayerUiPreferences(
            preferences.playerUiPreferences.copyWith(exoInterpolation: enabled),
          );
        },
      ),
      CoveSettingsTile(
        icon: Icons.file_open_outlined,
        title: context.l10n.text('导入或替换 RIFE 模型'),
        subtitle: context.l10n.text(
          '请选择可信的单文件 ONNX 模型（FP32、RGB、NCHW，最大 64 MiB），仅保存在本机',
        ),
        onTap: () => _importInterpolationModel(context),
      ),
    ],
    CoveSettingsChoiceTile<DecoderPreference>(
      icon: Icons.audiotrack_outlined,
      title: context.l10n.text('音频解码策略'),
      value: preferences.exoAudioDecoderPreference,
      choices: [
        CoveSettingsChoice(
          value: DecoderPreference.automatic,
          label: context.l10n.text('自动'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferHardware,
          label: context.l10n.text('硬件解码器'),
        ),
        CoveSettingsChoice(
          value: DecoderPreference.preferSoftware,
          label: context.l10n.text('软件解码器'),
        ),
      ],
      onSelected: preferences.setExoAudioDecoderPreference,
    ),
    if (!grouped) _cellularBufferTile(),
    CoveSettingsChoiceTile<BufferPreset>(
      icon: Icons.downloading_outlined,
      title: context.l10n.text('缓冲预设'),
      value: preferences.exoBufferPreset,
      choices: _bufferPresetChoices(context),
      onSelected: preferences.setExoBufferPreset,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.hourglass_top_outlined,
      title: context.l10n.text('起播预加载时长'),
      value: preferences.exoStartupBufferSeconds,
      choices: const [
        CoveSettingsChoice(value: 0, label: '自动'),
        CoveSettingsChoice(value: 2, label: '2 秒'),
        CoveSettingsChoice(value: 5, label: '5 秒'),
        CoveSettingsChoice(value: 10, label: '10 秒'),
        CoveSettingsChoice(value: 15, label: '15 秒'),
      ],
      onSelected: preferences.setExoStartupBufferSeconds,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.playlist_play_outlined,
      title: context.l10n.text('HLS 缓冲优先'),
      subtitle: context.l10n.text(
        '对 .m3u8 流优先按时长缓冲，目标不少于 30 秒（受时长上限约束）；可能增加流量',
      ),
      value: preferences.exoHlsPrefetchEnabled,
      onChanged: preferences.setExoHlsPrefetchEnabled,
    ),
    CoveSettingsChoiceTile<BufferTimeLimit>(
      icon: Icons.timer_outlined,
      title: context.l10n.text('缓冲时长上限'),
      value: preferences.exoBufferTimeLimit,
      choices: _SettingsTabState._bufferTimeLimitChoices,
      onSelected: preferences.setExoBufferTimeLimit,
    ),
    if (!grouped)
      CoveSettingsChoiceTile<BufferByteLimit>(
        icon: Icons.storage_outlined,
        title: context.l10n.text('缓冲容量上限'),
        value: preferences.exoBufferByteLimit,
        choices: _SettingsTabState._bufferByteLimitChoices,
        onSelected: preferences.setExoBufferByteLimit,
      ),
    CoveSettingsChoiceTile<StreamingCacheSize>(
      icon: Icons.sd_storage_outlined,
      title: context.l10n.text('磁盘缓存大小'),
      value: preferences.exoStreamingCacheSize,
      choices: [
        const CoveSettingsChoice(
          value: StreamingCacheSize.wifi,
          label: '自动 · 仅 Wi-Fi 1 GB',
        ),
        CoveSettingsChoice(
          value: StreamingCacheSize.off,
          label: context.l10n.text('关闭'),
        ),
        const CoveSettingsChoice(
          value: StreamingCacheSize.mb256,
          label: '256 MB',
        ),
        const CoveSettingsChoice(
          value: StreamingCacheSize.mb512,
          label: '512 MB',
        ),
        const CoveSettingsChoice(value: StreamingCacheSize.gb1, label: '1 GB'),
        const CoveSettingsChoice(value: StreamingCacheSize.gb2, label: '2 GB'),
      ],
      onSelected: preferences.setExoStreamingCacheSize,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.auto_delete_outlined,
      title: context.l10n.text('播放结束后清空磁盘缓存'),
      value: preferences.exoClearCacheAfterPlayback,
      onChanged: preferences.setExoClearCacheAfterPlayback,
    ),
    CoveSettingsTile(
      icon: Icons.delete_sweep_outlined,
      title: context.l10n.text('清空磁盘缓存'),
      subtitle: context.l10n.text('不会影响离线下载内容'),
      onTap: () async {
        try {
          await Media3Video.clearStreamingCache();
          if (context.mounted) {
            showCoveFeedback(context, context.l10n.text('磁盘缓存已清空'));
          }
        } on PlatformException catch (error) {
          if (context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text(
                error.code == 'cache_clear_busy'
                    ? '请先关闭播放器或等待当前清理完成'
                    : '清空磁盘缓存失败，请重试',
              ),
              severity: CoveFeedbackSeverity.warning,
            );
          }
        } on Object {
          if (context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('清空磁盘缓存失败，请重试'),
              severity: CoveFeedbackSeverity.warning,
            );
          }
        }
      },
    ),
  ];

  Widget _enhancementTile(BuildContext context) =>
      CoveSettingsChoiceTile<Anime4kMode>(
        icon: Icons.auto_fix_high_outlined,
        title: context.l10n.text('画质增强'),
        subtitle: context.l10n.text('仅 MPV 支持，启动或重开媒体时应用'),
        value: preferences.anime4kMode,
        choices: _anime4kChoices(context),
        onSelected: preferences.setAnime4kMode,
      );

  Widget _cellularBufferTile() => CoveSettingsChoiceTile<int>(
    icon: Icons.network_cell,
    title: '移动网络预缓冲上限',
    value: preferences.cellularMb,
    choices: [
      for (final mb in [16, 32, 64])
        CoveSettingsChoice(value: mb, label: '$mb MiB'),
    ],
    onSelected: preferences.setCellularMb,
  );
}
