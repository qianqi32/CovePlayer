part of 'mpv_video.dart';

extension _MpvOptions on _MpvVideoState {
  Future<MpvNativeOptionsResult> _queueNativeOptions(
    Future<MpvNativeOptionsResult> Function() apply,
  ) {
    final next = _nativeOptionsUpdate.then((_) async {
      final opening = _openingMedia;
      if (opening != null) {
        try {
          await opening;
        } on Object {
          // Opening failures are reported by the playback path.
        }
      }
      if (_disposed) throw StateError('MPV player has been disposed');
      final verificationRequested = !widget.ignoreInvalidCertificates;
      final result = await apply();
      if (!_disposed) {
        _tlsVerificationApplied =
            verificationRequested &&
            !result.optionIssues.contains(MpvNativeOptionIssue.tlsVerification);
      }
      return result;
    });
    _nativeOptionsUpdate = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  bool _tlsVerificationRejected(MpvNativeOptionsResult result) =>
      !kIsWeb &&
      !widget.ignoreInvalidCertificates &&
      result.optionIssues.contains(MpvNativeOptionIssue.tlsVerification);

  Future<void> _applyMusicSound() async {
    if (_disposed) return;
    if (_musicSoundFilterApplied) {
      try {
        await runMpvCommand(_player, const [
          'af',
          'remove',
          '@cove_music_sound',
        ], throwOnError: true);
        _musicSoundFilterApplied = false;
      } on Object catch (error) {
        _reportMusicSoundUnavailable(error);
        return;
      }
    }
    if (!widget.isMusic) return;
    try {
      _musicSoundFilterApplied = await applyMpvMusicSound(
        _player,
        widget.musicSoundPreferences,
        removeExisting: false,
      );
    } on Object catch (error) {
      _reportMusicSoundUnavailable(error);
    }
  }

  void _reportMusicSoundUnavailable(Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_music_sound_unavailable',
      fields: {
        'filter_may_remain': _musicSoundFilterApplied,
        'error_type': error.runtimeType.toString(),
      },
    );
    if (mounted) widget.onMusicSoundUnavailable();
  }

  Future<void> _applyVideoAudioMode() async {
    if (_disposed) return;
    final mode = widget.isMusic
        ? VideoAudioMode.original
        : widget.videoAudioMode;
    final removeExisting = _videoAudioFilterApplied;
    if (removeExisting) {
      try {
        await runMpvCommand(_player, const [
          'af',
          'remove',
          '@cove_video_audio',
        ], throwOnError: true);
        _videoAudioFilterApplied = false;
      } on Object catch (error) {
        _reportVideoAudioModeUnavailable(mode, error);
        return;
      }
    }
    if (mode == VideoAudioMode.original) return;
    try {
      _videoAudioFilterApplied = await applyMpvVideoAudioMode(
        _player,
        mode,
        removeExisting: false,
      );
    } on Object catch (error) {
      _videoAudioFilterApplied = false;
      _reportVideoAudioModeUnavailable(mode, error);
    }
  }

  void _reportVideoAudioModeUnavailable(VideoAudioMode mode, Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_video_audio_mode_unavailable',
      fields: {
        'mode': mode.name,
        'filter_may_remain': _videoAudioFilterApplied,
        'error_type': error.runtimeType.toString(),
      },
    );
    if (mounted) widget.onVideoAudioModeUnavailable();
  }

  Future<void> _applyOpeningOptions() async {
    try {
      final optionsGeneration = ++_nativeOptionsGeneration;
      final anime4kPlan = await _queueNativeOptions(
        () => applyMpvNativeOptions(
          _player,
          startupSpeedProfile: widget.startupSpeedProfile,
          simpleStream: widget.simpleStream && !widget.hdr,
          deferPresentation: (apply) => _presentation = apply,
          anime4kMode: widget.anime4kMode,
          customConfiguration: widget.customConfiguration,
          gpuNextEnabled: widget.gpuNextEnabled,
          smoothMotion:
              widget.smoothMotion &&
              !widget.isMusic &&
              !widget.hdr &&
              !_dvSoftwareRetry,
          hdrSubtitleBrightnessEnabled: widget.hdrSubtitleBrightnessEnabled,
          hdrSubtitlePeakNits: widget.hdrSubtitlePeakNits,
          hdrToneMapping: widget.hdrToneMapping,
          hdrTargetPeakNits: widget.hdrTargetPeakNits,
          fastDecodeEnabled: widget.fastDecodeEnabled,
          dolbyVisionFixEnabled: widget.dolbyVisionFixEnabled,
          stretchImageSubtitlesEnabled: widget.stretchImageSubtitlesEnabled,
          bufferPreset: widget.bufferPreset,
          decoderPreference: widget.decoderPreference,
          bufferTimeLimit: widget.bufferTimeLimit,
          bufferByteLimit: widget.bufferByteLimit,
          audioOutputMode: widget.audioOutputMode,
          musicReplayGainMode: widget.musicReplayGainMode,
          subtitleScale: widget.subtitleScale,
          subtitleBold: widget.subtitleBold,
          secondarySubtitleScale: widget.secondarySubtitleScale,
          secondarySubtitlePosition: widget.secondarySubtitlePosition,
          primaryAssOverride: widget.primaryAssOverride,
          secondaryAssOverride: widget.secondaryAssOverride,
          subtitleBottomPadding: widget.subtitleBottomPadding,
          subtitleTopPadding: widget.subtitleTopPadding,
          subtitleBackgroundColor: widget.subtitleBackgroundColor,
          subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
          subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
          subtitleColor: widget.subtitleColor,
          subtitleOpacity: widget.subtitleOpacity,
          subtitleOutlineSize: widget.subtitleOutlineSize,
          subtitleShadowOffset: widget.subtitleShadowOffset,
          subtitleFontPath: widget.subtitleFontPath,
          subtitleFontFamily: widget.subtitleFontFamily,
          ignoreInvalidCertificates: widget.ignoreInvalidCertificates,
        ),
      );
      if (!_disposed &&
          mounted &&
          optionsGeneration == _nativeOptionsGeneration) {
        if (_presentation == null) {
          if (widget.mirror && !kIsWeb) {
            await widget.controller.setMirror(true);
          }
          widget.controller.recordAnime4kPlan(anime4kPlan.anime4kPlan);
          widget.onAnime4kPlan(anime4kPlan.anime4kPlan);
        }
        if (anime4kPlan.hasRejectedConfiguration) {
          _recordRejectedMpvConfiguration(
            anime4kPlan.rejectedConfigurationLines.length,
          );
          if (anime4kPlan.optionIssues.isEmpty ||
              widget.onNativeOptionsWarning == null) {
            widget.onCustomConfigurationRejected(
              anime4kPlan.rejectedConfigurationLines.join('\n'),
            );
          }
        }
        if (anime4kPlan.optionIssues.isNotEmpty) {
          widget.onNativeOptionsWarning?.call(anime4kPlan);
        }
      }
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_native_options_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
      if (!_disposed && mounted) {
        widget.onAnime4kPlan(
          Anime4kPolicy.resolve(
            widget.anime4kMode,
            runtimeIssue: Anime4kRuntimeIssue.nativeApplicationFailed,
          ),
        );
      }
    }
  }

  void _refreshNativeOptions(MpvVideo oldWidget) {
    final optionsGeneration = ++_nativeOptionsGeneration;
    unawaited(
      _queueNativeOptions(
            () => applyMpvNativeOptions(
              _player,
              anime4kMode: oldWidget.anime4kMode != widget.anime4kMode
                  ? widget.anime4kMode
                  : widget.controller.activeAnime4kMode ?? widget.anime4kMode,
              customConfiguration: widget.customConfiguration,
              gpuNextEnabled: widget.gpuNextEnabled,
              smoothMotion:
                  widget.smoothMotion &&
                  !widget.isMusic &&
                  !widget.hdr &&
                  !_dvSoftwareRetry &&
                  _dvProfile == null,
              hdrSubtitleBrightnessEnabled: widget.hdrSubtitleBrightnessEnabled,
              hdrSubtitlePeakNits: widget.hdrSubtitlePeakNits,
              hdrToneMapping: widget.hdrToneMapping,
              hdrTargetPeakNits: widget.hdrTargetPeakNits,
              fastDecodeEnabled: widget.fastDecodeEnabled,
              dolbyVisionFixEnabled: widget.dolbyVisionFixEnabled,
              stretchImageSubtitlesEnabled: widget.stretchImageSubtitlesEnabled,
              bufferPreset: widget.bufferPreset,
              decoderPreference: widget.decoderPreference,
              bufferTimeLimit: widget.bufferTimeLimit,
              bufferByteLimit: widget.bufferByteLimit,
              audioOutputMode: widget.audioOutputMode,
              musicReplayGainMode: widget.musicReplayGainMode,
              subtitleScale: widget.subtitleScale,
              subtitleBold: widget.subtitleBold,
              secondarySubtitleScale: widget.secondarySubtitleScale,
              secondarySubtitlePosition: widget.secondarySubtitlePosition,
              primaryAssOverride: widget.primaryAssOverride,
              secondaryAssOverride: widget.secondaryAssOverride,
              subtitleBottomPadding: widget.subtitleBottomPadding,
              subtitleTopPadding: widget.subtitleTopPadding,
              subtitleBackgroundColor: widget.subtitleBackgroundColor,
              subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
              subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
              subtitleColor: widget.subtitleColor,
              subtitleOpacity: widget.subtitleOpacity,
              subtitleOutlineSize: widget.subtitleOutlineSize,
              subtitleShadowOffset: widget.subtitleShadowOffset,
              subtitleFontPath: widget.subtitleFontPath,
              subtitleFontFamily: widget.subtitleFontFamily,
              ignoreInvalidCertificates: widget.ignoreInvalidCertificates,
              applyCustomConfiguration: false,
              reportReplayGainOffFailure:
                  oldWidget.musicReplayGainMode != widget.musicReplayGainMode,
              coreCapabilities: _coreCapabilities,
            ),
          )
          .then((result) async {
            if (!_disposed &&
                mounted &&
                optionsGeneration == _nativeOptionsGeneration) {
              if (_tlsVerificationRejected(result)) {
                var stopped = true;
                try {
                  await runMpvCommand(_player, const [
                    'stop',
                  ], throwOnError: true);
                } on Object {
                  stopped = false;
                }
                if (!_disposed &&
                    mounted &&
                    optionsGeneration == _nativeOptionsGeneration) {
                  widget.onError(
                    stopped
                        ? MpvNetworkPolicy.tlsStopRequested
                        : MpvNetworkPolicy.tlsStopFailure,
                  );
                }
                return;
              }
              if (widget.mirror && !kIsWeb) {
                await widget.controller.setMirror(true);
              }
              widget.controller.recordAnime4kPlan(result.anime4kPlan);
              widget.onAnime4kPlan(result.anime4kPlan);
              if (result.hasRejectedConfiguration) {
                _recordRejectedMpvConfiguration(
                  result.rejectedConfigurationLines.length,
                );
                if (result.optionIssues.isEmpty ||
                    widget.onNativeOptionsWarning == null) {
                  widget.onCustomConfigurationRejected(
                    result.rejectedConfigurationLines.join('\n'),
                  );
                }
              }
              if (result.optionIssues.isNotEmpty) {
                widget.onNativeOptionsWarning?.call(result);
              }
            }
          })
          .catchError((Object error) {
            RuntimeDiagnosticLog.instance.record(
              level: RuntimeDiagnosticLevel.warning,
              category: RuntimeDiagnosticCategory.playback,
              event: 'mpv_native_options_failed',
              fields: {'error_type': error.runtimeType.toString()},
            );
            if (!_disposed &&
                mounted &&
                optionsGeneration == _nativeOptionsGeneration) {
              widget.onAnime4kPlan(
                Anime4kPolicy.resolve(
                  widget.anime4kMode,
                  runtimeIssue: Anime4kRuntimeIssue.nativeApplicationFailed,
                ),
              );
              widget.onError('MPV 画质设置失败，已尝试恢复播放默认值');
            }
          }),
    );
  }
}
