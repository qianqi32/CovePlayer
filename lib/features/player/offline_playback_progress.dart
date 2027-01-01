import 'dart:async';
import 'dart:convert';

import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/storage/playback_records.dart';
import '../library/media_item.dart';
import '../library/media_identity.dart';
import '../servers/media_events.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';

class OfflinePlaybackProgress {
  OfflinePlaybackProgress._();

  static final shared = OfflinePlaybackProgress._();
  final _store = PlaybackRecords('offline_playback_progress_v1');

  final _active = <String, int>{};
  Map<String, _OfflineProgress>? _entries;
  Future<void> _writes = Future.value();
  bool _syncing = false;
  final _uploads = <String, Future<void>>{};

  Future<void> markPlayed(
    Server server,
    String itemId,
    bool played,
    Future<void> Function() send,
  ) async {
    final key = _key(server, itemId);
    begin(server, itemId);
    try {
      await _uploads[key]?.catchError(
        (Object error) => logFailure('offline_superseded_upload_failed', error),
      );
      final changedAt = DateTime.now().toUtc();
      await send();
      await _write(key, (entries) {
        final old = entries[key];
        if (old == null || old.updatedAt.isAfter(changedAt)) return false;
        entries[key] = _OfflineProgress(
          position: Duration.zero,
          completed: played,
          updatedAt: changedAt,
          pending: false,
        );
        return true;
      });
    } finally {
      end(server, itemId);
    }
  }

  String _key(Server server, String itemId) =>
      jsonEncode([server.id, server.userId, itemId]);

  bool isActive(Server server, String itemId) =>
      _active.containsKey(_key(server, itemId));

  void begin(Server server, String itemId) {
    final key = _key(server, itemId);
    _active.update(key, (count) => count + 1, ifAbsent: () => 1);
  }

  void end(Server server, String itemId) {
    final key = _key(server, itemId);
    final count = _active[key] ?? 0;
    if (count <= 1) {
      _active.remove(key);
    } else {
      _active[key] = count - 1;
    }
  }

  Future<({Duration position, bool completed, DateTime? updatedAt})> status(
    Server server,
    MediaItem item,
  ) async {
    await _writes;
    final entry = (await _load())[_key(server, item.id)];
    if (entry != null && incomingWins(item, entry.updatedAt)) {
      return (
        position: entry.position,
        completed: entry.completed,
        updatedAt: entry.updatedAt,
      );
    }
    return (
      position: Duration(microseconds: (item.resumeTicks ?? 0) ~/ 10),
      completed: item.isPlayed && (item.resumeTicks ?? 0) <= 0,
      updatedAt: item.lastPlayedAt,
    );
  }

  Future<Duration?> resumePosition(Server server, MediaItem item) async {
    await _writes;
    final entry = (await _load())[_key(server, item.id)];
    if (entry == null || !incomingWins(item, entry.updatedAt)) {
      return null;
    }
    return entry.completed ? Duration.zero : entry.position;
  }

  Future<bool> hasPending(Server server, String itemId) async {
    await _writes;
    return (await _load())[_key(server, itemId)]?.pending == true;
  }

  Future<void> record(
    Server server,
    String itemId,
    Duration position, {
    required bool completed,
  }) {
    final entry = _OfflineProgress(
      position: position,
      completed: completed,
      updatedAt: DateTime.now().toUtc(),
      pending: true,
    );
    final key = _key(server, itemId);
    return _write(key, (entries) {
      final previous = entries[key];
      if (previous?.position == position && previous?.completed == completed) {
        return false;
      }
      entries[key] = entry;
      return true;
    });
  }

  Future<void> sync(List<Server> Function() servers) async {
    if (_syncing || servers().isEmpty) return;
    _syncing = true;
    MediaServerRepository? repository;
    try {
      await _writes;
      final entries = await _load();
      final pending = entries.entries
          .where(
            (entry) => entry.value.pending && !_active.containsKey(entry.key),
          )
          .toList();
      if (pending.isEmpty) return;
      repository = MediaServerRepository();
      for (final record in pending) {
        final [serverId, userId, itemId] = (jsonDecode(record.key) as List)
            .cast<String>();
        final server = servers()
            .where(
              (server) =>
                  server.id == serverId &&
                  server.userId == userId &&
                  server.token.isNotEmpty,
            )
            .firstOrNull;
        if (server == null) continue;
        final progress = record.value;
        try {
          final state = await repository.offlineProgressState(server, itemId);
          await _writes;
          if (_active.containsKey(record.key) ||
              !identical(_entries?[record.key], progress) ||
              !servers().any(
                (current) =>
                    current.id == server.id &&
                    current.userId == server.userId &&
                    current.token == server.token,
              )) {
            continue;
          }
          final serverPlayedAt = state.item.lastPlayedAt;
          final newerServerProgress = !incomingWins(
            state.item,
            progress.updatedAt,
          );
          if (!newerServerProgress) {
            final upload = _uploads[record.key] = repository
                .reportOfflineProgress(
                  server,
                  itemId,
                  progress.position,
                  playedAt: progress.updatedAt,
                  completed: progress.completed,
                  remoteServerId: state.remoteServerId,
                );
            try {
              await upload;
            } finally {
              _uploads.remove(record.key);
            }
          }
          await _write(record.key, (entries) {
            if (_active.containsKey(record.key) ||
                !servers().any(
                  (current) =>
                      current.id == server.id &&
                      current.userId == server.userId &&
                      current.token == server.token,
                ) ||
                !identical(entries[record.key], progress)) {
              return false;
            }
            final serverTicks = state.item.resumeTicks ?? 0;
            entries[record.key] = _OfflineProgress(
              position: newerServerProgress
                  ? Duration(microseconds: serverTicks ~/ 10)
                  : progress.position,
              completed: newerServerProgress
                  ? state.item.isPlayed && serverTicks <= 0
                  : progress.completed,
              updatedAt: newerServerProgress
                  ? serverPlayedAt ?? progress.updatedAt
                  : progress.updatedAt,
              pending: false,
            );
            return true;
          });
          MediaChange(server, libraryChanged: false).publish();
        } on Object catch (error) {
          logFailure('offline_progress_sync_failed', error);
        }
      }
    } on Object catch (error) {
      logFailure('offline_progress_sync_failed', error);
    } finally {
      repository?.dispose();
      _syncing = false;
    }
  }

  static void logFailure(String event, Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {'error_type': error.runtimeType},
    );
  }

  Future<Map<String, _OfflineProgress>> _load() async {
    if (_entries case final entries?) return entries;
    final values = await _store.read();
    return _entries ??= values.map((key, value) {
      final json = value as Map<String, dynamic>;
      return MapEntry(
        key,
        _OfflineProgress(
          position: Duration(microseconds: json['position'] as int),
          completed: json['completed'] as bool,
          updatedAt: DateTime.parse(json['updatedAt'] as String),
          pending: json['pending'] as bool,
        ),
      );
    });
  }

  Future<void> _write(
    String key,
    bool Function(Map<String, _OfflineProgress>) change,
  ) {
    final write = _writes.then((_) async {
      final entries = Map<String, _OfflineProgress>.of(await _load());
      if (!change(entries)) return;
      await _store.save(entries, changed: key);
      _entries = entries;
    });
    _writes = write.catchError((Object _) {});
    return write;
  }
}

class _OfflineProgress {
  const _OfflineProgress({
    required this.position,
    required this.completed,
    required this.updatedAt,
    required this.pending,
  });

  final Duration position;
  final bool completed;
  final DateTime updatedAt;
  final bool pending;

  Map<String, Object> toJson() => {
    'position': position.inMicroseconds,
    'completed': completed,
    'updatedAt': updatedAt.toIso8601String(),
    'pending': pending,
  };
}
