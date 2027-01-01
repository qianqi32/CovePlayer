import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_modal.dart';
import '../home/forward_widgets.dart';

class PendingWidgetSection extends StatelessWidget {
  const PendingWidgetSection({
    super.key,
    required this.store,
    required this.busy,
    required this.perform,
  });
  final ForwardWidgets store;
  final bool busy;
  final Future<void> Function(Future<String?> Function()) perform;

  Future<void> _confirm(BuildContext context, List<WidgetJson> rows) async {
    final sources = rows
        .map((row) => Uri.parse(row['url']).host)
        .toSet()
        .join('\n');
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: '确认安装同步组件？',
      message: '将下载并运行以下来源的脚本，请确认信任这些来源。\n$sources',
      confirmLabel: '安装',
    );
    if (!confirmed || !context.mounted) return;
    await perform(() async {
      var failed = 0;
      for (final row in rows) {
        try {
          await store.installPending(row);
        } on FormatException {
          failed++;
        }
      }
      if (failed > 0) throw FormatException('$failed 个组件未安装，请查看原因后重试');
      return '安装成功';
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final rows = store.pendingSubscriptions.toList();
      if (rows.isEmpty) return const SizedBox.shrink();
      final available = rows.where((row) => row['url'] != null).toList();
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: CoveCupertinoFormSection(
          title: '待安装同步组件',
          children: [
            if (available.length > 1)
              CupertinoListTile(
                title: const Text('全部安装'),
                onTap: busy ? null : () => _confirm(context, available),
              ),
            for (final row in rows)
              CupertinoListTile(
                title: Text(row['id']),
                subtitle: Text(
                  [
                    if (row['url'] != null) Uri.parse(row['url']).host,
                    row['lastError'] ?? '等待确认',
                  ].join(' · '),
                  maxLines: 3,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: busy
                          ? null
                          : () => perform(() async {
                              await store.ignoreSubscription(row['id']);
                              return null;
                            }),
                      child: const Text('忽略'),
                    ),
                    if (row['url'] != null)
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        onPressed: busy ? null : () => _confirm(context, [row]),
                        child: Text(row['lastError'] == null ? '安装' : '重试'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
