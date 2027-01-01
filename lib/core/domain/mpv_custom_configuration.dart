class MpvCustomOption {
  const MpvCustomOption(this.name, this.value);

  final String name;
  final String value;
}

class MpvCustomConfiguration {
  const MpvCustomConfiguration({
    required this.options,
    required this.rejectedLines,
  });

  final List<MpvCustomOption> options;
  final List<String> rejectedLines;

  static const _ownedByPlayer = <String>{
    'video-sync',
    'interpolation',
    'tscale',
    'vd-lavc-dr',
    'vd-lavc-o',
    'vo',
    'gpu-api',
    'gpu-context',
    'opengl-es',
    'wid',
    'force-window',
    'android-surface-size',
    'start',
    'pause',
    'speed',
    'volume',
    'af',
    'vf',
    'audio-spdif',
    'aid',
    'sid',
    'secondary-sid',
    'user-agent',
    'referrer',
    'http-proxy',
    'tls-verify',
    'tls-ca-file',
    'keep-open',
    'idle',
    'sub-border-style',
    'sub-line-spacing',
    'sub-hdr-peak',
    'embeddedfonts',
    'vd-lavc-fast',
    'vd-lavc-skiploopfilter',
    'stretch-image-subs-to-screen',
    'audio-pitch-correction',
    'replaygain',
    'network-timeout',
    'hwdec',
    'audio-channels',
    'sub-scale',
    'sub-delay',
    'sub-pos',
    'sub-color',
    'sub-border-size',
    'sub-shadow-color',
    'sub-back-color',
    'sub-font',
    'sub-font-size',
    'sub-bold',
    'sub-ass-override',
    'tone-mapping',
    'hdr-compute-peak',
    'target-peak',
    'target-prim',
    'target-trc',
    'target-colorspace-hint',
    'audio-delay',
    'cache-on-disk',
    'demuxer-max-bytes',
    'demuxer-max-back-bytes',
    'cache-secs',
  };

  static const pictureControls = {
    'brightness': '亮度',
    'contrast': '对比度',
    'saturation': '饱和度',
    'gamma': '伽马',
    'hue': '色相',
  };

  static final _forbidden = RegExp(
    r'^(config|load-config|include|input|log-file|scripts?|load-scripts|glsl-shaders?|'
    r'http-header-fields|tls|stream-record|stream-dump|dumpfile|screenshot|write-filename-in-watch-later-config|'
    r'watch-later|save-position-on-quit|sub-files?|audio-files?|external-files?|playlist|'
    r'demuxer-lavf-o|o|output|ytdl|profile|apply-profile|vf|af|lavfi-complex|'
    r'options|user-data|cache-dir|gpu-shader-cache-dir|icc-profile|msg-log-level)(-|$)',
  );

  String get summary => [
    if (options.isNotEmpty)
      '下次播放交给 MPV 应用（以当前内核支持为准）\n${options.map((e) => e.name).join("、")}',
    ...rejectedLines,
    if (options.isEmpty && rejectedLines.isEmpty) '使用应用默认配置',
  ].join('\n');

  static MpvCustomConfiguration parse(String source) {
    final options = <String, String>{};
    final rejectedLines = <String>[];
    for (final entry in source.split('\n').indexed) {
      final lineNumber = entry.$1 + 1;
      final trimmed = entry.$2.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final separator = trimmed.indexOf('=');
      if (separator <= 0) {
        rejectedLines.add('第 $lineNumber 行需要 name=value，已跳过');
        continue;
      }
      final rawName = trimmed.substring(0, separator).trim();
      final name = rawName.startsWith('--') ? rawName.substring(2) : rawName;
      final value = trimmed.substring(separator + 1).trim();
      if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(name) ||
          _forbidden.hasMatch(name.replaceFirst(RegExp('^no-'), ''))) {
        rejectedLines.add('第 $lineNumber 行的 $name 因安全策略禁止，已跳过');
        continue;
      }
      if (_ownedByPlayer.contains(name)) {
        rejectedLines.add('第 $lineNumber 行的 $name 由播放器管理，已跳过');
        continue;
      }
      if (pictureControls.containsKey(name)) {
        final number = int.tryParse(value, radix: 10);
        if (number == null || number.abs() > 100) {
          rejectedLines.add('第 $lineNumber 行的 $name 需要 -100 到 100 的整数，已跳过');
          continue;
        }
      }
      if (value.isNotEmpty &&
          (value.length > 1024 ||
              value.contains('\x00') ||
              value.contains('\r') ||
              value.contains('\n'))) {
        rejectedLines.add('第 $lineNumber 行的参数值无效，已跳过');
        continue;
      }
      options[name] = value;
    }
    return MpvCustomConfiguration(
      options: [
        for (final entry in options.entries)
          MpvCustomOption(entry.key, entry.value),
      ],
      rejectedLines: rejectedLines,
    );
  }
}
