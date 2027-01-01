import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/storage/app_preferences.dart';
import '../../core/storage/playback_records.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/media_events.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'offline_download.dart';
import 'offline_download_manifest.dart';
import 'offline_playback_progress.dart';
import 'auto_download_planner.dart';

typedef SeriesDownloadRule = ({
  int count,
  bool specials,
  bool cleanPlayed,
  bool delayed,
  String title,
});

class SeriesDownloads extends ChangeNotifier {
  SeriesDownloads._();
  static final shared = SeriesDownloads._();
  final _store = PlaybackRecords('offline_series_rules');
  final _retried = <String>{};
  final _rules = <String, SeriesDownloadRule>{};
  final _errors = <String, String>{};
  final _queued = <String>{};
  StreamSubscription<MediaChange>? _changes;
  StreamSubscription<OfflineDownload>? _downloads;
  SessionController? _session;
  AppPreferences? _preferences;
  Future<void>? _loading;
  bool _running = false;
  final _players = <Object, bool Function(Server, String)>{};
  void watchPlayer(Object owner, bool Function(Server, String) playing) =>
      _players[owner] = playing;
  void forgetPlayer(Object owner) => _players.remove(owner);
  bool _playing(Server server, String itemId) =>
      OfflinePlaybackProgress.shared.isActive(server, itemId) ||
      _players.values.any((active) => active(server, itemId));
  Iterable<String> get subscriptions => _rules.keys.where((id) {
    final ids = jsonDecode(id) as List;
    return _session?.servers.any(
          (s) => s.id == ids[0] && s.userId == ids[1] && !s.isPrivate,
        ) ==
        true;
  });
  bool saving = false;
  bool loadFailed = false;
  bool get ready => _session != null && _loaded;
  bool _loaded = false;

  String key(Server server, String seriesId) =>
      jsonEncode([server.id, server.userId, seriesId]);
  SeriesDownloadRule? rule(String id) => _rules[id];
  String? error(String id) => _errors[id];

  void start(SessionController session, AppPreferences preferences) {
    _session = session;
    _preferences = preferences;
    _changes = MediaChange.events.listen(
      (event) => refresh(server: event.server),
    );
    _downloads = OfflineDownloads.changes.listen(
      (task) {
        if (task.state == OfflineDownloadState.failed &&
            !_retried.contains(task.id)) {
          unawaited(_refreshFailed(task.id));
        }
      },
      onError: (Object error) => OfflinePlaybackProgress.logFailure(
        'series_download_events_failed',
        error,
      ),
    );
    unawaited(refresh());
  }

  Future<void> _refreshFailed(String downloadId) async {
    try {
      final manifest = await OfflineDownloadManifestStore.shared.read();
      final id = manifest.entries[downloadId]?.subscription;
      if (id != null && _rules.containsKey(id)) await refresh(only: id);
    } on Object catch (error) {
      OfflinePlaybackProgress.logFailure(
        'series_download_refresh_failed',
        error,
      );
    }
  }

  void stop() {
    unawaited(_downloads?.cancel());
    _downloads = null;
    _session = null;
    _preferences = null;
    _queued.clear();
    unawaited(_changes?.cancel());
    _changes = null;
  }

  Future<void> _load() async {
    final entries = await _store.read();
    final rules = <String, SeriesDownloadRule>{};
    for (final entry in entries.entries) {
      final ids = jsonDecode(entry.key) as List;
      final count = entry.value['count'] as int;
      if (ids.length != 3 ||
          !ids.every((id) => id is String) ||
          count < 1 ||
          count > 5) {
        throw const FormatException('剧集下载规则无效');
      }
      rules[entry.key] = (
        count: count,
        delayed: entry.value['delayed'] as bool? ?? false,
        title: entry.value['title'] as String? ?? '追剧订阅',
        specials: entry.value['specials'] as bool,
        cleanPlayed: entry.value['cleanPlayed'] as bool? ?? false,
      );
    }
    _rules.addAll(rules);
    _loaded = true;
    loadFailed = false;
    notifyListeners();
  }

  Future<void> save(String id, SeriesDownloadRule? value) async {
    if (saving) throw StateError('正在保存下载规则');
    saving = true;
    notifyListeners();
    try {
      await (_loading ??= _load());
      final updated = {..._rules};
      if (value == null) {
        updated.remove(id);
      } else {
        updated[id] = value;
      }
      await _store.save({
        for (final entry in updated.entries)
          entry.key: {
            'count': entry.value.count,
            'title': entry.value.title,
            'delayed': entry.value.delayed,
            'specials': entry.value.specials,
            'cleanPlayed': entry.value.cleanPlayed,
          },
      }, changed: id);
      _rules
        ..clear()
        ..addAll(updated);
      _errors.remove(id);
      if (value != null) unawaited(refresh(only: id));
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  Future<void> refresh({Server? server, String? only}) async {
    final session = _session;
    if (session == null || _preferences!.hasRestoreFailure) return;
    try {
      await (_loading ??= _load());
    } on Object catch (error) {
      _loading = null;
      loadFailed = true;
      OfflinePlaybackProgress.logFailure('series_rules_read_failed', error);
      notifyListeners();
      return;
    }
    if (_session != session || _preferences!.hasRestoreFailure) return;
    for (final id in _rules.keys) {
      if (only != null && id != only) continue;
      final ids = jsonDecode(id) as List;
      if (server == null || (server.id == ids[0] && server.userId == ids[1])) {
        _queued.add(id);
      }
    }
    if (_running || _queued.isEmpty) return;
    _running = true;
    final repository = MediaServerRepository();
    try {
      while (_queued.isNotEmpty && _session == session) {
        final id = _queued.first;
        _queued.remove(id);
        final ids = jsonDecode(id) as List;
        final source = session.servers
            .where((s) => s.id == ids[0] && s.userId == ids[1])
            .firstOrNull;
        final rule = _rules[id];
        if (source == null || session.loginExpired(source) || rule == null) {
          continue;
        }
        final series = MediaItem(
          id: ids[2] as String,
          name: '',
          type: 'Series',
          isFolder: true,
        );
        bool current() =>
            _session == session &&
            _rules[id] == rule &&
            !session.loginExpired(source) &&
            session.servers.any(
              MediaChange(source, libraryChanged: false).matches,
            );
        try {
          _errors.remove(id);
          final episodes = await repository.playableEpisodesFor(source, series);
          if (!current()) continue;
          final manifest = await OfflineDownloadManifestStore.shared.read();
          if (manifest.isCorrupted) throw const FormatException('无法读取下载清单');
          if (rule.cleanPlayed) {
            for (final item in episodes.where(
              (item) =>
                  item.seriesId == series.id &&
                  item.isPlayed &&
                  (!rule.delayed ||
                      (item.lastPlayedAt != null &&
                          DateTime.now().difference(item.lastPlayedAt!) >=
                              const Duration(hours: 24))) &&
                  (item.resumeTicks ?? 0) == 0,
            )) {
              final downloadId = OfflineDownloads.idFor(source.id, item.id);
              final entry = manifest.entries[downloadId];
              if (entry?.subscription != id ||
                  entry?.userId != source.userId ||
                  entry?.item.id != item.id) {
                continue;
              }
              if ((await OfflineDownloads.status(downloadId)).state !=
                  OfflineDownloadState.completed) {
                continue;
              }
              final progress = OfflinePlaybackProgress.shared;
              if (await progress.hasPending(source, item.id) ||
                  _playing(source, item.id) ||
                  !current()) {
                continue;
              }
              await OfflineDownloads.removeSubscription(
                downloadId,
                id,
                () => current() && !_playing(source, item.id),
              );
            }
          }
          final candidates = AutoDownloadPlanner.upcoming(
            episodes,
            seriesId: series.id,
            count: rule.count,
            includeSpecials: rule.specials,
            now: DateTime.now(),
            isPlaying: (itemId) => _playing(source, itemId),
          );
          for (final item in candidates) {
            if (!current()) break;
            bool wanted() => current() && !_playing(source, item.id);
            if (!wanted()) continue;
            final downloadId = OfflineDownloads.idFor(source.id, item.id);
            final task = await OfflineDownloads.status(downloadId);
            if (task.state != OfflineDownloadState.none) {
              if (task.state == OfflineDownloadState.failed &&
                  manifest.entries[downloadId]?.subscription == id) {
                final transient =
                    task.failureReason ==
                        OfflineDownloadFailureReason.network ||
                    task.failureReason == OfflineDownloadFailureReason.server;
                if (!transient || !_retried.add(downloadId)) {
                  _errors[id] = '有分集下载失败，请在下载管理中处理';
                  continue;
                }
                if (wanted()) await OfflineDownloads.retry(downloadId);
              } else if (task.state == OfflineDownloadState.completed) {
                _retried.remove(downloadId);
              }
              continue;
            }
            final (:target, :version) = await repository.episodeDownload(
              source,
              item,
              _preferences!.playbackVersionPreference,
            );
            if (!current()) break;
            await OfflineDownloads.configure(
              networkPolicy: _preferences!.offlineDownloadNetworkPolicy,
              storageReserve: _preferences!.offlineDownloadStorageReserve,
              storageLimitGb: _preferences!.playerUiPreferences.offlineLimitGb,
            );
            final storage = await OfflineDownloads.storageStatus();
            if (!wanted()) break;
            AutoDownloadPlanner.checkSpace(target.contentLength, storage);
            await OfflineDownloads.enqueueMedia(
              server: source,
              entry: OfflineDownloadManifestEntry(
                downloadId: downloadId,
                subscription: id,
                serverId: source.id,
                userId: source.userId,
                item: item,
              ),
              mediaSource: version,
              source: target.source,
              headers: target.headers,
              expectedBytes: target.contentLength,
              stillWanted: wanted,
            );
          }
        } on Object catch (error) {
          if (current()) {
            _errors[id] = error is OfflineDownloadStorageException
                ? '下载空间不足'
                : '自动下载失败';
            OfflinePlaybackProgress.logFailure('series_download_failed', error);
          }
        }
        notifyListeners();
      }
    } finally {
      repository.dispose();
      _running = false;
    }
  }
}
