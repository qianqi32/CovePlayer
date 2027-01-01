import '../core/storage/app_preferences.dart';

class MpvBufferPlan {
  const MpvBufferPlan({
    required this.maxBytes,
    required this.maxBackBytes,
    required this.readAheadSeconds,
  });

  final int maxBytes;
  final int maxBackBytes;
  final int readAheadSeconds;

  List<List<String>> memoryCommands(int pressure) {
    const floor = 32 * 1024 * 1024;
    final forward = pressure == 2 && maxBytes > floor ? floor : maxBytes;
    final back = switch (pressure) {
      2 => 0,
      1 => maxBackBytes ~/ 4,
      _ => maxBackBytes,
    };
    return [
      ['set', 'demuxer-max-back-bytes', back.toString()],
      ['set', 'demuxer-max-bytes', forward.toString()],
    ];
  }

  List<List<String>> get commands => [
    ['set', 'demuxer-max-bytes', maxBytes.toString()],
    ['set', 'demuxer-max-back-bytes', maxBackBytes.toString()],
    ['set', 'cache-secs', readAheadSeconds.toString()],
    ['set', 'demuxer-readahead-secs', readAheadSeconds.toString()],
  ];
}

/// Maps the app's coarse presets to bounded libmpv cache settings.
class MpvBufferPolicy {
  MpvBufferPolicy._();

  static const maximumBytes = 256 * 1024 * 1024;
  static const maximumBackBytes = 16 * 1024 * 1024;
  static const maximumReadAheadSeconds = 90;

  static Map<String, String> startupOptions(
    StartupSpeedProfile profile, {
    required bool simpleStream,
  }) {
    final fast = profile == StartupSpeedProfile.fast;
    final stable = profile == StartupSpeedProfile.stable;
    return {
      'cache-pause-initial': stable ? 'yes' : 'no',
      if (stable) 'cache-pause-wait': '2.5',
      if (!stable && simpleStream) ...{
        // libmpv 的 analyzeduration 单位为秒，FFmpeg 底层才使用微秒。
        'demuxer-lavf-probesize': fast ? '1500000' : '3000000',
        'demuxer-lavf-analyzeduration': fast ? '1.5' : '3',
      },
    };
  }

  static BufferByteLimit networkLimit(
    BufferByteLimit maximum,
    int? cellularMb,
  ) {
    if (cellularMb == null) return maximum;
    final bytes = cellularMb * 1024 * 1024;
    if (bytes >= maximum.bytes) return maximum;
    return BufferByteLimit.values.lastWhere(
      (e) => e.bytes <= bytes,
      orElse: () => BufferByteLimit.mib16,
    );
  }

  static MpvBufferPlan resolve(
    BufferPreset preset, {
    BufferTimeLimit timeLimit = BufferTimeLimit.seconds60,
    BufferByteLimit byteLimit = BufferByteLimit.mib64,
  }) {
    final presetReadAhead = switch (preset) {
      BufferPreset.dataSaver => 5,
      BufferPreset.balanced => 60,
      BufferPreset.lessStalls => maximumReadAheadSeconds,
    };
    final boundedBytes = byteLimit.bytes.clamp(1, maximumBytes).toInt();
    return MpvBufferPlan(
      maxBytes: boundedBytes,
      maxBackBytes: (boundedBytes ~/ 4).clamp(0, maximumBackBytes).toInt(),
      // The coarse preset remains responsible for startup/rebuffer behaviour;
      // the explicit cap prevents libmpv from reading beyond the user's limit.
      readAheadSeconds: presetReadAhead.clamp(1, timeLimit.seconds).toInt(),
    );
  }
}
