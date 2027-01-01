part of 'player_page.dart';

class _PlaybackStatisticsOverlay extends StatelessWidget {
  const _PlaybackStatisticsOverlay({
    required this.snapshot,
    this.selection = const [],
    required this.clock,
    required this.deviceStatus,
    required this.playbackSpeed,
    this.decoderChoices,
    this.asPanel = false,
  });

  final PlaybackInspectorSnapshot snapshot;
  final List<MapEntry<String, String>> selection;
  final String Function(Duration) clock;
  final PlayerDeviceStatus deviceStatus;
  final double playbackSpeed;
  final Widget? decoderChoices;
  final bool asPanel;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final sections = <({String title, List<MapEntry<String, String>> fields})>[
      (
        title: text.text('运行状态'),
        fields: _fields([
          MapEntry(text.text('选择的内核'), _enginePreference(text, snapshot.requestedEngine)),
          MapEntry(text.text('当前内核'), _playerEngineDisplayName(snapshot.engine)),
          MapEntry(text.text('内核状态'), _engineStage(text, snapshot.engineStage)),
          if (snapshot.engineReason != null)
            MapEntry(text.text('切换原因'), _engineReason(text, snapshot.engineReason)),
          MapEntry(text.text('播放方式'), _technical(snapshot.playMethod)),
          ...selection,
          MapEntry(
            text.text('播放状态'),
            snapshot.isBuffering
                ? text.text('缓冲中')
                : snapshot.isPlaying
                ? text.text('播放中')
                : text.text('已暂停'),
          ),
          MapEntry(text.text('倍速'), _speed(playbackSpeed)),
          MapEntry(
            text.text('进度'),
            '${clock(snapshot.position)} / ${clock(snapshot.duration)}',
          ),
          MapEntry(
            text.text('缓冲'),
            '${clock(snapshot.bufferAhead)} · ${clock(snapshot.bufferedPosition)}',
          ),
          MapEntry(
            text.text('可跳转'),
            snapshot.canSeek ? text.text('可用') : text.text('不可用'),
          ),
        ]),
      ),
      if (snapshot.transcodingReasons.isNotEmpty)
        (
          title: text.text('转码原因'),
          fields: [
            for (final reason in snapshot.transcodingReasons)
              MapEntry(
                text.text('限制'),
                _transcodingReasonDescription(text, reason),
              ),
          ],
        ),
      if (_videoFields(text).isNotEmpty)
        (title: text.text('视频'), fields: _videoFields(text)),
      if (_decoderFields(text).isNotEmpty)
        (title: text.text('解码'), fields: _decoderFields(text)),
      if (_audioFields(text).isNotEmpty)
        (title: text.text('音频'), fields: _audioFields(text)),
      if (_networkFields(text).isNotEmpty)
        (title: text.text('网络'), fields: _networkFields(text)),
    ];
    if (asPanel) {
      return _PlayerOverlayPanel(
        title: text.text('OSD 信息'),
        children: [
          ?decoderChoices,
          for (final section in sections)
            Container(
              margin: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final field in section.fields)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: Text(
                              field.key,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              field.value,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    }
    final spans = <InlineSpan>[];
    for (final section in sections) {
      spans.add(
        TextSpan(
          text: '${section.title}\n',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      for (final field in section.fields) {
        spans.add(
          TextSpan(
            text: '${field.key}  ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        spans.add(TextSpan(text: '${field.value}\n'));
      }
    }
    final maximumWidth = MediaQuery.sizeOf(context).width * .78;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maximumWidth.clamp(0, 620)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text.rich(
          TextSpan(children: spans),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            height: 1.3,
            fontWeight: FontWeight.w500,
            fontFeatures: [FontFeature.tabularFigures()],
            shadows: [
              Shadow(
                color: Color(0xE6000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<MapEntry<String, String>> _videoFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('视频编码'), _technical(snapshot.videoCodec)),
        MapEntry(text.text('分辨率'), _technical(snapshot.videoResolution)),
        MapEntry(text.text('帧率'), _frameRate(snapshot.videoFrameRate)),
        MapEntry(text.text('码率'), _bitrate(snapshot.videoBitrate)),
        MapEntry(text.text('片源动态范围'), _technical(snapshot.videoHdrFormat)),
        MapEntry('Dolby Vision', snapshot.dvDetails ?? ''),
        if (snapshot.mpvDvProfile != null)
          MapEntry('MPV Dolby Vision', 'P${snapshot.mpvDvProfile}'),
        if (snapshot.enhancementStatus != null || snapshot.mpvDvProfile == 7 ||
            snapshot.dvDetails?.startsWith('P7') == true)
          MapEntry('Dolby Vision 处理', snapshot.enhancementStatus ??
              (snapshot.dvDetails?.startsWith('P7 ->') == true ? '已丢弃增强层' : '增强层合成未验证')),
        MapEntry(snapshot.engine == 'MPV' ? 'MPV 渲染路径' : '渲染路径', snapshot.renderPath ?? ''),
        if (snapshot.interpolation case final String state) ...[
          MapEntry(text.text('AI 插帧'), _interpolationDescription(text, state)),
          MapEntry(text.text('已显示插帧'), '${snapshot.interpolatedFrames ?? 0}'),
        ],
        if (snapshot.renderTelemetry case final layers?) ...[
          MapEntry('MPV 片源', layers.sourceFormat),
          MapEntry('MPV 解码', layers.decodeState),
          MapEntry('MPV 渲染', layers.renderState),
          MapEntry('显示器声明能力', layers.displayState),
        ] else
          MapEntry('显示器声明能力', snapshot.displayHdr ?? text.text('未知')),
        MapEntry(text.text('显示端 HDR 输出'), text.text('未知')),
        MapEntry(text.text('色彩空间'), _colorInfo),
      ]);

  String _interpolationDescription(CoveLocalizations text, String state) {
    final reason = switch (state) {
      'model missing' => '未导入模型',
      'low memory' => '低内存设备',
      'incompatible source' => '片源或解码器不兼容',
      'hardware only' => '仅硬件解码',
      'live' => '直播',
      'stream type' => '不支持当前流类型',
      'decoder failed' => '软解失败',
      'profiling' => '正在评估设备性能',
      'PiP' => '画中画',
      'speed' => '非原速播放',
      'resolution' => '分辨率超限',
      'thermal' => '设备温度过高',
      'power saver' => '省电模式',
      'frame interval' => '帧间隔不适合插帧',
      'inference failed' => '模型推理失败',
      'runtime unavailable' => '当前设备无法加载推理引擎',
      _ => null,
    };
    if (reason != null) return text.text(reason);
    return state
        .replaceFirst('budget', text.text('推理超时，已停用'))
        .replaceFirst('profiling', text.text('正在评估设备性能'));
  }

  List<MapEntry<String, String>> _decoderFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('解码请求'), _decoderPreference(text, snapshot.decoderRequest)),
        MapEntry(text.text('实际解码'), _actualDecode(snapshot, text)),
        if (snapshot.videoBitDepth != null)
          MapEntry(text.text('位深'), '${snapshot.videoBitDepth} bit'),
        if (snapshot.renderedFrames != null)
          MapEntry(text.text('已渲染帧'), '${snapshot.renderedFrames}'),
        if (snapshot.decoderDrops != null)
          MapEntry(text.text('解码掉帧'), '${snapshot.decoderDrops}'),
        if (snapshot.inputBitrate != null)
          MapEntry(text.text('估算拉流速率'), '${(snapshot.inputBitrate! / 1000000).toStringAsFixed(2)} Mbps'),
        if (snapshot.stallReason != null)
          MapEntry(text.text('卡顿诊断'), text.text(snapshot.stallReason!)),
        MapEntry(text.text('视频解码器'), _technical(snapshot.videoDecoder)),
        if (snapshot.droppedFrames != null)
          MapEntry(text.text('掉帧'), '${snapshot.droppedFrames}'),
        MapEntry(text.text('音频解码器'), _technical(snapshot.audioDecoder)),
        if (snapshot.normalization != null && snapshot.normalization != 'off')
          MapEntry('响度处理', snapshot.normalization!),
        if ((snapshot.assCorrectionUs ?? 0) != 0)
          MapEntry('ASS 自动校准', '${(snapshot.assCorrectionUs! / 1000).toStringAsFixed(1)} ms'),
      ]);

  List<MapEntry<String, String>> _audioFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('音频编码'), _technical(snapshot.audioCodec)),
        MapEntry(text.text('音频输出'), _technical(snapshot.audioOutput)),
        MapEntry(text.text('码率'), _bitrate(snapshot.audioBitrate)),
      ]);

  List<MapEntry<String, String>> _networkFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('网络路由'), _technical(snapshot.networkRoute)),
        for (final entry in snapshot.startupMetrics.entries)
          MapEntry(entry.key, entry.value is int ? '${entry.value} ms' : entry.value.toString()),
        if (snapshot.switchFirstFrameMs != null)
          MapEntry(text.text('切集至首帧'), '${snapshot.switchFirstFrameMs} ms'),
        if (snapshot.preloadNegotiationMs != null)
          MapEntry(text.text('预读地址协商'), '${snapshot.preloadNegotiationMs} ms'),
        if (snapshot.preloadStatus != null)
          MapEntry(text.text('下一集预读'), _preloadStatus(text, snapshot.preloadStatus)),
        if (snapshot.preloadReason != null)
          MapEntry(text.text('预读原因'), _technical(snapshot.preloadReason)),
        if (snapshot.preloadBytes != null)
          MapEntry(text.text('已缓存字节'), '${snapshot.preloadBytes} B'),
        if (snapshot.preloadTakeover != null)
          MapEntry(text.text('媒体源接管'), _technical(snapshot.preloadTakeover)),
        if (snapshot.preloadRangeReused)
          MapEntry(text.text('当前播放读取预读范围缓存'), text.text('已观察到缓存读取'))
        else if (snapshot.preloadStatus == 'completed')
          MapEntry(text.text('切集缓存命中'), text.text('未确认')),
        MapEntry(text.text('网络'), _networkTypeLabel(deviceStatus.networkType)),
        if (deviceStatus.receiveBytesPerSecond != null)
          MapEntry(
            text.text('码率'),
            PlayerDeviceStatus.speedLabel(deviceStatus.receiveBytesPerSecond!),
          ),
      ]);

  List<MapEntry<String, String>> _fields(
    List<MapEntry<String, String>> fields,
  ) => asPanel
      ? fields
            .map(
              (field) => MapEntry(
                field.key,
                field.value.isEmpty ? '不可用' : field.value,
              ),
            )
            .toList(growable: false)
      : fields.where((field) => field.value.isNotEmpty).toList(growable: false);

  String _technical(String? value) =>
      sanitizePlaybackTechnicalValue(value) ?? '';

  String _enginePreference(CoveLocalizations text, String? value) {
    if (value == 'automatic') return text.text('自动');
    final name = _playerEngineDisplayName(value ?? '');
    return name == value ? _technical(value) : name;
  }

  String _engineStage(CoveLocalizations text, String? value) => switch (value) {
    'preparing' => text.text('准备中'),
    'first_frame' => text.text('已收到首帧'),
    'video_size_available' => text.text('视频尺寸已就绪'),
    'failed' => text.text('失败'),
    _ => text.text('未知'),
  };

  String _engineReason(CoveLocalizations text, String? value) => switch (value) {
    'dv_p5' => text.text('杜比视界 P5 软件纠色'),
    'offline_playback' => text.text('离线播放'),
    'negotiation_fallback' => text.text('播放协商回退'),
    'platform_fallback' => text.text('平台不支持所选内核'),
    'manual' => text.text('手动切换'),
    'decoder' || 'decoder_error' => text.text('解码失败'),
    'first_frame_timeout' => text.text('首帧超时'),
    _ => text.text('未知'),
  };

  String _decoderPreference(CoveLocalizations text, String? value) => switch (value) {
    'automatic' => text.text('自动'),
    'preferHardware' => text.text('优先硬解'),
    'hardwareCopy' => text.text('硬解拷回'),
    'preferSoftware' => text.text('优先软解'),
    'software (DV)' => 'Dolby Vision 软件修正',
    'hardwareCopy (DV)' => 'Dolby Vision 硬解回拷修正',
    _ => text.text('未知'),
  };

  String _preloadStatus(CoveLocalizations text, String? value) => switch (value) {
    'resolving' => text.text('正在解析'),
    'started' => text.text('已提交预读'),
    'in_progress' => text.text('正在预读'),
    'cancel_requested' => text.text('已请求取消预读'),
    'completed' => text.text('已预读'),
    'skipped' => text.text('已跳过'),
    'failed' => text.text('失败'),
    'canceled' => text.text('已取消'),
    _ => text.text('未知'),
  };

  String _frameRate(double? value) {
    if (value == null || value <= 0) return '';
    final rounded = value.roundToDouble();
    return '${value == rounded ? value.toStringAsFixed(0) : value.toStringAsFixed(2)} fps';
  }

  String _bitrate(int? value) {
    if (value == null || value <= 0) return '';
    if (value >= 1000000) {
      final megabits = value / 1000000;
      return '${megabits.toStringAsFixed(megabits == megabits.roundToDouble() ? 0 : 1)} Mbps';
    }
    return '${(value / 1000).round()} kbps';
  }

  String get _colorInfo => [
    _technical(snapshot.videoColorSpace),
    _technical(snapshot.videoColorRange),
    _technical(snapshot.videoColorTransfer),
  ].where((value) => value.isNotEmpty).join(' · ');

  String _speed(double value) {
    final rounded = value.roundToDouble();
    return '${value == rounded ? value.toStringAsFixed(0) : value.toStringAsFixed(2)}x';
  }

  String _networkTypeLabel(PlayerNetworkType value) => switch (value) {
    PlayerNetworkType.wifi => 'Wi-Fi',
    PlayerNetworkType.cellular => 'Cellular',
    PlayerNetworkType.other => 'Other',
  };

  String _transcodingReasonDescription(CoveLocalizations text, String reason) {
    final normalized = reason
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll('-', '')
        .replaceAll(' ', '');
    return switch (normalized) {
      'containernotsupported' => text.text('容器格式无法直接播放。建议切换播放器内核，或允许服务器仅转换封装。'),
      'videocodecnotsupported' ||
      'videocodecprofileunsupported' ||
      'videoprofilenotsupported' => text.text(
        '视频编码或配置不受当前设备支持。建议切换内核或使用服务器转码。',
      ),
      'videolevelnotsupported' ||
      'videobitdepthnotsupported' ||
      'videoframeratenotsupported' ||
      'videorangenotsupported' ||
      'resolutionnotsupported' => text.text('视频规格超过当前设备解码能力。建议降低画质上限或切换播放器内核。'),
      'audiocodecnotsupported' || 'audioprofilenotsupported' => text.text(
        '音频编码无法直接播放。建议调整音频输出模式或由服务器转换音频。',
      ),
      'audiochannelsnotsupported' => text.text('音频声道数不受支持。建议关闭直通或由服务器转换为兼容声道。'),
      'subtitlecodecnotsupported' => text.text('字幕格式需要烧录到画面。切换到文本字幕可避免视频转码。'),
      'videobitratenotsupported' ||
      'containerbitrateexceedslimit' ||
      'videobitrateexceedslimit' ||
      'bitratelimitexceeded' ||
      'containerbitratenotsupported' ||
      'audiobitratenotsupported' => text.text(
        '媒体码率超过当前播放上限。可在播放设置中提高码率，或继续使用服务器转码。',
      ),
      _ => text.text('服务器报告其他转码原因'),
    };
  }
}

class _PlayerShortcutsSheet extends StatelessWidget {
  const _PlayerShortcutsSheet({required this.supportsFrameStep});

  final bool supportsFrameStep;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final style = CoveDesignSystemScope.of(context);
    final shortcuts = playerShortcuts
        .where(
          (shortcut) =>
              supportsFrameStep ||
              (shortcut.command != PlayerShortcutCommand.frameBackward &&
                  shortcut.command != PlayerShortcutCommand.frameForward),
        )
        .toList(growable: false);
    if (style == CoveInterfaceStyle.fluent ||
        style == CoveInterfaceStyle.cupertino) {
      return CoveModalSheetContent(
        title: text.text('快捷键'),
        content: Column(
          children: [
            for (final shortcut in shortcuts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(text.text(shortcut.label))),
                    Text(
                      shortcut.keysLabel,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text.text('快捷键'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: text.text('关闭'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                itemCount: shortcuts.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: Color(0x3DFFFFFF)),
                itemBuilder: (context, index) {
                  final shortcut = shortcuts[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      text.text(shortcut.label),
                      style: const TextStyle(color: Colors.white),
                    ),
                    trailing: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF34363C),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          shortcut.keysLabel,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SystemLevelIndicator extends StatelessWidget {
  const _SystemLevelIndicator({required this.gesture, required this.level});

  final _VerticalGesture gesture;
  final double level;

  @override
  Widget build(BuildContext context) {
    final isBrightness = gesture == _VerticalGesture.brightness;
    final percent = (level * 100).round();
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xCC000000),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isBrightness
                    ? (percent < 34
                          ? Icons.brightness_low_rounded
                          : percent < 67
                          ? Icons.brightness_medium_rounded
                          : Icons.brightness_high_rounded)
                    : (percent == 0
                          ? Icons.volume_off_rounded
                          : percent < 50
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                color: Colors.white,
              ),
              const SizedBox(width: 10),
              Text(
                '${context.l10n.text(isBrightness ? '亮度' : '音量')} $percent%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _subtitleColorLabel(int value) => switch (value) {
  0xFFFFFFFF => '白色',
  0xFFFFFF00 => '黄色',
  0xFF00FFFF => '青色',
  0xFF00FF00 => '绿色',
  0xFFFF80AB => '粉色',
  _ => '#${(value & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}',
};

class _Track {
  const _Track({
    this.groupIndex,
    this.trackIndex,
    this.id,
    this.streamIndex,
    required this.label,
    this.language,
    required this.selected,
    this.secondarySelected = false,
    this.secondaryOnly = false,
    this.selectable = true,
    this.failureMessage,
  });

  final int? groupIndex;
  final int? trackIndex;
  final String? id;
  final int? streamIndex;
  final String label;
  final String? language;
  final bool selected;
  final bool secondarySelected;
  final bool secondaryOnly;
  final bool selectable;
  final String? failureMessage;

  bool hasSameIdentity(_Track other) {
    if (streamIndex != null && other.streamIndex != null) {
      return streamIndex == other.streamIndex;
    }
    if (groupIndex != null &&
        trackIndex != null &&
        other.groupIndex != null &&
        other.trackIndex != null) {
      return groupIndex == other.groupIndex && trackIndex == other.trackIndex;
    }
    return id != null && other.id != null && id == other.id;
  }
}

enum _SubtitlePickerAction { importLocal, searchOnline }

class _TrackPickerChoice {
  const _TrackPickerChoice.track(this.track) : action = null;

  const _TrackPickerChoice.none() : track = null, action = null;

  const _TrackPickerChoice.action(this.action) : track = null;

  final _Track? track;
  final _SubtitlePickerAction? action;
}

enum _DanmakuLoadState { idle, loading, loaded, empty, failed }

class _DanmakuSelectionCanceled extends DanmuApiException {
  const _DanmakuSelectionCanceled() : super('已取消选择弹幕匹配结果');
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class _PlayerDeviceStatusStrip extends StatelessWidget {
  const _PlayerDeviceStatusStrip({
    required this.status,
    required this.showNetworkSpeed,
    required this.showBattery,
    this.compact = false,
    this.textOnly = false,
  });

  final PlayerDeviceStatus status;
  final bool showNetworkSpeed;
  final bool showBattery;
  final bool compact;
  final bool textOnly;

  @override
  Widget build(BuildContext context) {
    final speed = status.receiveBytesPerSecond;
    final battery = status.batteryPercent;
    final referenceStyle =
        compact &&
        defaultTargetPlatform == TargetPlatform.android &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final appleReference = referenceStyle && appleTouch;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showNetworkSpeed && speed != null) ...[
          SizedBox(width: compact ? 8 : 12),
          if (!textOnly) ...[
            Icon(
              _networkIcon,
              size: appleReference
                  ? 13
                  : referenceStyle
                  ? 11
                  : compact
                  ? 14
                  : 17,
              color: Colors.white70,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            PlayerDeviceStatus.speedLabel(speed),
            style: _PlayerStatusTextStyle(
              fontSize: appleReference
                  ? 11
                  : referenceStyle
                  ? 10
                  : compact
                  ? 12
                  : 14,
            ),
          ),
        ],
        if (showBattery && battery != null) ...[
          SizedBox(width: compact ? 8 : 12),
          if (appleReference || textOnly) ...[
            Text(
              '$battery%',
              style: const _PlayerStatusTextStyle(fontSize: 11),
            ),
            if (!textOnly) const SizedBox(width: 2),
          ],
          if (!textOnly)
            Icon(
              status.isCharging
                  ? Icons.battery_charging_full_rounded
                  : Icons.battery_std_rounded,
              size: appleReference
                  ? 15
                  : referenceStyle
                  ? 12
                  : compact
                  ? 15
                  : 19,
              color: Colors.white70,
            ),
          if (!appleReference && !textOnly) ...[
            const SizedBox(width: 2),
            Text(
              '$battery%',
              style: _PlayerStatusTextStyle(
                fontSize: referenceStyle
                    ? 10
                    : compact
                    ? 12
                    : 14,
              ),
            ),
          ],
        ],
      ],
    );
  }

  IconData get _networkIcon => switch (status.networkType) {
    PlayerNetworkType.wifi => Icons.wifi_rounded,
    PlayerNetworkType.cellular => Icons.signal_cellular_alt_rounded,
    PlayerNetworkType.other => Icons.network_check_rounded,
  };
}

class _PlayerStatusTextStyle extends TextStyle {
  const _PlayerStatusTextStyle({double fontSize = 14})
    : super(
        color: Colors.white,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

class _PlayerOverlayIconButton extends StatefulWidget {
  const _PlayerOverlayIconButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.onLongPress,
    this.icon,
    this.glyph,
    this.label,
    this.size = 40,
    this.selected = false,
    this.muted = false,
    this.prominent = false,
    this.surface = false,
    this.labelFontSize,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final IconData? icon;
  final Widget? glyph;
  final String? label;
  final double size;
  final bool selected;
  final bool muted;
  final bool prominent;
  final bool surface;
  final double? labelFontSize;

  @override
  State<_PlayerOverlayIconButton> createState() =>
      _PlayerOverlayIconButtonState();
}

class _PlayerOverlayIconButtonState extends State<_PlayerOverlayIconButton> {
  var _focused = false;

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    final onPressed = widget.onPressed;
    if (onPressed == null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (isCoveActivationKey(event)) {
      onPressed();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final windows = isWindowsDesktop;
    final androidTouch =
        defaultTargetPlatform == TargetPlatform.android;
    final referenceStyle =
        androidTouch &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final buttonSize = appleTouch
        ? math.max(widget.size, 44.0)
        : (windows && widget.prominent)
        ? 52.0
        : windows
        ? 34.0
        : widget.size;
    final foreground = androidTouch
        ? widget.muted || (appleTouch && widget.onPressed == null)
              ? Colors.white38
              : appleTouch && widget.selected
              ? const Color(0xFF9FC5FF)
              : Colors.white
        : widget.prominent
        ? const Color(0xFF181818)
        : widget.muted
        ? Colors.white38
        : widget.selected
        ? const Color(0xFF9FC5FF)
        : Colors.white;
    final background = widget.prominent && !androidTouch
        ? Colors.white.withValues(alpha: 0.94)
        : widget.surface
        ? Colors.black.withValues(alpha: .38)
        : Colors.transparent;
    final iconSize = CoveCupertinoLayout.isAndroidPad(context)
        ? (widget.prominent ? 32.0 : 23.0)
        : appleTouch
        ? (widget.prominent ? 30.0 : 24.0)
        : (windows && widget.prominent)
        ? 28.0
        : referenceStyle
        ? 16.0
        : 22.0;
    final button = Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.tooltip,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: windows && _focused
              ? (widget.prominent && !androidTouch
                    ? Colors.black12
                    : Colors.white12)
              : background,
          shape: BoxShape.circle,
          boxShadow: windows && widget.prominent
              ? const [
                  BoxShadow(
                    color: Color(0x55000000),
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
          border: windows
              ? null
              : Border.all(
                  color: _focused
                      ? Colors.white.withValues(alpha: .86)
                      : Colors.transparent,
                ),
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            focusColor: windows ? Colors.transparent : null,
            hoverColor: widget.prominent && !androidTouch
                ? Colors.black12
                : Colors.white12,
            splashColor: widget.prominent && !androidTouch
                ? Colors.black12
                : Colors.white24,
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            child: SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: Center(
                child: widget.label == null
                    ? widget.glyph == null
                          ? Icon(
                              appleTouch && widget.icon != null
                                  ? CoveCupertinoIcons.resolve(widget.icon!)
                                  : widget.icon,
                              color: foreground,
                              size: iconSize,
                            )
                          : IconTheme.merge(
                              data: IconThemeData(
                                color: foreground,
                                size: iconSize,
                              ),
                              child: widget.glyph!,
                            )
                    : Align(
                        alignment: Alignment.center,
                        child: Text(
                          widget.label!,
                          maxLines: appleTouch ? 1 : null,
                          overflow: appleTouch ? TextOverflow.ellipsis : null,
                          style: TextStyle(
                            color: foreground,
                            fontSize:
                                widget.labelFontSize ??
                                (referenceStyle ? 10 : 12),
                            fontWeight: FontWeight.w700,
                            shadows: appleTouch ? CovePlayerIcon.shadows : null,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = isWindowsDesktop
        ? Tooltip(message: widget.tooltip, child: button)
        : Tooltip(message: widget.tooltip, child: appleTouch
            ? CovePressable(enabled: widget.onPressed != null, child: button)
            : button);
    return Focus(
      canRequestFocus: widget.onPressed != null,
      onFocusChange: (focused) {
        if (mounted && _focused != focused) {
          setState(() => _focused = focused);
        }
      },
      onKeyEvent: _onKeyEvent,
      child: tooltip,
    );
  }
}

class _PlayerDanmakuGlyph extends StatelessWidget {
  const _PlayerDanmakuGlyph({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    return ExcludeSemantics(
      child: isWindowsDesktop
          ? Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Text(
                  '弹',
                  style: TextStyle(
                    color: enabled
                        ? (iconTheme.color ?? Colors.white)
                        : Colors.white.withValues(alpha: 0.45),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1,
                  ),
                ),
                if (!enabled)
                  Transform.rotate(
                    angle: -0.78,
                    child: Container(
                      width: 20,
                      height: 1.6,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
              ],
            )
          : CustomPaint(
              size: Size.square(iconTheme.size ?? 24),
              painter: _PlayerDanmakuGlyphPainter(
                enabled: enabled,
                color: iconTheme.color ?? Colors.white,
              ),
            ),
    );
  }
}

class _PlayerDanmakuGlyphPainter extends CustomPainter {
  const _PlayerDanmakuGlyphPainter({
    required this.enabled,
    required this.color,
  });

  final bool enabled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final screen = Path()
      ..moveTo(13, 20)
      ..lineTo(6, 20)
      ..quadraticBezierTo(3, 20, 3, 17)
      ..lineTo(3, 9)
      ..quadraticBezierTo(3, 6, 6, 6)
      ..lineTo(17, 6)
      ..quadraticBezierTo(20, 6, 20, 9)
      ..lineTo(20, 13)
      ..moveTo(8, 2.5)
      ..lineTo(10.5, 6)
      ..moveTo(15, 2.5)
      ..lineTo(12.5, 6);
    canvas.drawPath(screen, stroke);

    final text = TextPainter(
      text: TextSpan(
        text: '弹',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(11.5 - text.width / 2, 13 - text.height / 2));
    text.dispose();

    if (enabled) {
      canvas.drawPath(
        Path()
          ..moveTo(15.5, 18)
          ..lineTo(18, 20.5)
          ..lineTo(22, 16),
        stroke,
      );
    } else {
      canvas.drawCircle(const Offset(19, 18), 3.3, stroke);
      canvas.drawLine(
        const Offset(16.7, 15.7),
        const Offset(21.3, 20.3),
        stroke,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlayerDanmakuGlyphPainter oldDelegate) =>
      enabled != oldDelegate.enabled || color != oldDelegate.color;
}
