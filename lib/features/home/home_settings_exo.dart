part of 'home_page.dart';

extension _HomeSettingsExo on _SettingsTabState {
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

  List<Widget> _exoVideoTiles(BuildContext context) => [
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
    CoveSettingsChoiceTile<ExoHdrMode>(
      icon: Icons.hdr_on_outlined,
      title: context.l10n.text('合成杜比视界（实验）'),
      subtitle: context.l10n.text('仅支持兼容的 HEVC 10 位片源和 P8 设备，失败时恢复原始 HDR'),
      value: preferences.playerUiPreferences.exoHdrMode,
      choices: [
        CoveSettingsChoice(
          value: ExoHdrMode.original,
          label: context.l10n.text('保留原始 HDR'),
        ),
        const CoveSettingsChoice(
          value: ExoHdrMode.hdr10Plus,
          label: 'HDR10+ → P8.1',
        ),
        const CoveSettingsChoice(
          value: ExoHdrMode.hdr10,
          label: 'HDR10 → P8.1',
        ),
        const CoveSettingsChoice(value: ExoHdrMode.hlg, label: 'HLG → P8.4'),
        CoveSettingsChoice(
          value: ExoHdrMode.all,
          label: context.l10n.text('所有兼容的 HDR 片源'),
        ),
      ],
      onSelected: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(exoHdrMode: value),
      ),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.hdr_on_outlined,
      title: 'DV P5 GPU 兼容渲染',
      subtitle: '无原生 P5 解码时尝试使用 HEVC Main10 和 OpenGL 转为 SDR，失败时提示切换 MPV。',
      value: preferences.playerUiPreferences.exoP5Rpu,
      onChanged: (enabled) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(exoP5Rpu: enabled),
      ),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.slow_motion_video_outlined,
      title: context.l10n.text('AI 插帧（实验）'),
      subtitle: context.l10n.text(
        preferences.exoVideoDecodeMode == ExoVideoDecodeMode.hardwareOnly
            ? '仅硬件解码时不可用，请先调整视频解码策略'
            : '使用 FFmpeg 软解，仅限 1080p、30 帧以内的 SDR 点播。过热或推理过慢时暂停插帧',
      ),
      value: preferences.playerUiPreferences.exoInterpolation,
      enabled:
          preferences.exoVideoDecodeMode != ExoVideoDecodeMode.hardwareOnly ||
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
  ];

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
      ..._exoVideoTiles(context),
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
}
