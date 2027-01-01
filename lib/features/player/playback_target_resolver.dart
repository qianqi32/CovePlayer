part of 'playback_target.dart';

class PlaybackResolver {
  const PlaybackResolver({this.failedRedirect});
  final Uri? failedRedirect;

  PlaybackTarget fromPlaybackInfo(
    Server server,
    String itemId,
    Map<String, dynamic> json, {
    Map<String, String>? headers,
    DeviceProfileCapabilities? capabilities,
    String? mediaSourceId,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    PlaybackVersionPreference versionPreference =
        PlaybackVersionPreference.automatic,
    bool preferRemoteDirectSource = true,
    bool preferTranscode = false,
    int? maxStreamingBitrate,
    LivePlaybackPreference livePlaybackPreference =
        LivePlaybackPreference.automatic,
  }) {
    final sources = (json['MediaSources'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
    if (sources.isEmpty) {
      throw const PlaybackException('服务器没有返回可播放的媒体源');
    }
    final requestedMediaSourceId = mediaSourceId?.trim();
    final resolvedSource = _selectMediaSource(
      server,
      itemId,
      PlaybackMediaSourceSorter.sortJsonSources(
        sources,
        preference: versionPreference,
      ),
      requestedMediaSourceId == null || requestedMediaSourceId.isEmpty
          ? null
          : requestedMediaSourceId,
      automatic: versionPreference == PlaybackVersionPreference.automatic,
      mediaSourceFingerprint: mediaSourceFingerprint?.isEmpty == true
          ? null
          : mediaSourceFingerprint,
      capabilities: capabilities,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      preferRemoteDirectSource: preferRemoteDirectSource,
      preferTranscode: preferTranscode,
      maxStreamingBitrate: maxStreamingBitrate,
      livePlaybackPreference: livePlaybackPreference,
    );
    final mediaSource = resolvedSource.source;
    final resolvedMediaSourceId = mediaSource['Id'] as String? ?? '';
    final mediaDuration =
        _durationFromTicks(mediaSource['RunTimeTicks']) ??
        _durationFromTicks(json['RunTimeTicks']);
    final selection = resolvedSource.selection;
    final source = _authenticatedUrl(
      server,
      _withStreamPrefix(server, selection.url),
    );
    if (!_isHttpUrl(source)) {
      throw const PlaybackException('服务器返回了不受支持的播放地址');
    }

    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final videoStream = streams.whereType<Map<String, dynamic>>().firstWhere(
      (stream) => stream['Type'] == 'Video',
      orElse: () => const <String, dynamic>{},
    );
    final mediaStreams = streams
        .cast<Map<String, dynamic>>()
        .map(MediaStream.fromJson)
        .toList();
    final subtitles = streams
        .cast<Map<String, dynamic>>()
        .where(
          (stream) =>
              stream['Type'] == 'Subtitle' && stream['IsExternal'] == true,
        )
        .map(
          (stream) =>
              _externalSubtitle(server, itemId, resolvedMediaSourceId, stream),
        )
        .whereType<ExternalSubtitle>()
        .toList();
    final subtitleDeliveryUrls = <int, ExternalSubtitle>{
      for (final stream in streams.cast<Map<String, dynamic>>())
        if (stream['Type'] == 'Subtitle')
          if (_externalSubtitle(server, itemId, resolvedMediaSourceId, stream)
              case final subtitle?)
            if (subtitle.streamIndex != null) subtitle.streamIndex!: subtitle,
    };
    final sourceIsTrusted = _isTrustedServerUrl(server, source);
    final sessionHeaders = headers ?? mediaServerAuthorizationHeaders(server);
    // A trusted direct file or transcode endpoint still needs the Emby
    // session headers. Do not attach them to a remote STRM redirect: libcurl
    // may forward custom headers to the provider after the 308 response.
    final mediaHeaders = withCovePlayerUserAgent({
      if (sourceIsTrusted && !selection.isRemoteDirectSource) ...sessionHeaders,
      ..._requiredMediaHeaders(mediaSource),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_target_resolved',
      fields: {
        'play_method': selection.playMethod,
        'source_kind': _diagnosticSourceKind(source),
        'remote_direct': selection.isRemoteDirectSource,
        'media_header_count': mediaHeaders.length,
        'direct_play': mediaSource['SupportsDirectPlay'],
        'direct_stream': mediaSource['SupportsDirectStream'],
        'transcoding': mediaSource['SupportsTranscoding'],
        'default_play_method': mediaSource['DefaultPlayMethod'],
        'transcoding_reasons': PlaybackDiagnostic.safeTranscodingReasons(
          _transcodingReasons(mediaSource),
        ).join(', '),
        'container': mediaSource['Container'],
        'video_codec': mediaSource['VideoCodec'],
        'audio_codec': mediaSource['AudioCodec'],
      },
    );
    final safeSubtitles = sourceIsTrusted
        ? subtitles
              .where((subtitle) => _isTrustedServerUrl(server, subtitle.url))
              .toList(growable: false)
        : subtitles;

    final displaySources = PlaybackMediaSource.fromJsonList(sources);
    return PlaybackTarget(
      itemId: itemId,
      mediaSourceId: resolvedMediaSourceId,
      playSessionId:
          json['PlaySessionId'] as String? ?? '${server.deviceId}-$itemId',
      playMethod: selection.playMethod,
      source: source,
      // Keep server session headers separate from headers required by a
      // remote media provider. The player passes mediaHeaders only to the
      // primary media data source.
      headers: sourceIsTrusted ? sessionHeaders : const {},
      mediaHeaders: mediaHeaders,
      externalSubtitles: safeSubtitles,
      subtitleDeliveryUrls: sourceIsTrusted
          ? Map.unmodifiable(
              subtitleDeliveryUrls..removeWhere(
                (_, subtitle) => !_isTrustedServerUrl(server, subtitle.url),
              ),
            )
          : subtitleDeliveryUrls,
      audioStreams: mediaStreams
          .where((stream) => stream.type == 'Audio')
          .toList(),
      subtitleStreams: mediaStreams
          .where((stream) => stream.type == 'Subtitle')
          .toList(),
      mediaSources: displaySources,
      mediaSourceCandidateIds: PlaybackMediaSourceSorter.candidateIds(
        displaySources,
        selectedId: resolvedMediaSourceId,
        preferredFingerprint: mediaSourceFingerprint,
        preference: versionPreference,
      ),
      mediaSourceFingerprint: _sourceFingerprint(mediaSource),
      sourceMimeType: _sourceMimeType(mediaSource, selection.url),
      liveStreamId:
          mediaSource['LiveStreamId'] as String? ??
          json['LiveStreamId'] as String? ??
          '',
      isLive:
          mediaSource['IsInfiniteStream'] == true ||
          (mediaSource['LiveStreamId'] as String?)?.isNotEmpty == true ||
          (json['LiveStreamId'] as String?)?.isNotEmpty == true,
      reportServerUrl: server.url,
      videoWidth:
          (mediaSource['Width'] as num?)?.toInt() ??
          (videoStream['Width'] as num?)?.toInt(),
      videoHeight:
          (mediaSource['Height'] as num?)?.toInt() ??
          (videoStream['Height'] as num?)?.toInt(),
      videoBitrate:
          _positiveInt(videoStream['BitRate']) ??
          _positiveInt(mediaSource['Bitrate']),
      videoHdrFormat: _videoHdrFormat(mediaSource, videoStream),
      transcodingReasons: List.unmodifiable(
        _transcodingReasons(mediaSource).toList()..sort(),
      ),
      trickplay: TrickplayInfo.fromJson(
        mediaSource['Trickplay'] ?? json['Trickplay'],
        mediaSourceId: resolvedMediaSourceId,
      ),
      contentLength: _contentLengthFor(mediaSource['Size']),
      mediaDuration: mediaDuration,
      isRemoteDirectSource: selection.isRemoteDirectSource,
      resumePosition: Duration(
        microseconds: (json['StartPositionTicks'] as num? ?? 0).toInt() ~/ 10,
      ),
    );
  }

  String _diagnosticSourceKind(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.contains('/original.strm')) return 'strm-redirect';
    if (path.contains('/stream')) return 'server-stream';
    if (path.contains('/transcode')) return 'server-transcode';
    if (uri.host.isEmpty) return 'local';
    return 'http';
  }

  _ResolvedMediaSource _selectMediaSource(
    Server server,
    String itemId,
    List<Map<String, dynamic>> sources,
    String? requestedMediaSourceId, {
    required bool automatic,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    required bool preferRemoteDirectSource,
    required bool preferTranscode,
    int? maxStreamingBitrate,
    required LivePlaybackPreference livePlaybackPreference,
  }) {
    if (requestedMediaSourceId != null) {
      for (final source in sources) {
        final id = source['Id'] as String? ?? '';
        if (id.toLowerCase() != requestedMediaSourceId.toLowerCase()) continue;
        final selection = _streamSelection(
          server,
          itemId,
          source,
          capabilities: capabilities,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
          preferRemoteDirectSource: preferRemoteDirectSource,
          preferTranscode: preferTranscode,
          maxStreamingBitrate: maxStreamingBitrate,
          livePlaybackPreference: livePlaybackPreference,
        );
        if (selection == null) {
          _throwIfBitrateLimited(
            server,
            itemId,
            source,
            capabilities,
            audioStreamIndex,
            subtitleStreamIndex,
            preferRemoteDirectSource,
            preferTranscode,
            maxStreamingBitrate,
            livePlaybackPreference,
          );
          throw const PlaybackSourceException(
            '所选版本当前不可播放，请重新选择',
            retryWithoutTracks: true,
          );
        }
        return _ResolvedMediaSource(source, selection);
      }
      throw const PlaybackSourceException('服务器没有返回所选媒体版本');
    }

    if (mediaSourceFingerprint != null) {
      _ResolvedMediaSource? matched;
      var matchedScore = 0;
      for (final source in sources) {
        final candidate = _sourceFingerprint(source);
        if (candidate == null) continue;
        final score = mediaSourceFingerprint.matchScore(candidate);
        if (score <= matchedScore) continue;
        final selection = _streamSelection(
          server,
          itemId,
          source,
          capabilities: capabilities,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
          preferRemoteDirectSource: preferRemoteDirectSource,
          preferTranscode: preferTranscode,
          maxStreamingBitrate: maxStreamingBitrate,
          livePlaybackPreference: livePlaybackPreference,
        );
        if (selection == null) continue;
        matched = _ResolvedMediaSource(source, selection);
        matchedScore = score;
      }
      if (matched != null) return matched;
    }

    // Preserve the server's ranking for the default while skipping a source
    // that has no endpoint compatible with this negotiated profile.
    _ResolvedMediaSource? transcode;
    for (final source in sources) {
      final selection = _streamSelection(
        server,
        itemId,
        source,
        capabilities: capabilities,
        audioStreamIndex: audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex,
        preferRemoteDirectSource: preferRemoteDirectSource,
        preferTranscode: preferTranscode,
        maxStreamingBitrate: maxStreamingBitrate,
        livePlaybackPreference: livePlaybackPreference,
      );
      if (selection == null) continue;
      final candidate = _ResolvedMediaSource(source, selection);
      if (!automatic ||
          preferTranscode ||
          selection.playMethod != 'Transcode' ||
          source['IsInfiniteStream'] == true) {
        return candidate;
      }
      transcode ??= candidate;
    }
    if (transcode != null) return transcode;
    if (preferTranscode) {
      throw const PlaybackException('服务器未返回可用的转码地址');
    }
    for (final source in sources) {
      _throwIfBitrateLimited(
        server,
        itemId,
        source,
        capabilities,
        audioStreamIndex,
        subtitleStreamIndex,
        preferRemoteDirectSource,
        preferTranscode,
        maxStreamingBitrate,
        livePlaybackPreference,
      );
    }
    if (!preferRemoteDirectSource) {
      throw const PlaybackException('服务器未提供可用的备用播放地址');
    }
    throw const PlaybackException('当前媒体格式不受支持，服务器也没有提供转码流');
  }

  void _throwIfBitrateLimited(
    Server server,
    String itemId,
    Map<String, dynamic> source,
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    bool preferRemoteDirectSource,
    bool preferTranscode,
    int? maxStreamingBitrate,
    LivePlaybackPreference livePlaybackPreference,
  ) {
    final bitrate = _positiveInt(source['Bitrate']);
    if (preferTranscode ||
        maxStreamingBitrate == null ||
        bitrate == null ||
        bitrate <= maxStreamingBitrate ||
        (source['TranscodingUrl'] as String?)?.isNotEmpty == true) {
      return;
    }
    final direct = _streamSelection(
      server,
      itemId,
      source,
      capabilities: capabilities,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      preferRemoteDirectSource: preferRemoteDirectSource,
      preferTranscode: false,
      maxStreamingBitrate: null,
      livePlaybackPreference: livePlaybackPreference,
    );
    if (direct != null && direct.playMethod != 'Transcode') {
      throw PlaybackBitrateLimitException(bitrate, maxStreamingBitrate);
    }
  }

  PlaybackSourceFingerprint? _sourceFingerprint(
    Map<String, dynamic> mediaSource,
  ) {
    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final fingerprint = PlaybackSourceFingerprint(
      label: _firstToken([mediaSource['Name'], mediaSource['DisplayTitle']]),
      container: _container(
        mediaSource,
        mediaSource['DirectStreamUrl'] as String?,
      ),
      videoCodec: _firstToken([mediaSource['VideoCodec'], video?['Codec']]),
      width:
          (mediaSource['Width'] as num?)?.toInt() ??
          (video?['Width'] as num?)?.toInt(),
      height:
          (mediaSource['Height'] as num?)?.toInt() ??
          (video?['Height'] as num?)?.toInt(),
      bitDepth:
          (mediaSource['BitDepth'] as num?)?.toInt() ??
          (video?['BitDepth'] as num?)?.toInt(),
      videoRange: _firstToken([
        mediaSource['VideoRangeType'],
        video?['VideoRangeType'],
        mediaSource['VideoRange'],
        video?['VideoRange'],
      ]),
    );
    return fingerprint.isEmpty ? null : fingerprint;
  }

  String? _sourceMimeType(Map<String, dynamic> mediaSource, String url) {
    final declared = <String>[
      '${mediaSource['Protocol'] ?? ''}',
      '${mediaSource['Container'] ?? ''}',
    ].map(_token).whereType<String>();
    if (declared.any(
      (value) =>
          const {'hls', 'm3u', 'm3u8', 'mpegurl', 'applehttp'}.contains(value),
    )) {
      return 'application/x-mpegURL';
    }
    if (declared.any(
      (value) => const {'dash', 'mpd', 'mpeg-dash'}.contains(value),
    )) {
      return 'application/dash+xml';
    }
    final uri = Uri.tryParse(url);
    final path = (uri?.path ?? url).toLowerCase();
    if (path.endsWith('.m3u8') || path.endsWith('.m3u')) {
      return 'application/x-mpegURL';
    }
    if (path.endsWith('.mpd')) return 'application/dash+xml';
    return null;
  }

  Map<String, String> _requiredMediaHeaders(Map<String, dynamic> source) {
    final raw = source['RequiredHttpHeaders'];
    if (raw is! Map) return const {};
    return Map.fromEntries(
      raw.entries
          .where((entry) => entry.key is String && entry.value is String)
          .map(
            (entry) => MapEntry(
              (entry.key as String).trim(),
              (entry.value as String).trim(),
            ),
          )
          .where((entry) => entry.key.isNotEmpty && entry.value.isNotEmpty)
          .where(
            (entry) =>
                entry.key.toLowerCase() != 'x-emby-token' &&
                entry.key.toLowerCase() != 'x-emby-authorization' &&
                entry.key.toLowerCase() != 'user-agent',
          ),
    );
  }

  Iterable<ExternalSubtitle> downloadSubtitles(
    Server server,
    String itemId,
    PlaybackMediaSource source,
  ) sync* {
    for (final track in source.subtitleTracks) {
      if (!track.isExternal) continue;
      final subtitle = _externalSubtitle(server, itemId, source.id, {
        'Index': track.index,
        'DisplayTitle': track.label,
        'Codec': track.codec,
        'DeliveryUrl': track.deliveryUrl,
      });
      if (subtitle == null) continue;
      final extension = _subtitleExtension(subtitle.codec);
      if (extension == null ||
          subtitle.url.origin != Uri.parse(server.url).origin) {
        continue;
      }
      yield ExternalSubtitle(
        url: subtitle.url,
        label: subtitle.label,
        codec: extension,
        streamIndex: track.index,
      );
    }
  }

  ExternalSubtitle? _externalSubtitle(
    Server server,
    String itemId,
    String mediaSourceId,
    Map<String, dynamic> stream,
  ) {
    final deliveryUrl = stream['DeliveryUrl'] as String?;
    if (server.kind == ServerKind.plex && deliveryUrl == null) return null;
    final codec = _subtitleCodec(deliveryUrl) ?? stream['Codec'] as String?;
    final path = deliveryUrl?.isNotEmpty == true
        ? deliveryUrl!
        : _fallbackSubtitleUrl(itemId, mediaSourceId, stream['Index'], codec);
    if (path == null) return null;
    final url = _authenticatedUrl(server, _withStreamPrefix(server, path));
    if (!_isHttpUrl(url)) return null;
    return ExternalSubtitle(
      url: url,
      label:
          stream['DisplayTitle'] as String? ??
          stream['Language'] as String? ??
          '外挂字幕',
      codec: codec,
      streamIndex: (stream['Index'] as num?)?.toInt(),
    );
  }

  String? _fallbackSubtitleUrl(
    String itemId,
    String mediaSourceId,
    Object? index,
    String? codec,
  ) {
    final extension = _subtitleExtension(codec);
    if (index is! num || extension == null) return null;
    return '/Videos/$itemId/$mediaSourceId/Subtitles/${index.toInt()}/0/Stream.$extension';
  }

  String? _subtitleExtension(String? codec) => switch (codec?.toLowerCase()) {
    'srt' || 'subrip' => 'srt',
    'vtt' || 'webvtt' => 'vtt',
    'ass' || 'ssa' => 'ass',
    'smi' || 'sami' => 'smi',
    'sub' || 'microdvd' => 'sub',
    'pgs' || 'sup' || 'pgssub' || 'hdmv_pgs_subtitle' => 'sup',
    _ => null,
  };

  String? _subtitleCodec(String? path) {
    final extension = Uri.tryParse(path ?? '')?.path
        .split('.')
        .last
        .toLowerCase();
    return switch (extension) {
      'srt' || 'subrip' => 'srt',
      'vtt' || 'webvtt' => 'vtt',
      'ass' || 'ssa' => 'ass',
      'smi' || 'sami' => 'smi',
      'sub' => 'sub',
      'pgs' || 'sup' => 'sup',
      _ => null,
    };
  }

  Uri _authenticatedUrl(Server server, String path) {
    final serverUri = Uri.parse(server.url.trim());
    final uri = Uri.parse(path.trim());
    final absolute = uri.hasScheme
        ? (_isTrustedServerUrl(server, uri)
              ? _withServerBasePath(serverUri, uri)
              : uri)
        : _joinServerPath(serverUri, uri);
    if (!_isTrustedServerUrl(server, absolute)) {
      return absolute;
    }
    if (server.kind == ServerKind.plex) return absolute;
    final parameters = absolute.queryParameters;
    if (parameters.containsKey('ApiKey')) return absolute;
    final jellyfin = server.kind == ServerKind.jellyfin;
    if (parameters.containsKey('api_key') && !jellyfin) return absolute;

    // 签名直链可能包含重复字段，重建整个 query 会改变顺序及转义。
    final token = Uri.encodeQueryComponent(server.token);
    final auth = jellyfin ? 'ApiKey=$token' : 'api_key=$token';
    final query = absolute.query;
    if (parameters.containsKey('api_key')) {
      final parts = query
          .split('&')
          .where(
            (part) =>
                Uri.decodeQueryComponent(part.split('=').first) != 'api_key',
          );
      return absolute.replace(query: [...parts, auth].join('&'));
    }
    return absolute.replace(query: query.isEmpty ? auth : '$query&$auth');
  }

  Uri _joinServerPath(Uri serverUri, Uri relative) => serverUri.replace(
    path: _joinUrlPath(serverUri.path, relative.path),
    query: relative.hasQuery ? relative.query : null,
    fragment: relative.hasFragment ? relative.fragment : null,
  );

  Uri _withServerBasePath(Uri serverUri, Uri candidate) {
    final path = _joinUrlPath(serverUri.path, candidate.path);
    return path == candidate.path ? candidate : candidate.replace(path: path);
  }

  String _joinUrlPath(String basePath, String candidatePath) {
    final base = _normalizedUrlPath(basePath, trimTrailing: true);
    final candidate = _normalizedUrlPath(candidatePath);
    if (base.isEmpty) return candidate.isEmpty ? '/' : candidate;
    if (candidate.isEmpty ||
        candidate == base ||
        candidate.startsWith('$base/')) {
      return candidate.isEmpty ? base : candidate;
    }
    return '$base/${candidate.substring(1)}';
  }

  String _normalizedUrlPath(String path, {bool trimTrailing = false}) {
    var normalized = path.trim();
    if (normalized.isEmpty || normalized == '/') return '';
    normalized = '/${normalized.replaceFirst(RegExp(r'^/+'), '')}';
    if (trimTrailing) normalized = normalized.replaceFirst(RegExp(r'/+$'), '');
    return normalized == '/' ? '' : normalized;
  }

  bool _isTrustedServerUrl(Server server, Uri url) {
    final serverUrl = Uri.tryParse(server.url);
    return serverUrl != null &&
        _isHttpUrl(serverUrl) &&
        _isHttpUrl(url) &&
        url.scheme.toLowerCase() == serverUrl.scheme.toLowerCase() &&
        url.host.toLowerCase() == serverUrl.host.toLowerCase() &&
        url.port == serverUrl.port;
  }

  bool _isHttpUrl(Uri url) {
    final scheme = url.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  String _withStreamPrefix(Server server, String path) {
    final prefix = server.streamUrlPrefix;
    final raw = path.trim();
    final resolved = raw.startsWith('//')
        ? '${Uri.parse(server.url).scheme}:$raw'
        : raw;
    final uri = Uri.tryParse(resolved);
    if (prefix.isEmpty || uri == null) return resolved;
    final normalizedPrefix = '/${prefix.replaceAll(RegExp(r'^/+|/+$'), '')}';
    if (!uri.hasScheme) {
      return resolved.startsWith(normalizedPrefix)
          ? resolved
          : '$normalizedPrefix/${resolved.replaceFirst(RegExp(r'^/+'), '')}';
    }
    if (!_isTrustedServerUrl(server, uri)) return resolved;
    final serverUri = Uri.tryParse(server.url);
    if (serverUri == null) return resolved;
    final serverPath = _normalizedUrlPath(serverUri.path, trimTrailing: true);
    final relativePath = serverPath.isEmpty
        ? uri.path
        : uri.path.toLowerCase().startsWith('${serverPath.toLowerCase()}/')
        ? uri.path.substring(serverPath.length)
        : null;
    if (relativePath == null || relativePath.isEmpty) return resolved;
    if (relativePath.toLowerCase().startsWith(
      '${normalizedPrefix.toLowerCase()}/',
    )) {
      return resolved;
    }
    return uri
        .replace(
          path: _joinUrlPath(serverUri.path, '$normalizedPrefix$relativePath'),
        )
        .toString();
  }

  String _fallbackStreamUrl(
    Server server,
    String itemId,
    String mediaSourceId,
    String? container, {
    Object? protocol,
    Object? eTag,
  }) {
    final isFnos = server.kind == ServerKind.fnos || _token(protocol) == 'fnos';
    final normalizedContainer = container?.trim() ?? '';
    final extension = normalizedContainer.isEmpty
        ? ''
        : '.${isFnos ? normalizedContainer.toUpperCase() : normalizedContainer}';
    final queryParameters = <String, String>{
      isFnos ? 'Static' : 'static': 'true',
      if (mediaSourceId.trim().isNotEmpty)
        (isFnos ? 'MediaSourceId' : 'mediaSourceId'): mediaSourceId.trim(),
      if (server.deviceId.trim().isNotEmpty)
        (isFnos ? 'DeviceId' : 'deviceId'): server.deviceId.trim(),
      if (eTag is String && eTag.trim().isNotEmpty) 'Tag': eTag.trim(),
    };
    var videos = '/Videos';
    if (isFnos) {
      final base = _normalizedUrlPath(
        Uri.parse(server.url).path,
        trimTrailing: true,
      );
      videos = base.toLowerCase().endsWith('/emby')
          ? '/videos'
          : '/emby/videos';
    }
    final path = '$videos/$itemId/stream$extension';
    return Uri(path: path, queryParameters: queryParameters).toString();
  }

  int? _contentLengthFor(Object? value) {
    final bytes = (value as num?)?.toInt();
    return bytes != null && bytes > 0 ? bytes : null;
  }

  int? _positiveInt(Object? value) {
    final number = (value as num?)?.toInt();
    return number != null && number > 0 ? number : null;
  }

  String? _videoHdrFormat(
    Map<String, dynamic> mediaSource,
    Map<String, dynamic> videoStream,
  ) {
    final details = PlaybackMediaSource.describeDolbyVision(videoStream);
    if (details?.startsWith('P') == true || details?.contains('RPU+') == true) {
      return 'Dolby Vision';
    }
    final values = <Object?>[
      videoStream['VideoDoViTitle'],
      videoStream['VideoRangeType'],
      videoStream['ExtendedVideoType'],
      mediaSource['VideoRangeType'],
      mediaSource['VideoRange'],
      videoStream['VideoRange'],
      mediaSource['ColorTransfer'],
      videoStream['ColorTransfer'],
    ].whereType<String>().map((value) => value.trim().toLowerCase());
    for (final value in values) {
      if (value.contains('dolby') ||
          value.contains('dovi') ||
          value.startsWith('dv')) {
        return 'Dolby Vision';
      }
      if (value.contains('hlg') || value.contains('b67')) return 'HLG';
      if (value.contains('hdr10+') || value.contains('hdr10plus')) {
        return 'HDR10+';
      }
      if (value.contains('hdr') ||
          value.contains('pq') ||
          value.contains('2084')) {
        return 'HDR10';
      }
      if (value == 'sdr') return 'SDR';
    }
    return null;
  }
}

class _StreamSelection {
  const _StreamSelection(
    this.url,
    this.playMethod, {
    this.isRemoteDirectSource = false,
  });

  final String url;
  final String playMethod;
  final bool isRemoteDirectSource;
}

class _ResolvedMediaSource {
  const _ResolvedMediaSource(this.source, this.selection);

  final Map<String, dynamic> source;
  final _StreamSelection selection;
}
