part of 'player_page.dart';

extension _PlayerPageSubtitleTranslation on _PlayerPageState {
  Future<void> _translateSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (_aiTranslationSession?.active == true) {
      _stopAiTranslation(restoreTrack: true);
      return;
    }
    final settings = widget.preferences;
    final api = Uri.tryParse(settings.aiSubtitleApiBaseUrl);
    if (!settings.isAiSubtitleConfigured ||
        !AiSubtitleTranslator.isValidApiBaseUrl(api)) {
      showCoveFeedback(
        context,
        '请先在设置中配置 AI 字幕翻译服务',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final candidates = _readableTranslationCandidates();
    if (candidates.isEmpty) {
      showCoveFeedback(
        context,
        '当前没有可读取的文本字幕',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: '选择要翻译的字幕',
            value:
                candidates
                    .where((entry) => entry.selectedByDefault)
                    .firstOrNull ??
                candidates.first,
            choices: [
              for (final subtitle in candidates)
                CoveChoiceOption(value: subtitle, label: subtitle.label),
            ],
          );
    if (selected == null || !mounted) return;
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final fromServer =
          _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any(
            (delivery) => delivery.url == selected.url,
          );
      final cues = await _aiSubtitleSource.loadCues(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer
            ? Uri.parse(_serverForTarget(_target).url)
            : _source.url,
      );
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) return;
      if (cues.isEmpty) {
        throw const AiSubtitleException('当前字幕没有可翻译的文本');
      }
      if (!await _confirmAiTranslationCost(
            settings: settings,
            api: api!,
            title: '开启滚动翻译',
            message:
                '从当前位置起每次翻译约 5 分钟，播放或跳播到未翻译区间时继续请求，'
                '最多涉及 ${cues.length} 条字幕。请求发送到 ${api.host}，服务商可能持续计费。',
          ) ||
          !_ownsSubtitleOperation(generation, playbackRun)) {
        return;
      }
      final session = _AiTranslationSession(
        cues: cues,
        apiBaseUrl: Uri.parse(settings.aiSubtitleApiBaseUrl),
        apiKey: settings.aiSubtitleApiKey,
        model: settings.aiSubtitleModel,
        targetLanguage: settings.aiSubtitleTargetLanguage,
        bilingual: settings.aiSubtitleBilingual,
        batchSize: settings.aiSubtitleBatchSize,
        customPrompt: settings.aiSubtitleCustomPrompt,
        playbackRun: playbackRun,
        itemId: _target.itemId,
        previousSubtitleStreamIndex: _preferredSubtitleStreamIndex,
        previousSubtitleDisabled: _subtitleSelectionDisabled,
        previousSubtitleTrack: _subtitleTracks
            .where((track) => track.selected)
            .firstOrNull,
      );
      _aiTranslationSession = session;
      await _translateAiWindow(session, _position);
      if (!_ownsAiTranslation(session) || session.failed) return;
      await _loadFlutterSubtitleFont();
      if (!await _disableSourceSubtitlesForAi(session)) return;
      if (!_ownsAiTranslation(session)) return;
      _updatePlayerState(() => session.active = true);
      if (!mounted) return;
      showCoveFeedback(
        context,
        'AI 滚动翻译已开启',
        severity: CoveFeedbackSeverity.success,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          'AI 字幕翻译失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (_aiTranslationSession case final session?
          when !session.active && session.failed) {
        _aiTranslationSession = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _translateWholeSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (_aiTranslationSession != null) {
      showCoveFeedback(context, context.l10n.text('请先关闭滚动翻译'));
      return;
    }
    final settings = widget.preferences;
    if (!settings.isAiSubtitleConfigured) {
      showCoveFeedback(
        context,
        context.l10n.text('请先在设置中配置 AI 字幕翻译服务'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final candidates = _readableTranslationCandidates();
    if (candidates.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前没有可读取的文本字幕'));
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: context.l10n.text('选择要翻译的字幕'),
            value:
                candidates
                    .where((entry) => entry.selectedByDefault)
                    .firstOrNull ??
                candidates.first,
            choices: [
              for (final subtitle in candidates)
                CoveChoiceOption(value: subtitle, label: subtitle.label),
            ],
          );
    if (selected == null ||
        !mounted ||
        _isLeaving ||
        _subtitleOperationInProgress ||
        initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final base = settings.aiSubtitleApiBaseUrl;
    final apiKey = settings.aiSubtitleApiKey;
    final model = settings.aiSubtitleModel;
    final language = settings.aiSubtitleTargetLanguage;
    final bilingual = settings.aiSubtitleBilingual;
    final batchSize = settings.aiSubtitleBatchSize;
    final prompt = settings.aiSubtitleCustomPrompt;
    final api = Uri.tryParse(base);
    if (!AiSubtitleTranslator.isValidApiBaseUrl(api) ||
        (AiSubtitleTranslator.requiresApiKey(api!) && apiKey.trim().isEmpty) ||
        model.trim().isEmpty) {
      showCoveFeedback(context, context.l10n.text('请先配置有效的 AI 翻译服务'));
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final abort = Completer<void>();
    final source = AiSubtitleSource();
    final translator = AiSubtitleTranslator();
    _wholeSubtitleAbort = abort;
    bool ownsOperation() =>
        mounted &&
        !_isLeaving &&
        !abort.isCompleted &&
        generation == _subtitleOperationGeneration &&
        _playbackRuns.isCurrent(playback) &&
        settings.aiSubtitleApiBaseUrl == base &&
        settings.aiSubtitleApiKey == apiKey &&
        settings.aiSubtitleModel == model &&
        settings.aiSubtitleTargetLanguage == language &&
        settings.aiSubtitleBilingual == bilingual &&
        settings.aiSubtitleBatchSize == batchSize &&
        settings.aiSubtitleCustomPrompt == prompt;
    _wholeSubtitleStillCurrent = ownsOperation;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    Future<void>? dialog;
    NavigatorState? dialogNavigator;
    Route<dynamic>? dialogRoute;
    ValueNotifier<({int processed, int total})>? progress;
    try {
      final fromServer =
          _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any(
            (entry) => entry.url == selected.url,
          );
      final cues = await source.loadCompleteCues(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer
            ? Uri.parse(_serverForTarget(_target).url)
            : _source.url,
        abortTrigger: abort.future,
      );
      if (!mounted || !ownsOperation()) return;
      final uniqueCount = cues.map((cue) => cue.text.trim()).toSet().length;
      if (!await _confirmAiTranslationCost(
            settings: settings,
            api: api,
            title: context.l10n.text('整轨翻译并保存'),
            message: context.l10n.format(
              '将向 {host} 发送 {count} 条字幕（{unique} 条不同文本），使用模型 {model} 翻译为 {language}。字幕内容会交给该服务商，可能产生费用；取消后已发送的请求仍可能计费。结果另存为 SRT，原字幕不会修改，ASS 等格式的样式将不保留。',
              {
                'host': api.host,
                'count': cues.length,
                'unique': uniqueCount,
                'model': model,
                'language': language,
              },
            ),
          ) ||
          !mounted ||
          !ownsOperation()) {
        return;
      }
      progress = ValueNotifier((processed: 0, total: cues.length));
      final activeProgress = progress;
      final ready = Completer<void>();
      dialog = showCoveDialog<void>(
        _playerModalContext,
        interfaceStyle: _playerModalStyle(context),
        barrierDismissible: false,
        builder: (dialogContext) {
          dialogNavigator = Navigator.of(dialogContext);
          dialogRoute = ModalRoute.of(dialogContext);
          if (!ready.isCompleted) ready.complete();
          return ValueListenableBuilder<({int processed, int total})>(
            valueListenable: activeProgress,
            builder: (dialogContext, value, _) => CoveDialog(
              title: Text(dialogContext.l10n.text('正在整轨翻译')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: value.total == 0
                        ? null
                        : value.processed / value.total,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    dialogContext.l10n.format('已处理 {done} / {total} 条字幕', {
                      'done': value.processed,
                      'total': value.total,
                    }),
                  ),
                ],
              ),
              actions: [
                CoveDialogAction(
                  label: dialogContext.l10n.text('取消'),
                  onPressed: () {
                    if (!abort.isCompleted) abort.complete();
                    Navigator.pop(dialogContext);
                  },
                ),
              ],
            ),
          );
        },
      );
      unawaited(
        dialog.then<void>((_) {
          if (!abort.isCompleted) abort.complete();
        }),
      );
      await Future.any<void>([ready.future, dialog.then<void>((_) {})]);
      if (!ready.isCompleted || !ownsOperation()) return;
      final translated = <MediaSubtitleCue>[];
      final cacheTrack = _privatePlayback
          ? null
          : AiSubtitleTranslator.trackKey(cues);
      for (
        var start = 0;
        start < cues.length;
        start += AiSubtitleTranslator.maximumCues
      ) {
        if (!ownsOperation()) return;
        final part = cues
            .skip(start)
            .take(AiSubtitleTranslator.maximumCues)
            .toList();
        translated.addAll(
          await translator.translate(
            cues: part,
            cacheTrack: cacheTrack,
            apiBaseUrl: api,
            apiKey: apiKey,
            model: model,
            targetLanguage: language,
            bilingual: bilingual,
            batchSize: batchSize,
            customPrompt: prompt,
            isCurrent: ownsOperation,
            abortTrigger: abort.future,
            onUsage: _recordAiUsage,
            onProgress: (done, _) {
              if (ownsOperation()) {
                activeProgress.value = (
                  processed: start + done,
                  total: cues.length,
                );
              }
            },
          ),
        );
      }
      if (!ownsOperation() || translated.length != cues.length) return;
      final savedSubtitle = await source.saveTranslatedSubtitle(
        translated,
        isCurrent: ownsOperation,
        abortTrigger: abort.future,
      );
      if (!mounted || !ownsOperation()) return;
      await _attachExternalSubtitle(
        savedSubtitle,
        select: true,
        successMessage: '翻译字幕已保存并自动加载',
        operationGeneration: generation,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && ownsOperation()) {
        showCoveFeedback(
          context,
          context.l10n.text('整轨字幕翻译失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && navigator != null && route.isActive) {
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }
      if (dialog != null) await dialog;
      progress?.dispose();
      source.dispose();
      translator.dispose();
      if (identical(_wholeSubtitleAbort, abort)) {
        _wholeSubtitleAbort = null;
        _wholeSubtitleStillCurrent = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _convertChineseSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final candidates = _readableTranslationCandidates(includeGenerated: true);
    if (candidates.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前没有可读取的文本字幕'));
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: context.l10n.text('选择要转换的字幕'),
            value:
                candidates
                    .where((entry) => entry.selectedByDefault)
                    .firstOrNull ??
                candidates.first,
            choices: [
              for (final subtitle in candidates)
                CoveChoiceOption(value: subtitle, label: subtitle.label),
            ],
          );
    if (selected == null ||
        !mounted ||
        _isLeaving ||
        _subtitleOperationInProgress ||
        initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final direction = await showCoveChoiceDialog<SubtitleChineseConversion>(
      context,
      title: context.l10n.text('字幕简繁转换'),
      subtitle: context.l10n.text(
        '仅支持可读取的 UTF-8 SRT、VTT、ASS 和 SSA；原文件不变，样式显示取决于播放器。',
      ),
      value: null,
      choices: [
        CoveChoiceOption(
          value: SubtitleChineseConversion.simplified,
          label: context.l10n.text('转换为简体'),
        ),
        CoveChoiceOption(
          value: SubtitleChineseConversion.traditional,
          label: context.l10n.text('转换为繁体'),
        ),
      ],
    );
    if (direction == null ||
        !mounted ||
        _isLeaving ||
        _subtitleOperationInProgress ||
        initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final abort = Completer<void>();
    final source = AiSubtitleSource();
    _wholeSubtitleAbort = abort;
    bool ownsOperation() =>
        mounted &&
        !_isLeaving &&
        !abort.isCompleted &&
        generation == _subtitleOperationGeneration &&
        _playbackRuns.isCurrent(playback);
    _wholeSubtitleStillCurrent = ownsOperation;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final fromServer =
          _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any(
            (entry) => entry.url == selected.url,
          );
      final document = await source.readTextDocument(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer
            ? Uri.parse(_serverForTarget(_target).url)
            : _source.url,
        abortTrigger: abort.future,
      );
      if (!ownsOperation()) return;
      final converted = await Future.any<String>([
        compute(convertChineseSubtitleTask, (
          document,
          selected.codec!,
          direction,
        )).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw const AiSubtitleException('字幕转换超时'),
        ),
        abort.future.then<String>(
          (_) => throw const AiSubtitleException('字幕转换已取消'),
        ),
      ]);
      if (!ownsOperation()) return;
      final savedSubtitle = await source.saveConvertedSubtitle(
        converted,
        codec: selected.codec!,
        simplified: direction == SubtitleChineseConversion.simplified,
        isCurrent: ownsOperation,
      );
      if (!mounted || !ownsOperation()) return;
      await _attachExternalSubtitle(
        savedSubtitle,
        select: true,
        successMessage: '简繁转换完成并已自动加载',
        operationGeneration: generation,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on FormatException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && ownsOperation()) {
        showCoveFeedback(
          context,
          context.l10n.text('字幕简繁转换失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      source.dispose();
      if (identical(_wholeSubtitleAbort, abort)) {
        _wholeSubtitleAbort = null;
        _wholeSubtitleStillCurrent = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _showSavedTranslatedSubtitles() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final source = AiSubtitleSource();
    try {
      final lists = await Future.wait([
        source.savedSubtitles(),
        source.convertedSubtitles(),
      ]);
      final subtitles = lists.expand((entries) => entries).toList();
      if (!mounted ||
          _isLeaving ||
          !_playbackRuns.isCurrent(playback) ||
          initialGeneration != _subtitleOperationGeneration) {
        return;
      }
      if (subtitles.isEmpty) {
        showCoveFeedback(context, context.l10n.text('没有已保存的字幕'));
        return;
      }
      final selected = await showCoveChoiceDialog<PlayerSubtitle>(
        context,
        title: context.l10n.text('已保存的字幕'),
        subtitle: context.l10n.text('请选择与当前媒体对应的字幕'),
        value: null,
        choices: [
          for (final subtitle in subtitles)
            CoveChoiceOption(value: subtitle, label: subtitle.label),
        ],
      );
      if (selected == null ||
          !mounted ||
          _isLeaving ||
          _subtitleOperationInProgress ||
          initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playback)) {
        return;
      }
      final selectPrimary = await showCoveChoiceDialog<bool>(
        context,
        title: context.l10n.text('选择字幕使用方式'),
        value: null,
        choices: [
          CoveChoiceOption(value: true, label: context.l10n.text('加载为主字幕')),
          CoveChoiceOption(
            value: false,
            label: context.l10n.text('添加到列表以选择副字幕'),
          ),
        ],
      );
      if (selectPrimary == null ||
          !mounted ||
          _isLeaving ||
          _subtitleOperationInProgress ||
          initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playback)) {
        return;
      }
      if (selectPrimary &&
          _isServerPlayback &&
          _target.burnedSubtitleStreamIndex(
                _preferredSubtitleStreamIndex,
                _subtitleMode,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ) !=
              null) {
        showCoveFeedback(
          context,
          context.l10n.text('当前为烧录字幕，请先关闭烧录后再加载主字幕'),
          severity: CoveFeedbackSeverity.warning,
        );
        return;
      }
      if (selectPrimary && _aiTranslationSession != null) _stopAiTranslation();
      await _attachExternalSubtitle(
        selected,
        select: selectPrimary,
        successMessage: selectPrimary ? '字幕已交给播放器加载' : '字幕已添加，请在副字幕中选择',
      );
    } on Object {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playback)) {
        showCoveFeedback(
          context,
          context.l10n.text('无法读取已保存的字幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      source.dispose();
    }
  }

  bool _ownsAiTranslation(_AiTranslationSession session) =>
      mounted &&
      !_isLeaving &&
      identical(_aiTranslationSession, session) &&
      session.playbackRun == _playbackRuns.run &&
      session.matches(widget.preferences);

  Future<void> _recordAiUsage(int tokens) async {
    try {
      await widget.preferences.addAiSubtitleUsage(tokens);
    } on Object {
      if (mounted && !_aiUsageWarningShown) {
        _aiUsageWarningShown = true;
        showCoveFeedback(
          context,
          '翻译已返回，但无法保存本机用量',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  Future<void> _loadFlutterSubtitleFont() async {
    final path = widget.preferences.subtitleFontPath;
    try {
      final loaded = await SubtitleFontRuntime.load(path);
      if (mounted && widget.preferences.subtitleFontPath == path) {
        _updatePlayerState(() => _flutterSubtitleFontLoaded = loaded);
      }
      if (mounted &&
          widget.preferences.subtitleFontPath == path &&
          path != null &&
          !loaded) {
        showCoveFeedback(
          context,
          '无法读取自定义字幕字体，已使用内置字体',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on Object {
      if (mounted) {
        if (widget.preferences.subtitleFontPath != path) return;
        if (_flutterSubtitleFontLoaded) {
          _updatePlayerState(() => _flutterSubtitleFontLoaded = false);
        }
        showCoveFeedback(
          context,
          '无法读取自定义字幕字体，已使用内置字体',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _updateAiTranslation(Duration position) {
    final session = _aiTranslationSession;
    if (session == null || !session.active) return;
    if (!_ownsAiTranslation(session)) {
      _stopAiTranslation();
      return;
    }
    if (session.busy || session.failed) return;
    final lastCueEnd = session.lastCueEnd;
    if (position >= lastCueEnd) return;
    final current = session.windows
        .where((window) => window.contains(position))
        .firstOrNull;
    if (current == null) {
      unawaited(_translateAiWindow(session, position));
    } else if (current.end < lastCueEnd &&
        current.end - position <= const Duration(minutes: 1) &&
        !session.windows.any((window) => window.contains(current.end))) {
      unawaited(_translateAiWindow(session, current.end));
    }
  }

  Future<void> _translateAiWindow(
    _AiTranslationSession session,
    Duration start,
  ) async {
    if (!_ownsAiTranslation(session) || session.busy || session.failed) return;
    final end = start + const Duration(minutes: 5);
    final window = _AiTranslationWindow(start, end);
    final selected = session.cues
        .where((cue) => cue.isValid && cue.end > start && cue.start < end)
        .toList(growable: false);
    session.busy = true;
    try {
      final translated = selected.isEmpty
          ? const <MediaSubtitleCue>[]
          : await _aiSubtitleTranslator.translate(
              cues: selected,
              cacheTrack: _privatePlayback ? null : session.cacheTrack,
              apiBaseUrl: session.apiBaseUrl,
              apiKey: session.apiKey,
              model: session.model,
              targetLanguage: session.targetLanguage,
              bilingual: session.bilingual,
              batchSize: session.batchSize,
              customPrompt: session.customPrompt,
              isCurrent: () => _ownsAiTranslation(session),
              abortTrigger: session.abort.future,
              onUsage: _recordAiUsage,
            );
      if (!_ownsAiTranslation(session)) return;
      session.windows.add(window);
      for (var index = 0; index < selected.length; index++) {
        session.translated[selected[index]] = translated[index];
      }
      if (session.active) _updatePlayerState(() {});
    } on AiSubtitleException catch (error) {
      if (mounted && _ownsAiTranslation(session)) {
        session.failed = true;
        if (session.active) _stopAiTranslation(restoreTrack: true);
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && _ownsAiTranslation(session)) {
        session.failed = true;
        if (session.active) _stopAiTranslation(restoreTrack: true);
        showCoveFeedback(
          context,
          'AI 字幕翻译失败，请重新开启',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      session.busy = false;
      if (session.active && _ownsAiTranslation(session)) {
        _updateAiTranslation(_position);
      }
    }
  }

  Future<bool> _disableSourceSubtitlesForAi(
    _AiTranslationSession session,
  ) async {
    if (!_ownsAiTranslation(session)) return false;
    final burned =
        _isServerPlayback &&
        _target.burnedSubtitleStreamIndex(
              _preferredSubtitleStreamIndex,
              _subtitleMode,
              subtitlesDisabled: _subtitleSelectionDisabled,
            ) !=
            null;
    _subtitleSelectionDisabled = true;
    _preferredSubtitleStreamIndex = null;
    _appliedSubtitleLanguage = true;
    try {
      if (burned) {
        final succeeded = await _refreshPlaybackTarget(
          retryReason: '关闭原字幕',
          preserveCurrentOnFailure: true,
        );
        if (!succeeded) {
          throw const AiSubtitleException('无法关闭烧录字幕');
        }
        session.playbackRun = _playbackRuns.run;
      } else {
        await _control(
          'selectTrack',
          _usesNativeVideo
              ? {'type': 'subtitle', 'id': null}
              : {'type': 'subtitle', 'groupIndex': -1, 'trackIndex': -1},
        );
      }
      if (!_ownsAiTranslation(session)) {
        if (mounted && !_isLeaving && _target.itemId == session.itemId) {
          _restoreAiSourceSubtitles(session);
        }
        return false;
      }
      return true;
    } on Object {
      _preferredSubtitleStreamIndex = session.previousSubtitleStreamIndex;
      _subtitleSelectionDisabled = session.previousSubtitleDisabled;
      _appliedSubtitleLanguage = false;
      if (identical(_aiTranslationSession, session)) {
        _aiTranslationSession = null;
      }
      if (mounted) {
        showCoveFeedback(
          context,
          '无法关闭原字幕，翻译未启用',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    }
  }

  void _restoreAiSourceSubtitles(_AiTranslationSession session) {
    if (!mounted || _isLeaving || _target.itemId != session.itemId) return;
    _preferredSubtitleStreamIndex = session.previousSubtitleStreamIndex;
    _subtitleSelectionDisabled = session.previousSubtitleDisabled;
    _appliedSubtitleLanguage = true;
    final previous = session.previousSubtitleTrack;
    final track = _subtitleTracks
        .where(
          (entry) =>
              (previous?.id != null && entry.id == previous!.id) ||
              (session.previousSubtitleStreamIndex != null &&
                  entry.streamIndex == session.previousSubtitleStreamIndex),
        )
        .firstOrNull;
    if (session.previousSubtitleDisabled) {
      _selectTrack('subtitle', null, revealControls: false);
    } else if (track != null) {
      _selectTrack('subtitle', track, revealControls: false);
    } else if (previous != null) {
      showCoveFeedback(
        context,
        '原字幕轨道已不可用，请手动重新选择',
        severity: CoveFeedbackSeverity.warning,
      );
    }
  }

  void _cancelWholeSubtitleTranslation() {
    final abort = _wholeSubtitleAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  void _stopAiTranslation({bool restoreTrack = false}) {
    _cancelWholeSubtitleTranslation();
    final session = _aiTranslationSession;
    if (session == null) return;
    session.abort.complete();
    if (mounted) {
      _updatePlayerState(() => _aiTranslationSession = null);
    } else {
      _aiTranslationSession = null;
    }
    if (!restoreTrack || !session.active || _isLeaving) return;
    _restoreAiSourceSubtitles(session);
    showCoveFeedback(context, 'AI 滚动翻译已关闭');
  }

  bool _isAiReadableSubtitle(String? codec) => const {
    'srt',
    'subrip',
    'vtt',
    'webvtt',
    'ass',
    'ssa',
  }.contains(codec?.trim().toLowerCase());

  List<PlayerSubtitle> _readableTranslationCandidates({
    bool includeGenerated = false,
  }) {
    final candidates = <String, PlayerSubtitle>{};
    for (final subtitle in _source.externalSubtitles) {
      if (_isAiReadableSubtitle(subtitle.codec) &&
          (includeGenerated || !subtitle.label.startsWith('AI 翻译 · '))) {
        candidates[subtitle.url.toString()] = subtitle;
      }
    }
    if (_isServerPlayback) {
      for (final stream in _target.subtitleStreams) {
        final delivery = _target.subtitleDeliveryUrls[stream.index];
        if (delivery == null ||
            !_isAiReadableSubtitle(delivery.codec ?? stream.codec)) {
          continue;
        }
        candidates.putIfAbsent(
          delivery.url.toString(),
          () => PlayerSubtitle(
            url: delivery.url,
            label:
                '${stream.isExternal ? '外挂' : '内嵌'} #${stream.index} · ${stream.label}',
            codec: delivery.codec ?? stream.codec,
            selectedByDefault:
                stream.index == _preferredSubtitleStreamIndex ||
                stream.isDefault,
          ),
        );
      }
    }
    return candidates.values.toList(growable: false);
  }

  Future<bool> _confirmAiTranslationCost({
    required AppPreferences settings,
    required Uri api,
    required String title,
    required String message,
  }) async {
    if (settings.skipAiSubtitleCostWarning ||
        !AiSubtitleTranslator.requiresApiKey(api)) {
      return true;
    }
    var dontAskAgain = false;
    final confirmed = await showCoveDialog<bool>(
      _playerModalContext,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => CoveDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(dialogContext.l10n.text('不再提示')),
                value: dontAskAgain,
                onChanged: (value) =>
                    setDialogState(() => dontAskAgain = value ?? false),
              ),
            ],
          ),
          actions: [
            CoveDialogAction(
              label: dialogContext.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            CoveDialogAction(
              label: dialogContext.l10n.text('开始翻译'),
              tone: CoveButtonTone.filled,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && dontAskAgain) {
      unawaited(settings.setSkipAiSubtitleCostWarning(true));
    }
    return confirmed == true;
  }
}
