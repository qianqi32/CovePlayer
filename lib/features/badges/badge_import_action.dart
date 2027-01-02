import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../../app/cove_modal.dart';
import '../../app/cove_feedback.dart';
import 'badge_catalog.dart';
import 'local_badge_pack.dart';

Future<void> importLocalBadges(BuildContext context) async {
  final catalog = BadgeCatalog.shared;
  try {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '徽章包', extensions: ['json', 'zip']),
      ],
    );
    if (file == null) return;
    if (await file.length() > badgeBudget) {
      throw const FormatException('徽章包超过 4 MiB');
    }
    final pack = await compute(parseLocalBadgePack, (
      file.name,
      await file.readAsBytes(),
    ));
    if (!context.mounted) return;
    await showCoveConfirmationDialog(
      context,
      title: pack.name,
      message:
          '共 ${pack.count} 条规则，${pack.invalid.length} 条无效。\n${pack.groups.values.expand((g) => g.rules).take(8).map((r) => r.name).join(' · ')}',
      confirmLabel: '导入',
      failureMessage: '导入失败',
      onConfirm: () async {
        await catalog.update(() {
          catalog.packs[pack.url] = pack;
          catalog.enabled = true;
        });
        if (catalog.error != null) throw StateError('保存失败');
      },
    );
  } on Object catch (error) {
    if (!context.mounted) return;
    showCoveFeedback(
      context,
      error is FormatException && error.source == null
          ? error.message
          : '无法导入徽章包，请检查文件格式和大小',
      severity: CoveFeedbackSeverity.warning,
    );
  }
}
