import 'dart:async';

import 'package:flutter/material.dart' as m;

import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_design_system.dart' show CoveMenuAction, CoveMenuButton;
import '../library/remote_media_connection.dart';
import 'scraped_relink.dart';
import 'scraped_source.dart';
import 'scraped_add_library_sheet.dart';
import 'scraped_match_manager_page.dart';
import 'scraped_ui.dart';
import 'scraped_wall_controller.dart';
import 'scraped_wall_query.dart';
import 'scraped_work_detail_page.dart';

part 'scraped_wall_windows.dart';

class ScrapedLibrariesSection extends StatefulWidget {
  const ScrapedLibrariesSection(
    this.preferences, {
    this.query,
    this.empty = const SizedBox.shrink(),
    super.key,
  });
  final AppPreferences preferences;
  final TextEditingController? query;
  final Widget empty;
  @override
  State<ScrapedLibrariesSection> createState() => _SectionState();
}

class _SectionState extends State<ScrapedLibrariesSection> {
  late var data = load();
  Future<List<ScrapedLibraryConfig>> load() async =>
      (await ScrapedLibraryStore.open()).libraries();
  void refresh() => setState(() => data = load());
  @override
  void initState() {
    super.initState();
    ScrapedLibraryStore.revision.addListener(refresh);
  }

  @override
  void dispose() {
    ScrapedLibraryStore.revision.removeListener(refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (context, snapshot) {
      final libraries = snapshot.data ?? [];
      if (snapshot.hasError) {
        return Column(
          children: [widget.empty, const LibraryNotice('无法读取本地媒体库')],
        );
      }
      if (libraries.isEmpty) return widget.empty;
      final prefs = widget.preferences;
      if (widget.query case final query?) {
        return ValueListenableBuilder(
          valueListenable: query,
          builder: (context, value, _) => value.text.trim().isEmpty
              ? const SizedBox.shrink()
              : CupertinoListTile(
                  leading: Icon(
                    CupertinoIcons.search,
                    color: CoveCupertinoColors.secondaryText(context),
                  ),
                  title: const Text('在本地与 NAS 媒体库中搜索'),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () => openScrapedPage<void>(
                    context,
                    prefs,
                    ScrapedLibraryPage(null, prefs, term: value.text.trim()),
                  ),
                ),
        );
      }
      if (isWindowsDesktop) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final config in libraries)
                SizedBox(
                  width: 240,
                  child: Column(
                    children: [
                      m.ListTile(
                        tileColor: desktopSoftFill(context),
                        shape: m.RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        title: Text(
                          config.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${config.sourceLabel} · ${config.itemCount} 部',
                        ),
                        trailing: _LibraryMenu(config, prefs),
                        onTap: () => openScrapedPage<void>(
                          context,
                          prefs,
                          ScrapedLibraryPage(config, prefs),
                        ),
                      ),
                      ScanProgress(config.id),
                    ],
                  ),
                ),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '本地与 NAS 媒体库',
              style: CupertinoTheme.of(context).textTheme.navTitleTextStyle,
            ),
            for (final config in libraries)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: CoveCupertinoFormSection(
                  children: [
                    CupertinoListTile(
                      leading: Icon(
                        config.sourceKind == ScrapedSourceKind.local
                            ? CupertinoIcons.film
                            : CupertinoIcons.cloud,
                        color: CoveCupertinoColors.secondaryText(context),
                      ),
                      title: Text(config.name),
                      subtitle: Text(
                        [
                          config.sourceLabel,
                          if (config.sourceRoot == '') '待关联本机目录',
                          '${config.itemCount} 部',
                          if (config.lastScannedAt != null)
                            config.lastScannedAt.toString().substring(0, 16),
                        ].join(' · '),
                      ),
                      trailing: _LibraryMenu(config, prefs),
                      onTap: () => openScrapedPage<void>(
                        context,
                        prefs,
                        ScrapedLibraryPage(config, prefs),
                      ),
                    ),
                    ScanProgress(config.id),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _LibraryMenu extends StatelessWidget {
  const _LibraryMenu(this.config, this.prefs, {this.allowRelink = true});
  final bool allowRelink;

  Future<void> _relink(BuildContext context) async {
    try {
      final store = await ScrapedLibraryStore.open();
      final current = await store.library(config.id);
      if (current == null) throw StateError('媒体库已移除');
      final protocol = current.sourceKind == ScrapedSourceKind.smb
          ? RemoteMediaProtocol.smb
          : RemoteMediaProtocol.webDav;
      final connections = await RemoteMediaConnectionStore().read();
      if (!context.mounted) return;
      final options = connections.where((c) => c.protocol == protocol);
      if (options.isEmpty) {
        showCoveFeedback(context, '请先在远程媒体中添加同协议连接');
        return;
      }
      final connection = await showCoveChoiceDialog<RemoteMediaConnection>(
        context,
        title: '重新关联',
        subtitle: '选择包含相同目录结构的连接，保留已有匹配和版本。',
        value: options.where((c) => c.id == current.connectionId).firstOrNull,
        choices: [
          for (final c in options) CoveChoiceOption(value: c, label: c.name),
        ],
      );
      if (connection == null || !context.mounted) return;
      final target = relinkTarget(current, connection);
      final source = await ScrapedSource.open(target);
      try {
        await source.list(target.rootPath);
      } finally {
        source.dispose();
      }
      if (!context.mounted) return;
      if (ScrapedLibraryScanner.of(current.id).running) throw StateError('扫描中');
      await store.relink(current, connection);
      if (context.mounted) showCoveFeedback(context, '已重新关联媒体库');
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '关联失败，请检查连接、目录和扫描状态后重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  final ScrapedLibraryConfig config;
  final AppPreferences prefs;
  @override
  Widget build(BuildContext context) {
    final job = ScrapedLibraryScanner.of(config.id);
    return ListenableBuilder(
      listenable: job,
      builder: (context, _) => CoveMenuButton(
        builder: (context, open, _) => isWindowsDesktop
            ? m.IconButton(
                tooltip: '管理媒体库',
                onPressed: open,
                icon: const Icon(m.Icons.more_horiz),
              )
            : CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: open,
                child: const Icon(CupertinoIcons.ellipsis_circle),
              ),
        actions: [
          CoveMenuAction(
            label: job.error.isEmpty ? '增量扫描' : '重试扫描',
            onPressed: job.running ? null : () => job.start(config, prefs),
          ),
          CoveMenuAction(
            label: '匹配管理',
            onPressed: job.running
                ? null
                : () => openScrapedPage<void>(
                    context,
                    prefs,
                    ScrapedMatchManagerPage(config, prefs),
                  ),
          ),
          if (allowRelink &&
              config.sourceKind != ScrapedSourceKind.local &&
              config.sourceRoot?.isNotEmpty == true)
            CoveMenuAction(
              label: '重新关联',
              onPressed: job.running ? null : () => _relink(context),
            ),
          CoveMenuAction(
            label: '编辑配置',
            onPressed: job.running
                ? null
                : () => openScrapedPage<ScrapedLibraryConfig>(
                    context,
                    prefs,
                    ScrapedAddLibrarySheet(config, prefs, edit: true),
                  ),
          ),
          CoveMenuAction(
            label: '移除媒体库索引',
            destructive: true,
            onPressed: () => showCoveConfirmationDialog(
              context,
              title: '移除「${config.name}」？',
              message: '仅移除索引，不删除原文件，保留观看记录。',
              confirmLabel: '移除',
              destructive: true,
              onConfirm: () async {
                ScrapedLibraryScanner.forget(config.id);
                await (await ScrapedLibraryStore.open()).remove(config.id);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ScrapedLibraryPage extends StatefulWidget {
  const ScrapedLibraryPage(
    this.config,
    this.prefs, {
    this.term = '',
    this.scanOnOpen = true,
    this.showLibraries = false,
    super.key,
  });
  final ScrapedLibraryConfig? config;
  final AppPreferences prefs;
  final String term;
  final bool scanOnOpen;
  final bool showLibraries;
  @override
  State<ScrapedLibraryPage> createState() => _WallState();
}

class _WallState extends State<ScrapedLibraryPage> {
  late ScrapedLibraryConfig? config = widget.config;

  Future<void> _reloadConfig() async {
    final id = widget.config?.id;
    if (id == null) return;
    final revision = ScrapedLibraryStore.revision.value;
    try {
      final latest = await (await ScrapedLibraryStore.open()).library(id);
      if (!mounted || revision != ScrapedLibraryStore.revision.value) return;
      if (latest == null) {
        final route = ModalRoute.of(context);
        if (route != null && route.isActive && !route.isFirst) {
          Navigator.of(context).removeRoute(route);
        } else {
          setState(() => config = null);
        }
        return;
      }
      setState(() => config = latest);
    } on Object {
      if (mounted) showCoveFeedback(context, '读取媒体库配置失败');
    }
  }

  late final query = TextEditingController(text: widget.term);
  late final wall = ScrapedWallController(
    ScrapedWallQuery(libraryId: config?.id, term: widget.term),
  );
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    ScrapedLibraryStore.revision.addListener(_reloadConfig);
    scroll.addListener(_loadNearEnd);
    unawaited(wall.refresh());
    wall.addListener(_wallChanged);
    if (widget.scanOnOpen && config?.autoUpdateOnOpen == true) {
      unawaited(scan());
    }
  }

  void _wallChanged() {
    setState(() {});
    if (wall.hasMore && !wall.loading && wall.error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadNearEnd();
      });
    }
  }

  void _loadNearEnd() {
    if (scroll.hasClients &&
        scroll.position.hasContentDimensions &&
        scroll.position.extentAfter < 480) {
      unawaited(wall.loadMore());
    }
  }

  void _change({int? kind, ScrapedWallSort? sort, bool search = false}) {
    if (scroll.hasClients) scroll.jumpTo(0);
    wall.changeQuery(
      ScrapedWallQuery(
        libraryId: config?.id,
        term: query.text,
        kind: kind == null
            ? wall.query.kind
            : kind == 0
            ? null
            : ScrapedKind.values[kind - 1],
        sort: sort ?? wall.query.sort,
      ),
      debounce: search,
    );
  }

  @override
  void dispose() {
    ScrapedLibraryStore.revision.removeListener(_reloadConfig);
    wall.dispose();
    scroll.dispose();
    query.dispose();
    super.dispose();
  }

  Future<void> scan() =>
      ScrapedLibraryScanner.of(config!.id).start(config!, widget.prefs);

  @override
  Widget build(BuildContext context) {
    if (isWindowsDesktop) return _desktopWall();
    final results = wall.works;
    final columns = (MediaQuery.sizeOf(context).width / 116).floor().clamp(
      2,
      9,
    );
    return CoveCupertinoPage(
      title: config?.name ?? '本地与 NAS 媒体库',
      role: CoveCupertinoPageRole.standard,
      scrollController: scroll,
      onRefresh: config == null ? wall.refresh : scan,
      trailing: config == null
          ? null
          : CoveCupertinoGlassIconButton(
              icon: CupertinoIcons.slider_horizontal_3,
              label: '匹配管理',
              onPressed: () => openScrapedPage<void>(
                context,
                widget.prefs,
                ScrapedMatchManagerPage(config!, widget.prefs),
              ),
            ),
      children: [
        if (widget.showLibraries)
          ScrapedLibrariesSection(
            widget.prefs,
            empty: const LibraryNotice('在本地媒体或远程媒体中选择文件夹，点击“加入媒体库”开始刮削。'),
          ),
        CupertinoSearchTextField(
          controller: query,
          placeholder: '搜索影片',
          onChanged: (_) => _change(search: true),
        ),
        _filters(),
        if (config != null) ScanProgress(config!.id),
        for (var i = 0; i < results.length; i += columns)
          Builder(
            builder: (_) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + columns; j++)
                  Expanded(
                    child: j >= results.length
                        ? const SizedBox.shrink()
                        : poster(results[j]),
                  ),
              ],
            ),
          ),
        if (wall.error != null) ...[
          const LibraryNotice('读取媒体库失败'),
          CupertinoButton(onPressed: wall.retry, child: const Text('重试')),
        ] else if (wall.loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: CupertinoActivityIndicator(),
          )
        else if (results.isEmpty)
          const LibraryNotice('暂无影片'),
      ],
    );
  }

  Widget _filters() {
    final kind = (wall.query.kind?.index ?? -1) + 1;
    final sort = wall.query.sort;
    return Row(
      children: [
        Expanded(
          child: CupertinoSlidingSegmentedControl<int>(
            groupValue: kind,
            children: const {0: Text('全部'), 1: Text('电影'), 2: Text('剧集')},
            onValueChanged: (v) => _change(kind: v ?? 0),
          ),
        ),
        CoveMenuButton(
          builder: (context, open, _) =>
              CupertinoButton(onPressed: open, child: Text(sort.label)),
          actions: [
            for (final option in ScrapedWallSort.values)
              CoveMenuAction(
                label: option.label,
                selected: sort == option,
                onPressed: () => _change(sort: option),
              ),
          ],
        ),
      ],
    );
  }

  Widget poster(ScrapedWork work) => CupertinoButton(
    key: ValueKey('poster-${work.id}'),
    padding: const EdgeInsets.fromLTRB(5, 6, 5, 14),
    onPressed: () => openScrapedPage<void>(
      context,
      widget.prefs,
      ScrapedWorkDetailPage(work, widget.prefs),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 2 / 3, child: ScrapedArtwork(work)),
        const SizedBox(height: 6),
        Text(
          work.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: CupertinoColors.label.resolveFrom(context),
          ),
        ),
        Text(
          [
            if (work.year != null) '${work.year}',
            if (work.rating != null) '★ ${work.rating!.toStringAsFixed(1)}',
          ].join(' · '),
          style: TextStyle(
            fontSize: 12,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      ],
    ),
  );
}
