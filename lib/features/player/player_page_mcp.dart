part of 'player_page.dart';

extension _McpPlayer on _PlayerPageState {
  Future<Object> _mcpCommand(String name, Json args) async {
    if (!mounted || _isLeaving || _activeServer.isPrivate) {
      throw StateError('unavailable');
    }
    if (name == 'get_playback_state') return _mcpSnapshot();
    if (name == 'select_track') {
      if (_refreshingStream) throw StateError('busy');
      final selected = <String, _Track?>{};
      for (final type in ['audio', 'subtitle', 'secondarySubtitle']) {
        final int? i = args['${type}Index'];
        if (i == null) continue;
        if (type == 'secondarySubtitle' && !_supportsSecondarySubtitle) {
          throw StateError('unsupported');
        }
        final track = i == -1
            ? null
            : (type == 'audio'
                  ? _audioTracksForPicker
                  : _subtitleTracksForPicker)[i];
        if (track != null &&
            (!track.selectable || type == 'subtitle' && track.secondaryOnly)) {
          throw StateError('track');
        }
        selected[type] = track;
      }
      for (final e in selected.entries) {
        _selectTrack(e.key, e.value);
      }
      if (args['danmakuEnabled'] != null &&
          args['danmakuEnabled'] != _sessionDanmakuEnabled) {
        _toggleSessionDanmaku();
      }
      return {'accepted': true};
    }
    switch (args['action']) {
      case 'stop':
        await _leavePlayer();
      case 'play':
      case 'pause':
        await _control(args['action']);
      case 'toggle':
        await _control(_playing ? 'pause' : 'play');
      case 'next_episode':
        if (!_hasNext) throw StateError('end');
        await _playNext();
      case 'previous_episode':
        if (!_hasPrevious) throw StateError('start');
        await _playPrevious();
      case 'seek':
      case 'seek_relative':
        if (!_canSeek) throw StateError('seek');
        final ms = args['action'] == 'seek'
            ? (args['positionSeconds'] as num) * 1000
            : _position.inMilliseconds + (args['deltaSeconds'] as num) * 1000;
        await _commitSeek(
          ms.clamp(0, _duration.inMilliseconds).toDouble(),
          propagateFailure: true,
        );
      case 'set_speed':
        final speed = (args['speed'] as num).toDouble();
        if (!await _dispatchSpeed(speed)) throw StateError('speed');
        if (mounted) {
          _updatePlayerState(() => _speed = _lastAppliedManualSpeed = speed);
        }
      case 'set_volume':
        final volume = (args['volume'] as num).toDouble();
        if (_isAndroid) {
          await Media3Video.control.invokeMethod<double>('setVolume', {
            'value': volume / 100,
          });
        } else {
          if (!_playerCapabilities.supportsVolume) throw StateError('volume');
          await _control('setVolume', {'volume': volume});
        }
        if (mounted) _updatePlayerState(() => _volume = volume);
      default:
        throw StateError('action');
    }
    return {'accepted': true};
  }

  Future<Json> _mcpSnapshot() async {
    final volume = _isAndroid
        ? (await Media3Video.control.invokeMethod<double>('volume') ?? 0) * 100
        : _volume;
    final snap = _inspectorSnapshot;
    final item = _currentItem;
    final audio = _audioTracksForPicker, subs = _subtitleTracksForPicker;
    List<Json> tracks(List<_Track> list) => [
      for (final (i, t) in list.indexed)
        if (t.selectable)
          {
            'index': i,
            'label': mcpText(t.label),
            'selected': t.selected,
            'secondarySelected': t.secondarySelected,
          },
    ];
    return {
      'active': true,
      'state': _buffering
          ? 'buffering'
          : _playing
          ? 'playing'
          : 'paused',
      if (_isServerPlayback)
        'serverId': McpPlaybackBridge.serverId(_activeServer.id),
      if (_isServerPlayback && RegExp(r'^[\w-]+$').hasMatch(_target.itemId))
        'itemId': _target.itemId,
      'title': mcpText(item?.name),
      if (item?.indexNumber != null)
        'episodeLabel': 'S${item?.parentIndexNumber ?? 0}E${item?.indexNumber}',
      'positionSeconds': _position.inMilliseconds / 1000,
      'durationSeconds': _duration.inMilliseconds / 1000,
      'speed': _speed,
      'volume': volume,
      'engine': _engine.name,
      'audioTracks': tracks(audio),
      'subtitleTracks': tracks(subs),
      'activeAudioIndex': audio.indexWhere((t) => t.selected),
      'activeSubtitleIndex': subs.indexWhere((t) => t.selected),
      'danmakuEnabled': _sessionDanmakuEnabled,
      'diagnostics': <String, dynamic>{
        'resolution': mcpText(snap.videoResolution),
        'codec': mcpText(snap.videoCodec),
        'decoder': mcpText(snap.videoDecoder),
        'hdr': mcpText(snap.videoHdrFormat),
        'bufferedSeconds': _bufferedPosition.inMilliseconds / 1000,
        'droppedFrames': snap.droppedFrames,
      },
    };
  }
}
