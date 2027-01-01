import '../../app/cove_modal.dart';

import 'package:prism_ui/prism_ui.dart' as prism;

import '../../app/cove_cupertino_design.dart';
import '../../ui/cove_cupertino_switch.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/foundation.dart';

import '../../app/cove_feedback.dart';
import '../../core/domain/cupertino_home_configuration.dart';
import '../../core/storage/app_preferences.dart' show AppPreferences;
import '../library/tmdb_api.dart';
import 'cupertino_home_components.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'forward_widgets.dart';
import '../widgets/pending_widget_section.dart';
import '../widgets/forward_widget_settings.dart';
import '../widgets/forward_widget_metadata.dart';

(IconData, Color) _widgetBadgeStyle(String? id) {
  final key = (id ?? '').toLowerCase();
  if (key.contains('tmdb')) {
    return (CupertinoIcons.film_fill, const Color(0xFF007AFF));
  }
  if (key.contains('douban')) {
    return (CupertinoIcons.star_fill, const Color(0xFF34C759));
  }
  if (key.contains('bangumi')) {
    return (CupertinoIcons.sparkles, const Color(0xFFFF2D55));
  }
  return (CupertinoIcons.square_grid_2x2_fill, const Color(0xFF5856D6));
}

Widget _widgetBadge(
  String? id, {
  double size = 34,
  double iconSize = 18,
  double radius = 9,
}) {
  final (icon, color) = _widgetBadgeStyle(id);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: iconSize, color: CupertinoColors.white),
  );
}

String _description(WidgetJson meta) =>
    meta['description']?.toString() ??
    (meta['modules'] as List)
        .take(3)
        .map((m) => m['title'] ?? m['functionName'])
        .join(' · ');

bool get forwardWidgetsAvailable =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.windows;

class ForwardWidgetCenter extends StatefulWidget {
  const ForwardWidgetCenter({
    super.key,
    required this.preferences,
    this.onManagePages,
    this.onDiscover,
  });

  final ValueChanged<BuildContext>? onManagePages;
  final ValueChanged<BuildContext>? onDiscover;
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
      return CoveCupertinoPage(
        title: '组件',
        role: CoveCupertinoPageRole.standard,
        trailing: CoveCupertinoGlassIconButton(
          icon: CupertinoIcons.add,
          label: '导入组件',
          onPressed:
              busy ||
                  snapshot.connectionState != ConnectionState.done ||
                  snapshot.hasError
              ? null
              : _import,
        ),
        children: [
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError) ...[
            PendingWidgetSection(store: store, busy: busy, perform: _perform),
            CoveCupertinoFormSection(
              children: [
                CupertinoListTile(
                  title: const Text('详情页聚合组件播放资源'),
                  trailing: CoveCupertinoSwitch(
                    value: store.aggregate,
                    label: '详情页聚合组件播放资源',
                    onChanged: busy
                        ? null
                        : (value) => _perform(() async {
                            await store.setAggregation(value);
                            return null;
                          }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (widget.onManagePages != null || widget.onDiscover != null) ...[
            CoveCupertinoFormSection(
              title: '首页',
              children: [
                if (widget.onManagePages case final manage?)
                  CupertinoListTile(
                    leading: Icon(
                      CupertinoIcons.square_grid_2x2,
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                    title: const Text('页面管理'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: () => manage(context),
                  ),
                if (widget.onDiscover case final discover?)
                  CupertinoListTile(
                    leading: Icon(
                      CupertinoIcons.list_bullet,
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                    title: const Text('片单广场'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: () => discover(context),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (busy || snapshot.connectionState == ConnectionState.waiting)
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Center(child: CupertinoActivityIndicator()),
            ),
          if (snapshot.hasError || store.failedBuiltins.isNotEmpty) ...[
            CoveCupertinoFormSection(
              children: [
                CupertinoListTile(
                  leading: _widgetBadge(null, size: 32, iconSize: 17),
                  title: Text(
                    snapshot.hasError
                        ? '读取组件库失败'
                        : store.runtimeError ??
                              '${store.failedBuiltins.join('、')} 初始化失败',
                  ),
                  subtitle: const Text('轻点重新加载'),
                  trailing: const CupertinoListTileChevron(),
                  onTap: busy
                      ? null
                      : () => _perform(() async {
                          await store.retry();
                          return null;
                        }),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          for (final builtin in [true, false])
            if (store.entries.any(
              (entry) => (entry['builtin'] == true) == builtin,
            )) ...[
              CoveCupertinoFormSection(
                title: builtin ? '内置组件' : '已安装',
                children: [
                  for (final entry in store.entries.where(
                    (entry) => (entry['builtin'] == true) == builtin,
                  ))
                    CupertinoListTile(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      leading: _widgetBadge(entry['meta']['id']?.toString()),
                      title: Text(
                        entry['meta']['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        _description(entry['meta']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      additionalInfo: entry['enabled'] == true
                          ? null
                          : Text(
                              '已停用',
                              style: TextStyle(
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              ),
                            ),
                      trailing: const CupertinoListTileChevron(),
                      onTap: busy ? null : () => _details(entry),
                    ),
                ],
              ),
              const SizedBox(height: 18),
            ],
          if (subscriptions.isNotEmpty)
            CoveCupertinoFormSection(
              title: '订阅',
              children: [
                for (final link in subscriptions)
                  CupertinoListTile(
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        CupertinoIcons.arrow_clockwise,
                        size: 17,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(Uri.parse(link).host),
                    subtitle: const Text('更新订阅中的所有组件'),
                    trailing: const CupertinoListTileChevron(),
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
            return target['type'] == 'media_list' &&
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
              globals: Map<String, dynamic>.from(
                store.enabledEntries.firstWhere(
                      (e) => e['meta']['id'] == meta['id'],
                    )['globals'] ??
                    {},
              ),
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
                    ? Center(
                        child: Text(
                          '暂无运行记录',
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: logs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final lines = logs[index].split('\n');
                          final header = lines.first;
                          final detail = lines.length > 1
                              ? lines.skip(1).join('\n')
                              : null;
                          return CoveCupertinoGroupedSurface(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    header,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'monospace',
                                      color: CupertinoColors.label.resolveFrom(
                                        context,
                                      ),
                                    ),
                                  ),
                                  if (detail != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      detail,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontFamily: 'monospace',
                                        color: CupertinoColors.secondaryLabel
                                            .resolveFrom(context),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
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
    final isBuiltin = entry['builtin'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: _widgetBadge(
            meta['id']?.toString(),
            size: 56,
            iconSize: 28,
            radius: 14,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          meta['title'],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          '${isBuiltin ? '内置' : '第三方'} · ${meta['modules'].length} 个数据源 · ${enabled ? '已启用' : '已停用'}',
          textAlign: TextAlign.center,
          style: CoveCupertinoTypography.metadata(context),
        ),
        const SizedBox(height: 20),
        CoveCupertinoFormSection(
          title: '信息',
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
        const SizedBox(height: 18),
        CoveCupertinoFormSection(
          title: '管理',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '启用组件',
                      style: CoveCupertinoTypography.settingsTitle(context),
                    ),
                  ),
                  CoveCupertinoSwitch(
                    value: enabled,
                    onChanged: loading
                        ? null
                        : (_) => _change(entry, toggle: true),
                  ),
                ],
              ),
            ),
            CupertinoListTile(
              title: const Text('运行日志'),
              trailing: const CupertinoListTileChevron(),
              onTap: () => _logs(meta['id']),
            ),
            if (!isBuiltin && widget.manage != null)
              CoveCupertinoFormAction(
                '管理或删除组件',
                destructive: true,
                onPressed: loading ? null : () => _change(entry),
              ),
          ],
        ),
        const SizedBox(height: 18),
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
      return CoveCupertinoPage(
        title: widget.entry == null ? '选择组件' : '组件详情',
        role: CoveCupertinoPageRole.standard,
        trailing: detail != null && detail['builtin'] != true
            ? CoveCupertinoGlassIconButton(
                icon: CupertinoIcons.ellipsis,
                label: '管理组件',
                onPressed: loading ? null : () => _change(detail),
              )
            : null,
        children: [
          if (detail != null) _overview(detail),
          if (detail != null &&
              objects(detail['meta']['globalParams']).isNotEmpty)
            ForwardGlobals(detail),
          if (loading || snapshot.connectionState == ConnectionState.waiting)
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Center(child: CupertinoActivityIndicator()),
            ),
          if (snapshot.hasError) const Center(child: Text('读取组件库失败')),
          for (final entry
              in detail == null
                  ? store.enabledEntries.where(
                      (e) => objects(e['meta']['modules']).any(homeModule),
                    )
                  : [detail]) ...[
            CoveCupertinoFormSection(
              title: detail == null
                  ? entry['meta']['title']
                  : '数据源（${entry['meta']['modules'].length}）',
              children: [
                for (final module in objects(entry['meta']['modules']))
                  if (detail != null || homeModule(module))
                    CupertinoListTile(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      title: Text(module['title'] ?? module['functionName']),
                      subtitle: Text(
                        [
                          module['type'],
                          if (module['description'] != null)
                            module['description'],
                          '${(module['params'] as List? ?? []).length} 个参数',
                          '超时 ${module['timeoutSeconds']}s',
                          '缓存 ${module['cacheDuration'] ?? 300}s',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: homeModule(module)
                          ? const CupertinoListTileChevron()
                          : null,
                      onTap:
                          loading ||
                              !homeModule(module) ||
                              entry['enabled'] != true
                          ? null
                          : () => _select(entry['meta'], module),
                    ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (widget.entry == null)
            CoveCupertinoFormSection(
              children: [
                CupertinoListTile(
                  title: const Text('组件管理'),
                  leading: _widgetBadge(
                    null,
                    size: 30,
                    iconSize: 16,
                    radius: 8,
                  ),
                  trailing: const CupertinoListTileChevron(),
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
    required this.globals,
    required this.meta,
    required this.module,
    required this.initial,
    required this.preset,
    required this.picker,
  });
  final WidgetJson globals;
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
      pair.key: pair.value['defaultValue'] ?? pair.value['value'] ?? '',
    if (same)
      for (final key in fields.keys)
        if (widget.initial.parameters.containsKey(key) &&
            fields[key]!['type'] != 'constant')
          key: widget.initial.parameters[key],
    ...widget.preset,
    ...widget.globals,
  };
  late String page = same ? '${widget.initial.page}' : '1';
  late String count = same ? '${widget.initial.itemCount}' : '20';
  final _controllers = <String, TextEditingController>{};
  late final _pageController = TextEditingController(text: page);
  late final _countController = TextEditingController(text: count);

  TextEditingController _controllerFor(String key) => _controllers.putIfAbsent(
    key,
    () => TextEditingController(text: '${values[key]}'),
  );

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _pageController.dispose();
    _countController.dispose();
    super.dispose();
  }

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
      if (visibleParameter(pair.value, values) &&
          pair.value['required'] == true &&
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
        for (final entry in values.entries)
          if (!widget.globals.containsKey(entry.key)) entry.key: entry.value,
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
      return ForwardParameterInput(
        field,
        _controllerFor(key),
        (value) => _edit(() => values[key] = value),
      );
    }
    if (options.length <= 5) {
      final accent = CoveCupertinoColors.selectionAccent(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: CoveCupertinoTypography.settingsTitle(context)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in options) ...[
                  Builder(
                    builder: (context) {
                      final selected = '${values[key]}' == '${option['value']}';
                      return CupertinoButton(
                        minimumSize: const Size(0, 32),
                        borderRadius: BorderRadius.circular(16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        color: selected
                            ? accent.withValues(alpha: .14)
                            : CupertinoColors.tertiarySystemFill.resolveFrom(
                                context,
                              ),
                        onPressed: () =>
                            _edit(() => values[key] = option['value']),
                        child: Text(
                          '${option['title'] ?? option['value']}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? accent
                                : CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      );
                    },
                  ),
                ],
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
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '${widget.module['title'] ?? widget.module['functionName']}',
    role: CoveCupertinoPageRole.standard,
    trailing: CoveCupertinoGlassIconButton(
      icon: CupertinoIcons.play_fill,
      label: '测试运行',
      onPressed: _result?.isWaiting == true ? null : _preview,
    ),
    children: [
      if (widget.module['description'] != null) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          child: Text(
            '${widget.module['description']}',
            style: CoveCupertinoTypography.settingsDescription(context),
          ),
        ),
      ],
      if (fields.values.any((field) => field['type'] != 'constant')) ...[
        CoveCupertinoFormSection(
          title: '参数',
          children: [
            for (final pair in fields.entries)
              if (!widget.globals.containsKey(pair.key) &&
                  pair.value['type'] != 'constant' &&
                  visibleParameter(pair.value, values))
                _field(pair.key, pair.value),
          ],
        ),
        const SizedBox(height: 18),
      ],
      CoveCupertinoFormSection(
        title: '分页',
        children: [
          if ((widget.module['params'] as List? ?? []).any(
            (field) => {'page', 'offset'}.contains(field['type']),
          ))
            CoveCupertinoInputRow(
              label: '起始页',
              controller: _pageController,
              enabled: true,
              keyboardType: TextInputType.number,
              onChanged: (value) => _edit(() => page = value),
            ),
          CoveCupertinoInputRow(
            label: '显示数量',
            controller: _countController,
            enabled: true,
            keyboardType: TextInputType.number,
            onChanged: (value) => _edit(() => count = value),
          ),
        ],
      ),
      if (widget.picker.entry == null) ...[
        const SizedBox(height: 18),
        CoveCupertinoFormSection(
          children: [
            CoveCupertinoFormAction(
              '使用此数据源',
              onPressed: () {
                final source = _configuration();
                if (source != null) Navigator.pop(context, source);
              },
            ),
          ],
        ),
      ],
      if (_result case final result?) ...[
        const SizedBox(height: 18),
        prism.SegmentedControl<bool>(
          value: _showLog,
          segments: const [(false, '结果预览'), (true, '日志')],
          onChanged: (value) => setState(() => _showLog = value),
        ),
        const SizedBox(height: 12),
        CoveCupertinoFormSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: result.isWaiting
                  ? const Center(child: CupertinoActivityIndicator())
                  : _showLog
                  ? Text(
                      _log,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'monospace',
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    )
                  : CupertinoHomeComponentPreview(
                      component: _posterComponent(result.source),
                      preferences: widget.picker.preferences,
                      snapshot: result,
                    ),
            ),
          ],
        ),
      ],
    ],
  );
}
