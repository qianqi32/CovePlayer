import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/network/playback_preload_gate.dart';
import '../../player/media3_video.dart';
import '../../player/mpv_network_policy.dart';
import '../../player/mpv_online_cache.dart';
import '../../player/mpv_tls_relay.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import 'device_profile.dart';
import 'playback_target.dart';

String playbackCacheScope(Server server, String itemId, String mediaSourceId) =>
    jsonEncode([
      'cove',
      server.id,
      server.userId.trim().isEmpty ? 'device' : 'user',
      server.userId.trim().isEmpty ? server.deviceId : server.userId,
      itemId,
      mediaSourceId,
    ]);

/// 详情页只保留一个可消费的直放结果。取消请求后，即使旧请求完成也不能回填。
class PlaybackPrewarmController {
  PlaybackPrewarmController({DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  static void stopBackground() => PlaybackPreloadGate.stopBackground();
  Timer? _timer;
  Completer<void>? _abort;
  Completer<void>? _negotiating;
  String? _server;
  Record? _key;
  DateTime? _expires;
  PlaybackTarget? _target;
  MpvTlsRelay? _relay;
  StreamSubscription<List<ConnectivityResult>>? _connection;

  void schedule({
    required String server,
    required Record key,
    required Future<PlaybackTarget> Function(Future<void> abort) negotiate,
    Future<void> Function(PlaybackTarget target, Future<void> abort)? readHead,
    bool cacheTarget = true,
  }) {
    if (_key == key && _server == server) return;
    cancel();
    _key = key;
    _server = server;
    _timer = Timer(const Duration(milliseconds: 600), () async {
      if (!PlaybackPreloadGate.acquire(server, this, cancel, _now())) return;
      final abort = _abort = Completer<void>();
      final pending = _negotiating = cacheTarget ? Completer<void>() : null;
      try {
        final target = await negotiate(abort.future);
        if (abort.isCompleted ||
            PlaybackPreloadGate.cooling(server, _now()) ||
            target.isLive ||
            !const {'DirectPlay', 'DirectStream'}.contains(target.playMethod)) {
          return;
        }
        if (cacheTarget) {
          _target = target;
          _expires = _now().add(const Duration(seconds: 45));
          pending!.complete();
          _negotiating = null;
        }
        if (readHead != null) await readHead(target, abort.future);
      } on Object catch (error) {
        if (error is MediaServerException) {
          PlaybackPreloadGate.status(server, error.statusCode, _now());
        }
        if (!abort.isCompleted) {
          RuntimeDiagnosticLog.instance.record(
            level: RuntimeDiagnosticLevel.warning,
            category: RuntimeDiagnosticCategory.playback,
            event: 'detail_prewarm_failed',
            fields: {'error_type': error.runtimeType},
          );
        }
      } finally {
        if (identical(abort, _abort)) _stop();
      }
    });
  }

  Future<PlaybackTarget?> takeForPlayback(String server, Record key) async {
    final pending = _negotiating;
    final owner = _abort;
    if (pending != null && server == _server && key == _key) {
      // 给同一版本已经发出的请求一次完成机会，避免点击播放时取消后重发。
      await pending.future.timeout(
        const Duration(milliseconds: 1200),
        onTimeout: () {},
      );
      if ((_abort != null && !identical(owner, _abort)) ||
          server != _server ||
          key != _key) {
        return null;
      }
    }
    return take(server, key);
  }

  PlaybackTarget? take(String server, Record key) {
    final result =
        server == _server &&
            key == _key &&
            _expires != null &&
            _now().isBefore(_expires!) &&
            !PlaybackPreloadGate.cooling(server, _now())
        ? _target
        : null;
    cancel();
    return result;
  }

  bool get readingHead => _relay != null;
  void stopReading() => _stop();

  void cancel() {
    _stop();
    _target = null;
    _key = null;
    _expires = null;
  }

  void _stop() {
    _negotiating?.complete();
    _negotiating = null;
    _timer?.cancel();
    _timer = null;
    _abort?.complete();
    _abort = null;
    unawaited(_connection?.cancel());
    _connection = null;
    unawaited(_relay?.dispose());
    _relay = null;
    PlaybackPreloadGate.release(this);
  }

  static bool _wifi(List<ConnectivityResult> types) =>
      types.contains(ConnectivityResult.wifi) &&
      !types.contains(ConnectivityResult.mobile);

  Future<void> prefetch(
    Server server,
    PlaybackTarget target,
    PlaybackRuntime runtime,
    AppPreferences prefs,
  ) async {
    final task = _abort;
    final uri = target.source;
    final path = uri.path.toLowerCase();
    if (task == null ||
        !prefs.detailHeadPrefetchEnabled ||
        prefs.privatePlayback ||
        target.isLive ||
        target.sourceMimeType != null ||
        target.mediaSourceId.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        path.endsWith('.m3u8') ||
        path.endsWith('.mpd') ||
        path.endsWith('.iso') ||
        target.playMethod != 'DirectPlay' &&
            !(target.playMethod == 'DirectStream' &&
                !target.isRemoteDirectSource &&
                uri.queryParameters.entries.any(
                  (e) =>
                      e.key.toLowerCase() == 'static' &&
                      e.value.toLowerCase() == 'true',
                ))) {
      return;
    }
    final media3 = runtime == PlaybackRuntime.androidMedia3;
    if (media3
        ? prefs.exoClearCacheAfterPlayback || target.isRemoteTransportStream
        : runtime != PlaybackRuntime.androidMpv &&
              runtime != PlaybackRuntime.windowsMpv) {
      return;
    }
    final size = media3
        ? prefs.exoStreamingCacheSize
        : prefs.mpvStreamingCacheSize;
    final limit = size.limitBytes(
      onWifi: true,
      windows: runtime == PlaybackRuntime.windowsMpv,
    );
    if (limit <= 0) return;
    final monitor = Connectivity();
    if (!_wifi(await monitor.checkConnectivity()) || task.isCompleted) return;
    _connection = monitor.onConnectivityChanged.listen(
      (types) {
        if (!_wifi(types) && !task.isCompleted) _stop();
      },
      onError: (Object _) {
        if (!task.isCompleted) _stop();
      },
    );
    final scope = playbackCacheScope(
      server,
      target.itemId,
      target.mediaSourceId,
    );
    final relay = _relay = MpvTlsRelay(
      uri,
      MpvNetworkPolicy.requestHeadersFor(
        target.mediaHeaders.isEmpty ? target.headers : target.mediaHeaders,
      ),
      cache: media3 ? null : MpvOnlineCache(scope, limit),
      onStatus: (code) => PlaybackPreloadGate.status(server.id, code),
    );
    const budget = 4 * 1024 * 1024;
    if (!media3) {
      await relay.preloadHead(budget);
      return;
    }
    final args = {
      'cacheScopeKey': scope,
      'url': uri.toString(),
      'limit': limit,
    };
    if (await Media3Video.control.invokeMethod<bool>('hasDetailHead', args) ==
            true ||
        task.isCompleted) {
      return;
    }
    await relay.preloadHead(
      budget,
      write: (offset, bytes) async {
        if (task.isCompleted) return;
        await Media3Video.control.invokeMethod<void>('writeDetailHead', {
          ...args,
          'offset': offset,
          'bytes': bytes,
        });
      },
    );
  }
}
