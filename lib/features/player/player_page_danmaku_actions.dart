part of 'player_page.dart';

extension _PlayerPageDanmakuActions on _PlayerPageState {
  bool get _hasEnabledDanmakuApiEndpoint =>
      widget.danmuApiEndpoints.any((endpoint) => endpoint.enabled);

  bool get _canLoadEmbyDanmaku =>
      _isServerPlayback &&
      _activeServer.kind == ServerKind.emby &&
      _target.itemId.trim().isNotEmpty;

  void _cancelEmbyDanmakuLoad() {
    _embyDanmakuLoadGeneration++;
    final abort = _embyDanmakuAbort;
    _embyDanmakuAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
    _loadingEmbyDanmaku = false;
  }

  void _showDanmakuFeedback(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
  }) {
    if (!mounted || _isLeaving) return;
    if (_isWindows) {
      _showWindowsPlayerOsd(message, severity: severity);
      return;
    }
    showCoveFeedback(context, message, severity: severity);
  }

  Future<void> _loadEmbyDanmaku({bool silent = false}) async {
    if (!mounted || _isLeaving || !_canLoadEmbyDanmaku || _loadingEmbyDanmaku) {
      return;
    }
    final server = _activeServer;
    final itemId = _target.itemId;
    final playbackRun = _playbackRuns.run;
    final generation = ++_embyDanmakuLoadGeneration;
    final abort = Completer<void>();
    _embyDanmakuAbort = abort;
    bool isCurrent() =>
        mounted &&
        !_isLeaving &&
        generation == _embyDanmakuLoadGeneration &&
        playbackRun == _playbackRuns.run &&
        server.id == _activeServer.id &&
        itemId == _target.itemId;

    if (!silent) {
      _updatePlayerState(() => _loadingEmbyDanmaku = true);
    } else {
      _loadingEmbyDanmaku = true;
    }
    try {
      final response = await _repository.embyDanmaku(
        server,
        itemId,
        abortTrigger: abort.future,
      );
      if (!mounted || !isCurrent()) return;
      if (!response.containsKey('data') && response['hasNext'] is! bool) {
        throw const FormatException();
      }
      final data = response['data'];
      if (data != null && data is! List) throw const FormatException();
      final previous = {
        for (final track in _danmakuTracks)
          if (track.id.startsWith(_embyDanmakuTrackPrefix)) track.id: track,
      };
      final tracks = <DanmakuTrack>[];
      final occurrences = <String, int>{};
      var eventCount = 0;
      const parser = DanmakuXmlParser();
      for (final source in (data as List? ?? const [])) {
        if (source is! Map) throw const FormatException();
        final rawEvents = source['danmuEvents'];
        if (rawEvents == null) continue;
        if (rawEvents is! List) throw const FormatException();
        final sourceKey =
            (source['source'] is String ? source['source'] as String : '')
                .trim();
        final key = sourceKey.isEmpty ? '其他' : sourceKey;
        final number = (occurrences[key] ?? 0) + 1;
        occurrences[key] = number;
        final id =
            '$_embyDanmakuTrackPrefix${Uri.encodeComponent(key)}:$number';
        final sourceName =
            (source['sourceName'] is String
                    ? source['sourceName'] as String
                    : '')
                .trim();
        final comments = <DanmakuComment>[];
        for (final event in rawEvents) {
          eventCount++;
          if (event is! Map || event['p'] is! String || event['m'] is! String) {
            continue;
          }
          final comment = parser.parseComment(
            event['p'] as String,
            event['m'] as String,
          );
          if (comment != null) comments.add(comment);
        }
        if (comments.isEmpty) continue;
        comments.sort((a, b) => a.start.compareTo(b.start));
        final oldTrack = previous[id];
        tracks.add(
          DanmakuTrack(
            id: id,
            label: 'Emby · ${sourceName.isEmpty ? key : sourceName}',
            source: DanmakuSource.provider,
            comments: List.unmodifiable(comments),
            enabled:
                oldTrack?.enabled ??
                !_rememberedDisabledDanmakuTracks.contains(id),
            timeOffsetMilliseconds:
                oldTrack?.timeOffsetMilliseconds ??
                _savedDanmakuTrackOffset(id),
          ),
        );
      }
      if (tracks.isEmpty) {
        if (eventCount > 0) throw const FormatException();
        if (!silent) {
          _showDanmakuFeedback(
            context.l10n.text('服务器没有返回当前媒体的弹幕'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
        return;
      }
      final count = tracks.fold<int>(
        0,
        (sum, track) => sum + track.commentCount,
      );
      _updatePlayerState(() {
        _danmakuTracks = List.unmodifiable([
          ..._danmakuTracks.where(
            (track) => !track.id.startsWith(_embyDanmakuTrackPrefix),
          ),
          ...tracks,
        ]);
        _sessionDanmakuEnabled = true;
        _danmakuLoadState = _DanmakuLoadState.loaded;
        _danmakuLoadError = null;
      });
      if (!silent) {
        _showDanmakuFeedback(
          context.l10n.format('已从 Emby 载入 {count} 条弹幕', {'count': count}),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on http.RequestAbortedException {
      // 播放对象切换或离开时主动取消请求。
    } on MediaServerException catch (error) {
      if (!mounted || !isCurrent() || silent) return;
      final message = switch (error.statusCode) {
        401 || 403 => '无权访问服务器弹幕，请检查账号权限',
        404 => '未找到 Emby 弹幕插件接口，请检查服务器插件',
        _ => error.message,
      };
      _showDanmakuFeedback(
        context.l10n.text(message),
        severity: CoveFeedbackSeverity.error,
      );
    } on FormatException {
      if (!mounted || !isCurrent() || silent) return;
      _showDanmakuFeedback(
        context.l10n.text('服务器弹幕返回的数据格式无效'),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted || !isCurrent() || silent) return;
      _showDanmakuFeedback(
        context.l10n.text('无法载入服务器弹幕'),
        severity: CoveFeedbackSeverity.error,
      );
    } finally {
      if (mounted && !_isLeaving && generation == _embyDanmakuLoadGeneration) {
        _embyDanmakuAbort = null;
        if (!silent) {
          _updatePlayerState(() => _loadingEmbyDanmaku = false);
        } else {
          _loadingEmbyDanmaku = false;
        }
      }
    }
  }

  Future<void> _loadDanmakuForCurrentItem({bool manual = false}) async {
    final playback = _playbackRuns.snapshot();
    final source = _source;
    final ui = widget.preferences.playerUiPreferences;
    for (final kind in ui.danmakuSourcesFor(_duration, manual: manual)) {
      if (!mounted ||
          _isLeaving ||
          !_sessionDanmakuEnabled ||
          !_playbackRuns.isCurrent(playback) ||
          !identical(source, _source) ||
          _target.isLive ||
          _currentItem?.isAudio == true) {
        return;
      }
      final generation = _danmakuLoadGeneration;
      switch (kind) {
        case 'local':
          await _loadDanmaku();
        case 'server':
          if (_canLoadEmbyDanmaku &&
              !_danmakuTracks.any(
                (track) => track.id.startsWith(_embyDanmakuTrackPrefix),
              )) {
            await _loadEmbyDanmaku(silent: true);
          }
        case 'api':
          if (!_hasEnabledDanmakuApiEndpoint) continue;
          switch (widget.preferences.danmakuMatchPolicy) {
            case DanmakuMatchPolicy.automatic:
              await _loadDanmakuFromApi(interactive: false);
            case DanmakuMatchPolicy.ask:
              await _loadDanmakuFromApi(interactive: true, forceRematch: true);
            case DanmakuMatchPolicy.manualOnly:
              continue;
          }
      }
      if (_danmakuLoadGeneration > generation + 1 ||
          _danmakuTracks.any(
            (track) => track.enabled && track.commentCount > 0,
          )) {
        return;
      }
    }
  }

  Future<void> _loadDanmaku() async {
    final provider = _source.danmakuProvider;
    if (provider == null) return;
    final generation = ++_danmakuLoadGeneration;
    if (mounted) {
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.loading;
        _danmakuLoadError = null;
      });
    }
    try {
      final comments = await provider.load();
      if (!mounted ||
          generation != _danmakuLoadGeneration ||
          !identical(provider, _source.danmakuProvider)) {
        return;
      }
      final previous = _danmakuTracks
          .where((track) => track.id == _sourceDanmakuTrackId)
          .firstOrNull;
      _updatePlayerState(() {
        _danmakuTracks = _replaceDanmakuTrack(
          DanmakuTrack(
            id: _sourceDanmakuTrackId,
            label: '弹幕来源',
            source: DanmakuSource.provider,
            comments: comments,
            enabled:
                previous?.enabled ??
                !_rememberedDisabledDanmakuTracks.contains(
                  _sourceDanmakuTrackId,
                ),
            removable: previous?.removable ?? false,
            timeOffsetMilliseconds:
                previous?.timeOffsetMilliseconds ??
                _savedDanmakuTrackOffset(_sourceDanmakuTrackId),
          ),
        );
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.empty
            : _DanmakuLoadState.loaded;
      });
    } on Object {
      if (mounted &&
          generation == _danmakuLoadGeneration &&
          identical(provider, _source.danmakuProvider)) {
        final previous = _danmakuTracks
            .where((track) => track.id == _sourceDanmakuTrackId)
            .firstOrNull;
        _updatePlayerState(() {
          _danmakuTracks = _replaceDanmakuTrack(
            DanmakuTrack(
              id: _sourceDanmakuTrackId,
              label: '弹幕来源',
              source: DanmakuSource.provider,
              comments: previous?.comments ?? const [],
              enabled:
                  previous?.enabled ??
                  !_rememberedDisabledDanmakuTracks.contains(
                    _sourceDanmakuTrackId,
                  ),
              removable: previous?.removable ?? false,
              timeOffsetMilliseconds:
                  previous?.timeOffsetMilliseconds ??
                  _savedDanmakuTrackOffset(_sourceDanmakuTrackId),
              error: '无法载入当前媒体的弹幕',
            ),
          );
          _danmakuLoadState = _DanmakuLoadState.failed;
          _danmakuLoadError = context.l10n.text('无法载入当前媒体的弹幕');
        });
        _showDanmakuFeedback(
          context.l10n.text('无法载入当前媒体的弹幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _importDanmaku() async {
    final generation = ++_danmakuLoadGeneration;
    try {
      final imported = await const DanmakuFileImporter().pick();
      if (!mounted ||
          generation != _danmakuLoadGeneration ||
          imported == null) {
        return;
      }
      final trackId = _uniqueDanmakuTrackId(
        'local:${imported.name.trim().isEmpty ? 'danmaku' : imported.name}',
      );
      _updatePlayerState(() {
        _danmakuTracks = [
          ..._danmakuTracks,
          DanmakuTrack(
            id: trackId,
            label: imported.name,
            source: DanmakuSource.localFile,
            comments: imported.comments,
            timeOffsetMilliseconds: _savedDanmakuTrackOffset(trackId),
          ),
        ];
        _sessionDanmakuEnabled = true;
        _danmakuLoadState = _DanmakuLoadState.loaded;
        _danmakuLoadError = null;
      });
      _showDanmakuFeedback(
        context.l10n.format('已载入 {count} 条弹幕', {
          'count': imported.comments.length,
        }),
        severity: CoveFeedbackSeverity.success,
      );
    } on DanmakuImportException {
      if (!mounted) return;
      _showDanmakuFeedback(
        context.l10n.text('未找到可用的 XML 弹幕'),
        severity: CoveFeedbackSeverity.warning,
      );
    } on Object {
      if (!mounted) return;
      _showDanmakuFeedback(
        context.l10n.text('无法载入弹幕文件'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  String? _danmakuSeasonVersionTag(MediaItem item) {
    if (!_isServerPlayback ||
        item.type != 'Episode' ||
        item.isMissing ||
        item.isVirtual ||
        (item.indexNumber ?? 0) <= 0 ||
        (item.parentIndexNumber ?? 0) <= 0 ||
        const DanmakuEpisodeMatcher().isComplexMediaEpisode(item) ||
        _target.mediaSourceId.trim().isEmpty ||
        (_target.mediaSources.isNotEmpty &&
            !_target.mediaSources.any((s) => s.id == _target.mediaSourceId))) {
      return null;
    }
    final source = _target.mediaSourceFingerprint;
    if (source == null ||
        source.label?.trim().isNotEmpty != true ||
        source.videoCodec?.trim().isNotEmpty != true ||
        source.width == null ||
        source.height == null) {
      return null;
    }
    var label = source.label!;
    final episodeMarker = RegExp(
      r'\bs(\d{1,3})e\d{1,4}\b',
      caseSensitive: false,
    );
    final matches = episodeMarker.allMatches(label).toList();
    if (matches.length > 1 ||
        (matches.length == 1 &&
            int.tryParse(matches.single.group(1)!) != item.parentIndexNumber)) {
      return null;
    }
    label = label.replaceAll(
      episodeMarker,
      'season-${item.parentIndexNumber}-episode',
    );
    return jsonEncode({
      'label': label,
      'container': source.container,
      'videoCodec': source.videoCodec,
      'width': source.width,
      'height': source.height,
      'bitDepth': source.bitDepth,
      'videoRange': source.videoRange,
    });
  }

  Future<void> _clearCurrentDanmakuSeasonOffset() async {
    final item = _currentItem;
    final seriesId = item?.seriesId?.trim() ?? '';
    final seasonId = item?.seasonId?.trim() ?? '';
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    if (!_isServerPlayback ||
        seriesId.isEmpty ||
        seasonId.isEmpty ||
        userId.isEmpty) {
      _showDanmakuFeedback(context.l10n.text('当前媒体缺少可管理的季信息'));
      return;
    }
    _danmakuLoadGeneration++;
    if (_loadingDanmakuFromApi ||
        _danmakuLoadState == _DanmakuLoadState.loading) {
      _updatePlayerState(() {
        _loadingDanmakuFromApi = false;
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle
            : _DanmakuLoadState.loaded;
      });
    }
    final rules = widget.preferences.danmakuSeasonOffsets(
      serverId: serverId,
      userId: userId,
      seriesId: seriesId,
      seasonId: seasonId,
    );
    if (rules.isEmpty) {
      _showDanmakuFeedback(context.l10n.text('本季没有已保存的弹幕偏移'));
      return;
    }
    final playback = _playbackRuns.snapshot();
    final confirmed = await showCoveDialog<bool>(
      _playerModalContext,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => CoveDialog(
        title: Text(dialogContext.l10n.text('清除本季弹幕偏移？')),
        content: Text(
          dialogContext.l10n.text('仅清除本季所有来源的偏移规则，不删除已确认的单集选择或弹幕文件。'),
        ),
        actions: [
          CoveDialogAction(
            label: dialogContext.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          CoveDialogAction(
            label: dialogContext.l10n.text('清除'),
            tone: CoveButtonTone.destructive,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        _isLeaving ||
        !_playbackRuns.isCurrent(playback) ||
        _activeServer.id != serverId ||
        _activeServer.userId != userId ||
        _currentItem?.id != item?.id) {
      return;
    }
    try {
      final removed = await widget.preferences.clearDanmakuSeasonOffsets(
        serverId: serverId,
        userId: userId,
        seriesId: seriesId,
        seasonId: seasonId,
      );
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playback)) {
        _showDanmakuFeedback(
          context.l10n.text(removed > 0 ? '本季弹幕偏移已清除' : '本季没有已保存的弹幕偏移'),
        );
      }
    } on Object {
      if (mounted && !_isLeaving) {
        _showDanmakuFeedback(
          context.l10n.text('无法保存弹幕季级规则'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  void _toggleSessionDanmaku() {
    _updatePlayerState(() => _sessionDanmakuEnabled = !_sessionDanmakuEnabled);
    if (_sessionDanmakuEnabled && !_hasDanmaku) {
      unawaited(_loadDanmakuForCurrentItem(manual: true));
    }
  }

  Future<void> _toggleDanmakuTrack(String id) async {
    final index = _danmakuTracks.indexWhere((track) => track.id == id);
    if (index < 0 || _danmakuTracks[index].commentCount == 0) return;
    final tracks = [..._danmakuTracks];
    final track = tracks[index];
    tracks[index] = track.copyWith(enabled: !track.enabled);
    _updatePlayerState(
      () => _danmakuTracks = List<DanmakuTrack>.unmodifiable(tracks),
    );
    if (!widget.preferences.playerUiPreferences.rememberDanmakuSources) return;
    final current = _mediaDisplayPreference;
    final disabled = Set<String>.of(current.disabledDanmakuTrackIds);
    if (tracks[index].enabled) {
      disabled.remove(id);
    } else {
      disabled.add(id);
    }
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final mediaId = _target.itemId;
    try {
      await widget.preferences.setMediaDisplayPreference(
        serverId,
        mediaId,
        current.copyWith(disabledDanmakuTrackIds: Set.unmodifiable(disabled)),
      );
    } on Object {
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          serverId != _activeServer.id ||
          mediaId != _target.itemId) {
        return;
      }
      final currentIndex = _danmakuTracks.indexWhere((entry) => entry.id == id);
      if (currentIndex >= 0 &&
          _danmakuTracks[currentIndex].enabled == tracks[index].enabled) {
        final restored = [..._danmakuTracks];
        restored[currentIndex] = restored[currentIndex].copyWith(
          enabled: track.enabled,
        );
        _updatePlayerState(() => _danmakuTracks = List.unmodifiable(restored));
      }
      _showDanmakuFeedback(
        context.l10n.text('弹幕来源设置保存失败'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _openDanmakuApiSettings() async {
    if (!mounted || _isLeaving) return;
    await Navigator.of(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => DanmuApiEndpointsPage(preferences: widget.preferences),
      ),
    );
  }

  Future<void> _setDanmakuTrackOffset(DanmakuTrack track) async {
    await showDanmakuTimeOffsetEditor(
      context,
      widget.preferences,
      initialValue: track.timeOffsetMilliseconds,
      title: '校准“${track.label}”',
      onSaved: (value) async {
        final index = _danmakuTracks.indexWhere(
          (candidate) => candidate.id == track.id,
        );
        if (index < 0) return;
        final tracks = [..._danmakuTracks];
        tracks[index] = tracks[index].copyWith(timeOffsetMilliseconds: value);
        _updatePlayerState(() => _danmakuTracks = List.unmodifiable(tracks));
        final current = widget.preferences.mediaDisplayPreference(
          _activeServer.id,
          _target.itemId,
        );
        final offsets = Map<String, int>.of(current.danmakuTrackOffsets);
        if (value == 0) {
          offsets.remove(track.id);
        } else {
          offsets[track.id] = value;
        }
        final playbackRun = _playbackRuns.run;
        final serverId = _activeServer.id;
        final mediaId = _target.itemId;
        try {
          await widget.preferences.setMediaDisplayPreference(
            serverId,
            mediaId,
            current.copyWith(danmakuTrackOffsets: Map.unmodifiable(offsets)),
          );
        } on Object {
          if (!mounted ||
              _isLeaving ||
              playbackRun != _playbackRuns.run ||
              serverId != _activeServer.id ||
              mediaId != _target.itemId) {
            return;
          }
          final saved = widget.preferences.mediaDisplayPreference(
            serverId,
            mediaId,
          );
          final currentIndex = _danmakuTracks.indexWhere(
            (entry) => entry.id == track.id,
          );
          if (currentIndex >= 0 &&
              _danmakuTracks[currentIndex].timeOffsetMilliseconds == value) {
            final restored = [..._danmakuTracks];
            restored[currentIndex] = restored[currentIndex].copyWith(
              timeOffsetMilliseconds: saved.danmakuTrackOffsets[track.id] ?? 0,
            );
            _updatePlayerState(
              () => _danmakuTracks = List.unmodifiable(restored),
            );
          }
          _showDanmakuFeedback(
            context.l10n.text('弹幕时间偏移保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      },
    );
  }

  Future<void> _removeDanmakuTrack(String id) async {
    final track = _danmakuTracks
        .where((candidate) => candidate.id == id)
        .firstOrNull;
    if (track == null || !track.removable) return;
    _updatePlayerState(() {
      _danmakuTracks = List<DanmakuTrack>.unmodifiable(
        _danmakuTracks.where((candidate) => candidate.id != id),
      );
      if (id == _apiDanmakuTrackId) {
        _danmakuLoadError = null;
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle
            : _DanmakuLoadState.loaded;
      } else if (_danmakuTracks.isEmpty) {
        _danmakuLoadState = _DanmakuLoadState.idle;
        _danmakuLoadError = null;
      }
    });
    _showDanmakuFeedback(
      context.l10n.format('已移除弹幕轨道：{name}', {'name': track.label}),
    );
  }
}
