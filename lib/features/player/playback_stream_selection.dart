part of 'playback_target.dart';

extension _PlaybackStreamSelection on PlaybackResolver {
  _StreamSelection? _streamSelection(
    Server server,
    String itemId,
    Map<String, dynamic> mediaSource, {
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    required bool preferRemoteDirectSource,
    required bool preferTranscode,
    int? maxStreamingBitrate,
    required LivePlaybackPreference livePlaybackPreference,
  }) {
    final mediaSourceId = mediaSource['Id'] as String? ?? '';
    final directStreamUrl = mediaSource['DirectStreamUrl'] as String?;
    final transcodingUrl = mediaSource['TranscodingUrl'] as String?;
    final supportsDirectPlay = mediaSource['SupportsDirectPlay'] == true;
    final supportsDirectStream = mediaSource['SupportsDirectStream'] == true;
    final supportsTranscoding =
        mediaSource['SupportsTranscoding'] as bool? ?? false;
    final isLive =
        mediaSource['IsInfiniteStream'] == true ||
        (mediaSource['LiveStreamId'] as String?)?.isNotEmpty == true;
    final preferLiveDirect =
        isLive && livePlaybackPreference == LivePlaybackPreference.preferDirect;
    final preferLiveTranscode =
        isLive &&
        livePlaybackPreference == LivePlaybackPreference.preferTranscode;
    final hasDirectStreamUrl = directStreamUrl?.isNotEmpty == true;
    final hasTranscodingUrl = transcodingUrl?.isNotEmpty == true;
    final serverPlayMethod = _token(mediaSource['DefaultPlayMethod']);
    final transcodingReasons = _transcodingReasons(mediaSource);
    final bitrate = _positiveInt(mediaSource['Bitrate']);
    final requiresVideoTranscode =
        preferTranscode ||
        (!preferLiveDirect &&
            (transcodingReasons.any(_requiresVideoTranscode) ||
                (maxStreamingBitrate != null &&
                    bitrate != null &&
                    bitrate > maxStreamingBitrate)));
    final isRemoteDirectSource =
        _isRemoteMediaSource(mediaSource) ||
        _isEmyaRedirectSource(directStreamUrl);
    final allowDirectSource =
        !isRemoteDirectSource ||
        preferRemoteDirectSource ||
        (supportsDirectStream &&
            _canUseServerRedirect(
              server,
              directStreamUrl,
              onlyRoute: !supportsTranscoding && !hasTranscodingUrl,
            ));
    final directSourceCompatible =
        capabilities == null ||
        _supportsDirectSource(
          mediaSource,
          capabilities,
          directStreamUrl: directStreamUrl,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
        );
    final directSourceUsable = directSourceCompatible;
    if (preferTranscode || preferLiveTranscode) {
      if (hasTranscodingUrl) {
        return _StreamSelection(transcodingUrl!, 'Transcode');
      }
      if (preferLiveTranscode) {
        // “优先”不是强制：直播服务器没有转码地址时继续尝试直链。
      } else {
        _recordRejectedSource(
          mediaSource,
          preferTranscode: true,
          directSourceCompatible: directSourceCompatible,
          allowDirectSource: allowDirectSource,
          isRemoteDirectSource: isRemoteDirectSource,
          hasDirectStreamUrl: hasDirectStreamUrl,
          hasTranscodingUrl: hasTranscodingUrl,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
        );
        return null;
      }
    }
    if (serverPlayMethod == 'transcode' && hasTranscodingUrl) {
      return _StreamSelection(transcodingUrl!, 'Transcode');
    }
    if (serverPlayMethod == 'directstream' &&
        !requiresVideoTranscode &&
        hasDirectStreamUrl &&
        allowDirectSource) {
      return _StreamSelection(
        directStreamUrl!,
        'DirectStream',
        isRemoteDirectSource: isRemoteDirectSource,
      );
    }
    if (supportsDirectPlay &&
        !requiresVideoTranscode &&
        directSourceUsable &&
        allowDirectSource) {
      // Emya's STRM source can expose both the provider URL in Path and its
      // authenticated server redirect in DirectStreamUrl. The redirect is
      // the negotiated playback endpoint: it preserves the server session,
      // Range handling and the server-side transcode fallback.
      if (directStreamUrl?.isNotEmpty == true && isRemoteDirectSource) {
        return _StreamSelection(
          directStreamUrl!,
          'DirectStream',
          isRemoteDirectSource: true,
        );
      }
      final remoteSource = preferRemoteDirectSource
          ? _remoteDirectSourceUrl(mediaSource)
          : null;
      if (remoteSource != null) {
        return _StreamSelection(
          remoteSource,
          'DirectPlay',
          isRemoteDirectSource: true,
        );
      }
      // A negotiated DirectStreamUrl is the server's explicit playback
      // endpoint. Some Emby-compatible servers expose it alongside
      // SupportsDirectPlay and do not implement the generic /Videos/{id}/stream
      // route, so preserve that endpoint before constructing a fallback URL.
      if (directStreamUrl?.isNotEmpty == true) {
        return _StreamSelection(
          directStreamUrl!,
          'DirectStream',
          isRemoteDirectSource:
              _isRemoteMediaSource(mediaSource) ||
              _isEmyaRedirectSource(directStreamUrl),
        );
      }
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (supportsDirectStream &&
        !requiresVideoTranscode &&
        directSourceUsable &&
        allowDirectSource &&
        hasDirectStreamUrl) {
      return _StreamSelection(
        directStreamUrl!,
        'DirectStream',
        isRemoteDirectSource: isRemoteDirectSource,
      );
    }
    // A server fallback may deliberately disable the remote provider URL.
    // When the response does not expose that URL at all, retain the server's
    // canonical stream route instead of discarding an otherwise usable source.
    // If DirectStreamUrl is present, do not reconstruct it: for Emya this
    // would select the same original.strm redirect that just failed.
    if (!allowDirectSource &&
        supportsDirectPlay &&
        directStreamUrl?.isNotEmpty != true) {
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (!requiresVideoTranscode &&
        directSourceCompatible &&
        allowDirectSource &&
        !hasDirectStreamUrl &&
        !hasTranscodingUrl) {
      // The static endpoint is an explicit terminal direct-play route for
      // servers that omit negotiated URL fields. It never represents a
      // transcode, regardless of the capability flags in the response.
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (hasTranscodingUrl && (supportsTranscoding || requiresVideoTranscode)) {
      return _StreamSelection(transcodingUrl!, 'Transcode');
    }
    _recordRejectedSource(
      mediaSource,
      preferTranscode: false,
      directSourceCompatible: directSourceCompatible,
      allowDirectSource: allowDirectSource,
      isRemoteDirectSource: isRemoteDirectSource,
      hasDirectStreamUrl: hasDirectStreamUrl,
      hasTranscodingUrl: hasTranscodingUrl,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
    );
    return null;
  }

  Set<String> _transcodingReasons(Map<String, dynamic> mediaSource) {
    final raw =
        mediaSource['TranscodingReasons'] ?? mediaSource['TranscodeReasons'];
    return raw is List
        ? raw.whereType<String>().map(_token).whereType<String>().toSet()
        : const {};
  }

  bool _requiresVideoTranscode(String reason) =>
      const {
        'videocodecnotsupported',
        'videocodecprofileunsupported',
        'videolevelnotsupported',
        'videobitdepthnotsupported',
        'videoframeratenotsupported',
        'videorangenotsupported',
        'refframesnotsupported',
        'anamorphicvideonotsupported',
        'interlacedvideonotsupported',
        'containerbitratelimitexceeded',
        'resolutionnotsupported',
        'bitratelimitexceeded',
      }.contains(
        reason.replaceAll('_', '').replaceAll('-', '').replaceAll(' ', ''),
      );

  void _recordRejectedSource(
    Map<String, dynamic> mediaSource, {
    required bool preferTranscode,
    required bool directSourceCompatible,
    required bool allowDirectSource,
    required bool isRemoteDirectSource,
    required bool hasDirectStreamUrl,
    required bool hasTranscodingUrl,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  }) {
    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final audio = _selectedStream(streams, 'Audio', audioStreamIndex);
    final subtitle = _selectedStream(streams, 'Subtitle', subtitleStreamIndex);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_source_rejected',
      fields: {
        'prefer_transcode': preferTranscode,
        'direct_compatible': directSourceCompatible,
        'allow_direct': allowDirectSource,
        'remote_direct': isRemoteDirectSource,
        'has_direct_url': hasDirectStreamUrl,
        'has_transcode_url': hasTranscodingUrl,
        'supports_direct_play': mediaSource['SupportsDirectPlay'],
        'supports_direct_stream': mediaSource['SupportsDirectStream'],
        'supports_transcoding': mediaSource['SupportsTranscoding'],
        'default_play_method': mediaSource['DefaultPlayMethod'],
        'transcoding_reasons': PlaybackDiagnostic.safeTranscodingReasons(
          _transcodingReasons(mediaSource),
        ).join(', '),
        'container': mediaSource['Container'],
        'video_codec': mediaSource['VideoCodec'],
        'audio_codec': mediaSource['AudioCodec'],
        'stream_video_codec': video?['Codec'],
        'stream_audio_codec': audio?['Codec'],
        'subtitle_codec': subtitle?['Codec'],
        'subtitle_external': subtitle?['IsExternal'],
        'subtitle_index': subtitle?['Index'],
        'subtitle_delivery': subtitle?['DeliveryUrl'] != null,
        'subtitle_delivery_format': _subtitleCodecFromDeliveryUrl(
          subtitle?['DeliveryUrl'],
        ),
      },
    );
  }

  bool _supportsDirectSource(
    Map<String, dynamic> mediaSource,
    DeviceProfileCapabilities capabilities, {
    required String? directStreamUrl,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  }) {
    // Remote providers do not expose reliable codec metadata in the Emby
    // source object. Preserve their negotiated URL and required headers.
    if (_isRemoteMediaSource(mediaSource)) return true;
    final profiles = capabilities.directPlayProfiles
        .where((profile) => _token(profile['Type']) == 'video')
        .toList(growable: false);
    if (profiles.isEmpty) return true;

    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final audio = _selectedStream(streams, 'Audio', audioStreamIndex);
    final subtitle = subtitleStreamIndex == null
        ? null
        : _selectedStream(streams, 'Subtitle', subtitleStreamIndex);
    final container = mediaSource['Container'] is String
        ? _container(mediaSource, directStreamUrl)
        : video == null
        ? null
        : _container(mediaSource, directStreamUrl);
    final videoCodec = _firstToken([
      mediaSource['VideoCodec'],
      video?['Codec'],
    ]);
    final audioCodec = _firstToken([
      if (audioStreamIndex != null &&
          (audio?['Index'] as num?)?.toInt() == audioStreamIndex)
        audio?['Codec'],
      mediaSource['AudioCodec'],
      audio?['Codec'],
    ]);
    final videoMatches = profiles.any(
      (profile) =>
          _matches(profile['Container'], container) &&
          _matches(profile['VideoCodec'], videoCodec) &&
          _matches(profile['AudioCodec'], audioCodec),
    );
    if (!videoMatches) return false;

    if (subtitle == null) return true;
    final subtitleCodec = _firstToken([
      _subtitleCodecFromDeliveryUrl(subtitle['DeliveryUrl']),
      subtitle['Codec'],
    ]);
    if (subtitleCodec == null) return true;
    final hasDeliveryUrl = switch (subtitle['DeliveryUrl']) {
      final String value => value.trim().isNotEmpty,
      _ => false,
    };
    final canDeliverExternally =
        subtitle['IsExternal'] == true ||
        hasDeliveryUrl ||
        (subtitle['Index'] is num && _subtitleExtension(subtitleCodec) != null);
    if (canDeliverExternally &&
        capabilities.subtitleProfiles.any(
          (profile) =>
              _matches(profile['Format'], subtitleCodec) &&
              _subtitleMethodMatches(profile['Method'], 'external'),
        )) {
      return true;
    }
    if (subtitle['IsExternal'] == true) return false;
    return capabilities.subtitleProfiles.any(
      (profile) =>
          _matches(profile['Format'], subtitleCodec) &&
          _subtitleMethodMatches(profile['Method'], 'embed'),
    );
  }

  bool _subtitleMethodMatches(Object? value, String requiredMethod) {
    final method = _token(value);
    if (method == requiredMethod) return true;
    // Emby's wire value is "Embed"; some clients expose the same mode as
    // "embedded" after converting it to a UI label.
    return requiredMethod == 'embed' && method == 'embedded';
  }

  Map<String, dynamic>? _streamOfType(List<dynamic> streams, String type) =>
      _selectedStream(streams, type, null);

  Map<String, dynamic>? _selectedStream(
    List<dynamic> streams,
    String type,
    int? index,
  ) {
    final values = streams
        .whereType<Map<String, dynamic>>()
        .where((stream) => stream['Type'] == type)
        .toList(growable: false);
    if (index != null) {
      for (final stream in values) {
        if ((stream['Index'] as num?)?.toInt() == index) return stream;
      }
    }
    for (final stream in values) {
      if (stream['IsDefault'] == true) return stream;
    }
    return values.isEmpty ? null : values.first;
  }

  String? _container(Map<String, dynamic> mediaSource, String? url) {
    final sourceContainer = _firstToken([mediaSource['Container']]);
    if (sourceContainer != null) return sourceContainer;
    final path = Uri.tryParse(url ?? '')?.path ?? url ?? '';
    final dot = path.lastIndexOf('.');
    return dot < 0 ? null : _token(path.substring(dot + 1));
  }

  String? _firstToken(Iterable<Object?> values) {
    for (final value in values) {
      final token = _token(value);
      if (token != null) return token;
    }
    return null;
  }

  bool _matches(Object? allowed, String? value) {
    if (value == null) return true;
    final values = switch (allowed) {
      String raw => raw.split(','),
      Iterable<Object?> raw => raw.map((entry) => '$entry'),
      _ => const <String>[],
    };
    final normalized = values.map(_token).whereType<String>();
    if (normalized.isEmpty) return true;
    return normalized.contains(value);
  }

  String? _token(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim().toLowerCase();
    return normalized.isEmpty ? null : normalized;
  }

  String? _subtitleCodecFromDeliveryUrl(Object? deliveryUrl) {
    if (deliveryUrl is! String) return null;
    final path = Uri.tryParse(deliveryUrl)?.path ?? deliveryUrl;
    final dot = path.lastIndexOf('.');
    return dot < 0 ? null : path.substring(dot + 1);
  }
}
