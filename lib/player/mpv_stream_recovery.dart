import 'dart:async';

class StreamRecoveryBudget {
  int _attempts = 0;
  Duration? _baseline;

  bool get available => _attempts < 2;

  void record(Duration position) {
    _attempts++;
    _baseline = position;
  }

  bool progress(Duration position) {
    final baseline = _baseline;
    if (baseline == null || position - baseline < const Duration(seconds: 30)) {
      return false;
    }
    reset();
    return true;
  }

  void reset() {
    _attempts = 0;
    _baseline = null;
  }
}

class MpvStreamRecovery {
  Timer? _watchdog;
  bool _transportError = false;
  int? fileSize;
  String? format;

  void recordLog(String prefix, String message) {
    if (!prefix.startsWith('ffmpeg')) return;
    if (RegExp(
      'connection reset|broken pipe|read error|read interrupted|input/output error|stream ends prematurely|connection timed out|error in the pull function',
      caseSensitive: false,
    ).hasMatch(message)) {
      _transportError = true;
    }
  }

  bool shouldRecover({
    required Duration position,
    required Duration duration,
    required bool remoteStream,
  }) {
    final container = format?.toLowerCase();
    return remoteStream &&
        _transportError &&
        (fileSize ?? 0) > 0 &&
        container != null &&
        container.isNotEmpty &&
        !{'null', 'hls', 'dash', 'image2', 'playlist'}.contains(container) &&
        position > Duration.zero &&
        duration - position > const Duration(seconds: 5) &&
        position.inMilliseconds < duration.inMilliseconds * .97;
  }

  void start503Watchdog({required void Function() onTimeout}) {
    _watchdog ??= Timer(const Duration(seconds: 20), onTimeout);
  }

  void cancelWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  void dispose() => cancelWatchdog();
}
