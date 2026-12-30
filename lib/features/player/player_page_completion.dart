part of 'player_page.dart';

extension _PlayerPageCompletion on _PlayerPageState {
  bool get _hasCompletionTarget => switch (_completionBehavior) {
    _CompletionBehavior.next => _hasNext,
    _CompletionBehavior.repeatAll => true,
    _ => false,
  };

  Future<void> _playCompletionTarget() async {
    switch (_completionBehavior) {
      case _CompletionBehavior.next:
        await _playNext();
      case _CompletionBehavior.repeatAll:
        if (_queue.length <= 1) {
          await _repeatCurrent();
        } else {
          await _switchTo(_hasNext ? _nextQueueIndex : 0);
        }
      case _CompletionBehavior.stop:
      case _CompletionBehavior.repeatOne:
        break;
    }
  }

  Future<void> _repeatCurrent() async {
    if (_isServerPlayback) {
      await _refreshPlaybackTarget(fromBeginning: true);
      return;
    }
    await _control('seekTo', {'positionMs': 0});
    _localPlaybackCompleted = false;
    if (mounted) {
      _refreshView(() {
        _target = _target.copyWith(resumePosition: Duration.zero);
        _position = Duration.zero;
      });
      if (_source.offlineOnly) {
        unawaited(_recordLocalProgress(explicitSeek: true));
      }
    }
  }

  void _onCompleted() {
    if (_skipUndo?.run == _playbackRuns.run) {
      _completionDuringSkip = true;
      return;
    }
    if (_switchingItem) {
      _completedDuringItemSwitch = true;
      return;
    }
    if (_isLocalPlayback || _source.offlineOnly) {
      unawaited(_recordLocalProgress(completed: true));
    }
    if ((_nextEpisodeTimer?.isActive ?? false) ||
        _refreshingStream ||
        _switchingEngine) {
      return;
    }
    if (!_privatePlayback) {
      _weTrakr?.stop(completed: true);
      _simklPlaybackReporter.stop(
        position: _position,
        duration: _duration,
        completed: true,
      );
    }
    _recordCurrentTraktCompletion();
    final episode = _currentItem;
    if (!_privatePlayback &&
        _isServerPlayback &&
        episode != null &&
        episode.type == 'Episode') {
      unawaited(
        AnimeTracking(_activeServer, episode).onCompleted().catchError((
          Object error,
        ) {
          if (mounted && !_isLeaving) {
            showCoveFeedback(
              context,
              error is FormatException ? error.message : '读取追番绑定失败',
            );
          }
        }),
      );
    }
    _updateTraktPlayback(pause: true);
    final action = PlaybackCompletionPolicy.resolve(
      stopAfterCurrentItem: _sleepTimer.completeCurrentItem(),
      repeatCurrent: _completionBehavior == _CompletionBehavior.repeatOne,
      hasCompletionTarget: _hasCompletionTarget,
      isAudio: _isCurrentQueueItemAudio,
    );
    _playing = false;
    switch (action) {
      case PlaybackCompletionAction.pauseForSleepTimer:
        _cancelNextEpisode();
        unawaited(_pauseForSleepTimer());
      case PlaybackCompletionAction.repeatCurrent:
        unawaited(_repeatCurrent());
      case PlaybackCompletionAction.advanceImmediately:
        unawaited(_playCompletionTarget());
      case PlaybackCompletionAction.showAdvanceCountdown:
        _revealControls();
        _nextEpisodeTimer?.cancel();
        _refreshView(() => _nextEpisodeSeconds = 8);
        _nextEpisodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          final seconds = _nextEpisodeSeconds;
          if (!mounted || seconds == null) {
            timer.cancel();
            return;
          }
          if (seconds <= 1) {
            timer.cancel();
            _nextEpisodeTimer = null;
            _nextEpisodeSeconds = null;
            unawaited(_playCompletionTarget());
            return;
          }
          _refreshView(() => _nextEpisodeSeconds = seconds - 1);
        });
      case PlaybackCompletionAction.stop:
        _sendLocalPlaybackResult(completed: true);
        _revealControls();
    }
  }

  void _recordCurrentTraktCompletion({bool ended = true}) {
    if (_privatePlayback) return;
    final item = _currentItem;
    if (!_isServerPlayback ||
        item == null ||
        (item.type != 'Episode' && item.type != 'Movie')) {
      return;
    }
    final accounts = <TraktService, int>{};
    for (final service in widget.preferences.connectedActivitySyncServices) {
      if (_historyAttempts[service] == service.accountRevision) continue;
      if (!ended &&
          _position.inMilliseconds * 100 <
              _duration.inMilliseconds * service.watchedThresholdPercent) {
        continue;
      }
      accounts[service] = service.accountRevision;
    }
    if (accounts.isEmpty) return;
    _historyAttempts.addAll(accounts);
    unawaited(_recordTraktCompletion(item, accounts));
  }

  Future<void> _recordTraktCompletion(
    MediaItem item,
    Map<TraktService, int> accounts,
  ) async {
    final services = accounts.keys.where(
      (service) => service.accountRevision == accounts[service],
    );
    try {
      final server = _activeServer;
      final movie = item.type == 'Movie';
      if (!movie && !item.hasUnambiguousEpisodeNumber) return;
      final id = int.tryParse(item.tmdbId ?? '');
      final showId = !movie && id == null
          ? (await _resolveTraktShowIds(item)).tmdbId
          : null;
      if (id == null &&
          (showId == null ||
              item.parentIndexNumber == null ||
              item.indexNumber == null)) {
        throw StateError('无法同步 ${item.title}，缺少 TMDB ID 或季集号');
      }
      final mapping = showId == null
          ? null
          : await EpisodeMapping(server, showId.toString()).source(item);
      if (showId != null && mapping == null) return;
      if (identical(item, _currentItem)) {
        _completedHistoryAccounts.addAll(accounts);
      }
      await Future.wait(
        services.map((service) async {
          try {
            await service.recordWatched(
              movieTmdbId: movie ? id : null,
              showTmdbId: showId,
              episodeTmdbId: movie ? null : id,
              season: mapping?.season ?? item.parentIndexNumber,
              episode: mapping?.episode ?? item.indexNumber,
              title: item.title,
            );
          } on Object catch (error) {
            if (service.accountRevision == accounts[service]) {
              service.reportSyncError(error);
            }
          }
        }),
      );
    } on Object catch (error) {
      for (final service in services) {
        service.reportSyncError(error);
      }
    }
  }

  void _maybeRecordTraktProgress() {
    if (_switchingItem || _isLeaving || _duration <= Duration.zero) return;
    _recordCurrentTraktCompletion(ended: false);
  }

  void _cancelNextEpisode() {
    if (_nextEpisodeTimer == null && _nextEpisodeSeconds == null) return;
    _nextEpisodeTimer?.cancel();
    _nextEpisodeTimer = null;
    _refreshView(() => _nextEpisodeSeconds = null);
  }
}
