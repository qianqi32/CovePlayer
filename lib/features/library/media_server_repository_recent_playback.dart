part of 'media_server_repository.dart';

// 仅在同一次仓库会话中短暂保留一份媒体源，按当前内核和选轨重新解析。
typedef _RecentPlaybackInfo = ({
  Record key,
  DateTime expires,
  List<dynamic> sources,
});

extension _RecentPlayback on MediaServerRepository {
  Record _playbackKey(Server server, String itemId) => (
    _sessionCache.serverKey(server),
    server.url,
    server.streamUrlPrefix,
    server.deviceId,
    server.token,
    _sessionCache.revisionFor(server),
    _sessionCache.apiBaseFor(server),
    itemId,
  );

  void _rememberPlaybackInfo(
    Server server,
    String itemId,
    List<dynamic> sources,
  ) {
    if (server.kind != ServerKind.emby ||
        _disposeAbort.isCompleted ||
        activityPreferences?.privatePlayback == true) {
      return;
    }
    _recentPlayback = (
      key: _playbackKey(server, itemId),
      expires: _now().add(const Duration(seconds: 45)),
      sources: sources,
    );
  }

  List<dynamic>? _recentSources(Server server, String itemId) {
    final recent = _recentPlayback;
    if (recent == null ||
        _disposeAbort.isCompleted ||
        activityPreferences?.privatePlayback == true ||
        !_now().isBefore(recent.expires) ||
        recent.key != _playbackKey(server, itemId)) {
      return null;
    }
    return recent.sources;
  }

  bool _hasDirectVersion(List<dynamic> sources, String? lockedId, int limit) {
    final matching = sources.whereType<Map<String, dynamic>>().where(
      (source) => lockedId == null || source['Id'] == lockedId,
    );
    if (matching.length != 1) return false;
    final source = matching.single;
    final bitrate = source['Bitrate'];
    final direct = source['DirectStreamUrl'];
    return source['IsInfiniteStream'] != true &&
        source['RequiresOpening'] != true &&
        source['LiveStreamId'] == null &&
        (bitrate == null || bitrate is num && bitrate <= limit) &&
        (source['SupportsDirectPlay'] == true ||
            source['SupportsDirectStream'] == true) &&
        direct is String &&
        direct.isNotEmpty &&
        !direct.toLowerCase().contains('playsessionid=');
  }

  void _checkRecentTarget(
    Server server,
    PlaybackTarget target,
    String? lockedId,
  ) {
    final source = target.source;
    final now = _now().millisecondsSinceEpoch ~/ 1000;
    final expired = source.queryParameters.entries.any((entry) {
      final name = entry.key.toLowerCase();
      if (name == 'playsessionid' || name == 'x-amz-signature') return true;
      if (!const {'expires', 'expire', 'exp', 'e'}.contains(name)) return false;
      final seconds = int.tryParse(entry.value);
      return seconds == null || seconds <= now + 15;
    });
    if (expired ||
        target.isLive ||
        target.liveStreamId.isNotEmpty ||
        !const {'DirectPlay', 'DirectStream'}.contains(target.playMethod) ||
        (!target.isRemoteDirectSource &&
            !_isTrustedPlaybackUrl(server, source)) ||
        (lockedId != null && target.mediaSourceId != lockedId)) {
      throw const MediaServerException('服务器连接失败，最近的播放信息无法用于直放。');
    }
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_info_recent_fallback',
    );
  }
}
