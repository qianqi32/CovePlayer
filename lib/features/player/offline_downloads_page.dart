import 'dart:async';

import 'package:prism_ui/prism_ui.dart' as prism;

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../app/router.dart';
import '../../core/platform/safe_stream_cancel.dart';
import '../../core/storage/app_preferences.dart';
import '../../player/player_engine.dart';
import '../home/cupertino_home_components.dart';
import '../servers/server.dart';
import '../servers/media_events.dart';
import '../servers/session_controller.dart';
import 'offline_download.dart';
import 'series_download_button.dart';
import 'offline_download_manifest.dart';
import 'offline_playback_policy.dart';
import 'offline_playback_progress.dart';
import 'playback_target.dart';

part 'offline_downloads_content.dart';

class DownloadSettingsPage extends StatelessWidget {
  const DownloadSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) => CoveSettingsPage(
      title: '下载设置',
      children: [
        CoveSettingsSection(
          children: downloadSettingsTiles(context, preferences),
        ),
      ],
    ),
  );
}

List<Widget> downloadSettingsTiles(
  BuildContext context,
  AppPreferences preferences,
) => [
  if (OfflineDownloads.isSupported)
    CoveSettingsSwitchTile(
      icon: Icons.download_for_offline_outlined,
      title: '自动下载下一集',
      subtitle: '开始播放后下载同一剧集的下一集，跳过已看和特别篇，遵循下载网络与保留空间设置',
      value: preferences.downloadNextEpisode,
      onChanged: preferences.setDownloadNextEpisode,
    ),
  CoveSettingsSwitchTile(
    icon: Icons.network_cell,
    title: '下载网络',
    subtitle: '允许移动网络下载，关闭时仅使用 Wi-Fi',
    value:
        preferences.offlineDownloadNetworkPolicy ==
        OfflineDownloadNetworkPolicy.anyNetwork,
    onChanged: (enabled) => preferences.setOfflineDownloadNetworkPolicy(
      enabled
          ? OfflineDownloadNetworkPolicy.anyNetwork
          : OfflineDownloadNetworkPolicy.wifiOnly,
    ),
  ),
  CoveSettingsChoiceTile<int>(
    icon: Icons.downloading,
    title: '最大同时下载数',
    value: preferences.playerUiPreferences.maxParallelDownloads,
    choices: [
      for (final n in [1, 2, 3]) CoveSettingsChoice(value: n, label: '$n'),
    ],
    onSelected: (n) => preferences.setPlayerUiPreferences(
      preferences.playerUiPreferences.copyWith(maxParallelDownloads: n),
    ),
  ),
  CoveSettingsChoiceTile<int>(
    icon: Icons.storage_rounded,
    title: '离线下载容量上限',
    subtitle: '按已用空间和排队任务预计大小限制新增下载，设置上限后仅接受已知大小的任务',
    value: preferences.playerUiPreferences.offlineLimitGb,
    choices: [
      const CoveSettingsChoice(value: 0, label: '不限'),
      for (final gb in [5, 10, 20, 50, 100])
        CoveSettingsChoice(value: gb, label: '$gb GB'),
    ],
    onSelected: (value) => preferences.setPlayerUiPreferences(
      preferences.playerUiPreferences.copyWith(offlineLimitGb: value),
    ),
  ),
  CoveSettingsChoiceTile<OfflineDownloadStorageReserve>(
    icon: Icons.sd_storage_outlined,
    title: context.l10n.text('下载保留空间'),
    value: preferences.offlineDownloadStorageReserve,
    choices: const [
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.mb128,
        label: '128 MB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.mb256,
        label: '256 MB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.mb512,
        label: '512 MB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.gb1,
        label: '1 GB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.gb2,
        label: '2 GB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.gb5,
        label: '5 GB',
      ),
      CoveSettingsChoice(
        value: OfflineDownloadStorageReserve.unlimited,
        label: '不限',
      ),
    ],
    onSelected: preferences.setOfflineDownloadStorageReserve,
  ),
];

class OfflineDownloadsPage extends StatefulWidget {
  const OfflineDownloadsPage({
    super.key,
    required this.sessionController,
    required this.preferences,
    this.readManifest,
  });

  final SessionController sessionController;
  final AppPreferences preferences;
  final Future<OfflineDownloadManifestSnapshot> Function()? readManifest;

  @override
  State<OfflineDownloadsPage> createState() => _OfflineDownloadsPageState();
}

class _OfflineDownloadsPageState extends State<OfflineDownloadsPage> {
  void _openSettings() {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: widget.preferences,
        builder: (_) => DownloadSettingsPage(preferences: widget.preferences),
      ),
    );
  }

  final _expanded = <String>{};
  final _selected = <String>{};
  final _art = <String, Future<Uint8List?>>{};
  final _clock = Stopwatch()..start();
  final _meters = <String, DownloadSpeed>{};
  final _progress = <String, ValueNotifier<(OfflineDownload, int)>>{};
  final _bytes = ValueNotifier(0);
  bool? _active;
  bool _selecting = false;
  bool _searching = false;
  String _query = '';
  Timer? _refreshTimer;
  _OfflineDownloadsData? _current;
  late Future<_OfflineDownloadsData> _downloads;
  StreamSubscription<OfflineDownload>? _downloadChanges;
  StreamSubscription<MediaChange>? _progressChanges;
  final Set<String> _busyDownloads = {};

  @override
  void initState() {
    super.initState();
    _reload();
    if (OfflineDownloads.isSupported) {
      _progressChanges = MediaChange.events.listen((change) {
        if (mounted && widget.sessionController.servers.any(change.matches)) {
          setState(_reload);
        }
      });
      _downloadChanges = OfflineDownloads.taskUpdates.listen(_update);
    }
  }

  void _update(OfflineDownload task) {
    if (!mounted || OfflineDownloads.isMusicCacheId(task.id)) return;
    final rows = _current?.downloads;
    final index = rows?.indexWhere((row) => row.id == task.id) ?? -1;
    if (_busyDownloads.contains(task.id) &&
        task.state == OfflineDownloadState.none) {
      return;
    }
    if (index < 0 ||
        task.state == OfflineDownloadState.none ||
        rows![index].isDownloaded != task.isDownloaded) {
      if (!task.progressOnly) {
        _refreshTimer ??= Timer(const Duration(milliseconds: 350), () {
          _refreshTimer = null;
          if (mounted) setState(_reload);
        });
      }
      return;
    }
    final old = rows[index];
    rows[index] = task;
    _bytes.value += task.bytesDownloaded - old.bytesDownloaded;
    var speed = 0;
    if (task.state == OfflineDownloadState.downloading) {
      speed = (_meters[task.id] ??= DownloadSpeed()).sample(
        task.bytesDownloaded,
        _clock.elapsed,
      );
    } else {
      _meters.remove(task.id);
    }
    _progress[task.id]?.value = (task, speed);
    if (old.state != task.state) setState(() {});
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _bytes.dispose();
    for (final row in _progress.values) {
      row.dispose();
    }
    unawaited(_progressChanges?.cancel());
    unawaited(cancelPlatformStream(_downloadChanges));
    super.dispose();
  }

  void _reload() {
    late final Future<_OfflineDownloadsData> next;
    next = _loadDownloads().then((data) {
      if (mounted && identical(_downloads, next)) {
        _current = data;
        final ids = data.downloads.map((task) => task.id).toSet();
        _selected.retainAll(ids);
        _meters.removeWhere((id, _) => !ids.contains(id));
        _art.removeWhere((id, _) => !ids.contains(id));
        for (final id in _progress.keys.toSet().difference(ids)) {
          _progress.remove(id)?.dispose();
        }
        for (final task in data.downloads) {
          _progress[task.id]?.value = (task, 0);
        }
        _bytes.value = data.downloads.fold<int>(
          0,
          (sum, task) => sum + task.bytesDownloaded,
        );
      }
      return data;
    });
    _downloads = next;
  }

  Future<_OfflineDownloadsData> _loadDownloads() async {
    late final List<OfflineDownload> downloads;
    try {
      downloads = (await OfflineDownloads.list())
          .where((item) => !OfflineDownloads.isMusicCacheId(item.id))
          .toList();
    } on Object catch (error) {
      if (error is MissingPluginException || error is PlatformException) {
        throw const _OfflineDownloadsUnavailable();
      }
      rethrow;
    }
    final readManifest =
        widget.readManifest ?? OfflineDownloadManifestStore.shared.read;
    final manifest = await readManifest();
    downloads.removeWhere((download) {
      final entry = manifest.entries[download.id];
      return entry != null && _serverFor(entry) == null;
    });
    final positions = <String, Duration>{};
    final pending = <String>{};
    final dates = <String, DateTime>{};
    for (final download in downloads) {
      final entry = manifest.entries[download.id];
      if (entry == null) continue;
      final server = _serverFor(entry);
      if (server != null && download.isDownloaded) {
        final progress = await OfflinePlaybackProgress.shared.status(
          server,
          entry.item,
        );
        positions[download.id] = progress.completed
            ? _duration(entry)
            : progress.position;
        if (progress.updatedAt != null) {
          dates[download.id] = progress.updatedAt!;
        }
      }
      if (server != null &&
          await OfflinePlaybackProgress.shared.hasPending(
            server,
            entry.item.id,
          )) {
        pending.add(download.id);
      }
    }
    downloads.sort(
      (a, b) =>
          (dates[b.id] ?? DateTime(0)).compareTo(dates[a.id] ?? DateTime(0)),
    );
    return _OfflineDownloadsData(
      downloads: downloads,
      manifest: manifest,
      pending: pending,
      positions: positions,
    );
  }

  Future<void> _refresh() async {
    setState(_reload);
    await _downloads;
  }

  Future<void> _runRowAction(
    OfflineDownload download,
    Future<void> Function() action, {
    String failureMessage = '无法更新下载任务',
    bool refreshAfter = false,
  }) async {
    if (_busyDownloads.contains(download.id)) return;
    setState(() => _busyDownloads.add(download.id));
    try {
      await action();
      if (mounted && refreshAfter) setState(_reload);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(failureMessage),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busyDownloads.remove(download.id));
    }
  }

  Future<void> _batch(
    List<OfflineDownload> tasks, {
    bool remove = false,
  }) async {
    final available = tasks
        .where((row) => !_busyDownloads.contains(row.id))
        .toList();
    if (available.isEmpty) return;
    if (remove &&
        !await showCoveConfirmationDialog(
          context,
          title: '删除离线文件',
          message: '将移除 ${available.length} 个任务、已下载内容和离线资料。',
          confirmLabel: '删除',
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    final ids = available.map((row) => row.id).toSet();
    setState(() => _busyDownloads.addAll(ids));
    var failures = 0;
    for (final row in available) {
      try {
        if (remove) {
          await OfflineDownloads.remove(row.id);
          await OfflineDownloadManifestStore.shared.remove(row.id);
        } else if (row.isActive) {
          await OfflineDownloads.pause(row.id);
        } else if (row.state == OfflineDownloadState.paused) {
          await OfflineDownloads.resume(row.id);
        } else if (row.state == OfflineDownloadState.failed) {
          await OfflineDownloads.retry(row.id);
        }
      } on Object {
        failures++;
      }
    }
    if (!mounted) return;
    setState(() {
      _busyDownloads.removeAll(ids);
      if (remove) {
        _selecting = false;
        _selected.clear();
        _reload();
      }
    });
    if (failures > 0) {
      showCoveFeedback(
        context,
        '$failures 个任务操作失败，请重试',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Server? _serverFor(OfflineDownloadManifestEntry entry) => widget
      .sessionController
      .servers
      .where(
        (server) =>
            server.id == entry.serverId && server.userId == entry.userId,
      )
      .firstOrNull;

  String _integrityLabel(String? status) => context.l10n.text(switch (status) {
    'missing' => '离线文件缺失',
    'corrupt' => '离线文件不完整或损坏',
    'partial' => '下载尚未完成',
    'ready' => '离线可播放',
    _ => '无法播放离线媒体',
  });

  Future<void> _details(
    OfflineDownload download,
    OfflineDownloadManifestEntry entry,
  ) async {
    if (_busyDownloads.contains(download.id)) return;
    try {
      await _showDetails(download, entry);
    } on Object {
      if (mounted) showCoveFeedback(context, context.l10n.text('无法读取离线下载'));
    }
  }

  Future<void> _showDetails(
    OfflineDownload download,
    OfflineDownloadManifestEntry entry,
  ) async {
    final server = _serverFor(entry);
    if (server == null) return;
    final item = entry.item;
    final artwork = await OfflineDownloadManifestStore.shared.artwork(
      download.id,
    );
    final status = await OfflineDownloads.integrity(download.id);
    final progress = await OfflinePlaybackProgress.shared.status(server, item);
    if (!mounted ||
        _serverFor(entry) == null ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final text = context.l10n;
    await showCoveDialog<void>(
      context,
      builder: (dialog) => CoveDialog(
        title: Text(item.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (artwork.isNotEmpty)
                Wrap(
                  spacing: 6,
                  children: [
                    for (final bytes in artwork)
                      Image.memory(
                        bytes,
                        height: 110,
                        width: 116,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                  ],
                ),
              Text(
                [
                  ?entry.originalTitle,
                  _integrityLabel(status),
                  [
                    if (item.year != null) item.year,
                    if (item.rating != null) '★ ${item.rating}',
                    if (item.runtimeTicks != null)
                      Duration(microseconds: item.runtimeTicks! ~/ 10)
                          .toString()
                          .split('.')
                          .first,
                    _sizeLabel(download.bytesDownloaded),
                  ].join(' · '),
                  if (progress.completed)
                    text.text('已观看')
                  else
                    progress.position.toString().split('.').first,
                  if (progress.updatedAt != null)
                    progress.updatedAt!.toLocal().toString().split('.').first,
                  ?entry.version,
                  if (entry.version == null && item.technicalTags.isNotEmpty)
                    item.technicalTags.join(' · '),
                  ?item.overview,
                ].join('\n'),
              ),
            ],
          ),
        ),
        actions: [
          CoveDialogAction(
            label: text.text('关闭'),
            onPressed: () => Navigator.pop(dialog),
          ),
          if (status == 'ready')
            CoveDialogAction(
              label: text.text('播放'),
              onPressed: () {
                Navigator.pop(dialog);
                _play(download, entry);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _play(
    OfflineDownload download,
    OfflineDownloadManifestEntry entry,
  ) async {
    final server = _serverFor(entry);
    if (server == null) {
      showCoveFeedback(context, context.l10n.text('原媒体来源当前不可用'));
      return;
    }
    await _runRowAction(
      download,
      () async {
        final source = await OfflineDownloads.completedSource(download.id);
        if (source == null) {
          final status = await OfflineDownloads.integrity(download.id);
          if (mounted) showCoveFeedback(context, _integrityLabel(status));
          return;
        }
        final item = entry.item;
        final resumeTicks = item.resumeTicks ?? 0;
        final resumePosition =
            await OfflinePlaybackProgress.shared.resumePosition(server, item) ??
            (resumeTicks <= 0
                ? Duration.zero
                : Duration(microseconds: resumeTicks ~/ 10));
        final target = PlaybackTarget(
          itemId: item.id,
          mediaSourceId: '',
          playSessionId: 'offline-${download.id}',
          playMethod: 'DirectPlay',
          source: source,
          externalSubtitles: await OfflineDownloadManifestStore.shared
              .subtitles(download.id),
          mediaDuration: item.runtimeTicks == null
              ? null
              : Duration(microseconds: item.runtimeTicks! ~/ 10),
          resumePosition: resumePosition,
        );
        if (!mounted ||
            _serverFor(entry) == null ||
            ModalRoute.of(context)?.isCurrent == false) {
          return;
        }
        await Navigator.of(context, rootNavigator: true).pushNamed(
          AppRoutes.player,
          arguments: PlayerRouteArguments(
            source: PlayerSource(
              url: source,
              title: item.title,
              offlineCacheKey: download.id,
              offlineOnly: true,
              externalSubtitles: [
                for (final sub in target.externalSubtitles)
                  PlayerSubtitle(
                    url: sub.url,
                    label: sub.label,
                    codec: sub.codec,
                  ),
              ],
            ),
            server: server,
            target: target,
            engine: OfflinePlaybackFallback.engine,
            requestedEngine: widget.preferences.playerEngine,
            initialEngineReason: 'offline_playback',
            playbackPreferences: widget.preferences.playbackPreferences(),
            queue: [item],
            mediaItem: item,
            danmuApiEndpoints: widget.preferences.danmuApiEndpoints,
          ),
        );
      },
      refreshAfter: true,
      failureMessage: '无法播放离线媒体',
    );
  }

  VoidCallback? _playAction(
    OfflineDownload download,
    OfflineDownloadManifestSnapshot manifest,
  ) {
    if (download.state != OfflineDownloadState.completed) return null;
    final entry = manifest.entries[download.id];
    if (entry == null || _serverFor(entry) == null) return null;
    return () => _play(download, entry);
  }

  String? _playbackUnavailableReason(
    OfflineDownload download,
    OfflineDownloadManifestSnapshot manifest,
  ) {
    if (download.state != OfflineDownloadState.completed) return null;
    final entry = manifest.entries[download.id];
    if (manifest.isCorrupted || entry == null) {
      return '此任务缺少有效的离线播放信息';
    }
    if (_serverFor(entry) == null) return '原媒体来源当前不可用';
    return null;
  }

  List<OfflineDownload> _visible(_OfflineDownloadsData data) =>
      data.downloads.where((task) {
        final item = data.manifest.entries[task.id]?.item;
        return task.isDownloaded != _active &&
            [
              task.title,
              ?item?.title,
              ?item?.seriesName,
            ].any((name) => name.toLowerCase().contains(_query));
      }).toList();

  void _updateView(VoidCallback update) => setState(update);

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    return FutureBuilder<_OfflineDownloadsData>(
      future: _downloads,
      builder: (context, snapshot) {
        final children = <Widget>[];
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          children.addAll([
            const SizedBox(height: 240),
            Center(
              child: isCupertino
                  ? const cupertino.CupertinoActivityIndicator()
                  : const CircularProgressIndicator(),
            ),
          ]);
        } else if (snapshot.hasError) {
          final unavailable = snapshot.error is _OfflineDownloadsUnavailable;
          children.addAll([
            const SizedBox(height: 120),
            Icon(
              unavailable ? Icons.phone_android_outlined : Icons.cloud_off,
              size: 48,
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                text.text(unavailable ? '当前平台暂不支持离线下载' : '无法读取离线下载'),
                textAlign: TextAlign.center,
                style: isCupertino
                    ? CoveCupertinoTypography.status(context)
                    : null,
              ),
            ),
            if (!unavailable) ...[
              const SizedBox(height: 12),
              Center(
                child: CoveButton(
                  onPressed: () => setState(_reload),
                  icon: const Icon(Icons.refresh),
                  child: Text(text.text('重试')),
                ),
              ),
            ],
          ]);
        } else {
          children.addAll(_body(snapshot.data!, isCupertino));
        }

        final tools = _tools(snapshot.data, isCupertino);
        if (isCupertino) {
          return CoveCupertinoPage(
            title: '离线下载',
            role: CoveCupertinoPageRole.standard,
            onRefresh: _refresh,
            trailing: SizedBox(
              width: ((MediaQuery.sizeOf(context).width - 104) / 2).clamp(
                76.0,
                156.0,
              ),
              child: FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: tools,
              ),
            ),
            children: children,
          );
        }

        final content = ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: children,
        );
        if (interfaceStyle == CoveInterfaceStyle.fluent) {
          return CovePageScaffold(
            title: text.text('离线下载'),
            actions: [
              tools,
              CoveIconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: text.text('刷新下载状态'),
              ),
            ],
            body: content,
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(text.text('离线下载')),
            actions: [
              tools,
              IconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: text.text('刷新下载状态'),
              ),
            ],
          ),
          body: RefreshIndicator(onRefresh: _refresh, child: content),
        );
      },
    );
  }
}

bool _isPendingDownload(OfflineDownload download) =>
    download.isActive ||
    download.state == OfflineDownloadState.paused ||
    download.state == OfflineDownloadState.failed;

String _stateLabel(CoveLocalizations text, OfflineDownloadState state) =>
    text.text(switch (state) {
      OfflineDownloadState.queued => '排队中',
      OfflineDownloadState.waitingForWifi => '等待 Wi-Fi',
      OfflineDownloadState.downloading => '下载中',
      OfflineDownloadState.paused => '已暂停',
      OfflineDownloadState.completed => '已完成',
      OfflineDownloadState.failed => '下载失败',
      OfflineDownloadState.none => '未下载',
    });

String? _failureReasonLabel(CoveLocalizations text, OfflineDownload download) {
  if (download.state != OfflineDownloadState.failed) return null;
  return switch (download.failureReason) {
    OfflineDownloadFailureReason.authentication => text.text(
      '登录凭据已失效，请重新登录后重试下载',
    ),
    OfflineDownloadFailureReason.forbidden => text.text('当前账户无权下载此媒体'),
    OfflineDownloadFailureReason.sourceExpired => text.text(
      '媒体地址已失效，请返回详情页重新发起下载',
    ),
    OfflineDownloadFailureReason.network => text.text('网络连接中断，请检查网络后重试下载'),
    OfflineDownloadFailureReason.server => text.text('服务器暂时无法下载，请稍后重试'),
    OfflineDownloadFailureReason.unknown => text.text('下载失败，请重试'),
    null => null,
  };
}

String _sizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes >= 1073741824) {
    return '${(bytes / 1073741824).toStringAsFixed(1)} GB';
  }
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _OfflineDownloadsUnavailable implements Exception {
  const _OfflineDownloadsUnavailable();
}

class _OfflineDownloadsData {
  const _OfflineDownloadsData({
    required this.downloads,
    required this.manifest,
    required this.pending,
    required this.positions,
  });

  final List<OfflineDownload> downloads;
  final OfflineDownloadManifestSnapshot manifest;
  final Set<String> pending;
  final Map<String, Duration> positions;
}
