import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../core/domain/danmaku_api_endpoint.dart';
import 'batch_server_import.dart';
import 'server_import_link.dart';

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
      final drafts = [
        for (final row in rows)
          if (row.selected) row.read(),
      ];
      if (drafts.isEmpty) return;
      Navigator.pop(context, drafts);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text('确认导入 ${rows.where((r) => r.selected).length} 个服务器'),
    content: Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('请核对地址和账号。确认后才会联网验证，匹配的账号将合并更新。'),
            if (error != null) Text(error!),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in widget.entries)
                    if (!item.isValid) Text(item.error!),
                  for (final row in rows) _card(row),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
      CoveDialogAction(
        label: '开始验证并导入',
        tone: CoveButtonTone.filled,
        onPressed: rows.any((r) => r.selected) ? accept : null,
      ),
    ],
  );
  Widget _card(_Row row) {
    final d = row.draft;
    return Column(
      key: ObjectKey(row),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              value: row.selected,
              onChanged: (v) => setState(() => row.selected = v == true),
            ),
            Expanded(
              child: Text(
                [
                  d.kind.label,
                  if (d.displayName.isNotEmpty) d.displayName,
                  if (d.isPrivate) '私密',
                ].join(' · '),
              ),
            ),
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
        if (d.remark.isNotEmpty) Text(d.remark),
        if (d.iconUrl != null) Text('图标来源 · ${Uri.parse(d.iconUrl!).host}'),
        CoveTextField(controller: row.primary, label: '主线路'),
        TextButton(
          onPressed: () => setState(() => row.expanded = !row.expanded),
          child: Text(
            '备用线路 ${row.urls.text.split("\n").where((v) => v.trim().isNotEmpty).length} 条 · ${row.expanded ? "收起" : "展开编辑"}',
          ),
        ),
        if (row.expanded)
          CoveTextField(
            controller: row.urls,
            label: '地址 ; 名称（每行一条，最多 64 条）',
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
          ),
        CoveTextField(controller: row.user, label: '用户名'),
        if (d.accessToken.isNotEmpty) const Text('密码留空将使用令牌校验导入，或补填密码重新登录'),
        CoveTextField(
          controller: row.password,
          label: '密码',
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
        ),
        if (d.danmuUrl.isNotEmpty)
          CoveTextField(controller: row.danmu, label: '弹幕接口（留空跳过）'),
      ],
    );
  }
}

class _Row {
  _Row(this.draft);
  final BatchServerDraft draft;
  bool selected = true, expanded = false;
  late final primary = TextEditingController(text: draft.url);
  late final urls = TextEditingController(
    text: [
      for (final r in draft.allRoutes)
        r.name.isEmpty ? r.url : '${r.url} ; ${r.name}',
    ].join('\n'),
  );
  late final user = TextEditingController(text: draft.username);
  late final password = TextEditingController(text: draft.password);
  late final danmu = TextEditingController(text: draft.danmuUrl);
  void dispose() {
    primary.dispose();
    urls.dispose();
    user.dispose();
    password.dispose();
    danmu.dispose();
  }

  BatchServerDraft read() {
    final url = serverImportUrl(primary.text);
    if (url == null ||
        (user.text.trim().isEmpty &&
            (draft.accessToken.isEmpty || password.text.isNotEmpty))) {
      throw const FormatException('请填写用户名及有效地址');
    }
    final routes = ImportRoutes(url);
    for (final line in urls.text.split('\n')) {
      routes.line(line);
    }
    final endpoint = danmu.text.trim();
    if (endpoint.isNotEmpty &&
        DanmuApiEndpoint.tryParse(name: '', baseUrl: endpoint) == null) {
      throw const FormatException('请检查弹幕接口地址');
    }
    return BatchServerDraft(
      line: draft.line,
      url: url,
      routes: routes.urls,
      namedRoutes: routes.named,
      displayName: draft.displayName,
      remark: draft.remark,
      accessToken: draft.accessToken,
      userId: draft.userId,
      iconUrl: draft.iconUrl,
      isPrivate: draft.isPrivate,
      hiddenLibraryIds: draft.hiddenLibraryIds,
      libraryOrder: draft.libraryOrder,
      username: user.text.trim(),
      password: password.text,
      kind: draft.kind,
      danmuUrl: endpoint,
    );
  }
}
