import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../core/domain/danmaku_api_endpoint.dart';
import 'batch_server_import.dart';

class ServerImportPreview extends StatefulWidget {
  const ServerImportPreview({super.key, required this.entries});
  final List<BatchServerParseResult> entries;
  @override
  State<ServerImportPreview> createState() => _PreviewState();
}

class _PreviewState extends State<ServerImportPreview> {
  late final rows = [
    for (final entry in widget.entries)
      if (entry.draft != null) _Row(entry.draft!),
  ];
  String? error;
  @override
  void dispose() {
    for (final row in rows) {
      row.dispose();
    }
    super.dispose();
  }

  void accept() {
    try {
      final drafts = [for (final row in rows) row.read()];
      if (drafts.isEmpty) return;
      Navigator.pop(context, drafts);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text('确认导入 ${rows.length} 个服务器'),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (error != null) Text(error!),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in widget.entries)
                  if (!item.isValid) Text(item.error!),
                for (final row in rows)
                  Padding(
                    key: ObjectKey(row),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(row.draft.kind.label)),
                            IconButton(
                              tooltip: '移除',
                              onPressed: () {
                                setState(() => rows.remove(row));
                                row.dispose();
                              },
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ],
                        ),
                        CoveTextField(
                          controller: row.urls,
                          label: '服务器地址与备用线路（每行一个）',
                          minLines: 1,
                          maxLines: 5,
                        ),
                        CoveTextField(controller: row.user, label: '用户名'),
                        CoveTextField(
                          controller: row.password,
                          label: '密码',
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                        ),
                        if (row.draft.danmuUrl.isNotEmpty)
                          CoveTextField(
                            controller: row.danmu,
                            label: '弹幕接口（留空跳过）',
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
      CoveDialogAction(
        label: '开始验证并导入',
        tone: CoveButtonTone.filled,
        onPressed: rows.isEmpty ? null : accept,
      ),
    ],
  );
}

class _Row {
  _Row(this.draft);
  final BatchServerDraft draft;
  late final urls = TextEditingController(
    text: [draft.url, ...draft.routes].join('\n'),
  );
  late final user = TextEditingController(text: draft.username);
  late final password = TextEditingController(text: draft.password);
  late final danmu = TextEditingController(text: draft.danmuUrl);
  void dispose() {
    urls.dispose();
    user.dispose();
    password.dispose();
    danmu.dispose();
  }

  BatchServerDraft read() {
    final addresses = urls.text
        .split('\n')
        .where((e) => e.trim().isNotEmpty)
        .map((v) => serverImportUrl(v))
        .toList();
    if (addresses.isEmpty ||
        addresses.contains(null) ||
        addresses.length > 12 ||
        user.text.trim().isEmpty) {
      throw const FormatException('请填写用户名及有效地址，最多 12 条线路');
    }
    final endpoint = danmu.text.trim();
    if (endpoint.isNotEmpty &&
        DanmuApiEndpoint.tryParse(name: '', baseUrl: endpoint) == null) {
      throw const FormatException('请检查弹幕接口地址');
    }
    return BatchServerDraft(
      line: draft.line,
      url: addresses.first!,
      routes: addresses.skip(1).nonNulls.toList(),
      username: user.text.trim(),
      password: password.text,
      kind: draft.kind,
      danmuUrl: endpoint,
    );
  }
}
