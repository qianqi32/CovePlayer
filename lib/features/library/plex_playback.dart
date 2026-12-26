part of 'media_server_repository.dart';

extension _PlexPlayback on _Plex {
  List<_Row> sources(_Row row) {
    final result = <_Row>[];
    for (final (mediaIndex, media) in _rows(row['Media']).indexed) {
      final parts = _rows(media['Part']);
      for (final (partIndex, part) in parts.indexed) {
        final path = _plexPath(part['key']);
        if (path == null ||
            part['accessible'] == false ||
            part['exists'] == false) {
          continue;
        }
        final streams = <_Row>[];
        for (final (index, stream) in _rows(part['Stream']).indexed) {
          final type = switch (_integer(stream['streamType'])) {
            1 => 'Video',
            2 => 'Audio',
            3 => 'Subtitle',
            _ => null,
          };
          if (type == null) continue;
          final key = _plexPath(stream['key']);
          streams.add({
            'Type': type,
            'Index': _integer(stream['index']) ?? 10000 + index,
            'PlexId': stream['id']?.toString(),
            'DisplayTitle': stream['displayTitle'] ?? stream['title'],
            'Language': stream['languageCode'] ?? stream['language'],
            'Codec': stream['codec'],
            'Width': stream['width'],
            'Height': stream['height'],
            'Channels': stream['channels'],
            'BitDepth': stream['bitDepth'],
            'Profile': stream['profile'],
            'RealFrameRate': num.tryParse('${stream['frameRate']}'),
            'BitRate': (_integer(stream['bitrate']) ?? 0) * 1000,
            'IsDefault':
                stream['selected'] == true || stream['default'] == true,
            'IsForced': stream['forced'] == true,
            'IsExternal': key != null,
            'DeliveryUrl': ?key,
            'DvProfile': stream['DOVIProfile'],
            'ColorTransfer': stream['colorTrc'],
          });
        }
        result.add({
          'Id': '${media['id'] ?? mediaIndex}:${part['id'] ?? partIndex}',
          'Name': parts.length > 1
              ? '${media['videoResolution'] ?? ''} · 第 ${partIndex + 1} 段'
              : media['videoResolution'],
          'MediaIndex': mediaIndex,
          'PartIndex': partIndex,
          'PartId': part['id']?.toString(),
          'DirectStreamUrl': path,
          'SupportsDirectPlay': true,
          'SupportsDirectStream': true,
          'SupportsTranscoding': true,
          'Size': _integer(part['size']),
          'Width': media['width'],
          'Height': media['height'],
          'Bitrate': (_integer(media['bitrate']) ?? 0) * 1000,
          'RunTimeTicks':
              (_integer(
                    part['duration'] ?? media['duration'] ?? row['duration'],
                  ) ??
                  0) *
              10000,
          'Container': part['container'] ?? media['container'],
          'MediaStreams': streams,
        });
      }
    }
    return result;
  }

  Future<PlaybackTarget> target(
    String id, {
    required int bitrate,
    required bool force,
    required bool direct,
    required bool burn,
    required PlaybackVersionPreference preference,
    DeviceProfileCapabilities? capabilities,
    String? sourceId,
    PlaybackSourceFingerprint? fingerprint,
    int? audio,
    int? subtitle,
    Duration? start,
  }) async {
    final session =
        '${server.deviceId}-${DateTime.now().microsecondsSinceEpoch}';
    final headers = {
      ...mediaServerAuthorizationHeaders(server),
      'X-Plex-Session-Identifier': session,
    };
    final live = id.startsWith('live:');
    final path = live
        ? await tune(id, session)
        : '/library/metadata/${Uri.encodeComponent(id)}';
    final row = live ? <String, dynamic>{} : await metadata(id);
    final versions = live
        ? <_Row>[
            {'Id': id, 'IsInfiniteStream': true, 'LiveStreamId': path},
          ]
        : sources(row);
    for (final source in versions) {
      final streams = _rows(source['MediaStreams']);
      String? track(String type, int? index) =>
          streams
                  .where(
                    (s) =>
                        s['Type'] == type &&
                        (index == null
                            ? s['IsDefault'] == true
                            : s['Index'] == index),
                  )
                  .firstOrNull?['PlexId']
              as String?;
      final transcode = force || (_integer(source['Bitrate']) ?? 0) > bitrate;
      final params = <String, String>{
        'path': path,
        'mediaIndex': '${source['MediaIndex'] ?? 0}',
        'partIndex': '${source['PartIndex'] ?? 0}',
        'protocol': 'hls',
        'hasMDE': '1',
        'directPlay': '0',
        'directStream': transcode ? '0' : '1',
        'directStreamAudio': '1',
        'session': session,
        'X-Plex-Client-Identifier': server.deviceId,
        'X-Plex-Session-Identifier': session,
        'X-Plex-Client-Profile-Name': 'Generic',
        'X-Plex-Client-Profile-Extra': 'add-transcode-target(type=videoProfile&context=streaming&protocol=hls&container=mpegts&videoCodec=h264&audioCodec=aac)',
        'maxVideoBitrate': '${bitrate ~/ 1000}',
        'videoQuality': '100',
        'audioStreamID': ?track('Audio', audio),
        'subtitles': burn ? 'burn' : 'none',
        if (live) 'copyts': '0',
      };
      source['TranscodingUrl'] = Uri(
        path: '/video/:/transcode/universal/start.m3u8',
        queryParameters: params,
      ).toString();
      source['SupportsTranscoding'] = true;
    }
    final target = const PlaybackResolver().fromPlaybackInfo(
      server,
      id,
      {
        'MediaSources': versions,
        'PlaySessionId': session,
        'StartPositionTicks': start != null
            ? start.inMicroseconds * 10
            : (_integer(row['viewOffset']) ?? 0) * 10000,
      },
      headers: headers,
      mediaSourceId: sourceId,
      mediaSourceFingerprint: fingerprint,
      versionPreference: preference,
      capabilities: capabilities,
      preferTranscode: force || live || !direct,
      maxStreamingBitrate: bitrate,
      audioStreamIndex: audio,
      subtitleStreamIndex: subtitle,
    );
    if (target.playMethod != 'Transcode') {
      return target.copyWith(playMethod: 'DirectPlay');
    }
    if (burn) {
      final source = versions.firstWhere(
        (s) => s['Id'] == target.mediaSourceId,
      );
      final stream = _rows(source['MediaStreams'])
          .where(
            (s) =>
                s['Type'] == 'Subtitle' &&
                (subtitle == null
                    ? s['IsDefault'] == true
                    : s['Index'] == subtitle),
          )
          .firstOrNull;
      if (stream?['PlexId'] == null || source['PartId'] == null) {
        throw const MediaServerException('请选择 Plex 烧录字幕');
      }
      await request(
        '/library/parts/${source['PartId']}',
        method: 'PUT',
        query: {'subtitleStreamID': stream!['PlexId'], 'allParts': '0'},
        expectBody: false,
      );
    }
    final decision = await request(
      '/video/:/transcode/universal/decision',
      query: target.source.queryParameters,
      session: session,
    );
    for (final field in [
      'generalDecisionCode',
      'transcodeDecisionCode',
      'mdeDecisionCode',
    ]) {
      if ((_integer(decision[field]) ?? 0) >= 2000) {
        throw const MediaServerException('Plex 服务器拒绝播放协商，请检查转码权限与媒体格式');
      }
    }
    return target.copyWith(sourceMimeType: 'application/vnd.apple.mpegurl');
  }

  Future<void> stop(String session) async {
    if (session.isEmpty) return;
    await request(
      '/video/:/transcode/universal/stop',
      query: {'session': session},
      session: session,
      expectBody: false,
    );
  }

  Future<void> played(String id, bool watched) async {
    await request(
      '/:/${watched ? 'scrobble' : 'unscrobble'}',
      query: {'key': id, 'identifier': 'com.plexapp.plugins.library'},
      expectBody: false,
    );
  }

  Future<void> hide(String id) async {
    await request(
      '/actions/removeFromContinueWatching',
      method: 'PUT',
      query: {'ratingKey': id},
      expectBody: false,
    );
  }

  Future<void> timeline(
    String id,
    Duration position,
    String state, {
    PlaybackTarget? target,
    DateTime? offline,
  }) async {
    final live = target?.isLive == true;
    final time = position.inMilliseconds.toString();
    final path = live ? target!.liveStreamId : '/library/metadata/$id';
    await request(
      '/:/timeline',
      method: live ? 'GET' : 'POST',
      session: target?.playSessionId,
      expectBody: false,
      query: {
        'key': path,
        'ratingKey': live ? path.split('/').last : id,
        'time': time,
        'state': state,
        if (target?.mediaDuration != null)
          'duration': '${target!.mediaDuration!.inMilliseconds}',
        if (live) ...{
          'hasMDE': '1',
          'playbackTime': time,
          'X-Plex-Session-Identifier': target!.playSessionId,
        },
        if (offline != null) ...{
          'offline': '1',
          'updated': '${offline.millisecondsSinceEpoch ~/ 1000}',
        },
      },
    );
  }

  Future<MediaDownloadTarget> download(String id, String? sourceId) async {
    final row = await metadata(id);
    final versions = sources(row);
    final source = sourceId == null || sourceId.isEmpty
        ? versions.firstOrNull
        : versions.where((v) => v['Id'] == sourceId).firstOrNull;
    if (source == null) throw const MediaServerException('找不到可下载的 Plex 原文件');
    if (_rows(_rows(row['Media'])[source['MediaIndex']]['Part']).length > 1) {
      throw const MediaServerException('暂不支持离线保存分段影片');
    }
    return MediaDownloadTarget(
      source: Uri.parse('${server.url}${source['DirectStreamUrl']}'),
      headers: mediaServerAuthorizationHeaders(server),
      contentLength: source['Size'],
    );
  }

  Future<PlaybackOptionalMetadata> markers(String id) async {
    if (id.startsWith('live:')) return const PlaybackOptionalMetadata();
    final data = await metadata(id);
    return PlaybackOptionalMetadata(
      mediaSegments: [
        for (final marker in _rows(data['Marker']))
          if (marker['type'] == 'intro' || marker['type'] == 'credits')
            MediaSegment(
              type: marker['type'] == 'intro' ? 'Intro' : 'Outro',
              start: Duration(
                milliseconds: _integer(marker['startTimeOffset']) ?? 0,
              ),
              end: Duration(
                milliseconds: _integer(marker['endTimeOffset']) ?? 0,
              ),
            ),
      ],
      chapters: [
        for (final (index, c) in _rows(data['Chapter']).indexed)
          MediaChapter(
            name: c['tag'] ?? '章节 ${index + 1}',
            position: Duration(
              milliseconds: _integer(c['startTimeOffset']) ?? 0,
            ),
          ),
      ],
    );
  }

  Future<List<({String id, String grid})>> _guides() async {
    final data = await request('/media/providers');
    return [
      for (final p in _rows(data['MediaProvider']))
        if (p['protocols'].toString().contains('livetv'))
          for (final f in _rows(p['Feature']))
            if (f['type'] == 'grid' && _plexPath(f['key']) != null)
              (id: p['identifier'].toString(), grid: _plexPath(f['key'])!),
    ];
  }

  Future<MediaItemPage> channels(int offset, int limit) async {
    final dvrs = _rows((await request('/livetv/dvrs'))['Dvr']);
    if (dvrs.isEmpty) throw const MediaServerException('Plex 未配置直播调谐器');
    final channels = <MediaItem>[];
    for (final dvr in dvrs) {
      final key = dvr['key'].toString().split('/').last;
      _Row data;
      try {
        data = await request('/lineups/plex/channels');
      } on MediaServerException catch (e) {
        if (!e.isUnsupportedRoute) rethrow;
        final providers = await _guides();
        if (providers.isEmpty) rethrow;
        final provider =
            providers.where((p) => p.id == dvr['lineup']).firstOrNull ??
            providers.first;
        data = await request('/${provider.id}/lineups/dvr/channels');
      }
      for (final c in _rows(data['Channel'] ?? data['Metadata'])) {
        final channel = c['identifier'] ?? c['id'] ?? c['key'];
        if (channel == null || c['drm'] == true) continue;
        channels.add(
          MediaItem(
            id: 'live:$key:$channel',
            name: c['title'] ?? c['callSign'] ?? '频道 $channel',
            type: 'TvChannel',
            isFolder: false,
            canDownload: false,
            primaryImageTag: _plexPath(c['thumb']),
          ),
        );
      }
    }
    return MediaItemPage(
      items: channels.skip(offset).take(limit).toList(),
      total: channels.length,
    );
  }

  Future<String> tune(String id, String session) async {
    final parts = id.split(':');
    final number = Uri.encodeComponent(parts.skip(2).join(':'));
    final data = await request(
      '/livetv/dvrs/${Uri.encodeComponent(parts[1])}/channels/$number/tune',
      method: 'POST',
      query: {'X-Plex-Session-Identifier': session},
      session: session,
    );
    final sub = _rows(data['MediaSubscription']).firstOrNull;
    final grab = _rows(sub?['MediaGrabOperation']).firstOrNull;
    final path = _plexPath(
      _rows(grab?['Metadata'] ?? data['Metadata']).firstOrNull?['key'],
    );
    if (path == null) throw const MediaServerException('Plex 无法调谐此频道');
    return path;
  }

  Future<List<({String name, DateTime start, DateTime end})>> guide(
    String id,
  ) async {
    final channel = id.split(':').skip(2).join(':');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final events = <({String name, DateTime start, DateTime end})>[];
    for (final provider in await _guides()) {
      final data = await request(
        provider.grid,
        query: {'endsAt>': '$now', 'beginsAt<': '${now + 86400}'},
      );
      for (final item in _rows(data['Metadata'])) {
        for (final media in _rows(item['Media'])) {
          if (![
            media['channelIdentifier'],
            media['channelID'],
            media['channelNumber'],
          ].any((value) => value?.toString() == channel)) {
            continue;
          }
          final start = _integer(media['beginsAt']);
          final end = _integer(media['endsAt']);
          if (start != null && end != null) {
            events.add((
              name: item['title'] ?? '直播',
              start: DateTime.fromMillisecondsSinceEpoch(start * 1000),
              end: DateTime.fromMillisecondsSinceEpoch(end * 1000),
            ));
          }
        }
      }
    }
    return events..sort((a, b) => a.start.compareTo(b.start));
  }
}
