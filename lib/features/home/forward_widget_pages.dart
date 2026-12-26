import '../../app/cove_modal.dart';

import 'package:prism_ui/prism_ui.dart' as prism;

import '../../app/cove_cupertino_design.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_settings.dart';
import '../../core/domain/cupertino_home_configuration.dart';
import '../../core/storage/app_preferences.dart' show AppPreferences;
import '../library/tmdb_api.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'forward_widgets.dart';

String _description(WidgetJson meta) =>
    meta['description']?.toString() ??
    (meta['modules'] as List)
        .take(3)
        .map((m) => m['title'] ?? m['functionName'])
        .join(' · ');

bool get forwardWidgetsAvailable =>
    defaultTargetPlatform == TargetPlatform.android;

class ForwardWidgetCenter extends StatefulWidget {
  const ForwardWidgetCenter({super.key, required this.preferences});
  final AppPreferences preferences;

  @override
  State<ForwardWidgetCenter> createState() => _ForwardWidgetCenterState();
}

class _ForwardWidgetCenterState extends State<ForwardWidgetCenter> {
  final store = ForwardWidgets.instance;
  bool busy = false;
  String url = '';

  Future<void> _perform(Future<String?> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final message = await action();
      if (mounted && message != null) showCoveFeedback(context, message);
    } catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error is FormatException ? error.message : '操作失败，请检查文件、网络和系统 WebView',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _file([String? id]) async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'ForwardWidget',
          extensions: ['js', 'fwd', 'json'],
          mimeTypes: ['*/*'],
        ),
      ],
    );
    if (file == null) return null;
    if (await file.length() > ForwardWidgets.limit) {
      throw const FormatException('文件超过 2 MB');
    }
    return store.install(await file.readAsString(), updating: id);
  }

  Future<String?> _link() async {
    final controller = TextEditingController(text: url);
    final accepted = await prism
        .showFloatingDialog<bool>(
          context: context,
          child: Center(
            child: Builder(
              builder: (dialog) => CoveCupertinoAlert(
                title: const Text('从链接导入'),
                content: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: CupertinoTextField(
                    controller: controller,
                    enableIMEPersonalizedLearning: false,
                    enableSuggestions: false,
                    placeholder: 'JS 或 .fwd 订阅地址',
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    autofocus: true,
                    onChanged: (text) => url = text.trim(),
                  ),
                ),
                actions: [
                  CoveCupertinoAlertAction(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('取消'),
                  ),
                  CoveCupertinoAlertAction(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('导入'),
                  ),
                ],
              ),
            ),
          ),
        )
        .whenComplete(controller.dispose);
    if (accepted != true) return null;
    final message = await store.install(await store.download(url), url: url);
    url = '';
    return message;
  }

  Future<String?> _manage(BuildContext context, WidgetJson entry) async {
    final meta = entry['meta'];
    final String id = meta['id'];
    final String? link = entry['url'];
    final String? subscription = entry['subscription'];
    final action = await showCoveActionSheet<String>(
      context: context,
      builder: (sheet) => CoveActionSheet(
        title: Text(meta['title']),
        actions: [
          if (entry['builtin'] != true)
            CoveSheetAction(
              onPressed: () => Navigator.pop(sheet, 'update'),
              child: Text(link == null ? '从文件更新' : '更新组件'),
            ),
          if (subscription != null)
            CoveSheetAction(
              onPressed: () => Navigator.pop(sheet, 'subscribe'),
              child: const Text('更新整个订阅'),
            ),
          if (entry['builtin'] != true)
            CoveSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(sheet, 'delete'),
              child: const Text('删除组件及其存储'),
            ),
        ],
        cancelButton: CoveSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('取消'),
        ),
      ),
    );
    if (action == 'update') {
      if (link == null) return _file(id);
      return store.install(await store.download(link), url: link, updating: id);
    }
    if (action == 'subscribe' && subscription != null) {
      return store.install(
        await store.download(subscription),
        url: subscription,
      );
    }
    if (action == 'delete') await store.change(id);
    return null;
  }

  Future<void> _import() async {
    final link = await showCoveActionSheet<bool>(
      context: context,
      builder: (sheet) => CoveActionSheet(
        title: const Text('导入 JS 组件或 FWD 订阅'),
        message: const Text('组件会运行 JavaScript 并可访问公网，请仅导入可信来源。'),
        actions: [
          CoveSheetAction(
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('从链接导入'),
          ),
          CoveSheetAction(
            onPressed: () => Navigator.pop(sheet, false),
            child: const Text('从本地文件导入'),
          ),
        ],
        cancelButton: CoveSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('取消'),
        ),
      ),
    );
    if (mounted && link != null) await _perform(link ? _link : _file);
  }

  Future<void> _details(WidgetJson entry) async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => ForwardModulePicker(
          entry: entry,
          manage: _manage,
          preferences: widget.preferences,
          initial: const CupertinoHomeDataSourceConfiguration(
            provider: CupertinoHomeDataProvider.script,
          ),
          tmdbToken: widget.preferences.tmdbReadAccessToken,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: store.ready,
    builder: (context, snapshot) {
      final subscriptions = store.entries
          .map((entry) => entry['subscription'])
          .whereType<String>()
          .toSet();
      return CoveSettingsPage(
        title: '组件中心',
        showCupertinoLeadingIcons: true,
        actions: [
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed:
                busy ||
                    snapshot.connectionState != ConnectionState.done ||
                    snapshot.hasError
                ? null
                : _import,
            child: const Icon(CupertinoIcons.plus, semanticLabel: '导入组件'),
          ),
        ],
        children: [
          if (busy || snapshot.connectionState == ConnectionState.waiting)
            const CupertinoActivityIndicator(),
          if (snapshot.hasError || store.failedBuiltins.isNotEmpty)
            CoveSettingsTile(
              icon: CupertinoIcons.arrow_clockwise,
              title: snapshot.hasError
                  ? '读取组件库失败'
                  : '${store.failedBuiltins.join('、')} 初始化失败',
              subtitle: '轻点重新加载',
              onTap: busy
                  ? null
                  : () => _perform(() async {
                      await store.retry();
                      return null;
                    }),
            ),
          for (final builtin in [true, false])
            if (store.entries.any(
              (entry) => (entry['builtin'] == true) == builtin,
            ))
              CoveSettingsSection(
                title: builtin ? '内置组件' : '已安装',
                children: [
                  for (final entry in store.entries.where(
                    (entry) => (entry['builtin'] == true) == builtin,
                  ))
                    CoveSettingsTile(
                      icon: CupertinoIcons.square_grid_2x2,
                      title: entry['meta']['title'],
                      subtitle: [
                        if (!entry['enabled']) '已停用',
                        _description(entry['meta']),
                      ].join(' · '),
                      trailing: CupertinoButton.tinted(
                        borderRadius: BorderRadius.circular(24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 32),
                        onPressed: busy ? null : () => _details(entry),
                        child: const Text('查看'),
                      ),
                      onTap: busy ? null : () => _details(entry),
                    ),
                ],
              ),
          if (subscriptions.isNotEmpty)
            CoveSettingsSection(
              title: '组件订阅',
              children: [
                for (final link in subscriptions)
                  CoveSettingsTile(
                    icon: CupertinoIcons.arrow_clockwise,
                    title: Uri.parse(link).host,
                    subtitle: '更新订阅中的所有组件',
                    onTap: busy
                        ? null
                        : () => _perform(
                            () async => store.install(
                              await store.download(link),
                              url: link,
                            ),
                          ),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

CupertinoHomeComponentConfiguration _posterComponent(
  CupertinoHomeDataSourceConfiguration source,
) => CupertinoHomeComponentConfiguration(
  id: 'component_${DateTime.now().microsecondsSinceEpoch}',
  source: CupertinoHomeComponentSource.featured,
  view: CupertinoHomeComponentView.poster,
  title: source.filterName,
  dataSource: source,
);

class ForwardModulePicker extends StatefulWidget {
  const ForwardModulePicker({
    super.key,
    this.entry,
    this.manage,
    required this.initial,
    required this.preferences,
    required this.tmdbToken,
  });
  final WidgetJson? entry;
  final Future<String?> Function(BuildContext, WidgetJson)? manage;
  final CupertinoHomeDataSourceConfiguration initial;
  final AppPreferences preferences;
  final String tmdbToken;

  @override
  State<ForwardModulePicker> createState() => _ForwardModulePickerState();
}

class _ForwardModulePickerState extends State<ForwardModulePicker> {
  final store = ForwardWidgets.instance;
  bool loading = false;

  Future<void> _select(WidgetJson meta, WidgetJson module) async {
    if (loading) return;
    WidgetJson preset = {};
    if (module['type'] == 'category') {
      setState(() => loading = true);
      final client = TmdbClient(
        token: widget.tmdbToken,
        preferences: widget.preferences,
      );
      try {
        final rows = await store.categories(
          meta['id'],
          module['functionName'],
          client,
        );
        if (!mounted) return;
        if (rows.isEmpty) throw const FormatException('没有可用的分类');
        final category = await showCoveActionSheet<WidgetJson>(
          context: context,
          builder: (sheet) => CoveActionSheet(
            title: Text(module['title'] ?? '分类'),
            actions: [
              for (final row in rows)
                CoveSheetAction(
                  onPressed: () => Navigator.pop(sheet, row),
                  child: Text('${row['name'] ?? row['title'] ?? row['id']}'),
                ),
            ],
            cancelButton: CoveSheetAction(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('取消'),
            ),
          ),
        );
        if (category == null || !mounted) return;
        preset = category['params'];
        final targets = (meta['modules'] as List).whereType<WidgetJson>().where(
          (target) {
            final names = (target['params'] as List? ?? [])
                .whereType<Map>()
                .map((field) => field['name']);
            return target['type'] != 'category' &&
                preset.keys.every(names.contains);
          },
        );
        if (targets.isEmpty) throw const FormatException('没有匹配此分类参数的影片模块');
        module = targets.first;
      } catch (error) {
        if (mounted) {
          showCoveFeedback(
            context,
            error is FormatException ? error.message : '分类加载失败',
          );
        }
        return;
      } finally {
        client.dispose();
        if (mounted) setState(() => loading = false);
      }
    }
    if (!mounted) return;
    final result = await Navigator.of(context)
        .push<CupertinoHomeDataSourceConfiguration>(
          CupertinoPageRoute(
            builder: (_) => _ModuleForm(
              meta: meta,
              module: module,
              initial: widget.initial,
              preset: preset,
              picker: widget,
            ),
          ),
        );
    if (mounted && result != null) Navigator.pop(context, result);
  }

  Future<void> _change(WidgetJson entry, {bool toggle = false}) async {
    if (loading) return;
    setState(() => loading = true);
    final String id = entry['meta']['id'];
    try {
      if (toggle) {
        await store.change(id, enabled: entry['enabled'] != true);
      } else {
        final message = await widget.manage!(context, entry);
        if (!mounted) return;
        if (!store.entries.any((e) => e['meta']['id'] == id)) {
          Navigator.pop(context);
        } else if (message != null) {
          showCoveFeedback(context, message);
        }
      }
    } catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error is FormatException ? error.message : '组件操作失败，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _logs(String id) {
    showCoveAdaptiveSheet<void>(
      context,
      longList: true,
      builder: (_) => StatefulBuilder(
        builder: (context, refresh) {
          final logs = store.logs(id);
          return Column(
            children: [
              CoveModalHeader(
                title: '运行日志',
                cupertinoTrailing: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: logs.isEmpty
                      ? null
                      : () => refresh(() => store.clearLogs(id)),
                  child: Text(
                    '清空',
                    style: TextStyle(
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: logs.isEmpty
                    ? const Center(child: Text('暂无运行记录'))
                    : ListView.builder(
                        itemCount: logs.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          child: Text(
                            logs[index],
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _overview(WidgetJson entry) {
    final WidgetJson meta = entry['meta'];
    final enabled = entry['enabled'] == true;
    final host = Uri.tryParse(entry['url'] ?? '')?.host;
    return Column(
      children: [
        const Icon(CupertinoIcons.square_grid_2x2_fill, size: 48),
        const SizedBox(height: 8),
        Text(
          meta['title'],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final label in [
              enabled ? '已启用' : '已停用',
              '${meta['modules'].length} 个源',
              entry['builtin'] == true ? '内置' : '第三方',
            ])
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: CupertinoColors.tertiarySystemFill.resolveFrom(
                    context,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label, style: const TextStyle(fontSize: 13)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        CoveCupertinoGroupedSurface(
          child: Column(
            children: [
              CupertinoListTile(
                title: const Text('版本'),
                additionalInfo: Text('${meta['version'] ?? '未知'}'),
              ),
              CupertinoListTile(
                title: const Text('作者'),
                additionalInfo: Text('${meta['author'] ?? '未知'}'),
              ),
              if (host != null && host.isNotEmpty)
                CupertinoListTile(
                  title: const Text('来源'),
                  additionalInfo: Text(host),
                ),
              CupertinoListTile(
                title: const Text('描述'),
                subtitle: Text(_description(meta)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CupertinoButton.tinted(
                onPressed: loading ? null : () => _change(entry, toggle: true),
                child: Text(enabled ? '禁用' : '启用'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CupertinoButton.tinted(
                onPressed: () => _logs(meta['id']),
                child: const Text('日志'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: store.ready,
    builder: (context, snapshot) {
      final detail = store.entries
          .where((e) => e['meta']['id'] == widget.entry?['meta']['id'])
          .firstOrNull;
      return CoveSettingsPage(
        title: widget.entry == null ? '选择组件' : '组件详情',
        showCupertinoLeadingIcons: true,
        actions: [
          if (detail != null && detail['builtin'] != true)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: loading ? null : () => _change(detail),
              child: const Icon(CupertinoIcons.ellipsis, semanticLabel: '管理组件'),
            ),
        ],
        children: [
          if (detail != null) _overview(detail),
          if (loading || snapshot.connectionState == ConnectionState.waiting)
            const CupertinoActivityIndicator(),
          if (snapshot.hasError) const Text('读取组件库失败'),
          for (final entry in detail == null ? store.enabledEntries : [detail])
            CoveSettingsSection(
              title: detail == null
                  ? entry['meta']['title']
                  : '数据源 (${entry['meta']['modules'].length})',
              children: [
                for (final module in entry['meta']['modules'])
                  CoveSettingsTile(
                    icon: CupertinoIcons.rectangle_stack,
                    title: module['title'] ?? module['functionName'],
                    subtitle: [
                      if (module['description'] != null) module['description'],
                      '${(module['params'] as List? ?? []).length} 个参数',
                      if (module['timeout'] != null) '超时 ${module['timeout']}s',
                      '缓存 ${module['cacheDuration'] ?? 300}s',
                    ].join(' · '),
                    onTap: loading || entry['enabled'] != true
                        ? null
                        : () => _select(entry['meta'], module),
                  ),
              ],
            ),
          if (widget.entry == null)
            CoveSettingsSection(
              children: [
                CoveSettingsTile(
                  title: '管理与导入组件',
                  icon: CupertinoIcons.plus_circle,
                  onTap: () async {
                    await Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) => ForwardWidgetCenter(
                          preferences: widget.preferences,
                        ),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _ModuleForm extends StatefulWidget {
  const _ModuleForm({
    required this.meta,
    required this.module,
    required this.initial,
    required this.preset,
    required this.picker,
  });
  final ForwardModulePicker picker;
  final WidgetJson preset;
  final WidgetJson meta;
  final WidgetJson module;
  final CupertinoHomeDataSourceConfiguration initial;

  @override
  State<_ModuleForm> createState() => _ModuleFormState();
}

class _ModuleFormState extends State<_ModuleForm> {
  late final fields = <String, WidgetJson>{
    for (final field in [
      ...?widget.meta['globalParams'] as List?,
      ...?widget.module['params'] as List?,
    ].whereType<WidgetJson>())
      if (field['name'] is String &&
          !{'page', 'offset', 'count'}.contains(field['type']))
        field['name']: field,
  };
  late final same =
      widget.initial.widgetId == widget.meta['id'] &&
      widget.initial.functionName == widget.module['functionName'] &&
      widget.initial.filterName ==
          (widget.module['title'] ?? widget.module['functionName']);
  late final values = <String, dynamic>{
    for (final pair in fields.entries)
      pair.key: pair.value['value'] ?? pair.value['defaultValue'] ?? '',
    if (same)
      for (final key in fields.keys)
        if (widget.initial.parameters.containsKey(key) &&
            fields[key]!['type'] != 'constant')
          key: widget.initial.parameters[key],
    ...widget.preset,
  };
  late String page = same ? '${widget.initial.page}' : '1';
  late String count = same ? '${widget.initial.itemCount}' : '20';

  CupertinoHomeDataSourceConfiguration? _configuration() {
    final start = int.tryParse(page);
    final size = int.tryParse(count);
    if (start == null ||
        start < 1 ||
        start > 500 ||
        size == null ||
        size < 1 ||
        size > 40) {
      showCoveFeedback(context, '页码范围为 1–500，每页显示 1–40 项');
      return null;
    }
    for (final pair in fields.entries) {
      if (pair.value['required'] == true &&
          '${values[pair.key]}'.trim().isEmpty) {
        showCoveFeedback(context, '请填写${pair.value['title'] ?? pair.key}');
        return null;
      }
    }
    return CupertinoHomeDataSourceConfiguration(
      provider: CupertinoHomeDataProvider.script,
      widgetId: widget.meta['id'],
      functionName: widget.module['functionName'],
      filterName: widget.module['title'] ?? widget.module['functionName'],
      parameters: {
        ...values,
        if ((widget.module['params'] as List? ?? []).any(
          (field) => {'page', 'offset'}.contains(field['type']),
        ))
          '__covePaging': true,
      },
      page: start,
      itemCount: size,
    );
  }

  CupertinoHomeContentSnapshot? _result;
  bool _showLog = false;
  String _log = '';
  int _revision = 0;

  void _edit(VoidCallback update) {
    setState(() {
      update();
      _revision++;
      _result = null;
    });
  }

  Future<void> _preview() async {
    final source = _configuration();
    if (source == null || _result?.isWaiting == true) return;
    final revision = _revision;
    FocusScope.of(context).unfocus();
    setState(() {
      _showLog = false;
      _log = '';
      _result = CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.waiting,
      );
    });
    final client = TmdbClient(
      token: widget.picker.tmdbToken,
      preferences: widget.picker.preferences,
    );
    final store = ForwardWidgets.instance;
    try {
      final rows = await store.load(source, client, force: true);
      if (!mounted || revision != _revision) return;
      setState(
        () => _result = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          tmdbItems: rows,
        ),
      );
    } catch (error) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _showLog = true;
        _result = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          error: error,
        );
      });
    } finally {
      if (mounted && revision == _revision) {
        _log = store.logs(source.widgetId!).firstOrNull ?? '暂无运行记录';
      }
      client.dispose();
    }
  }

  Widget _field(String key, WidgetJson field) {
    final options = (field['enumOptions'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final title = '${field['title'] ?? key}';
    if (options.isEmpty) {
      return CupertinoTextFormFieldRow(
        prefix: Text(title),
        initialValue: '${values[key]}',
        placeholder: field['description'],
        onChanged: (value) => _edit(() => values[key] = value),
      );
    }
    if (options.length <= 5) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final option in options)
                  CupertinoButton(
                    minimumSize: const Size(0, 34),
                    borderRadius: BorderRadius.circular(24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    color: '${values[key]}' == '${option['value']}'
                        ? CupertinoTheme.of(context).primaryColor
                        : CupertinoColors.tertiarySystemFill.resolveFrom(
                            context,
                          ),
                    onPressed: () => _edit(() => values[key] = option['value']),
                    child: Text(
                      '${option['title'] ?? option['value']}',
                      style: TextStyle(
                        fontSize: 14,
                        color: '${values[key]}' == '${option['value']}'
                            ? CupertinoColors.white
                            : CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final selected = options
        .where((option) => '${option['value']}' == '${values[key]}')
        .firstOrNull;
    return CupertinoListTile(
      title: Text(title),
      additionalInfo: Text('${selected?['title'] ?? '请选择'}'),
      trailing: const CupertinoListTileChevron(),
      onTap: () async {
        final choice = await showCoveActionSheet<Map>(
          context: context,
          builder: (sheet) => CoveActionSheet(
            title: Text(title),
            actions: [
              for (final option in options)
                CoveSheetAction(
                  onPressed: () => Navigator.pop(sheet, option),
                  child: Text('${option['title'] ?? option['value']}'),
                ),
            ],
            cancelButton: CoveSheetAction(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('取消'),
            ),
          ),
        );
        if (mounted && choice != null) {
          _edit(() => values[key] = choice['value']);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground.resolveFrom(
      context,
    ),
    navigationBar: CoveCupertinoNavigationBar(
      middle: Text(widget.module['title'] ?? widget.module['functionName']),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _result?.isWaiting == true ? null : _preview,
        child: const Icon(CupertinoIcons.play_fill, semanticLabel: '测试运行'),
      ),
    ),
    child: SafeArea(
      child: ListView(
        children: [
          if (widget.module['description'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text('${widget.module['description']}'),
            ),
          if (fields.values.any((field) => field['type'] != 'constant'))
            CupertinoListSection.insetGrouped(
              children: [
                for (final pair in fields.entries)
                  if (pair.value['type'] != 'constant')
                    _field(pair.key, pair.value),
              ],
            ),
          CupertinoListSection.insetGrouped(
            children: [
              if ((widget.module['params'] as List? ?? []).any(
                (field) => {'page', 'offset'}.contains(field['type']),
              ))
                CupertinoTextFormFieldRow(
                  prefix: const Text('起始页'),
                  initialValue: page,
                  keyboardType: TextInputType.number,
                  onChanged: (value) => _edit(() => page = value),
                ),
              CupertinoTextFormFieldRow(
                prefix: const Text('显示数量'),
                initialValue: count,
                keyboardType: TextInputType.number,
                onChanged: (value) => _edit(() => count = value),
              ),
            ],
          ),
          if (_result case final result?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  prism.SegmentedControl<bool>(
                    value: _showLog,
                    segments: const [(false, '结果预览'), (true, '日志')],
                    onChanged: (value) => setState(() => _showLog = value),
                  ),
                  const SizedBox(height: 16),
                  if (result.isWaiting)
                    const CupertinoActivityIndicator()
                  else if (_showLog)
                    Text(_log)
                  else
                    CupertinoHomeComponentPreview(
                      component: _posterComponent(result.source),
                      preferences: widget.picker.preferences,
                      snapshot: result,
                    ),
                ],
              ),
            ),
          if (widget.picker.entry == null)
            Padding(
              padding: const EdgeInsets.all(18),
              child: CupertinoButton.filled(
                onPressed: () {
                  final source = _configuration();
                  if (source != null) Navigator.pop(context, source);
                },
                child: const Text('使用此数据源'),
              ),
            ),
        ],
      ),
    ),
  );
}
