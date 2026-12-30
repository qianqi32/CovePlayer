part of 'media_detail_page.dart';

Future<PlayerRouteArguments?> _prepareServerPlayback(
  BuildContext context, {
  required PlaybackStartup startup,
  PlaybackTarget? warmed,
  required MediaServerRepository repository,
  required AppPreferences preferences,
  required Server targetServer,
  required MediaItem item,
  List<MediaItem>? queue,
  bool resumeFromList = false,
  Completer<void>? abort,
  MediaDetail? series,
  bool fromBeginning = false,
  String? mediaSourceId,
  int? audioStreamIndex,
  int? subtitleStreamIndex,
  int? secondarySubtitleStreamIndex,
  bool subtitleSelectionDisabled = false,
  int? savedMaxBitrateMbps,
}) async {
  if (resumeFromList && item.resumeTicks == null && !item.externalProgress) {
    try {
      final metadata = await repository.playbackItem(
        targetServer,
        item.id,
        abortTrigger: abort?.future,
      );
      item = item.withServerProgress(metadata);
    } on http.RequestAbortedException {
      rethrow;
    } on Object catch (error) {
      // 进度查询断网时仍走既有播放协商及离线回退。
      if (error is! http.ClientException &&
          error is! TimeoutException &&
          !(error is MediaServerException &&
              (error.isTransportFailure || error.isUnsupportedRoute))) {
        rethrow;
      }
    }
    if (!context.mounted || abort?.isCompleted == true) return null;
  }
  final remembered = preferences.playbackSelection(
    targetServer.id,
    targetServer.userId,
    item.id,
    seriesId: item.seriesId,
    seasonId: item.seasonId,
  );
  savedMaxBitrateMbps ??= remembered.maxStreamingBitrateMbps;
  if (subtitleStreamIndex == null && remembered.subtitlesDisabled == true) {
    subtitleSelectionDisabled = true;
  }
  final preferredVersion =
      mediaSourceId == null && remembered.sourceDefault != true
      ? remembered.source
      : null;
  final serverPosition = fromBeginning
      ? Duration.zero
      : _resumePositionFor(item);
  final offlineDownloadId = OfflineDownloads.idFor(targetServer.id, item.id);
  var offlineCacheId = offlineDownloadId;
  late PlaybackTarget target;
  Duration? position = serverPosition;
  int? sessionMaxBitrateMbps = savedMaxBitrateMbps == 0
      ? null
      : savedMaxBitrateMbps;
  var isOfflineFallback = false;
  final requestedEngine = preferences.playerEngine;
  String? initialEngineReason;
  var playbackEngine = requestedEngine;
  Future<PlaybackTarget> negotiate(
    PlayerEnginePreference engine, {
    int? maxBitrateMbps,
  }) => startup.negotiate(
    () => repository.playbackTarget(
      targetServer,
      item.id,
      preferences: preferences.playbackPreferences(),
      runtime: resolveCurrentPlaybackRuntime(engine).runtime,
      mediaSourceFingerprint: preferredVersion,
      maxStreamingBitrateMbps: maxBitrateMbps,
      mediaSourceId: mediaSourceId,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      startPosition: position,
      abortTrigger: abort?.future,
    ),
  );
  // 先监听协商错误，避免等待进度选择时产生未处理的异步异常。
  final reuse =
      warmed != null &&
      !preferences.privatePlayback &&
      preferences.detailPrewarmEnabled &&
      warmed.itemId == item.id &&
      warmed.negotiatedLimitMbps ==
          (sessionMaxBitrateMbps ??
              await repository.networkBitrateMbps(
                preferences.playbackPreferences(),
              ));
  if (!context.mounted || abort?.isCompleted == true) return null;
  startup.detailPrewarm = reuse;
  if (reuse) startup.negotiationMs = 0;
  final pending = reuse
      ? Future.value(warmed.copyWith(resumePosition: serverPosition))
      : negotiate(playbackEngine, maxBitrateMbps: sessionMaxBitrateMbps);
  pending.ignore();
  final simklPlayback = preferences.privatePlayback
      ? SimklPlaybackSelection(position: serverPosition)
      : await resolveSimklPlayback(
          context: context,
          simkl: preferences.simkl,
          repository: repository,
          server: targetServer,
          item: item,
          series: series,
          serverPosition: serverPosition,
          fromBeginning: fromBeginning,
        );
  if (!context.mounted || abort?.isCompleted == true || simklPlayback == null) {
    return null;
  }
  position = simklPlayback.position;
  try {
    try {
      target = await pending;
      if (position != serverPosition && position != null) {
        target = target.playMethod == 'Transcode'
            ? await negotiate(
                playbackEngine,
                maxBitrateMbps: sessionMaxBitrateMbps,
              )
            : target.copyWith(resumePosition: position);
      }
    } on PlaybackBitrateLimitException catch (error) {
      if (!context.mounted || abort?.isCompleted == true) return null;
      final sourceMbps = (error.sourceBitrate / 1000000).toStringAsFixed(1);
      final limitMbps = (error.limit / 1000000).toStringAsFixed(0);
      final confirmed = await showCoveConfirmationDialog(
        context,
        title: context.l10n.text('以原码率播放？'),
        message: context.l10n
            .text(
              '媒体码率约 {source} Mbps，超过当前 {limit} Mbps 上限。服务器没有提供转码流；继续播放可能增加移动流量消耗。',
            )
            .replaceAll('{source}', sourceMbps)
            .replaceAll('{limit}', limitMbps),
        confirmLabel: context.l10n.text('仅本次直流播放'),
      );
      if (!confirmed || !context.mounted || abort?.isCompleted == true) {
        return null;
      }
      sessionMaxBitrateMbps = (error.sourceBitrate / 1000000).ceil() + 1;
      target = await negotiate(
        playbackEngine,
        maxBitrateMbps: sessionMaxBitrateMbps,
      );
    } on PlaybackException catch (error) {
      if (playbackEngine == PlayerEnginePreference.mpv ||
          (defaultTargetPlatform != TargetPlatform.android &&
              defaultTargetPlatform != TargetPlatform.windows) ||
          kIsWeb ||
          error.message != '当前媒体格式不受支持，服务器也没有提供转码流') {
        rethrow;
      }
      playbackEngine = PlayerEnginePreference.mpv;
      initialEngineReason = 'negotiation_fallback';
      target = await negotiate(
        playbackEngine,
        maxBitrateMbps: sessionMaxBitrateMbps,
      );
    }
  } on http.RequestAbortedException {
    rethrow;
  } on Object catch (error) {
    final isTransportFailure =
        error is http.ClientException ||
        error is TimeoutException ||
        (error is MediaServerException && error.isTransportFailure);
    if (!isTransportFailure) rethrow;
    if (item.isChannel ||
        !OfflinePlaybackFallback.canUse(
          platform: defaultTargetPlatform,
          mediaSourceId: mediaSourceId,
        )) {
      rethrow;
    }
    var source = await OfflineDownloads.completedSource(offlineCacheId);
    if (source == null && item.isAudio) {
      offlineCacheId = OfflineDownloads.musicCacheIdFor(
        targetServer.id,
        item.id,
      );
      source = await OfflineDownloads.completedSource(offlineCacheId);
    }
    if (source == null) rethrow;
    isOfflineFallback = true;
    target = PlaybackTarget(
      itemId: item.id,
      mediaSourceId: '',
      playSessionId: 'offline-$offlineCacheId',
      playMethod: 'DirectPlay',
      source: source,
      headers: const {},
      externalSubtitles: await OfflineDownloadManifestStore.shared.subtitles(
        offlineCacheId,
      ),
      resumePosition:
          await OfflinePlaybackProgress.shared.resumePosition(
            targetServer,
            item,
          ) ??
          simklPlayback.position ??
          _resumePositionFor(item),
    );
  }
  if (!context.mounted || abort?.isCompleted == true) return null;
  if (!isOfflineFallback) {
    final selected = target.mediaSources
        .where((source) => source.id == target.mediaSourceId)
        .firstOrNull;
    if (selected != null) {
      if (remembered.audioDefault != true) {
        audioStreamIndex ??= _trackForFingerprint(
          selected.audioTracks,
          remembered.audio,
        )?.index;
      }
      if (!subtitleSelectionDisabled &&
          remembered.primarySubtitleDefault != true) {
        subtitleStreamIndex ??= _trackForFingerprint(
          selected.subtitleTracks,
          remembered.primarySubtitle,
        )?.index;
      }
      if (remembered.secondarySubtitleDisabled != true) {
        secondarySubtitleStreamIndex ??= _trackForFingerprint(
          selected.subtitleTracks,
          remembered.secondarySubtitle,
        )?.index;
      }
    }
  }
  final resolvedTarget = item.isChannel
      ? target.copyWith(isLive: true, resumePosition: Duration.zero)
      : fromBeginning
      ? target.copyWith(resumePosition: Duration.zero)
      : target;
  final effectiveSubtitleStreamIndex = subtitleSelectionDisabled
      ? null
      : subtitleStreamIndex ??
            resolvedTarget.subtitleStreams
                .where((stream) => stream.isDefault)
                .map((stream) => stream.index)
                .firstOrNull;
  final burnedSubtitleStreamIndex = resolvedTarget.burnedSubtitleStreamIndex(
    effectiveSubtitleStreamIndex,
    PlaybackSubtitleMode.automatic,
    subtitlesDisabled: subtitleSelectionDisabled,
  );
  final primarySidecar = resolvedTarget.playbackSidecar(
    effectiveSubtitleStreamIndex,
  );
  final artworkServer = resolvedTarget.reportServerUrl.trim().isEmpty
      ? targetServer
      : targetServer.copyWith(url: resolvedTarget.reportServerUrl);
  final initialQueue = isOfflineFallback ? [item] : queue ?? [item];
  return PlayerRouteArguments(
    source: PlayerSource(
      startup: startup,
      url: resolvedTarget.source,
      title: item.title,
      subtitle: _episodeSubtitle(context, item, initialQueue),
      artworkUri: MediaImageRequest.primary(
        artworkServer,
        item,
        role: MediaImageRole.detailHero,
        quality: ImageQuality.standard,
      ).uri,
      headers: resolvedTarget.headers,
      mediaHeaders: resolvedTarget.mediaHeaders,
      offlineCacheKey: isOfflineFallback ? offlineCacheId : null,
      offlineOnly: isOfflineFallback,
      externalSubtitles: resolvedTarget.externalSubtitles
          .followedBy([
            if (primarySidecar != null &&
                isTextSubtitleCodec(primarySidecar.codec))
              primarySidecar,
            ?resolvedTarget.playbackSidecar(secondarySubtitleStreamIndex),
          ])
          .whereType<ExternalSubtitle>()
          .where(
            (subtitle) => subtitle.streamIndex != burnedSubtitleStreamIndex,
          )
          .fold(<String, PlayerSubtitle>{}, (subtitles, subtitle) {
            subtitles[subtitle.url.toString()] = PlayerSubtitle(
              url: subtitle.url,
              label: subtitle.label,
              codec: subtitle.codec,
              selectedByDefault:
                  !subtitleSelectionDisabled &&
                  subtitle.streamIndex == effectiveSubtitleStreamIndex,
            );
            return subtitles;
          })
          .values
          .toList(growable: false),
    ),
    server: targetServer,
    target: resolvedTarget,
    engine: isOfflineFallback ? OfflinePlaybackFallback.engine : playbackEngine,
    requestedEngine: requestedEngine,
    initialEngineReason: isOfflineFallback
        ? 'offline_playback'
        : initialEngineReason,
    playbackPreferences: preferences.playbackPreferences(),
    initialMaxStreamingBitrateMbps: sessionMaxBitrateMbps,
    queue: initialQueue,
    loadEpisodeQueue:
        !isOfflineFallback && queue == null && item.type == 'Episode',
    queueIndex: initialQueue.indexWhere((child) => child.id == item.id),
    initialAudioStreamIndex: audioStreamIndex,
    initialSubtitleStreamIndex: subtitleStreamIndex,
    subtitleInitiallyDisabled: subtitleSelectionDisabled,
    mediaSourceLocked: mediaSourceId != null,
    mediaItem: item,
    simklPlayback: isOfflineFallback ? null : simklPlayback,
    danmuApiEndpoints: preferences.danmuApiEndpoints,
  );
}
