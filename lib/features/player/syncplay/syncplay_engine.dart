import 'syncplay_models.dart';

class SyncplayEngine {
  SyncplayEngine({this.thresholds = const SyncplayThresholds()});
  final SyncplayThresholds thresholds;
  int clientIgnoreCount = 0;
  double userBaseSpeed = 1;
  bool _slowing = false;

  void localAction() => clientIgnoreCount++;
  int? consumeServerIgnore(int? value) { if (value == null) return null; return value; }
  void reset() { _slowing = false; clientIgnoreCount = 0; }

  SyncplayAction reconcile({required double localPosition, required bool localPaused, required double remotePosition, required bool remotePaused, required bool remoteDoSeek, required double remoteRtt, double serverRtt = 0}) {
    final forwardDelay = remotePaused ? 0 : (remoteRtt + serverRtt) / 2000;
    final target = remotePosition + forwardDelay;
    final diff = localPosition - target;
    if (remoteDoSeek || (remotePaused && diff.abs() > .35) || diff > thresholds.rewindThreshold || diff < -thresholds.fastforwardThreshold) {
      _slowing = false;
      return SyncplayAction.seek(target, remotePaused ? null : userBaseSpeed);
    }
    if (!remotePaused && diff > thresholds.slowdownThreshold) {
      _slowing = true;
      return SyncplayAction.speed(userBaseSpeed * thresholds.slowdownRate);
    }
    if (_slowing && diff <= thresholds.slowdownResetThreshold) {
      _slowing = false;
      return SyncplayAction.speed(userBaseSpeed);
    }
    if (localPaused != remotePaused) return remotePaused ? const SyncplayAction.pause() : const SyncplayAction.play();
    return const SyncplayAction.none();
  }
}

class SyncplayAction {
  const SyncplayAction._(this.type, {this.position, this.speed});
  const SyncplayAction.none() : this._('none');
  const SyncplayAction.pause() : this._('pause');
  const SyncplayAction.play() : this._('play');
  const SyncplayAction.seek(double position, double? speed) : this._('seek', position: position, speed: speed);
  const SyncplayAction.speed(double speed) : this._('speed', speed: speed);
  final String type; final double? position; final double? speed;
}
