part of 'player_page.dart';

extension _DiscRouting on _PlayerPageState {
  void _prepareDisc() {
    unawaited(_indexedDisc?.dispose());
    _indexedDisc = null;
    _discTransport = null;
    if (!_isBlurayIso ||
        !_isAndroid ||
        _switchingEngine ||
        widget.preferences.playerEngine != PlayerEnginePreference.automatic) {
      return;
    }
    final disc = _indexedDisc = BlurayStream();
    unawaited(_prepareIndex(disc));
  }

  Future<void> _prepareIndex(BlurayStream disc) async {
    bool current() => mounted && !_isLeaving && _indexedDisc == disc;
    try {
      final address = await disc.open(
        _source.url,
        _source.requestHeaders,
        indexed: true,
      );
      if (!current()) return;
      if (disc.index != null) {
        _runtime = PlaybackRuntime.androidMedia3;
        _engine = PlayerEnginePreference.exoPlayer;
        _nativeReporter = null;
        await _listenToMedia3Events();
        if (!current()) return;
        _updatePlayerState(() {
          _discTransport = Uri.parse(address);
          if (disc.chapters.isNotEmpty) {
            _target = _target.copyWith(
              chapters: [
                for (final entry in disc.chapters.indexed)
                  MediaChapter(name: '章节 ${entry.$1 + 1}', position: entry.$2),
              ],
            );
          }
        });
        return;
      }
    } on Exception catch (error) {
      debugPrint('CLPI 不可用，使用 MPV：${error.runtimeType}');
    }
    await disc.dispose();
    if (current()) {
      _updatePlayerState(() {
        _indexedDisc = null;
      });
    }
  }
}
