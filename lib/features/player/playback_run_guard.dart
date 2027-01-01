import 'dart:async';

import '../../player/mpv_stream_recovery.dart';

/// Owns the generation of the currently rendered playback session.
///
/// Negotiating a replacement is asynchronous. A token makes the caller prove
/// that it still owns the current session before it stops the old player or
/// installs a newly negotiated source.
class PlaybackRunToken {
  const PlaybackRunToken._({
    required this.run,
    required this.transition,
    this.abortTrigger,
  });

  final Future<void>? abortTrigger;

  final int run;
  final int transition;
}

class PlaybackRunGuard {
  int _run = 0;
  int _transition = 0;

  int get run => _run;
  Completer<void>? _pendingAbort;
  bool _failed = false;
  bool get failed => _failed;
  bool networkFailed = false;
  int? _retryRun;
  int? get retryRun => _retryRun;
  bool get acceptsEvents => !_failed && _retryRun != _run;

  final streamRecovery = StreamRecoveryBudget();
  final failedVideoCodecs = <String>{};
  final failedAudioCodecs = <String>{};

  void markFailed({bool network = false}) {
    _failed = true;
    networkFailed = network;
  }

  void markRebuilding() => _retryRun = _run;

  void resetDecoderFailures() {
    failedVideoCodecs.clear();
    failedAudioCodecs.clear();
  }

  void resetEpisodeRecovery() {
    _retryRun = null;
    streamRecovery.reset();
    resetDecoderFailures();
    resetLocalRecovery();
  }

  String resultStatus({required bool opened, required bool completed}) {
    if (_failed) return 'failed';
    return completed || opened ? 'ready' : 'cancelled';
  }

  bool _localRecoveryAttempted = false;
  bool get localRecoveryAttempted => _localRecoveryAttempted;

  Future<bool> recoverLocalSource(Future<void> Function() resolve) async {
    if (_localRecoveryAttempted) return false;
    _localRecoveryAttempted = true;
    final previous = _run;
    await resolve();
    return _run != previous;
  }

  void resetLocalRecovery() => _localRecoveryAttempted = false;

  PlaybackRunToken snapshot() =>
      PlaybackRunToken._(run: _run, transition: _transition);

  PlaybackRunToken beginReplacement() {
    invalidatePendingReplacements();
    networkFailed = false;
    final abort = _pendingAbort = Completer<void>();
    return PlaybackRunToken._(
      run: _run,
      transition: _transition,
      abortTrigger: abort.future,
    );
  }

  void invalidatePendingReplacements() {
    _transition += 1;
    _pendingAbort?.complete();
    _pendingAbort = null;
  }

  bool isCurrent(PlaybackRunToken token) =>
      token.run == _run && token.transition == _transition;

  /// Commits a source replacement and advances the renderer session.
  ///
  /// Returns false when a newer transition has superseded [token].
  bool commit(PlaybackRunToken token) {
    if (!isCurrent(token)) return false;
    _pendingAbort = null;
    _failed = false;
    networkFailed = false;
    _run += 1;
    return true;
  }
}
