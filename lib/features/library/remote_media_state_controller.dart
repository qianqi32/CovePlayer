import 'local_media_state_store.dart';
import 'media_source.dart';

class RemoteMediaStateController {
  RemoteMediaStateController({
    required this.connectionId,
    LocalMediaStateStore? store,
  }) : _store = store ?? LocalMediaStateStore();

  final String connectionId;
  final LocalMediaStateStore _store;
  final Map<String, MediaUserState> _states = {};
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();

  String get _stateKey => 'remote-media-source:$connectionId';

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    _states.addAll(await _store.readStates(_stateKey));
  }

  MediaUserState stateFor(String resourceId) =>
      _states[resourceId] ?? const MediaUserState();

  Iterable<MapEntry<String, MediaUserState>> get entries => _states.entries;

  Future<void> setFavorite(String resourceId, bool value) => _update(
    resourceId,
    (current) => _copy(current, isFavorite: value),
    exposeFailure: true,
  );

  Future<void> setPlayed(String resourceId, bool value) => _update(
    resourceId,
    (current) => _copy(
      current,
      resumePosition: value ? Duration.zero : current.resumePosition,
      isPlayed: value,
    ),
    exposeFailure: true,
  );

  Future<void> record(String resourceId, MediaPlaybackProgress progress) async {
    if (progress.position.isNegative || progress.duration?.isNegative == true) {
      throw const MediaSourceException(
        'Playback positions cannot be negative.',
      );
    }
    final duration = progress.duration;
    final position = duration != null && progress.position > duration
        ? duration
        : progress.position;
    final completed =
        progress.completed || (duration != null && position >= duration);
    await _update(
      resourceId,
      (current) => _copy(
        current,
        resumePosition: completed ? Duration.zero : position,
        lastPlayedAt: progress.updatedAt ?? DateTime.now().toUtc(),
        isPlayed: completed || current.isPlayed,
      ),
    );
  }

  Future<void> rememberSubtitle(String resourceId, String? label) async {
    final normalized = label?.trim();
    await _update(
      resourceId,
      (current) => MediaUserState(
        isFavorite: current.isFavorite,
        resumePosition: current.resumePosition,
        lastPlayedAt: current.lastPlayedAt,
        isPlayed: current.isPlayed,
        externalSubtitleLabel: normalized?.isNotEmpty == true
            ? normalized
            : null,
        externalSubtitlesDisabled: normalized == null || normalized.isEmpty,
      ),
    );
  }

  MediaUserState _copy(
    MediaUserState value, {
    bool? isFavorite,
    Duration? resumePosition,
    DateTime? lastPlayedAt,
    bool? isPlayed,
    String? externalSubtitleLabel,
    bool? externalSubtitlesDisabled,
  }) => MediaUserState(
    isFavorite: isFavorite ?? value.isFavorite,
    resumePosition: resumePosition ?? value.resumePosition,
    lastPlayedAt: lastPlayedAt ?? value.lastPlayedAt,
    isPlayed: isPlayed ?? value.isPlayed,
    externalSubtitleLabel: externalSubtitleLabel ?? value.externalSubtitleLabel,
    externalSubtitlesDisabled:
        externalSubtitlesDisabled ?? value.externalSubtitlesDisabled,
  );

  Future<void> _update(
    String id,
    MediaUserState Function(MediaUserState) change, {
    bool exposeFailure = false,
  }) {
    final operation = _writes.then((_) async {
      await load();
      final next = change(stateFor(id));
      final snapshot = {
        id: next,
        for (final entry in _states.entries)
          if (entry.key != id) entry.key: entry.value,
      };
      await _store.writeStates(
        _stateKey,
        snapshot,
        exposeFailure: exposeFailure,
      );
      _states
        ..clear()
        ..addAll(snapshot);
    });
    _writes = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
