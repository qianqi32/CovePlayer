import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../core/domain/danmaku_api_endpoint.dart';
import 'batch_server_import.dart';
import 'server_import_link.dart';
import 'server.dart';

class ServerImportPreview extends StatefulWidget {
  const ServerImportPreview({
    super.key,
    required this.entries,
    this.existing = const [],
  });
  final List<Server> existing;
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

  bool _matches(_Row row) {
    final url = ImportRoutes.normalize(row.primary.text.trim());
    final username = row.user.text.trim();
    return widget.existing.any(
      (s) =>
          s.kind == row.draft.kind &&
          (ImportRoutes.normalize(s.url) == url ||
              ImportRoutes.normalize(s.originUrl) == url) &&
          (username.isNotEmpty
              ? s.userName == username
              : row.draft.userId.isNotEmpty && s.userId == row.draft.userId),
    );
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
            if (rows.length > 1)
              Row(
                children: [
                  Checkbox(
                    value: rows.every((r) => r.selected),
                    onChanged: (v) => setState(() {
                      for (final row in rows) {
                        row.selected = v == true;
                      }
                    }),
                  ),
                  Expanded(
                    child: Text(
                      '全选 · 已选 ${rows.where((r) => r.selected).length}/${rows.length} · 预计合并 ${rows.where((r) => r.selected && _matches(r)).length}',
                    ),
                  ),
                ],
              ),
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
        if (_matches(row)) const Text('本机已有相同账号，预计合并'),
        if (rows.length > 1)
          TextButton(
            onPressed: () => setState(() => row.editing = !row.editing),
            child: Text(
              row.editing
                  ? '收起账号'
                  : '${row.user.text} · ${row.primary.text}\n${row.routeCount} 条备用线路 · ${row.password.text.isEmpty && d.accessToken.isNotEmpty ? "令牌" : "密码"}登录 · 编辑',
            ),
          ),
        if (rows.length == 1 || row.editing) ..._fields(row),
      ],
    );
  }

  List<Widget> _fields(_Row row) {
    final d = row.draft;
    return [
      if (d.remark.isNotEmpty) Text(d.remark),
      if (d.iconUrl != null) Text('图标来源 · ${Uri.parse(d.iconUrl!).host}'),
      CoveTextField(
        controller: row.primary,
        label: '主线路',
        onChanged: (_) => setState(() {}),
      ),
      TextButton(
        onPressed: () => setState(() => row.expanded = !row.expanded),
        child: Text(
          '备用线路 ${row.routeCount} 条 · ${row.expanded ? "收起" : "展开编辑"}',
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
      CoveTextField(
        controller: row.user,
        label: '用户名',
        onChanged: (_) => setState(() {}),
      ),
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
    ];
  }
}

class _Row {
  _Row(this.draft);
  final BatchServerDraft draft;
  bool selected = true, expanded = false, editing = false;
  int get routeCount =>
      urls.text.split('\n').where((line) => line.trim().isNotEmpty).length;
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
