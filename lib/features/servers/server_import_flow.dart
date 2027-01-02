import 'package:flutter/widgets.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../core/domain/danmaku_api_endpoint.dart';
import '../../core/storage/app_preferences.dart';
import 'batch_server_import.dart';
import 'server_import_link.dart';
import 'server_import_preview.dart';
import 'session_controller.dart';

Future<void> openServerImport(
  BuildContext context,
  String link,
  SessionController session,
  AppPreferences preferences,
) async {
  try {
    final draft = ExternalServerImportLink.parse(link);
    await confirmServerImport(
      context,
      [BatchServerParseResult(draft: draft)],
      session,
      preferences,
    );
  } on FormatException {
    if (context.mounted) {
      showCoveFeedback(
        context,
        '服务器导入链接无效，请检查参数',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}

Future<void> confirmServerImport(
  BuildContext context,
  List<BatchServerParseResult> parsed,
  SessionController session,
  AppPreferences preferences,
) async {
  if (!parsed.any((e) => e.isValid)) {
    showCoveFeedback(context, '未找到服务器，请检查导入格式');
    return;
  }
  final drafts = await showCoveDialog<List<BatchServerDraft>>(
    context,
    builder: (_) => ServerImportPreview(
      entries: parsed,
      existing: session.servers.where((s) => !s.isPrivate).toList(),
    ),
  );
  if (drafts == null || !context.mounted) return;
  if (session.isLoading || session.hasRestoreFailure || session.spaceLocked) {
    showCoveFeedback(context, '请先等待加载完成或解锁服务器列表后重新导入');
    return;
  }
  final List<BatchServerImportResult> results;
  try {
    results = await session.importBatch(drafts);
  } catch (_) {
    if (context.mounted) showCoveFeedback(context, '保存服务器失败，请检查本机存储');
    return;
  }
  if (!context.mounted) return;
  final endpoints = [...preferences.danmuApiEndpoints];
  for (final result in results.where((r) => r.isSuccess)) {
    final url = result.draft.danmuUrl;
    if (url.isEmpty) continue;
    final endpoint = DanmuApiEndpoint.tryParse(name: '', baseUrl: url);
    if (endpoint != null &&
        !endpoints.any((e) => e.baseUrl == endpoint.baseUrl)) {
      endpoints.add(endpoint);
    }
  }
  if (endpoints.length > preferences.danmuApiEndpoints.length) {
    try {
      await preferences.setDanmuApiEndpoints(endpoints);
    } catch (_) {
      if (context.mounted) showCoveFeedback(context, '服务器已导入，弹幕接口保存失败');
      return;
    }
  }
  if (!context.mounted) return;
  final failures = results.where((result) => !result.isSuccess).length;
  showCoveFeedback(
    context,
    failures == 0
        ? context.l10n.format('已导入 {count} 个服务器', {'count': results.length})
        : '${context.l10n.format('已导入 {success} 个，{failures} 个未能连接', {'success': results.length - failures, 'failures': failures})}\n${results.map((r) => r.error).nonNulls.toSet().take(3).join(' · ')}',
    severity: failures == 0
        ? CoveFeedbackSeverity.success
        : CoveFeedbackSeverity.warning,
  );
}
