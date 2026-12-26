import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../library/media_server_repository.dart';

import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_settings.dart';
import '../../core/diagnostics/network_diagnostic.dart';
import '../../core/diagnostics/network_diagnostic_models.dart';
import '../servers/session_controller.dart';
import '../servers/server.dart';

class NetworkDiagnosticsPage extends StatefulWidget {
  const NetworkDiagnosticsPage({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  State<NetworkDiagnosticsPage> createState() => _NetworkDiagnosticsPageState();
}

class _NetworkDiagnosticsPageState extends State<NetworkDiagnosticsPage> {
  final Map<NetworkDiagnosticStage, NetworkDiagnosticResult> _results = {};
  Completer<void>? _abort;
  var _running = false;
  final results = <String, String>{};
  final running = <String>{};

  @override
  void dispose() {
    _abort?.complete();
    super.dispose();
  }

  Future<void> _run() async {
    if (_running) return;
    final abort = Completer<void>();
    _abort = abort;
    setState(() {
      _running = true;
      _results.clear();
    });
    try {
      await for (final result in runNetworkDiagnostics(
        serverBase: Uri.tryParse(
          widget.sessionController.activeServer?.url ?? '',
        ),
        userId: widget.sessionController.activeServer?.userId,
        headers: widget.sessionController.activeServer == null
            ? const {}
            : mediaServerAuthorizationHeaders(
                widget.sessionController.activeServer!,
              ),
        abortTrigger: abort.future,
      )) {
        if (!mounted || !identical(_abort, abort)) return;
        setState(() => _results[result.stage] = result);
      }
    } on Object {
      if (mounted && identical(_abort, abort)) {
        setState(
          () => _results[NetworkDiagnosticStage.network] =
              const NetworkDiagnosticResult(
                stage: NetworkDiagnosticStage.network,
                status: NetworkDiagnosticStatus.failed,
                message: '诊断未能完成，请检查设备网络状态后重试',
              ),
        );
      }
    } finally {
      if (mounted && identical(_abort, abort)) {
        setState(() {
          _running = false;
          _abort = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('连接诊断'),
    showCupertinoLeadingIcons: true,
    actions: [
      IconButton(
        tooltip: context.l10n.text(_running ? '诊断运行中' : '开始诊断'),
        onPressed: _running ? null : _run,
        icon: _running
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.play_arrow_rounded),
      ),
    ],
    children: [
      StatefulBuilder(
        builder: (page, update) => CoveSettingsSection(
          title: '媒体库访问',
          description: widget.sessionController.servers.isEmpty
              ? '请先添加服务器'
              : '点按服务器，用当前账号读取媒体库列表。耗时包含线路重试，不代表播放速度。',
          children: [
            for (final server in widget.sessionController.servers)
              CoveSettingsTile(
                icon: CupertinoIcons.antenna_radiowaves_left_right,
                title: server.displayName,
                subtitle: running.contains(server.id)
                    ? '正在读取…'
                    : results[server.id] ?? '点按检测',
                enabled: !running.contains(server.id),
                onTap: () async {
                  if (!running.add(server.id)) return;
                  update(() {});
                  final repository = MediaServerRepository();
                  final watch = Stopwatch()..start();
                  try {
                    final items = await repository.libraries(server);
                    results[server.id] =
                        '${items.length} 个媒体库 · ${watch.elapsedMilliseconds} ms';
                  } on MediaServerException catch (error) {
                    final code = error.statusCode;
                    final hint = switch (code) {
                      401 => '请重新登录',
                      403 => '请检查访问权限',
                      404 || 405 => '请检查服务器地址及代理路径',
                      429 => '请求过于频繁，请稍后再试',
                      522 || 524 => '上游连接超时',
                      525 || 526 => '上游证书异常',
                      int status when status >= 500 => '服务器或网关异常',
                      _ => '请检查网络、证书和线路',
                    };
                    results[server.id] =
                        '${code == null ? '连接失败' : 'HTTP $code'} · $hint';
                  } on Object {
                    results[server.id] = '媒体库读取失败，请查看诊断日志';
                  } finally {
                    repository.dispose();
                    running.remove(server.id);
                    if (page.mounted) update(() {});
                  }
                },
              ),
          ],
        ),
      ),
      CoveSettingsSection(
        title: '分阶段网络诊断',
        children: [
          for (final stage in NetworkDiagnosticStage.values)
            _NetworkDiagnosticTile(stage: stage, result: _results[stage]),
        ],
      ),
    ],
  );
}

class _NetworkDiagnosticTile extends StatelessWidget {
  const _NetworkDiagnosticTile({required this.stage, this.result});

  final NetworkDiagnosticStage stage;
  final NetworkDiagnosticResult? result;

  @override
  Widget build(BuildContext context) {
    final value = result;
    final status = value?.status;
    return CoveSettingsTile(
      icon: status == NetworkDiagnosticStatus.running
          ? Icons.sync_rounded
          : status == NetworkDiagnosticStatus.succeeded
          ? Icons.check_circle_outline_rounded
          : status == NetworkDiagnosticStatus.failed
          ? Icons.error_outline_rounded
          : status == NetworkDiagnosticStatus.unsupported
          ? Icons.info_outline_rounded
          : Icons.radio_button_unchecked_rounded,
      title: context.l10n.text(_stageLabel(stage)),
      description: context.l10n.text(value?.message ?? '等待运行'),
      value: value?.elapsed == null
          ? null
          : '${value!.elapsed!.inMilliseconds} ms',
    );
  }
}

String _stageLabel(NetworkDiagnosticStage stage) => switch (stage) {
  NetworkDiagnosticStage.network => '网络可用性',
  NetworkDiagnosticStage.resolution => '服务器地址解析',
  NetworkDiagnosticStage.connection => '服务器连接',
  NetworkDiagnosticStage.authentication => '登录会话',
  NetworkDiagnosticStage.media => '媒体接口',
};
