import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_motion.dart';
import '../player/cove_disc_launch_transition.dart';
import '../../app/router.dart';
import '../../app/windows_window_controls.dart';
import '../../core/storage/app_preferences.dart';
import 'local_media_player_page.dart';
import 'local_media_source.dart';
import 'local_media_state_store.dart';
import 'media_source.dart';
import 'windows_media_open_request.dart';
import 'android_local_playback_source.dart';
import 'external_play_link.dart';
import '../servers/session_controller.dart';
import '../servers/server_import_flow.dart';
import '../servers/server_import_link.dart';

class WindowsMediaOpenCoordinator {
  WindowsMediaOpenCoordinator({
    required this.navigatorKey,
    required this.preferences,
    required this.session,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final AppPreferences preferences;
  final SessionController session;
  final List<String> _requests = [];
  late final AsyncCallback _pendingCallback = _collectPendingRequests;
  Future<void>? _drain;
  var _initialized = false;

  void initialize() {
    if (!Platform.isWindows || _initialized) return;
    _initialized = true;
    CoveWindowsWindowControls.registerOpenMediaRequestsChanged(
      _pendingCallback,
    );
    unawaited(_collectPendingRequests());
  }

  void dispose() {
    if (!_initialized) return;
    CoveWindowsWindowControls.unregisterOpenMediaRequestsChanged(
      _pendingCallback,
    );
    _initialized = false;
  }

  Future<void> _collectPendingRequests() async {
    final pending = await CoveWindowsWindowControls.takePendingOpenRequests();
    if (pending.isEmpty) return;
    _requests.addAll(pending);
    _drain ??= _drainRequests().whenComplete(() => _drain = null);
    await _drain;
  }

  Future<void> _drainRequests() async {
    while (_requests.isNotEmpty && _initialized) {
      final request = _requests.removeAt(0);
      await _open(request);
    }
  }

  Future<void> _open(String request) async {
    if (ExternalServerImportLink.matches(request)) {
      final context = navigatorKey.currentState?.overlay?.context;
      if (context != null && context.mounted) {
        await openServerImport(context, request, session, preferences);
      }
      return;
    }
    if (RegExp(
      r'^coveplayer://(play|x-callback-url/play)',
      caseSensitive: false,
    ).hasMatch(request)) {
      try {
        await _playLink(ExternalPlayLink.parse(request));
      } on FormatException {
        _showFailure('外部播放链接无效');
      }
      return;
    }
    final parsedPath = WindowsMediaOpenRequest.pathFrom(request);
    if (parsedPath == null) {
      _showFailure('Windows 打开请求不是受支持的本地媒体文件');
      return;
    }
    final file = File(parsedPath).absolute;
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      _showFailure('Windows 打开的媒体文件不存在或不可用');
      return;
    }

    final source = LocalMediaSource(
      root: file.parent,
      sourceId: 'local-session',
      name: _directoryName(file.parent),
      stateStore: LocalMediaStateStore(),
    );
    MediaResource resource;
    try {
      resource = (await source.detail(
        MediaResourceRef(
          sourceId: source.descriptor.id,
          resourceId: file.uri.pathSegments.last,
        ),
      )).resource;
      await source.resolvePlayback(resource.ref);
      await source.queueFor(resource.ref);
    } on Object {
      _showFailure('Windows 打开的媒体文件无法建立播放计划');
      return;
    }

    await CoveWindowsWindowControls.preparePlayerForOpenMedia();
    if (!_initialized) return;
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      _requests.insert(0, request);
      await WidgetsBinding.instance.endOfFrame;
      return;
    }
    unawaited(
      navigator.push(
        CovePlayerRoute<void>(
          discLaunch: CoveDiscLaunchConfig.forResource(preferences, resource),
          settings: const RouteSettings(name: AppRoutes.player),
          preference: preferences.motionPreference,
          builder: (_) => LocalMediaPlayerPage(
            source: source,
            resource: resource,
            preferences: preferences,
            failureMessage: 'Windows 打开的媒体文件无法播放',
          ),
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _playLink(ExternalPlayLink link) async {
    final sub = link.subtitle;
    final source = AndroidLocalPlaybackSource(
      [
        {'uri': link.url.toString(), 'title': link.title},
      ],
      startPosition: link.position,
      headers: link.headers,
      subtitles: [
        if (sub != null)
          MediaExternalSubtitle(
            uri: sub,
            label: sub.pathSegments.lastOrNull ?? '外挂字幕',
            codec: switch (sub.path.split('.').last.toLowerCase()) {
              'ass' => 'ass',
              'ssa' => 'ssa',
              'vtt' => 'webvtt',
              'ttml' || 'dfxp' || 'xml' => 'ttml',
              _ => 'srt',
            },
            selectedByDefault: true,
          ),
      ],
    );
    await CoveWindowsWindowControls.preparePlayerForOpenMedia();
    final nav = navigatorKey.currentState;
    if (nav == null || !_initialized) return;
    unawaited(
      nav.push(
        CovePlayerRoute<void>(
          discLaunch: CoveDiscLaunchConfig.forResource(
            preferences,
            source.initial,
          ),
          preference: preferences.motionPreference,
          settings: const RouteSettings(name: AppRoutes.player),
          builder: (_) => LocalMediaPlayerPage(
            source: source,
            resource: source.initial,
            preferences: preferences,
          ),
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  String _directoryName(Directory directory) {
    final segments = directory.uri.pathSegments.where(
      (part) => part.isNotEmpty,
    );
    return segments.isEmpty ? directory.path : segments.last;
  }

  void _showFailure(String message) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    showCoveFeedback(context, message, severity: CoveFeedbackSeverity.error);
  }
}
