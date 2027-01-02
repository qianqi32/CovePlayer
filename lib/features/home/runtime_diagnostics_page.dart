import 'startup_history_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../player/mpv_log_rotation_stub.dart'
    if (dart.library.io) '../../player/mpv_log_rotation.dart';

import 'package:flutter/services.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../app/cove_cupertino_design.dart';
import 'cupertino_home_components.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/diagnostics/diagnostic_export.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../player/playback_inspector.dart';
part 'crash_diagnostics_page.dart';

class RuntimeDiagnosticsPage extends StatefulWidget {
  const RuntimeDiagnosticsPage({
    super.key,
    this.log,
    this.reporter,
    this.detailed = false,
  });
  final bool detailed;

  final RuntimeDiagnosticLog? log;
  final CrashReporter? reporter;

  @override
  State<RuntimeDiagnosticsPage> createState() => _RuntimeDiagnosticsPageState();
}

class _RuntimeDiagnosticsPageState extends State<RuntimeDiagnosticsPage> {
  late final RuntimeDiagnosticLog _log;
  late final CrashReporter _reporter;
  Future<void> _setRemoteEnabled(bool enabled) async {
    setState(() => _busy = true);
    final changed = await _reporter.setRemoteEnabled(enabled);
    if (!mounted) return;
    setState(() => _busy = false);
    showCoveFeedback(
      context,
      context.l10n.text(
        changed
            ? enabled
                  ? '匿名崩溃报告已开启'
                  : '匿名崩溃报告已关闭'
            : '无法更改匿名上报设置',
      ),
      severity: changed
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.error,
    );
  }

  final _scroll = ScrollController();
  var _busy = false, _parsed = true, _wrap = true;
  late bool _details;
  var _level = 'ALL', _query = '';

  @override
  void initState() {
    super.initState();
    _log = widget.log ?? RuntimeDiagnosticLog.instance;
    _reporter = widget.reporter ?? CrashReporter.instance;
    _details = widget.detailed;
    if (_details) _reporter.markReviewed();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) showCoveFeedback(context, '日志已复制');
    } on PlatformException {
      if (mounted) {
        showCoveFeedback(context, '复制失败', severity: CoveFeedbackSeverity.error);
      }
    }
  }

  Future<void> _clear() async {
    if (!await showCoveConfirmationDialog(
      context,
      title: '立即清空日志？',
      message: '运行日志、MPV 日志文件和本地崩溃记录将被同时删除，无法恢复。',
      confirmLabel: '清空',
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await clearMpvLogs();
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          'MPV 日志清理失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted) return;
    _reporter.clearReports();
    _log.clear();
    PlaybackSupportBundle.clearLastPublished();
    setState(() {});
  }

  void _tab(bool details) {
    setState(() {
      _details = details;
      if (!details && _level == 'CRASH') _level = 'ALL';
    });
    if (details) _reporter.markReviewed();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _menu(IconData icon, String label, List<CoveMenuAction> actions) =>
      CoveMenuButton(
        actions: actions,
        builder: (_, open, _) => CoveCupertinoGlassIconButton(
          icon: icon,
          label: label,
          onPressed: _busy ? null : open,
        ),
      );

  Widget _header(List<_LogRow> rows) => Row(
    children: [
      CoveCupertinoGlassIconButton(
        icon: CupertinoIcons.back,
        label: '返回',
        onPressed: () => Navigator.maybePop(context),
      ),
      const Spacer(),
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          _menu(CupertinoIcons.slider_horizontal_3, '级别筛选', [
            for (final level in ['ALL', 'INFO', 'WARNING', 'ERROR', 'CRASH'])
              CoveMenuAction(
                label: level,
                selected: _level == level,
                onPressed: () {
                  setState(() => _level = level);
                  if (level == 'CRASH') _tab(true);
                },
              ),
          ]),
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.share,
            label: '复制当前日志',
            onPressed: rows.isEmpty
                ? null
                : () => _copy(rows.map((e) => e.full).join('\n\n')),
          ),
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.arrow_down_to_line,
            label: '导出支持包',
            onPressed: _busy ? null : _exportSupportBundle,
          ),
          _menu(CupertinoIcons.ellipsis_circle, '更多', [
            CoveMenuAction(
              label: '解析视图',
              selected: _parsed,
              onPressed: () => setState(() => _parsed = !_parsed),
            ),
            CoveMenuAction(
              label: '自动换行',
              selected: _wrap,
              onPressed: _parsed ? null : () => setState(() => _wrap = !_wrap),
            ),
            CoveMenuAction(
              label: '增强日志模式',
              selected: _log.enhancedLogging,
              onPressed: () => _setEnhancedLogging(!_log.enhancedLogging),
            ),
            if (!kIsWeb) ...[
              CoveMenuAction(
                label: '写入 MPV 脱敏日志（最多 20 MB）',
                selected: writingMpvLogs,
                onPressed: () => setState(() {
                  writingMpvLogs = !writingMpvLogs;
                  if (writingMpvLogs) _log.enableEnhancedLogging();
                }),
              ),
              CoveMenuAction(label: '查看 MPV 日志文件', onPressed: _viewMpvLogs),
              CoveMenuAction(label: '仅清理 MPV 日志文件', onPressed: _clearMpvFiles),
            ],
            if (_reporter.remoteAvailable)
              CoveMenuAction(
                label: '匿名崩溃上报',
                selected: _reporter.remoteEnabled,
                onPressed: () => _setRemoteEnabled(!_reporter.remoteEnabled),
              ),
            CoveMenuAction(
              label: '滚动到顶部',
              separatorBefore: true,
              onPressed: () => _scroll.jumpTo(0),
            ),
            CoveMenuAction(
              label: '滚动到底部',
              onPressed: () => _scroll.jumpTo(_scroll.position.maxScrollExtent),
            ),
            CoveMenuAction(
              label: '立即清空日志',
              separatorBefore: true,
              destructive: true,
              onPressed: _clear,
            ),
          ]),
        ],
      ),
    ],
  );

  Widget _row(_LogRow row) {
    final secondary = CoveCupertinoTypography.metadata(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: CoveCupertinoGroupedSurface(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showCoveAdaptiveSheet<void>(
            context,
            builder: (sheet) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.name,
                            style: CoveCupertinoTypography.sectionTitle(sheet),
                          ),
                        ),
                        IconButton(
                          tooltip: '复制',
                          onPressed: () => _copy(row.full),
                          icon: const Icon(CupertinoIcons.doc_on_doc),
                        ),
                      ],
                    ),
                    SelectableText(
                      row.full,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Container(
                      width: 23,
                      height: 23,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: row.color,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: Text(
                        row.level[0],
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      row.timestamp,
                      style: secondary.copyWith(fontSize: 11),
                    ),
                  ],
                ),
                Text(row.path, style: secondary),
                if (row.summary.isNotEmpty)
                  Text(
                    row.summary,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.35),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_log, _reporter]),
    builder: (context, _) {
      final rows =
          _LogRow.records(_log, _reporter, _details)
              .where(
                (row) =>
                    (_level == 'ALL' || row.level == _level) &&
                    row.full.toLowerCase().contains(_query),
              )
              .toList()
            ..sort((a, b) => b.time.compareTo(a.time));
      final raw = Text(
        rows.map((e) => e.full).join('\n'),
        softWrap: _wrap,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          height: 1.4,
        ),
      );
      return CoveCupertinoPage(
        title: '日志',
        role: CoveCupertinoPageRole.standard,
        header: _header(rows),
        scrollController: _scroll,
        children: [
          Text(
            '日志',
            style: Theme.of(context).textTheme.headlineLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const StartupHistoryCard(),
          prism.SearchField(
            hintText: '搜索',
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          prism.SegmentedControl<bool>(
            segments: const [(false, '运行日志'), (true, '详细日志')],
            value: _details,
            onChanged: _tab,
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('没有匹配的日志')),
            )
          else if (_parsed)
            ...rows.map(_row)
          else if (_wrap)
            raw
          else
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: raw),
        ],
      );
    },
  );

  Future<void> _setEnhancedLogging(bool enabled) async {
    if (enabled) {
      _log.enableEnhancedLogging();
    } else {
      _log.disableEnhancedLogging();
    }
    if (!mounted) return;
    showCoveFeedback(
      context,
      context.l10n.text(enabled ? '增强日志已开启' : '增强日志已关闭'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  Future<void> _clearMpvFiles() async {
    if (!await showCoveConfirmationDialog(
      context,
      title: '清理 MPV 日志文件？',
      message: '清理本机的 MPV 日志文件，保留运行日志和崩溃记录。',
      confirmLabel: '清理',
      destructive: true,
    )) {
      return;
    }
    try {
      await clearMpvLogs();
      if (mounted) showCoveFeedback(context, 'MPV 日志文件已清理');
    } on Object {
      if (mounted) {
        showCoveFeedback(context, '清理失败', severity: CoveFeedbackSeverity.error);
      }
    }
  }

  Future<void> _viewMpvLogs() async {
    try {
      final value = await readMpvLogs();
      if (!mounted) return;
      final lines = value.split('\n');
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: const Text('MPV 日志文件')),
            body: value.isEmpty
                ? const Center(child: Text('暂无日志文件'))
                : ListView.builder(
                    itemCount: lines.length,
                    itemBuilder: (_, i) => SelectableText(lines[i]),
                  ),
          ),
        ),
      );
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '读取 MPV 日志失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _exportSupportBundle() async {
    final String files;
    try {
      files = await readMpvLogs();
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '读取 MPV 日志失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted) return;
    final playback = PlaybackSupportBundle.captureForExport();
    final content = [
      'CovePlayer support bundle',
      'Generated at: ${DateTime.now().toUtc().toIso8601String()}',
      '',
      _log.exportPlainText(title: 'Runtime diagnostics'),
      '',
      playback?.toPlainText() ??
          'CovePlayer playback support bundle\nNo session recorded.',
      '',
      _reporter.exportPlainText(),
      if (files.isNotEmpty) files,
    ].join('\n');
    return _exportText(
      fileName:
          'CovePlayer-support-bundle-${DateTime.now().millisecondsSinceEpoch}.txt',
      content: content,
      successMessage: '支持包已导出',
    );
  }

  Future<void> _exportText({
    required String fileName,
    required String content,
    required String successMessage,
  }) async {
    setState(() => _busy = true);
    try {
      final saved = await exportDiagnosticText(
        fileName: fileName,
        content: content,
      );
      if (saved && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(successMessage),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('导出诊断信息失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
