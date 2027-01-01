part of 'player_page.dart';

class _AutomaticSubtitleDocument {
  const _AutomaticSubtitleDocument(this.subtitle, this.cues);
  final PlayerSubtitle subtitle;
  final List<MediaSubtitleCue> cues;
}

class _AutomaticSubtitleBinding {
  const _AutomaticSubtitleBinding({
    required this.original,
    required this.converted,
    required this.originalTrack,
    required this.direction,
    required this.playbackRun,
    required this.secondary,
    this.nativeId,
  });
  final PlayerSubtitle original;
  final PlayerSubtitle converted;
  final _Track originalTrack;
  final SubtitleChineseConversionPreference direction;
  final int playbackRun;
  final bool secondary;
  final String? nativeId;
}

class _AiTranslationWindow {
  const _AiTranslationWindow(this.start, this.end);

  final Duration start;
  final Duration end;

  bool contains(Duration position) => start <= position && position < end;
}

class _AiTranslationSession {
  _AiTranslationSession({
    required this.cues,
    required this.apiBaseUrl,
    required this.apiKey,
    required this.model,
    required this.targetLanguage,
    required this.bilingual,
    required this.batchSize,
    required this.customPrompt,
    required this.playbackRun,
    required this.itemId,
    required this.previousSubtitleStreamIndex,
    required this.previousSubtitleDisabled,
    required this.previousSubtitleTrack,
  });

  final List<MediaSubtitleCue> cues;
  final abort = Completer<void>();
  late final String cacheTrack = AiSubtitleTranslator.trackKey(cues);
  Duration get lastCueEnd => cues.fold(
    Duration.zero,
    (latest, cue) => cue.end > latest ? cue.end : latest,
  );
  final Uri apiBaseUrl;
  final String apiKey;
  final String model;
  final String targetLanguage;
  final bool bilingual;
  final int batchSize;
  final String customPrompt;
  int playbackRun;
  final String itemId;
  final int? previousSubtitleStreamIndex;
  final bool previousSubtitleDisabled;
  final _Track? previousSubtitleTrack;
  final List<_AiTranslationWindow> windows = [];
  final Map<MediaSubtitleCue, MediaSubtitleCue> translated = {};
  bool active = false;
  bool busy = false;
  bool failed = false;

  bool matches(AppPreferences preferences) =>
      preferences.aiSubtitleApiBaseUrl == apiBaseUrl.toString() &&
      preferences.aiSubtitleApiKey == apiKey &&
      preferences.aiSubtitleModel == model &&
      preferences.aiSubtitleTargetLanguage == targetLanguage &&
      preferences.aiSubtitleBilingual == bilingual &&
      preferences.aiSubtitleBatchSize == batchSize &&
      preferences.aiSubtitleCustomPrompt == customPrompt;
}

extension _PlayerPageSubtitleActions on _PlayerPageState {
  void _resetAutomaticSubtitleSession() {
    if (_automaticSubtitleCacheRun == _playbackRuns.run) return;
    final previousOwner = _automaticSubtitleCacheOwner;
    final generatedUris = _automaticSubtitleBindings.values
        .map((binding) => binding.converted.url)
        .toSet();
    if (generatedUris.isNotEmpty) {
      _source = _source.copyWith(
        externalSubtitles: _source.externalSubtitles
            .where((subtitle) => !generatedUris.contains(subtitle.url))
            .toList(),
      );
    }
    _automaticSubtitleCacheOwner = Object();
    _automaticSubtitleCacheRun = _playbackRuns.run;
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleOriginalPrimary = null;
    _automaticSubtitleOriginalSecondary = null;
    _automaticPrimaryPendingSelection = null;
    _automaticPrimaryRestoring = false;
    _automaticSubtitleAttempts.clear();
    _automaticSubtitleBindings.clear();
    if (_automaticSubtitleCommitting.contains('primary')) {
      _subtitleOperationGeneration++;
      _subtitleOperationInProgress = false;
    }
    _automaticSubtitleCommitting.clear();
    AutomaticSubtitleCache.shared.release(previousOwner);
  }

  bool _sameAutomaticSubtitleTrack(_Track left, _Track right) {
    if (identical(left, right)) return true;
    if (_usesMpv && left.id != null && right.id != null) {
      final leftUri = _mpvController.externalSubtitleUriForId(left.id);
      final rightUri = _mpvController.externalSubtitleUriForId(right.id);
      if (leftUri != null && rightUri != null) return leftUri == rightUri;
    }
    if (left.id != null && right.id != null) return left.id == right.id;
    if (left.streamIndex != null && right.streamIndex != null) {
      return left.streamIndex == right.streamIndex;
    }
    return left.groupIndex != null &&
        left.trackIndex != null &&
        left.groupIndex == right.groupIndex &&
        left.trackIndex == right.trackIndex;
  }

  bool _isAutomaticSubtitleTrack(_Track track) {
    if (_automaticSubtitleBindings[track.label]?.playbackRun ==
        _playbackRuns.run) {
      return true;
    }
    return track.id != null &&
        _automaticSubtitleBindings.values.any(
          (binding) =>
              binding.playbackRun == _playbackRuns.run &&
              binding.nativeId == track.id,
        );
  }

  PlayerSubtitle? _automaticSubtitleSourceForTrack(_Track track) {
    if (_isAutomaticSubtitleTrack(track)) return null;
    final id = track.id;
    if (id != null && id.startsWith('sidecar-') && !_usesNativeVideo) {
      final index = int.tryParse(id.substring('sidecar-'.length));
      final sidecars = _source.externalSubtitles
          .where((entry) => !entry.isVobSubSidecar)
          .toList();
      if (index != null && index >= 0 && index < sidecars.length) {
        return sidecars[index];
      }
    }
    if (id != null && id.startsWith('external-') && _usesMdk) {
      final index = int.tryParse(id.substring('external-'.length));
      if (index != null &&
          index >= 0 &&
          index < _source.externalSubtitles.length) {
        return _source.externalSubtitles[index];
      }
    }
    if (_usesMpv && id != null) {
      final uri = _mpvController.externalSubtitleUriForId(id);
      if (uri != null) {
        final matches = _source.externalSubtitles
            .where((entry) => entry.url == uri)
            .toList();
        if (matches.length == 1) return matches.single;
      }
    }
    final streamIndex = track.streamIndex;
    if (streamIndex != null) {
      final delivery = _target.subtitleDeliveryUrls[streamIndex];
      final stream = _target.subtitleStreams
          .where((entry) => entry.index == streamIndex)
          .firstOrNull;
      if (delivery != null) {
        return PlayerSubtitle(
          url: delivery.url,
          label: delivery.label,
          codec: delivery.codec ?? stream?.codec,
        );
      }
    }
    if (_isServerPlayback &&
        track.selected &&
        _subtitleTracks.where((entry) => entry.label == track.label).length ==
            1) {
      final matches = _target.subtitleStreams
          .where((entry) => entry.label == track.label)
          .toList();
      if (matches.length == 1) {
        final stream = matches.single;
        final delivery = _target.subtitleDeliveryUrls[stream.index];
        if (delivery != null &&
            _source.externalSubtitles
                .where((entry) => entry.label == track.label)
                .every((entry) => entry.url == delivery.url)) {
          return PlayerSubtitle(
            url: delivery.url,
            label: delivery.label,
            codec: delivery.codec ?? stream.codec,
          );
        }
      }
    }
    return null;
  }

  String? _automaticSubtitleCodec(PlayerSubtitle subtitle) {
    final declared = subtitle.codec?.trim().toLowerCase();
    if (_isAiReadableSubtitle(declared)) return declared;
    if (declared != null && declared.isNotEmpty) return null;
    final name = subtitle.url.pathSegments.lastOrNull ?? '';
    final extension = name.contains('.')
        ? name.split('.').last.toLowerCase()
        : '';
    return _isAiReadableSubtitle(extension) ? extension : null;
  }

  int _nextAutomaticSubtitleGeneration(bool secondary) {
    final abort = secondary
        ? _automaticSecondarySubtitleAbort
        : _automaticPrimarySubtitleAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
    if (secondary) {
      _automaticSecondarySubtitleAbort = null;
      return ++_automaticSecondarySubtitleGeneration;
    }
    _automaticPrimarySubtitleAbort = null;
    return ++_automaticPrimarySubtitleGeneration;
  }

  int _currentAutomaticSubtitleGeneration(bool secondary) => secondary
      ? _automaticSecondarySubtitleGeneration
      : _automaticPrimarySubtitleGeneration;

  void _scheduleAutomaticSubtitleConversion(
    _Track track, {
    required bool secondary,
  }) {
    final preference = widget.preferences.subtitleChineseConversion;
    if (kIsWeb ||
        preference == SubtitleChineseConversionPreference.off ||
        (_usesMpv && _mpvController.preferredExternalSubtitlePending) ||
        _isLeaving ||
        _subtitleOperationInProgress ||
        _aiTranslationSession != null ||
        _isAutomaticSubtitleTrack(track) ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _automaticSubtitleCommitting.isNotEmpty) {
      return;
    }
    final id =
        '${_playbackRuns.run}|${secondary ? 'secondary' : 'primary'}|${track.streamIndex}|${track.id}|${track.groupIndex}|${track.trackIndex}|${track.label}|${preference.name}';
    if (!_automaticSubtitleAttempts.add(id)) return;
    final generation = _nextAutomaticSubtitleGeneration(secondary);
    unawaited(
      _applyAutomaticSubtitleConversion(
        track,
        secondary: secondary,
        preference: preference,
        generation: generation,
      ),
    );
  }

  Future<void> _applyAutomaticSubtitleConversion(
    _Track track, {
    required bool secondary,
    required SubtitleChineseConversionPreference preference,
    required int generation,
  }) async {
    final playback = _playbackRuns.snapshot();
    final cacheOwner = _automaticSubtitleCacheOwner;
    bool ownsSelection() {
      if (!mounted ||
          _isLeaving ||
          !_acceptsPlaybackEvents ||
          !_playbackRuns.isCurrent(playback) ||
          _currentAutomaticSubtitleGeneration(secondary) != generation ||
          widget.preferences.subtitleChineseConversion != preference ||
          (_subtitleOperationInProgress &&
              !_automaticSubtitleCommitting.contains(
                secondary ? 'secondary' : 'primary',
              )) ||
          _aiTranslationSession != null) {
        return false;
      }
      if (secondary && !_usesMpv) {
        final current = _nonMpvSecondaryTrack;
        return current != null && _sameAutomaticSubtitleTrack(current, track);
      }
      return _subtitleTracks.any(
        (current) =>
            _sameAutomaticSubtitleTrack(current, track) &&
            (secondary ? current.secondarySelected : current.selected),
      );
    }

    if (!ownsSelection()) return;
    final burned =
        !secondary &&
        _isServerPlayback &&
        _target.burnedSubtitleStreamIndex(
              _preferredSubtitleStreamIndex,
              _subtitleMode,
              subtitlesDisabled: _subtitleSelectionDisabled,
            ) !=
            null;
    final original = burned ? null : _automaticSubtitleSourceForTrack(track);
    final codec = original == null ? null : _automaticSubtitleCodec(original);
    if (original == null ||
        codec == null ||
        (!secondary &&
            !_usesNativeVideo &&
            (track.id == null ||
                _subtitleTracks.where((entry) => entry.id == track.id).length !=
                    1))) {
      if (mounted && ownsSelection()) {
        showCoveFeedback(
          context,
          context.l10n.text('自动字幕转换不可用，请检查当前字幕'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    final direction =
        preference == SubtitleChineseConversionPreference.simplified
        ? SubtitleChineseConversion.simplified
        : SubtitleChineseConversion.traditional;
    final abort = Completer<void>();
    if (secondary) {
      _automaticSecondarySubtitleAbort = abort;
    } else {
      _automaticPrimarySubtitleAbort = abort;
    }
    final source = AiSubtitleSource();
    String? pendingBindingLabel;
    try {
      final fromServer =
          _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any(
            (entry) => entry.url == original.url,
          );
      final originalText = await source.readTextDocument(
        PlayerSubtitle(url: original.url, label: original.label, codec: codec),
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer
            ? Uri.parse(_serverForTarget(_target).url)
            : _source.url,
        abortTrigger: abort.future,
      );
      if (!ownsSelection()) throw const AiSubtitleException('字幕转换已取消');
      final (convertedText, cues) = await convertAutomaticSubtitle(
        document: originalText,
        codec: codec,
        direction: direction,
        abortTrigger: abort.future,
      );
      if (!ownsSelection()) throw const AiSubtitleException('字幕转换已取消');
      final cached = await AutomaticSubtitleCache.shared.acquire(
        owner: cacheOwner,
        sourceIdentity:
            '${secondary ? 'secondary' : 'primary'}|${original.url}',
        original: originalText,
        converted: convertedText,
        codec: codec,
        direction: direction,
        label: 'CoveAuto',
        isCurrent: ownsSelection,
      );
      final document = _AutomaticSubtitleDocument(cached, cues);
      if (!ownsSelection()) return;
      final existing = _automaticSubtitleBindings.values
          .where(
            (binding) =>
                binding.playbackRun == _playbackRuns.run &&
                binding.secondary == secondary &&
                binding.direction == preference &&
                binding.original.url == original.url &&
                binding.converted.url == document.subtitle.url,
          )
          .firstOrNull;
      var serial = _automaticSubtitleBindings.length + 1;
      String convertedLabel(int number) =>
          context.l10n.format('{label} · {direction}（自动 {number}）', {
            'label': original.label,
            'direction': context.l10n.text(
              direction == SubtitleChineseConversion.simplified ? '简体' : '繁体',
            ),
            'number': number,
          });
      var label = existing?.converted.label ?? convertedLabel(serial);
      while (existing == null &&
          (_subtitleTracks.any((entry) => entry.label == label) ||
              _source.externalSubtitles.any((entry) => entry.label == label))) {
        label = convertedLabel(++serial);
      }
      final converted = PlayerSubtitle(
        url: document.subtitle.url,
        label: label,
        codec: document.subtitle.codec,
        cues: document.cues,
      );
      final nativeId =
          existing?.nativeId ??
          (secondary && !_usesMpv
              ? null
              : _usesMdk
              ? 'cove-auto-$serial'
              : (!_usesNativeVideo
                    ? 'sidecar-${_source.externalSubtitles.where((entry) => !entry.isVobSubSidecar).length}'
                    : null));
      final binding = _AutomaticSubtitleBinding(
        original: original,
        converted: converted,
        originalTrack: track,
        direction: preference,
        playbackRun: _playbackRuns.run,
        secondary: secondary,
        nativeId: nativeId,
      );
      _automaticSubtitleBindings[label] = binding;
      if (!secondary) _automaticPrimaryPendingSelection = binding;
      if (existing == null) pendingBindingLabel = label;
      if (secondary) {
        _automaticSubtitleOriginalSecondary = track;
      } else {
        _automaticSubtitleOriginalPrimary = track;
      }
      _automaticSubtitleCommitting.add(secondary ? 'secondary' : 'primary');
      final operationGeneration = !secondary
          ? ++_subtitleOperationGeneration
          : null;
      if (!secondary) {
        _updatePlayerState(() => _subtitleOperationInProgress = true);
      }
      try {
        if (secondary && !_usesMpv) {
          final cues = document.cues;
          _updatePlayerState(() {
            _nonMpvSecondaryCues = cues;
            _nonMpvSecondaryLongestCue = cues.fold(
              Duration.zero,
              (longest, cue) =>
                  cue.end - cue.start > longest ? cue.end - cue.start : longest,
            );
          });
        } else {
          await _attachAutomaticConvertedSubtitle(
            binding,
            secondary: secondary,
            alreadyAttached: existing != null,
            isCurrent: ownsSelection,
          );
          if (mounted &&
              !_isLeaving &&
              _playbackRuns.isCurrent(playback) &&
              !_source.externalSubtitles.any(
                (entry) => entry.url == converted.url,
              )) {
            _updatePlayerState(() {
              _source = _source.copyWith(
                externalSubtitles: [..._source.externalSubtitles, converted],
              );
            });
          }
        }
      } finally {
        _automaticSubtitleCommitting.remove(
          secondary ? 'secondary' : 'primary',
        );
        if (mounted &&
            operationGeneration != null &&
            operationGeneration == _subtitleOperationGeneration) {
          _updatePlayerState(() => _subtitleOperationInProgress = false);
        }
        if (mounted && !_isLeaving) {
          scheduleMicrotask(_observeAutomaticSubtitleTracks);
        }
      }
      if (!mounted ||
          _isLeaving ||
          !_playbackRuns.isCurrent(playback) ||
          _currentAutomaticSubtitleGeneration(secondary) != generation) {
        return;
      }
    } on Object {
      if (!secondary && _automaticPrimarySubtitleGeneration == generation) {
        _automaticPrimaryPendingSelection = null;
      }
      if (pendingBindingLabel != null) {
        _automaticSubtitleBindings.remove(pendingBindingLabel);
      }
      if (mounted && ownsSelection()) {
        showCoveFeedback(
          context,
          context.l10n.text('自动字幕转换不可用，请检查当前字幕'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } finally {
      if (secondary && identical(_automaticSecondarySubtitleAbort, abort)) {
        _automaticSecondarySubtitleAbort = null;
      } else if (!secondary &&
          identical(_automaticPrimarySubtitleAbort, abort)) {
        _automaticPrimarySubtitleAbort = null;
      }
      source.dispose();
    }
  }

  Future<void> _attachAutomaticConvertedSubtitle(
    _AutomaticSubtitleBinding binding, {
    required bool secondary,
    required bool alreadyAttached,
    required bool Function() isCurrent,
  }) async {
    final subtitle = binding.converted;
    if (_usesMpv) {
      await _mpvController.applyAutomaticSubtitle(
        subtitle,
        secondary: secondary,
        isCurrent: isCurrent,
      );
    } else if (_usesMdk) {
      if (alreadyAttached) {
        await _control('selectTrack', {
          'type': 'subtitle',
          'id': binding.nativeId,
        });
      } else {
        await _control('addSubtitle', {
          'subtitle': subtitle,
          'select': true,
          'id': binding.nativeId,
        });
      }
    } else {
      await _control('addSubtitle', {
        'url': subtitle.url.toString(),
        'label': subtitle.label,
        'codec': subtitle.codec,
        'selectedByDefault': true,
        'automatic': true,
      });
    }
  }

  void _observeAutomaticSubtitleTracks() {
    if (_automaticSubtitleCommitting.isNotEmpty ||
        _subtitleOperationInProgress) {
      return;
    }
    _automaticSubtitleBindings.removeWhere(
      (_, binding) => binding.playbackRun != _playbackRuns.run,
    );
    final primary = _subtitleTracks
        .where((track) => track.selected)
        .firstOrNull;
    if (_automaticPrimaryRestoring &&
        primary != null &&
        _automaticSubtitleOriginalPrimary != null &&
        _sameAutomaticSubtitleTrack(
          primary,
          _automaticSubtitleOriginalPrimary!,
        )) {
      _automaticPrimaryRestoring = false;
    }
    if (primary != null && _isAutomaticSubtitleTrack(primary)) {
      _automaticPrimaryPendingSelection = null;
    }
    if (primary != null &&
        !_subtitleSelectionDisabled &&
        !_automaticPrimaryRestoring) {
      final desired = _automaticSubtitleOriginalPrimary;
      if (desired == null ||
          _isAutomaticSubtitleTrack(primary) ||
          _sameAutomaticSubtitleTrack(desired, primary)) {
        _scheduleAutomaticSubtitleConversion(
          desired != null && _sameAutomaticSubtitleTrack(desired, primary)
              ? desired
              : primary,
          secondary: false,
        );
      }
    }
    if (_usesMpv) {
      final secondary = _subtitleTracks
          .where((track) => track.secondarySelected)
          .firstOrNull;
      if (secondary != null) {
        final desired = _automaticSubtitleOriginalSecondary;
        if (desired == null ||
            _isAutomaticSubtitleTrack(secondary) ||
            _sameAutomaticSubtitleTrack(desired, secondary)) {
          _scheduleAutomaticSubtitleConversion(
            desired != null && _sameAutomaticSubtitleTrack(desired, secondary)
                ? desired
                : secondary,
            secondary: true,
          );
        }
      }
    } else if (_nonMpvSecondaryTrack case final secondary?) {
      _scheduleAutomaticSubtitleConversion(secondary, secondary: true);
    }
  }

  void _cancelPendingAutomaticSubtitleSelection({
    bool restore = false,
    _AutomaticSubtitleBinding? activeBinding,
  }) {
    final binding = _automaticPrimaryPendingSelection ?? activeBinding;
    if (binding == null) return;
    _automaticPrimaryPendingSelection = null;
    if (!_usesNativeVideo && _isAndroid) {
      _automaticPrimaryRestoring = restore;
      unawaited(
        Media3Video.control
            .invokeMethod<bool>('cancelPendingSubtitleSelection', {
              'sessionId': _media3SessionId,
              'restore': restore,
              'restoreTrackId': binding.originalTrack.id,
            })
            .then<void>((_) {}, onError: (Object _) {}),
      );
    }
  }

  void _onAutomaticSubtitlePreferenceChanged() {
    final primary = _subtitleTracks
        .where((track) => track.selected)
        .firstOrNull;
    final activeBinding = primary == null
        ? null
        : _automaticSubtitleBindings[primary.label];
    final wasPending = _automaticPrimaryPendingSelection != null;
    final restoringMedia3 =
        !_usesNativeVideo && (wasPending || activeBinding != null);
    _cancelPendingAutomaticSubtitleSelection(
      restore: true,
      activeBinding: activeBinding,
    );
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleAttempts.clear();
    if (restoringMedia3) {
      final original =
          activeBinding?.originalTrack ?? _automaticSubtitleOriginalPrimary;
      _automaticSubtitleOriginalPrimary = original;
      if (original?.id == null && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } else if (wasPending ||
        (primary != null && _isAutomaticSubtitleTrack(primary))) {
      final binding = primary == null
          ? null
          : _automaticSubtitleBindings[primary.label];
      final original =
          binding?.originalTrack ?? _automaticSubtitleOriginalPrimary;
      final current = original == null
          ? null
          : _subtitleTracksForPicker
                .where((track) => _sameAutomaticSubtitleTrack(track, original))
                .firstOrNull;
      if (current != null) {
        _selectTrack('subtitle', current, revealControls: false);
      } else {
        _selectTrack('subtitle', null, revealControls: false);
        if (mounted) {
          showCoveFeedback(
            context,
            context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      }
    }
    if (_usesMpv && _automaticSubtitleOriginalSecondary != null) {
      final original = _automaticSubtitleOriginalSecondary!;
      final current = _subtitleTracksForPicker
          .where((track) => _sameAutomaticSubtitleTrack(track, original))
          .firstOrNull;
      if (current != null) {
        _selectTrack('secondarySubtitle', current, revealControls: false);
      } else {
        _selectTrack('secondarySubtitle', null, revealControls: false);
        if (mounted) {
          showCoveFeedback(
            context,
            context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
      }
    } else if (!_usesMpv) {
      final secondary = _nonMpvSecondaryTrack;
      if (secondary != null) {
        unawaited(
          _selectNonMpvSecondarySubtitle(
            secondary,
            remember: false,
          ).whenComplete(() {
            if (mounted && !_isLeaving) _observeAutomaticSubtitleTracks();
          }),
        );
        return;
      }
    }
    _observeAutomaticSubtitleTracks();
  }

  Future<void> _recognizeSpeech() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (!_usesMpv) {
      showCoveFeedback(
        context,
        '语音识别需要准确读取当前音轨，请先切换 MPV 内核',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final settings = widget.preferences;
    if (!settings.hasAiSpeechApiKey) {
      showCoveFeedback(
        context,
        '请先在设置中配置 AI 语音识别服务',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final translateAfterRecognition =
        settings.aiSpeechTranslateAfterRecognition;
    if (translateAfterRecognition && !settings.hasAiSubtitleApiKey) {
      showCoveFeedback(
        context,
        '请先配置 AI 翻译服务，或关闭识别后翻译',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    if (_source.offlineOnly &&
        (_source.url.scheme == 'http' || _source.url.scheme == 'https')) {
      showCoveFeedback(
        context,
        '当前离线缓存无法作为语音识别音源',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final start = _position;
    final confirmedRun = _playbackRuns.run;
    final apiBaseUrl = settings.aiSpeechApiBaseUrl;
    final apiKey = settings.aiSpeechApiKey;
    final model = settings.aiSpeechModel;
    final language = settings.aiSpeechLanguage;
    final audioTrackId = _audioTracks
        .where((track) => track.selected)
        .firstOrNull
        ?.id;
    if (audioTrackId == null && _audioTracks.isNotEmpty) {
      showCoveFeedback(
        context,
        '无法确认当前音轨，请重新选择后再识别',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final requestedEnd = start + const Duration(minutes: 5);
    final end = _duration > start && _duration < requestedEnd
        ? _duration
        : requestedEnd;
    if (end - start < const Duration(seconds: 2)) {
      showCoveFeedback(context, '剩余播放时间不足以识别对白');
      return;
    }
    final confirmed = await showCoveDialog<bool>(
      _playerModalContext,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => CoveDialog(
        title: const Text('识别当前对白'),
        content: Text(
          '将重新读取当前媒体${audioTrackId == null ? '默认音轨' : '所选音轨'}从当前位置起 ${(end - start).inSeconds} 秒'
          '（最多 ${((end - start).inSeconds / 30).ceil()} 段），并发送到 '
          '${Uri.parse(apiBaseUrl).host}。'
          '服务商可能产生费用，也会增加流量。'
          '${translateAfterRecognition ? '识别后还会将字幕发送到 ${Uri.parse(settings.aiSubtitleApiBaseUrl).host} 翻译，可能额外计费。' : ''}'
          '若服务只返回文本而没有时间戳，字幕将按每段音频显示，无法逐句对齐。',
        ),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          CoveDialogAction(
            label: '开始识别',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        _isLeaving ||
        confirmedRun != _playbackRuns.run) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      bool recognitionIsCurrent() =>
          _ownsSubtitleOperation(generation, playbackRun) &&
          settings.aiSpeechApiBaseUrl == apiBaseUrl &&
          settings.aiSpeechApiKey == apiKey &&
          settings.aiSpeechModel == model &&
          settings.aiSpeechLanguage == language &&
          settings.aiSpeechTranslateAfterRecognition ==
              translateAfterRecognition &&
          _audioTracks.where((track) => track.selected).firstOrNull?.id ==
              audioTrackId;
      final cues = <MediaSubtitleCue>[];
      for (var cursor = start; cursor < end;) {
        if (!recognitionIsCurrent()) return;
        final chunkEnd = cursor + AiSpeechRecognizer.maximumChunkDuration < end
            ? cursor + AiSpeechRecognizer.maximumChunkDuration
            : end;
        cues.addAll(
          await _aiSpeechRecognizer.recognize(
            mediaUri: _source.url,
            mediaHeaders: _source.requestHeaders,
            start: cursor,
            end: chunkEnd,
            apiBaseUrl: Uri.parse(apiBaseUrl),
            apiKey: apiKey,
            model: model,
            audioTrackId: audioTrackId,
            language: language.isEmpty ? null : language,
            isCurrent: recognitionIsCurrent,
          ),
        );
        cursor = chunkEnd;
      }
      if (!recognitionIsCurrent()) return;
      var outputCues = List<MediaSubtitleCue>.unmodifiable(cues);
      String? translationFailure;
      if (translateAfterRecognition && outputCues.isNotEmpty) {
        try {
          outputCues = await _aiSubtitleTranslator.translate(
            cues: outputCues,
            apiBaseUrl: Uri.parse(settings.aiSubtitleApiBaseUrl),
            apiKey: settings.aiSubtitleApiKey,
            model: settings.aiSubtitleModel,
            targetLanguage: settings.aiSubtitleTargetLanguage,
            bilingual: settings.aiSubtitleBilingual,
            batchSize: settings.aiSubtitleBatchSize,
            customPrompt: settings.aiSubtitleCustomPrompt,
            isCurrent: recognitionIsCurrent,
            onUsage: _recordAiUsage,
          );
        } on AiSubtitleException catch (error) {
          translationFailure = error.message;
        } on Object {
          translationFailure = '无法完成翻译请求';
        }
      }
      if (!recognitionIsCurrent()) return;
      final subtitle = await _aiSubtitleSource.createSubtitle(
        outputCues,
        label:
            '${translationFailure == null && translateAfterRecognition ? 'AI 识别翻译' : 'AI 识别'} · ${start.inMinutes} 分钟',
      );
      if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      final attached = await _attachExternalSubtitle(
        subtitle,
        select: true,
        successMessage: translationFailure == null && translateAfterRecognition
            ? 'AI 识别与翻译字幕已应用'
            : 'AI 识别字幕已应用',
        operationGeneration: generation,
      );
      if (attached && translationFailure != null && mounted) {
        showCoveFeedback(
          context,
          '翻译失败，已保留识别字幕：$translationFailure',
          severity: CoveFeedbackSeverity.warning,
        );
      }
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
          'AI 语音识别失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }
}
