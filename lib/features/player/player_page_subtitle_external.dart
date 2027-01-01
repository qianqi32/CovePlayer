part of 'player_page.dart';

extension _PlayerPageSubtitleExternal on _PlayerPageState {
  Future<void> _showRemoteSubtitleSearch() async {
    if ((!_isServerPlayback && kIsWeb) ||
        _subtitleOperationInProgress ||
        _isLeaving) {
      return;
    }
    if (_refreshingStream) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    final playbackContext = _playbackRuns.snapshot();
    if (!_isServerPlayback && kIsWeb) return;
    final initialSubtitleGeneration = _subtitleOperationGeneration;
    if (!kIsWeb) {
      final source = await showCoveChoiceDialog<String>(
        context,
        title: context.l10n.text('在线字幕来源'),
        value: _isServerPlayback ? 'server' : 'assrt',
        choices: [
          if (_isServerPlayback)
            const CoveChoiceOption(value: 'server', label: '媒体服务器'),
          const CoveChoiceOption(value: 'assrt', label: '射手网'),
          const CoveChoiceOption(value: 'open', label: 'OpenSubtitles'),
        ],
      );
      if (source == null || !mounted || _isLeaving) return;
      if (_subtitleOperationInProgress ||
          initialSubtitleGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      if (source != 'server') {
        await _showProviderSubtitleSearch(
          playbackContext,
          open: source == 'open',
        );
        return;
      }
    }
    final defaultLanguage = switch (_preferences.subtitleLanguage) {
      TrackLanguagePreference.chinese => 'chi',
      TrackLanguagePreference.english => 'eng',
      TrackLanguagePreference.japanese => 'jpn',
      TrackLanguagePreference.korean => 'kor',
      TrackLanguagePreference.system => 'chi',
    };
    final language = await showCoveChoiceDialog<String>(
      context,
      title: context.l10n.text('在线搜索字幕'),
      subtitle: context.l10n.text('选择要搜索的字幕语言'),
      value: defaultLanguage,
      choices: const [
        CoveChoiceOption(value: 'chi', label: '中文'),
        CoveChoiceOption(value: 'eng', label: 'English'),
        CoveChoiceOption(value: 'jpn', label: '日本語'),
        CoveChoiceOption(value: 'kor', label: '한국어'),
      ],
    );
    if (language == null || !mounted || _isLeaving) return;
    if (_subtitleOperationInProgress ||
        initialSubtitleGeneration != _subtitleOperationGeneration) {
      showCoveFeedback(context, context.l10n.text('字幕操作已变化，请重新搜索字幕'));
      return;
    }
    if (!_playbackRuns.isCurrent(playbackContext)) {
      showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final results = await _repository.searchRemoteSubtitles(
        _serverForTarget(_target),
        _target.itemId,
        language,
      );
      if (!mounted ||
          _isLeaving ||
          generation != _subtitleOperationGeneration) {
        return;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      if (results.isEmpty) {
        showCoveFeedback(context, context.l10n.text('没有找到可用的在线字幕'));
        return;
      }
      _updatePlayerState(() => _subtitleOperationInProgress = false);
      final selected = await showCoveAdaptiveSheet<RemoteSubtitleResult>(
        _playerModalContext,
        interfaceStyle: _playerModalStyle(context),
        builder: (sheetContext) => _PlayerOverlayPanel(
          title: context.l10n.text('在线字幕'),
          children: [
            for (final result in results)
              _PlayerOverlayPanelAction(
                icon: result.isHashMatch
                    ? Icons.verified_rounded
                    : Icons.subtitles_outlined,
                label: result.name,
                detail: result.detail.isEmpty ? result.comment : result.detail,
                onTap: () => Navigator.of(sheetContext).pop(result),
              ),
          ],
        ),
      );
      if (selected == null ||
          !mounted ||
          _isLeaving ||
          generation != _subtitleOperationGeneration) {
        return;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      await _downloadAndAttachRemoteSubtitle(selected, playbackContext);
    } on http.RequestAbortedException {
      if (mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? '字幕请求已取消，请重试'
            : '播放状态已变化，请重新搜索字幕';
        showCoveFeedback(
          context,
          context.l10n.text(message),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on MediaServerException catch (error) {
      if (mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? context.l10n.text(error.message)
            : context.l10n.format('播放状态已变化；原字幕搜索失败：{error}', {
                'error': context.l10n.text(error.message),
              });
        showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _showProviderSubtitleSearch(
    PlaybackRunToken playbackContext, {
    required bool open,
  }) async {
    final initialGeneration = _subtitleOperationGeneration;
    final provider = open ? 'OpenSubtitles' : '射手网';
    var token = '';
    Map<String, String> credentials = const {};
    try {
      if (open) {
        credentials = await OpenSubtitlesService.read();
      } else {
        token = await AssrtSubtitleService.readToken();
      }
    } on Object {
      if (mounted && !_isLeaving) {
        showCoveFeedback(
          context,
          '无法读取 $provider 配置',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted || _isLeaving || !_playbackRuns.isCurrent(playbackContext)) {
      return;
    }
    if (open ? credentials.isEmpty : token.isEmpty) {
      showCoveFeedback(context, '请先在设置的字幕选项中配置 $provider');
      return;
    }
    final item = _currentItem;
    final series = item?.seriesName?.trim() ?? '';
    final season = item?.parentIndexNumber;
    final episode = item?.indexNumber;
    final suggested = series.isNotEmpty && season != null && episode != null
        ? '$series S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'
        : item?.name ?? _source.title;
    final service = AssrtSubtitleService();
    final api = open ? OpenSubtitlesService(credentials) : null;
    try {
      final file = await showCoveAdaptiveSheet<AssrtSubtitleFile>(
        _playerModalContext,
        interfaceStyle: _playerModalStyle(context),
        builder: (sheetContext) => _AssrtSubtitleSearchSheet(
          provider: provider,
          initialQuery: open && series.isNotEmpty ? series : suggested,
          initialLanguage: switch (_preferences.subtitleLanguage) {
            TrackLanguagePreference.english => 'en',
            TrackLanguagePreference.japanese => 'ja',
            TrackLanguagePreference.korean => 'ko',
            _ => 'zh-cn',
          },
          search: (query, language, byId) => api == null
              ? service.search(token, query)
              : api.search(
                  query,
                  language,
                  imdb: byId ? item?.imdbId : null,
                  tmdb: byId ? item?.tmdbId : null,
                  season: season,
                  episode: episode,
                ),
          files: (id) async =>
              api == null ? await service.files(token, id) : api.files(id),
        ),
      );
      if (file == null ||
          !mounted ||
          _isLeaving ||
          !_playbackRuns.isCurrent(playbackContext)) {
        return;
      }
      final primary = api == null
          ? true
          : await showCoveChoiceDialog<bool>(
              context,
              title: '下载字幕',
              subtitle: '下载将使用 OpenSubtitles 额度',
              value: true,
              choices: const [
                CoveChoiceOption(value: true, label: '设为主字幕'),
                CoveChoiceOption(value: false, label: '加入轨道列表，稍后选择为副字幕'),
              ],
            );
      if (primary == null || !mounted || _isLeaving) return;
      if (_subtitleOperationInProgress ||
          initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, '播放状态已变化，请重新搜索字幕');
        return;
      }
      final generation = ++_subtitleOperationGeneration;
      _updatePlayerState(() => _subtitleOperationInProgress = true);
      bool ownsOperation() =>
          mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration &&
          _playbackRuns.isCurrent(playbackContext);
      try {
        final resolved = api == null ? file : await api.resolve(file);
        if (!ownsOperation()) return;
        final bytes = await service.download(resolved);
        if (!ownsOperation()) return;
        final original = MediaExternalSubtitle(
          uri: resolved.url,
          label: file.name,
          codec: file.codec,
          selectedByDefault: true,
        );
        final prepared = (await LocalSubtitleTextCache().normalize([
          original,
        ], bytesLoader: (_) async => bytes)).first;
        if (!ownsOperation()) return;
        if (prepared.uri.scheme != 'file') {
          throw const AssrtSubtitleException('字幕文件无法解码或保存');
        }
        await _attachExternalSubtitle(
          PlayerSubtitle(
            url: prepared.uri,
            label: prepared.label,
            codec: prepared.codec,
            selectedByDefault: primary,
            cues: prepared.cues,
          ),
          select: primary,
          successMessage: '$provider 字幕已交给播放器加载，可在副字幕中选择',
          operationGeneration: generation,
        );
      } finally {
        if (mounted && generation == _subtitleOperationGeneration) {
          _updatePlayerState(() => _subtitleOperationInProgress = false);
        }
      }
    } on AssrtSubtitleException catch (error) {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(
          context,
          '$provider 字幕处理失败，请检查网络和文件格式',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      api?.dispose();
      service.dispose();
    }
  }

  Future<void> _downloadAndAttachRemoteSubtitle(
    RemoteSubtitleResult result,
    PlaybackRunToken playbackContext,
  ) async {
    if (_subtitleOperationInProgress ||
        !_isServerPlayback ||
        !_playbackRuns.isCurrent(playbackContext)) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final existingUrls = _target.subtitleDeliveryUrls.values
        .map((subtitle) => subtitle.url.toString())
        .toSet();
    bool ownsDownload() {
      if (!mounted ||
          _isLeaving ||
          generation != _subtitleOperationGeneration) {
        return false;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请检查原媒体的字幕下载结果'));
        return false;
      }
      return true;
    }

    _updatePlayerState(() => _subtitleOperationInProgress = true);
    var downloadSubmitted = false;
    try {
      await _repository.downloadRemoteSubtitle(
        _serverForTarget(_target),
        _target.itemId,
        result.id,
      );
      downloadSubmitted = true;
      if (!ownsDownload()) return;
      const delays = <int>[
        300,
        300,
        500,
        700,
        1000,
        1000,
        1500,
        2000,
        2000,
        3000,
        3000,
        4000,
      ];
      ExternalSubtitle? downloaded;
      for (final delay in delays) {
        await Future<void>.delayed(Duration(milliseconds: delay));
        if (!ownsDownload()) return;
        final refreshed = await _repository.playbackTarget(
          _activeServer,
          _target.itemId,
          routeUrl: _playbackRouteUrl,
          preferences: _preferences,
          runtime: _runtime,
          mediaSourceId: _target.mediaSourceId,
          startPosition: _position,
        );
        if (!ownsDownload()) return;
        downloaded = refreshed.subtitleDeliveryUrls.values
            .where(
              (subtitle) => !existingUrls.contains(subtitle.url.toString()),
            )
            .firstOrNull;
        if (downloaded != null) break;
      }
      if (!ownsDownload()) return;
      if (downloaded == null) {
        throw const MediaServerException('字幕已提交下载，但服务器尚未完成媒体信息刷新');
      }
      final attached = await _attachExternalSubtitle(
        PlayerSubtitle(
          url: downloaded.url,
          label: result.name,
          codec: downloaded.codec ?? result.format,
          selectedByDefault: true,
          cues: const [],
        ),
        select: true,
        operationGeneration: generation,
      );
      if (!ownsDownload()) return;
      if (attached && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('在线字幕已下载并应用'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on http.RequestAbortedException {
      if (mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration) {
        final message = switch ((
          downloadSubmitted,
          _playbackRuns.isCurrent(playbackContext),
        )) {
          (true, true) => '服务器已接受字幕下载请求，后续刷新已取消，请先检查字幕列表',
          (false, true) => '字幕请求已取消，服务器可能已接收，请先检查字幕列表',
          (true, false) => '原媒体的字幕下载请求已被服务器接受，后续刷新已取消，请检查原媒体的字幕列表',
          (false, false) => '原媒体的字幕请求已取消，服务器可能已接收，请检查原媒体的字幕列表',
        };
        showCoveFeedback(
          context,
          context.l10n.text(message),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on MediaServerException catch (error) {
      if (mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? context.l10n.text(error.message)
            : context.l10n.format('播放状态已变化；原字幕请求失败：{error}', {
                'error': context.l10n.text(error.message),
              });
        showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _addExternalSubtitleFromFile() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_subtitleFileTypeGroup],
    );
    if (file == null || !mounted) return;
    final path = file.path.trim();
    if (path.isEmpty) {
      showCoveFeedback(
        context,
        context.l10n.text('无法读取所选字幕文件'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final uri = _subtitleUriFromPath(path);
    if (uri == null) {
      showCoveFeedback(
        context,
        context.l10n.text('所选字幕文件地址无效'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    var codec = _subtitleCodecFromName(file.name);
    Uri? companionUri;
    final vobSubSecondary = codec == 'idx' && _isAndroid && !_usesMpv;
    if (codec == 'idx' && !_isAndroid && !_usesMpv) {
      showCoveFeedback(
        context,
        '当前播放器不能加载 VobSub 字幕',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (vobSubSecondary) {
      final dataFile = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[_vobSubDataFileTypeGroup],
      );
      if (dataFile == null || !mounted) return;
      if (_subtitleCodecFromName(dataFile.name) != 'sub' ||
          _subtitleStemFromName(dataFile.name).toLowerCase() !=
              _subtitleStemFromName(file.name).toLowerCase()) {
        showCoveFeedback(
          context,
          '请选择与 .idx 同名的 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      final dataPath = dataFile.path.trim();
      if (dataPath.isEmpty) {
        showCoveFeedback(
          context,
          '无法读取所选 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      companionUri = _subtitleUriFromPath(dataPath);
      if (companionUri == null) {
        showCoveFeedback(
          context,
          '无法读取所选 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      codec = 'vobsub';
    }
    final subtitle = MediaExternalSubtitle(
      uri: uri,
      label: file.name.trim().isEmpty ? '外挂字幕' : file.name.trim(),
      codec: codec,
      companionUri: companionUri,
      selectedByDefault: !vobSubSecondary,
    );
    var prepared = subtitle;
    if (!vobSubSecondary) {
      try {
        final length = await file.length();
        if (length > 0 &&
            length <= SubtitlePlaybackPolicy.maximumSubtitleBytes) {
          prepared = await LocalSubtitleTextCache().prepareForTimeline(
            subtitle,
            bytesLoader: (_) => file.readAsBytes(),
          );
        }
      } on Object {
        // The player can still open the original URI when timeline parsing is
        // unavailable.
      }
    }
    final playerSubtitle = PlayerSubtitle(
      url: prepared.uri,
      label: prepared.label,
      codec: prepared.codec,
      companionUrl: prepared.companionUri,
      selectedByDefault: !vobSubSecondary,
      cues: prepared.cues,
    );
    if (vobSubSecondary) {
      final attached = await _attachExternalSubtitle(
        playerSubtitle,
        select: false,
        successMessage: 'VobSub 已添加，可在副字幕中选择',
      );
      if (!attached || !mounted) return;
      final index = _source.externalSubtitles.indexWhere(
        (entry) => entry.url == playerSubtitle.url,
      );
      if (index >= 0) {
        await _selectNonMpvSecondarySubtitle(
          _Track(
            id: 'external-$index',
            label: playerSubtitle.label,
            selected: false,
            secondaryOnly: true,
          ),
          remember: false,
        );
      }
      return;
    }
    await _attachExternalSubtitle(
      playerSubtitle,
      select: true,
      successMessage: '已添加外挂字幕',
    );
  }

  Future<void> _rescanExternalSubtitles() async {
    final session = widget.localSession;
    final item = _currentItem;
    if (session == null || item == null || _subtitleOperationInProgress) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    MediaPlayback? playback;
    var retainPlayback = false;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      playback = await session.source.resolvePlayback(
        MediaResourceRef(
          sourceId: session.source.descriptor.id,
          resourceId: item.id,
        ),
      );
      if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      final known = _source.externalSubtitles
          .map((subtitle) => subtitle.url.toString())
          .toSet();
      var added = 0;
      for (final subtitle in playback.externalSubtitles) {
        if (!known.add(subtitle.uri.toString())) continue;
        final attached = await _attachExternalSubtitle(
          PlayerSubtitle(
            url: subtitle.uri,
            label: subtitle.label,
            codec: subtitle.codec,
            companionUrl: subtitle.companionUri,
            selectedByDefault: subtitle.selectedByDefault,
            cues: subtitle.cues,
          ),
          select: false,
          operationGeneration: generation,
        );
        if (!attached) break;
        added++;
        if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      }
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) return;
      if (added > 0) {
        _ownedPlaybackPlans.add(playback);
        retainPlayback = true;
      }
      showCoveFeedback(
        context,
        added == 0 ? '未发现新的外挂字幕' : '已发现 $added 个外挂字幕',
        severity: added == 0
            ? CoveFeedbackSeverity.info
            : CoveFeedbackSeverity.success,
      );
    } on Object {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          context.l10n.text('重新扫描外挂字幕失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (playback != null && !retainPlayback) {
        await _releasePlayback(playback);
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<bool> _attachExternalSubtitle(
    PlayerSubtitle subtitle, {
    required bool select,
    String? successMessage,
    int? operationGeneration,
  }) async {
    if (_isLeaving) return false;
    final existing = _source.externalSubtitles.any(
      (value) => value.url.toString() == subtitle.url.toString(),
    );
    if (existing) {
      if (select && mounted) {
        showCoveFeedback(context, context.l10n.text('该字幕已经添加'));
      }
      return false;
    }
    final generation = operationGeneration ?? ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    if (successMessage != null && mounted) {
      _updatePlayerState(() => _subtitleOperationInProgress = true);
    }
    try {
      final independentVobSub =
          _isAndroid && !_usesMpv && subtitle.isVobSubSidecar;
      if (!independentVobSub) {
        if (_usesNativeVideo) {
          await _control('addSubtitle', {
            'subtitle': subtitle,
            'select': select,
            if (_usesMdk) 'id': 'external-${_source.externalSubtitles.length}',
          });
        } else {
          await _control('addSubtitle', {
            'url': subtitle.url.toString(),
            'label': subtitle.label,
            'codec': subtitle.codec,
            'selectedByDefault': select,
          });
        }
      }
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) {
        return false;
      }
      _updatePlayerState(() {
        _source = _source.copyWith(
          externalSubtitles: [..._source.externalSubtitles, subtitle],
        );
        if (select) _subtitleSelectionDisabled = false;
      });
      if (successMessage != null) {
        showCoveFeedback(
          context,
          context.l10n.text(successMessage),
          severity: CoveFeedbackSeverity.success,
        );
      }
      return true;
    } on Object {
      if (successMessage != null && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法添加外挂字幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    } finally {
      if (successMessage != null &&
          mounted &&
          generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  bool _ownsSubtitleOperation(int generation, int playbackRun) =>
      mounted &&
      !_isLeaving &&
      generation == _subtitleOperationGeneration &&
      playbackRun == _playbackRuns.run;

  Uri? _subtitleUriFromPath(String path) {
    final isWindowsPath = RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path);
    if (isWindowsPath) return Uri.file(path);
    final parsed = Uri.tryParse(path);
    if (parsed?.hasScheme == true) return parsed;
    return Uri.file(path);
  }

  String? _subtitleCodecFromName(String name) {
    final extension = name.contains('.')
        ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
        : '';
    return extension.isEmpty ? null : extension;
  }

  String _subtitleStemFromName(String name) {
    final separator = name.lastIndexOf('.');
    return separator <= 0 ? name : name.substring(0, separator);
  }
}

class _AssrtSubtitleSearchSheet extends StatefulWidget {
  const _AssrtSubtitleSearchSheet({
    required this.provider,
    required this.search,
    required this.files,
    required this.initialLanguage,
    required this.initialQuery,
  });

  final String provider;
  final String initialLanguage;
  final Future<List<AssrtSubtitleResult>> Function(String, String, bool) search;
  final Future<List<AssrtSubtitleFile>> Function(int) files;
  final String initialQuery;

  @override
  State<_AssrtSubtitleSearchSheet> createState() =>
      _AssrtSubtitleSearchSheetState();
}

class _AssrtSubtitleSearchSheetState extends State<_AssrtSubtitleSearchSheet> {
  late final TextEditingController _queryController;
  bool _loading = false;
  String? _error;
  late String _language = widget.initialLanguage;
  List<AssrtSubtitleResult> _results = const [];
  AssrtSubtitleResult? _selectedResult;
  List<AssrtSubtitleFile> _files = const [];

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      unawaited(_search(byId: true));
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search({bool byId = false}) async {
    final query = _queryController.text.trim();
    if (query.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _selectedResult = null;
      _results = const [];
      _files = const [];
    });
    try {
      final results = await widget.search(query, _language, byId);
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _error = '没有找到匹配的字幕，可修改关键词后搜索';
      });
    } on AssrtSubtitleException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '字幕搜索失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openResult(AssrtSubtitleResult result) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _selectedResult = result;
      _files = const [];
    });
    try {
      final files = await widget.files(result.id);
      if (!mounted) return;
      if (files.length == 1) {
        Navigator.of(context).pop(files.single);
        return;
      }
      setState(() {
        _files = files;
        if (files.isEmpty) _error = '该字幕包内没有可用文件';
      });
    } on AssrtSubtitleException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '无法读取字幕文件列表');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedResult;
    return _PlayerOverlayPanel(
      title: selected == null ? widget.provider : selected.name,
      subtitle: selected == null ? '可编辑关键词重新搜索并直接选择字幕文件' : '选择要下载的字幕文件',
      children: [
        if (widget.provider == 'OpenSubtitles' && selected == null)
          Wrap(
            children: [
              for (final entry in const {
                'zh-cn': '简中',
                'zh-tw': '繁中',
                'en': '英语',
                'ja': '日语',
                'ko': '韩语',
              }.entries)
                TextButton(
                  onPressed: _loading
                      ? null
                      : () {
                          setState(() => _language = entry.key);
                          unawaited(_search());
                        },
                  child: Text(
                    entry.value,
                    style: TextStyle(
                      color: _language == entry.key
                          ? Colors.lightBlueAccent
                          : Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: '返回搜索结果',
                    onPressed: () => setState(() {
                      _selectedResult = null;
                      _files = const [];
                      _error = null;
                    }),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              Expanded(
                child: CoveTextField(
                  controller: _queryController,
                  label: '关键词',
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_search()),
                ),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _loading ? null : () => unawaited(_search()),
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.white70)),
          )
        else if (selected == null)
          for (final result in _results)
            _PlayerOverlayPanelAction(
              icon: Icons.subtitles_outlined,
              label: result.name,
              detail: result.detail,
              onTap: () => unawaited(_openResult(result)),
            )
        else
          for (final file in _files)
            _PlayerOverlayPanelAction(
              icon: Icons.description_outlined,
              label: file.name,
              onTap: () => Navigator.of(context).pop(file),
            ),
      ],
    );
  }
}
