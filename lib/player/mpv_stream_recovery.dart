import 'dart:async';

class MpvStreamRecovery {
  MpvStreamRecovery({this.maxAttempts = 2});
  final int maxAttempts;
  var _attempts = 0;
  var _transportError = false;
  Timer? _watchdog;

  void recordLog(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('ffmpeg') || lower.contains('connection reset') ||
        lower.contains('broken pipe') || lower.contains('read error') ||
        lower.contains('http error 503') || lower.contains('server returned 503')) {
      _transportError = true;
    }
  }

  bool shouldRecover({required Duration position, required Duration duration, required bool remoteStream}) {
    if (!remoteStream || !_transportError || duration <= Duration.zero) return false;
    final progress = position.inMilliseconds / duration.inMilliseconds;
    return duration - position > const Duration(seconds: 5) && progress < .97 && _attempts < maxAttempts;
  }

  void markRecoveryAttempt() => _attempts++;
  void markStablePlayback() { _attempts = 0; _transportError = false; }
  void start503Watchdog({Duration timeout = const Duration(seconds: 20), required void Function() onTimeout}) {
    _watchdog?.cancel();
    _watchdog = Timer(timeout, onTimeout);
  }
  void cancelWatchdog() { _watchdog?.cancel(); _watchdog = null; }
  void dispose() => cancelWatchdog();
}
