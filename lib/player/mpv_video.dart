import 'dart:async';

import 'mpv_dv_render_policy.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../app/device_capabilities.dart';
import '../core/diagnostics/crash_report.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';
import '../core/domain/anime4k_policy.dart';
import '../core/domain/video_audio_processing.dart';
import 'anime4k_apply_failure.dart';
import 'web_playback_policy.dart';
import 'mpv_buffer_policy.dart';
import 'bluray_stream_stub.dart' if (dart.library.io) 'bluray_stream_io.dart';
import 'mpv_core_capabilities.dart';
import 'volume_gain.dart';
import 'mpv_anime4k_assets.dart';
import 'mpv_native_options.dart';
import 'mpv_network_policy.dart';
import 'mpv_signed_url_session.dart';
import 'mpv_online_cache.dart';
import 'mpv_device_compat_policy.dart';
import 'mpv_tls_relay.dart';
import '../core/network/parallel_range_proxy.dart';
import 'player_engine.dart';
import 'playback_video_state.dart';
import 'native_video_controller.dart';
import 'subtitle_layout_policy.dart';
import 'subtitle_playback_policy.dart';
import 'subtitle_font_store.dart';
import 'mpv_stream_recovery.dart';

part 'mpv_video_state.dart';
part 'mpv_video_render.dart';
part 'mpv_video_options.dart';
part 'mpv_video_opening.dart';
part 'mpv_video_diagnostics.dart';
part 'mpv_video_tracks.dart';

class MpvVideoController implements NativeVideoController {
  ValueChanged<int>? onMemoryPressure;
  Player? _player;
  bool _pausedBeforeOpen = false;
  bool get playWhenOpened => !_pausedBeforeOpen;
  final Map<String, PlayerSubtitle> _deferredExternalSubtitles = {};
  final Map<String, String> _deferredSubtitleIdsByUri = {};
  final Map<String, String> _loadedExternalSubtitleIds = {};
  final Set<String> _loadingExternalSubtitleUris = {};
  final Set<String> _loadedExternalAudioUris = {};
  final Set<String> _loadingExternalAudioUris = {};
  String? _secondarySubtitleId;
  MpvCoreCapabilities _coreCapabilities = const MpvCoreCapabilities.unknown();
  Anime4kMode? _activeAnime4kMode;
  bool _dynamicCropEnabled = false;
  Timer? _dynamicCropTimer;
  String? _previousHwdecForCrop;
  String? _lastPendingCrop;
  String? _appliedVideoCrop;
  var _attachmentGeneration = 0;
  var _nextDeferredSubtitleId = 0;
  var _subtitleSelectionRevision = 0;
  var _secondarySubtitleSelectionRevision = 0;
  bool _preferredExternalSubtitlePending = false;
  bool get preferredExternalSubtitlePending =>
      _preferredExternalSubtitlePending;
  VoidCallback? _onTracksChanged;
  VoidCallback? _onSecondarySubtitleChanged;
  Future<void> _subtitleSelectionQueue = Future<void>.value();

  Future<void> _enqueueSubtitleSelection(
    Future<void> Function() action, {
    bool Function()? isCurrent,
  }) {
    final player = _player;
    final generation = _attachmentGeneration;
    final ready = _subtitleSelectionQueue.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then((_) async {
      if (player == null ||
          !identical(_player, player) ||
          generation != _attachmentGeneration ||
          isCurrent?.call() == false) {
        return;
      }
      await action();
    });
    _subtitleSelectionQueue = operation;
    return operation;
  }

  @override
  PlayerCapabilities get capabilities => MpvVideo.capabilities;

  @override
  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  }) {
    return switch (command) {
      PlayerCommand.setSpeed => setRate((arguments['speed'] as num).toDouble()),
      PlayerCommand.setVolume => setVolume(
        (arguments['volume'] as num).toDouble(),
      ),
      PlayerCommand.frameStep => frameStep(
        backward: arguments['backward'] == true,
      ),
      PlayerCommand.selectTrack => _selectTrack(arguments),
      PlayerCommand.addSubtitle => addSubtitle(
        arguments['subtitle'] as PlayerSubtitle,
        select: arguments['select'] == true,
      ),
      PlayerCommand.addExternalAudio => addAudioTrack(
        arguments['track'] as PlayerAudioTrack,
        select: arguments['select'] == true,
      ),
    };
  }

  Anime4kMode? get activeAnime4kMode => _activeAnime4kMode;

  void recordAnime4kPlan(Anime4kPlan plan) {
    _activeAnime4kMode =
        plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
        ? null
        : plan.effectiveMode;
  }

  bool _mirror = false;
  Future<void> setMirror(bool enabled) async {
    final native = _player?.platform;
    if (native is! NativePlayer) throw StateError('MPV 尚未就绪');
    final path = await materializeMirrorShader();
    if (!identical(_player?.platform, native)) return;
    final current = await native.getProperty('glsl-shaders');
    if (current.contains(path) == enabled) {
      _mirror = enabled;
      return;
    }
    await native.command([
      'change-list',
      'glsl-shaders',
      enabled ? 'append' : 'remove',
      path,
    ], throwOnError: true);
    _mirror = enabled;
  }

  Future<Anime4kPlan> applyAnime4kMode(Anime4kMode mode) async {
    final player = _player?.platform;
    if (player is! NativePlayer) throw StateError('MPV 播放器尚未就绪');
    final plan = Anime4kPolicy.resolve(mode);
    try {
      await player.command(const [
        'change-list',
        'glsl-shaders',
        'clr',
        '',
      ], throwOnError: true);
      if (!plan.isEnabled) {
        if (_mirror) await setMirror(true);
        _activeAnime4kMode = Anime4kMode.off;
        return plan;
      }
      for (final asset in plan.shaderAssets) {
        final file = await materializeAnime4kShader(asset);
        await player.command([
          'change-list',
          'glsl-shaders',
          'append',
          file.path,
        ], throwOnError: true);
      }
      if (_mirror) await setMirror(true);
      _activeAnime4kMode = plan.effectiveMode;
      return plan;
    } on Object {
      try {
        await player.command(const [
          'change-list',
          'glsl-shaders',
          'clr',
          '',
        ], throwOnError: true);
        _activeAnime4kMode = Anime4kMode.off;
        throw const Anime4kApplyFailure(cleanupSucceeded: true);
      } on Anime4kApplyFailure {
        rethrow;
      } on Object {
        _activeAnime4kMode = null;
        throw const Anime4kApplyFailure(cleanupSucceeded: false);
      }
    }
  }

  bool get dynamicBlackBarCropEnabled => _dynamicCropEnabled;

  /// Dynamically detects letterbox/pillarbox black bars via libmpv cropdetect
  /// and applies GPU-side `video-crop` while staying compatible with hwdec.
  Future<bool> setDynamicBlackBarCrop(bool enabled) async {
    final player = _player;
    final native = player?.platform;
    if (player == null || native is! NativePlayer) {
      _dynamicCropEnabled = false;
      return false;
    }
    if (enabled == _dynamicCropEnabled &&
        (!enabled || _dynamicCropTimer != null)) {
      return _dynamicCropEnabled;
    }
    if (!enabled) {
      await _teardownDynamicBlackBarCrop(player: player, native: native);
      return false;
    }

    final generation = _attachmentGeneration;
    try {
      final currentHwdec = (await native.getProperty('hwdec')).trim();
      if (!identical(_player, player) || generation != _attachmentGeneration) {
        return false;
      }
      if (currentHwdec.isNotEmpty &&
          currentHwdec != 'no' &&
          !currentHwdec.endsWith('-copy')) {
        _previousHwdecForCrop ??= currentHwdec;
        await native.setProperty('hwdec', 'auto-copy');
      }
      await native.command([
        'vf',
        'add',
        '@cove_cropdetect:lavfi=[cropdetect=limit=24:round=2:reset=0]',
      ], throwOnError: true);
    } on Object {
      await _teardownDynamicBlackBarCrop(player: player, native: native);
      return false;
    }
    if (!identical(_player, player) || generation != _attachmentGeneration) {
      return false;
    }
    _dynamicCropEnabled = true;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = Timer.periodic(
      const Duration(milliseconds: 800),
      (_) => unawaited(_pollDynamicCrop(player, generation)),
    );
    return true;
  }

  Future<void> _selectTrack(Map<String, Object?> arguments) {
    final type = arguments['type'];
    if (type == 'audio') {
      final id = arguments['id'] as String?;
      return id == null ? Future.value() : selectAudio(id);
    }
    if (type == 'secondarySubtitle') {
      return selectSecondarySubtitle(arguments['id'] as String?);
    }
    return selectSubtitle(arguments['id'] as String?);
  }

  void _attach(
    Player player,
    List<PlayerSubtitle> externalSubtitles,
    VoidCallback onTracksChanged, {
    VoidCallback? onSecondarySubtitleChanged,
  }) {
    _attachmentGeneration += 1;
    _player = player;
    _onTracksChanged = onTracksChanged;
    _onSecondarySubtitleChanged = onSecondarySubtitleChanged;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _activeAnime4kMode = null;
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _preferredExternalSubtitlePending = externalSubtitles.any(
      (subtitle) => subtitle.selectedByDefault,
    );
    _updateExternalSubtitles(externalSubtitles);
  }

  void _detach(Player player) {
    if (!identical(_player, player)) return;
    onMemoryPressure = null;
    _attachmentGeneration += 1;
    _pausedBeforeOpen = false;
    _mirror = false;
    _player = null;
    _onTracksChanged = null;
    _onSecondarySubtitleChanged = null;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _preferredExternalSubtitlePending = false;
  }

  void _updateExternalSubtitles(List<PlayerSubtitle> subtitles) {
    final activeUris = subtitles
        .map((subtitle) => subtitle.url.toString())
        .toSet();
    _deferredExternalSubtitles.removeWhere(
      (_, subtitle) => !activeUris.contains(subtitle.url.toString()),
    );
    _deferredSubtitleIdsByUri.removeWhere(
      (uri, _) => !activeUris.contains(uri),
    );
    for (final subtitle in subtitles) {
      final uri = subtitle.url.toString();
      final id = _deferredSubtitleIdsByUri.putIfAbsent(
        uri,
        () => 'cove-external-${_nextDeferredSubtitleId++}',
      );
      _deferredExternalSubtitles[id] = subtitle;
    }
  }

  List<PlaybackVideoTrack> _deferredSubtitleTracks(
    Set<String> nativeIds,
    String selectedId,
  ) => [
    for (final entry in _deferredExternalSubtitles.entries)
      if (!nativeIds.contains(
        _loadedExternalSubtitleIds[entry.value.url.toString()],
      ))
        PlaybackVideoTrack(
          id: entry.key,
          label: entry.value.label,
          language: null,
          selected:
              _loadedExternalSubtitleIds[entry.value.url.toString()] ==
              selectedId,
        ),
  ];

  void _markExternalAudioLoaded(Player player, Uri uri) {
    if (identical(_player, player)) {
      _loadedExternalAudioUris.add(uri.toString());
    }
  }

  @override
  Future<Uint8List?> screenshot() =>
      _player?.screenshot(format: 'image/png') ?? Future.value(null);

  @override
  Future<void> play() {
    _pausedBeforeOpen = false;
    return _player?.play() ?? Future.value();
  }

  @override
  Future<void> pause() {
    _pausedBeforeOpen = true;
    return _player?.pause() ?? Future.value();
  }

  @override
  Future<void> stop() => _player?.stop() ?? Future.value();
  @override
  Future<void> seek(Duration position) =>
      _player?.seek(position) ?? Future.value();
  @override
  Future<void> setRate(double rate) => _player?.setRate(rate) ?? Future.value();
  @override
  Future<void> setVolume(double volume) =>
      _player?.setVolume(volume.clamp(0.0, 100.0).toDouble()) ?? Future.value();

  Future<bool> setVolumeGain(int db) async {
    final player = _player;
    final command = VolumeGain.mpvCommand(_coreCapabilities, db);
    if (player == null || command == null) return false;
    await runMpvCommand(player, command, throwOnError: true);
    return true;
  }

  Future<void> setAudioDelay(int milliseconds) {
    final player = _player;
    if (player == null) return Future.value();
    return runMpvCommand(player, [
      'set',
      'audio-delay',
      (milliseconds / 1000).toString(),
    ]);
  }

  @override
  Future<void> frameStep({required bool backward}) {
    final player = _player;
    if (player == null) return Future.value();
    return runMpvCommand(player, [backward ? 'frame-back-step' : 'frame-step']);
  }

  @override
  Future<void> setSubtitleStyle({
    required double scale,
    bool bold = false,
    double secondaryScale = 1.0,
    int secondaryPosition = 0,
    SubtitleAssOverride primaryAssOverride = SubtitleAssOverride.no,
    SubtitleAssOverride secondaryAssOverride = SubtitleAssOverride.strip,
    required double bottomPadding,
    double topPadding = .05,
    int backgroundColor = 0xFF000000,
    double backgroundOpacity = 0,
    required int delayMilliseconds,
    required int color,
    required double opacity,
    required double outlineSize,
    required double shadowOffset,
    String? fontPath,
    String? fontFamily,
  }) {
    final player = _player;
    if (player == null) return Future.value();
    return applyMpvSubtitleStyle(
      player,
      subtitleScale: scale,
      subtitleBold: bold,
      secondarySubtitleScale: secondaryScale,
      secondarySubtitlePosition: secondaryPosition,
      primaryAssOverride: primaryAssOverride,
      secondaryAssOverride: secondaryAssOverride,
      subtitleBottomPadding: bottomPadding,
      subtitleTopPadding: topPadding,
      subtitleBackgroundColor: backgroundColor,
      subtitleBackgroundOpacity: backgroundOpacity,
      subtitleDelayMilliseconds: delayMilliseconds,
      subtitleColor: color,
      subtitleOpacity: opacity,
      subtitleOutlineSize: outlineSize,
      subtitleShadowOffset: shadowOffset,
      subtitleFontPath: fontPath,
      subtitleFontFamily: fontFamily,
      coreCapabilities: _coreCapabilities,
    );
  }

  Future<void> selectAudio(String id) async {
    final player = _player;
    if (player == null) return;
    final track = player.state.tracks.audio
        .where((track) => track.id == id)
        .firstOrNull;
    if (track != null) await player.setAudioTrack(track);
  }

  Uri? externalSubtitleUriForId(String? id) {
    if (id == null) return null;
    final deferred = _deferredExternalSubtitles[id];
    if (deferred != null) return deferred.url;
    for (final entry in _loadedExternalSubtitleIds.entries) {
      if (entry.value == id) return Uri.tryParse(entry.key);
    }
    return null;
  }

  String? _resolveSubtitleNativeId(String? id) {
    if (id == null) return null;
    final deferred = _deferredExternalSubtitles[id];
    if (deferred != null) {
      return _loadedExternalSubtitleIds[deferred.url.toString()];
    }
    return id;
  }

  Future<String?> _activePrimarySubtitleNativeId(Player player) async {
    final native = player.platform;
    var active = '';
    if (native is NativePlayer) {
      try {
        active = (await native.getProperty('sid')).trim();
      } on Object {
        active = '';
      }
    }
    if (active.isEmpty) {
      active = player.state.track.subtitle.id.trim();
    }
    if (active.isEmpty || active == 'no' || active == 'auto') {
      return null;
    }
    return active;
  }

  Future<void> selectSubtitle(String? id) {
    final revision = ++_subtitleSelectionRevision;
    return _enqueueSubtitleSelection(
      () => _selectSubtitleNow(id),
      isCurrent: () => revision == _subtitleSelectionRevision,
    );
  }

  Future<void> _selectSubtitleNow(String? id) async {
    final player = _player;
    if (player == null) return;
    try {
      if (id == null) {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else {
        final deferred = _deferredExternalSubtitles[id];
        if (deferred != null) {
          await _addSubtitleNow(deferred, select: true);
        } else {
          final track = player.state.tracks.subtitle
              .where((track) => track.id == id)
              .firstOrNull;
          if (track != null) {
            await player.setSubtitleTrack(track);
          } else if (RegExp(r'^[1-9]\d*$').hasMatch(id)) {
            await player.setSubtitleTrack(SubtitleTrack(id, null, null));
          } else {
            throw StateError('MPV subtitle track is unavailable');
          }
        }
      }
      if (id != null && _secondarySubtitleId != null) {
        final activePrimary = await _activePrimarySubtitleNativeId(player);
        final secondaryNative = _resolveSubtitleNativeId(_secondarySubtitleId);
        if (_secondarySubtitleId == id ||
            (activePrimary != null && activePrimary == secondaryNative)) {
          try {
            await runMpvCommand(player, const ['set', 'secondary-sid', 'no']);
          } on Object {
            // Clearing a colliding secondary track must not fail primary selection.
          }
          _secondarySubtitleId = null;
          _onSecondarySubtitleChanged?.call();
          _onTracksChanged?.call();
        }
      }
      unawaited(_recordSubtitleState('mpv_subtitle_selected'));
    } catch (error) {
      unawaited(
        _recordSubtitleState(
          'mpv_subtitle_select_failed',
          level: RuntimeDiagnosticLevel.warning,
          error: error,
        ),
      );
      rethrow;
    }
  }

  Future<void> selectSecondarySubtitle(String? id) {
    final revision = ++_secondarySubtitleSelectionRevision;
    return _enqueueSubtitleSelection(
      () => _selectSecondarySubtitleNow(id),
      isCurrent: () => revision == _secondarySubtitleSelectionRevision,
    );
  }

  Future<void> _selectSecondarySubtitleNow(String? id) async {
    final player = _player;
    if (player == null) return;
    var nativeId = id;
    if (id != null) {
      final deferred = _deferredExternalSubtitles[id];
      if (deferred != null) {
        await _addSubtitleNow(deferred, select: false);
        nativeId = _loadedExternalSubtitleIds[deferred.url.toString()];
        if (nativeId == null) return;
      }
      final activePrimary = await _activePrimarySubtitleNativeId(player);
      if (activePrimary != null && activePrimary == nativeId) {
        try {
          await runMpvCommand(player, const ['set', 'secondary-sid', 'no']);
        } on Object {
          // Ignore if already unset.
        }
        _secondarySubtitleId = null;
        _onSecondarySubtitleChanged?.call();
        _onTracksChanged?.call();
        return;
      }
    }
    await runMpvCommand(player, [
      'set',
      'secondary-sid',
      nativeId ?? 'no',
    ], throwOnError: true);
    final native = player.platform;
    if (native is! NativePlayer ||
        (await native.getProperty('secondary-sid')).trim() !=
            (nativeId ?? 'no')) {
      throw StateError('MPV secondary subtitle selection failed');
    }
    _secondarySubtitleId = id;
    _onSecondarySubtitleChanged?.call();
    _onTracksChanged?.call();
  }

  Future<void> addSubtitle(
    PlayerSubtitle subtitle, {
    required bool select,
    int? expectedRevision,
  }) {
    final revision =
        expectedRevision ??
        (select ? ++_subtitleSelectionRevision : _subtitleSelectionRevision);
    return _enqueueSubtitleSelection(
      () => _addSubtitleNow(subtitle, select: select),
      isCurrent: () => revision == _subtitleSelectionRevision,
    );
  }

  Future<void> applyAutomaticSubtitle(
    PlayerSubtitle subtitle, {
    required bool secondary,
    required bool Function() isCurrent,
  }) {
    final revision = secondary
        ? ++_secondarySubtitleSelectionRevision
        : ++_subtitleSelectionRevision;
    bool valid() =>
        isCurrent() &&
        (secondary
            ? revision == _secondarySubtitleSelectionRevision
            : revision == _subtitleSelectionRevision);
    return _enqueueSubtitleSelection(() async {
      if (!secondary) {
        await _addSubtitleNow(subtitle, select: true);
        return;
      }
      await _addSubtitleNow(subtitle, select: false);
      if (!valid()) return;
      final id = _loadedExternalSubtitleIds[subtitle.url.toString()];
      if (id == null) throw StateError('MPV subtitle was not loaded');
      await _selectSecondarySubtitleNow(id);
    }, isCurrent: valid);
  }

  Future<void> _addSubtitleNow(
    PlayerSubtitle subtitle, {
    required bool select,
  }) async {
    final player = _player;
    if (player == null) return;
    final attachmentGeneration = _attachmentGeneration;
    final sourceKey = subtitle.url.toString();
    final loadedId = _loadedExternalSubtitleIds[sourceKey];
    if (loadedId != null) {
      if (select) await _selectSubtitleNow(loadedId);
      return;
    }
    if (!_loadingExternalSubtitleUris.add(sourceKey)) return;
    final native = player.platform;
    if (native is! NativePlayer) {
      _loadingExternalSubtitleUris.remove(sourceKey);
      throw UnsupportedError('MPV subtitle properties are unavailable');
    }
    try {
      final previousId = (await native.getProperty('sid')).trim();
      await runMpvCommand(player, [
        'sub-add',
        sourceKey,
        'select',
        subtitle.label,
        'auto',
      ], throwOnError: true);
      if (!identical(_player, player) ||
          attachmentGeneration != _attachmentGeneration) {
        return;
      }
      final currentId = (await native.getProperty('sid')).trim();
      if (!RegExp(r'^[1-9]\d*$').hasMatch(currentId)) {
        throw StateError('MPV did not expose the loaded subtitle track');
      }
      _loadedExternalSubtitleIds[sourceKey] = currentId;
      unawaited(_recordSubtitleState('mpv_subtitle_external_loaded'));
      if (select) {
        _onTracksChanged?.call();
        return;
      }
      if (previousId == 'no') {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else if (previousId == 'auto') {
        await player.setSubtitleTrack(SubtitleTrack.auto());
      } else if (RegExp(r'^[1-9]\d*$').hasMatch(previousId)) {
        await player.setSubtitleTrack(SubtitleTrack(previousId, null, null));
      } else {
        throw StateError('MPV original subtitle track is unavailable');
      }
      _onTracksChanged?.call();
    } finally {
      if (attachmentGeneration == _attachmentGeneration) {
        _loadingExternalSubtitleUris.remove(sourceKey);
      }
    }
  }

  Future<void> _recordSubtitleState(
    String event, {
    RuntimeDiagnosticLevel level = RuntimeDiagnosticLevel.info,
    Object? error,
  }) async {
    final player = _player;
    if (player == null) return;
    final nativePlayer = player.platform;
    if (nativePlayer is! NativePlayer) return;

    Future<String?> property(String name) async {
      try {
        final value = await nativePlayer.getProperty(name);
        return value.trim().isEmpty ? null : value.trim();
      } catch (_) {
        return null;
      }
    }

    final values = await Future.wait([
      property('sid'),
      property('sub-visibility'),
      property('secondary-sid'),
      property('track-list/count'),
    ]);
    RuntimeDiagnosticLog.instance.record(
      level: level,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {
        'sid': values[0],
        'sub_visibility': values[1],
        'secondary_sid': values[2],
        'track_count': values[3],
        'state_subtitle_id': player.state.track.subtitle.id,
        'native_subtitle_count': player.state.tracks.subtitle.length,
        'native_subtitle_ids': player.state.tracks.subtitle
            .map((track) => track.id)
            .join(','),
        'external_loaded_count': _loadedExternalSubtitleIds.length,
        'external_pending_count': _deferredExternalSubtitles.length,
        'error': error,
      },
    );
  }

  Future<void> addAudioTrack(
    PlayerAudioTrack track, {
    required bool select,
  }) async {
    final player = _player;
    if (player == null) return;
    final attachmentGeneration = _attachmentGeneration;
    final sourceKey = track.url.toString();
    if (_loadedExternalAudioUris.contains(sourceKey) ||
        !_loadingExternalAudioUris.add(sourceKey)) {
      return;
    }
    final previous = player.state.track.audio;
    try {
      await player.setAudioTrack(
        AudioTrack.uri(sourceKey, title: track.label, language: track.language),
      );
      if (!identical(_player, player) ||
          attachmentGeneration != _attachmentGeneration) {
        return;
      }
      _loadedExternalAudioUris.add(sourceKey);
      if (!select) {
        try {
          await player.setAudioTrack(previous);
        } catch (_) {
          // The optional sidecar remains loaded even if the previous track
          // cannot be restored by the native backend.
        }
      }
    } finally {
      if (attachmentGeneration == _attachmentGeneration) {
        _loadingExternalAudioUris.remove(sourceKey);
      }
    }
  }

  @override
  Future<void> dispose() {
    _attachmentGeneration += 1;
    _player = null;
    _onTracksChanged = null;
    _onSecondarySubtitleChanged = null;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    return Future.value();
  }
}

class MpvVideo extends StatefulWidget {
  const MpvVideo({
    super.key,
    this.mirror = false,
    this.rangeWorkers = 0,
    this.onRangeStartupFailure,
    this.useTlsRelay = false,
    this.initialVideoWidth,
    this.initialVideoHeight,
    this.isBlurayIso = false,
    this.remoteDirect = false,
    this.startupSpeedProfile = StartupSpeedProfile.smart,
    this.simpleStream = false,
    this.skipDurationProbe = false,
    this.onDiscChapters,
    this.streamingCacheScope,
    this.onPreloadReuse,
    this.streamingCacheLimit = 0,
    required this.source,
    required this.startPosition,
    required this.speed,
    required this.anime4kMode,
    required this.customConfiguration,
    this.smoothMotion = false,
    required this.gpuNextEnabled,
    required this.hdrSubtitleBrightnessEnabled,
    required this.hdrSubtitlePeakNits,
    required this.hdrToneMapping,
    required this.hdrTargetPeakNits,
    required this.fastDecodeEnabled,
    required this.dolbyVisionFixEnabled,
    this.dolbyVisionMode = MpvDolbyVisionMode.hardware,
    this.reconnect = true,
    this.hdr = false,
    required this.stretchImageSubtitlesEnabled,
    required this.bufferPreset,
    required this.decoderPreference,
    required this.bufferTimeLimit,
    required this.bufferByteLimit,
    required this.audioOutputMode,
    required this.musicReplayGainMode,
    required this.musicSoundPreferences,
    required this.isMusic,
    required this.videoAudioMode,
    required this.onVideoAudioModeUnavailable,
    required this.subtitleScale,
    required this.subtitleBold,
    required this.resizeMode,
    required this.secondarySubtitleScale,
    required this.secondarySubtitlePosition,
    required this.primaryAssOverride,
    required this.secondaryAssOverride,
    required this.subtitleBottomPadding,
    required this.subtitleTopPadding,
    required this.subtitleBackgroundColor,
    required this.subtitleBackgroundOpacity,
    required this.audioDelayMilliseconds,
    required this.subtitleDelayMilliseconds,
    required this.subtitleColor,
    required this.subtitleOpacity,
    required this.subtitleOutlineSize,
    required this.subtitleShadowOffset,
    this.subtitleFontPath,
    this.subtitleFontFamily,
    required this.ignoreInvalidCertificates,
    required this.controller,
    required this.onSnapshot,
    required this.onTracks,
    required this.onCoreCapabilities,
    required this.onAnime4kPlan,
    required this.onCustomConfigurationRejected,
    this.onNativeOptionsWarning,
    required this.onFirstFrame,
    this.onExternalAudioFailure,
    required this.onMusicSoundUnavailable,
    required this.onCompleted,
    required this.onUnexpectedEnd,
    required this.onError,
  });

  final PlayerSource source;
  final int rangeWorkers;
  final bool Function()? onRangeStartupFailure;
  final int? initialVideoWidth;
  final int? initialVideoHeight;
  final bool useTlsRelay;
  final bool mirror;
  final bool isBlurayIso;
  final bool remoteDirect;
  final StartupSpeedProfile startupSpeedProfile;
  final bool simpleStream;
  final bool skipDurationProbe;
  final ValueChanged<List<Duration>>? onDiscChapters;
  final String? streamingCacheScope;
  final VoidCallback? onPreloadReuse;
  final int streamingCacheLimit;
  static const capabilities = PlayerCapabilities.mpv();
  final Duration startPosition;
  final double speed;
  final Anime4kMode anime4kMode;
  final String customConfiguration;
  final bool smoothMotion;
  final bool gpuNextEnabled;
  final bool hdrSubtitleBrightnessEnabled;
  final int hdrSubtitlePeakNits;
  final MpvHdrToneMapping hdrToneMapping;
  final int hdrTargetPeakNits;
  final bool fastDecodeEnabled;
  final bool dolbyVisionFixEnabled;
  final MpvDolbyVisionMode dolbyVisionMode;
  final bool reconnect;
  final bool hdr;
  final bool stretchImageSubtitlesEnabled;
  final BufferPreset bufferPreset;
  final DecoderPreference decoderPreference;
  final BufferTimeLimit bufferTimeLimit;
  final BufferByteLimit bufferByteLimit;
  final AudioOutputMode audioOutputMode;
  final MusicReplayGainMode musicReplayGainMode;
  final MusicSoundPreferences musicSoundPreferences;
  final bool isMusic;
  final VideoAudioMode videoAudioMode;
  final VoidCallback onVideoAudioModeUnavailable;
  final double subtitleScale;
  final bool subtitleBold;
  final String resizeMode;
  final double secondarySubtitleScale;
  final int secondarySubtitlePosition;
  final SubtitleAssOverride primaryAssOverride;
  final SubtitleAssOverride secondaryAssOverride;
  final double subtitleBottomPadding;
  final double subtitleTopPadding;
  final int subtitleBackgroundColor;
  final double subtitleBackgroundOpacity;
  final int audioDelayMilliseconds;
  final int subtitleDelayMilliseconds;
  final int subtitleColor;
  final double subtitleOpacity;
  final double subtitleOutlineSize;
  final double subtitleShadowOffset;
  final String? subtitleFontPath;
  final String? subtitleFontFamily;
  final bool ignoreInvalidCertificates;
  final MpvVideoController controller;
  final ValueChanged<PlaybackVideoSnapshot> onSnapshot;
  final ValueChanged<PlaybackVideoTracks> onTracks;
  final ValueChanged<MpvCoreCapabilities> onCoreCapabilities;
  final ValueChanged<Anime4kPlan> onAnime4kPlan;
  final ValueChanged<String> onCustomConfigurationRejected;
  final ValueChanged<MpvNativeOptionsResult>? onNativeOptionsWarning;
  final VoidCallback onFirstFrame;
  final ValueChanged<PlayerAudioTrackFailure>? onExternalAudioFailure;
  final VoidCallback onMusicSoundUnavailable;
  final VoidCallback onCompleted;
  final ValueChanged<PlaybackUnexpectedEnd> onUnexpectedEnd;
  final ValueChanged<String> onError;

  @override
  State<MpvVideo> createState() => _MpvVideoState();
}

String _externalAudioFailureMessage(Object _) => '外挂音轨无法打开';

PlayerAudioTrack? playerAudioTrackForMpvError(
  Iterable<PlayerAudioTrack> tracks,
  String error,
) {
  final normalized = error.toLowerCase();
  if (normalized.isEmpty) return null;
  for (final track in tracks) {
    final uri = track.url.toString().toLowerCase();
    final path = track.url.path.toLowerCase();
    final windowsPath = path.replaceAll('/', '\\');
    final filename = track.url.pathSegments.isEmpty
        ? ''
        : track.url.pathSegments.last.toLowerCase();
    if ((uri.isNotEmpty && normalized.contains(uri)) ||
        (path.isNotEmpty && normalized.contains(path)) ||
        (windowsPath.isNotEmpty && normalized.contains(windowsPath)) ||
        (filename.isNotEmpty && normalized.contains(filename))) {
      return track;
    }
  }
  return null;
}

extension _MpvCrop on MpvVideoController {
  Future<void> _pollDynamicCrop(Player player, int generation) async {
    if (!_dynamicCropEnabled ||
        !identical(_player, player) ||
        generation != _attachmentGeneration) {
      return;
    }
    final native = player.platform;
    if (native is! NativePlayer) return;
    try {
      final values = await Future.wait([
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.w'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.h'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.x'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.y'),
      ]);
      if (!_dynamicCropEnabled ||
          !identical(_player, player) ||
          generation != _attachmentGeneration) {
        return;
      }
      final w = int.tryParse(values[0].trim());
      final h = int.tryParse(values[1].trim());
      final x = int.tryParse(values[2].trim());
      final y = int.tryParse(values[3].trim());
      if (w == null ||
          h == null ||
          x == null ||
          y == null ||
          w <= 0 ||
          h <= 0) {
        return;
      }
      final sourceW =
          player.state.videoParams.dw ??
          player.state.videoParams.w ??
          int.tryParse((await native.getProperty('video-params/w')).trim());
      final sourceH =
          player.state.videoParams.dh ??
          player.state.videoParams.h ??
          int.tryParse((await native.getProperty('video-params/h')).trim());
      if (sourceW == null || sourceH == null || sourceW <= 0 || sourceH <= 0) {
        return;
      }
      final areaRatio = (w * h) / (sourceW * sourceH);
      if (areaRatio < 0.45 || areaRatio > 0.96) return;

      final cropSpec = '${w}x$h+$x+$y';
      if (_lastPendingCrop != cropSpec) {
        _lastPendingCrop = cropSpec;
        return;
      }
      if (_appliedVideoCrop == cropSpec) return;
      await native.setProperty('video-crop', cropSpec);
      if (_dynamicCropEnabled &&
          identical(_player, player) &&
          generation == _attachmentGeneration) {
        _appliedVideoCrop = cropSpec;
      }
    } on Object {
      // Transient metadata gaps before the first decoded frame are expected.
    }
  }

  Future<void> _teardownDynamicBlackBarCrop({
    Player? player,
    NativePlayer? native,
  }) async {
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _lastPendingCrop = null;
    final previousHwdec = _previousHwdecForCrop;
    _previousHwdecForCrop = null;
    final hadAppliedCrop = _appliedVideoCrop != null;
    _appliedVideoCrop = null;
    if (player == null || native == null || !identical(_player, player)) return;
    try {
      await native.command(const ['vf', 'remove', '@cove_cropdetect']);
    } on Object {
      // Filter may already be absent.
    }
    if (hadAppliedCrop) {
      try {
        await native.setProperty('video-crop', '');
      } on Object {
        // Ignore if VO is already torn down.
      }
    }
    if (previousHwdec != null) {
      try {
        await native.setProperty('hwdec', previousHwdec);
      } on Object {
        // Ignore if player is disposing.
      }
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
