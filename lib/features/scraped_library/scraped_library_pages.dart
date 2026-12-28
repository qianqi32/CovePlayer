import 'dart:async';

import '../../app/cove_modal.dart';
import '../../app/cove_design_system.dart' show CoveMenuAction, CoveMenuButton;
import 'scraped_add_library_sheet.dart';
import 'scraped_match_manager_page.dart';
import 'scraped_ui.dart';
import 'scraped_work_detail_page.dart';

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
  const _LibraryMenu(this.config, this.prefs);
  final ScrapedLibraryConfig config;
  final AppPreferences prefs;
  @override
  Widget build(BuildContext context) {
    final job = ScrapedLibraryScanner.of(config.id);
    return ListenableBuilder(
      listenable: job,
      builder: (context, _) => CoveMenuButton(
        builder: (context, open, _) => CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: open,
          child: const Icon(CupertinoIcons.ellipsis_circle),
        ),
        actions: [
          CoveMenuAction(
            label: '增量扫描',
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
  late final config = widget.config;
  late final query = TextEditingController(text: widget.term);
  List<ScrapedWork> works = [];
  String? error;
  bool loading = true;
  String sort = '添加时间';
  int kind = 0;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    ScrapedLibraryStore.revision.addListener(load);
    load();
    if (widget.scanOnOpen && config?.autoUpdateOnOpen == true) {
      unawaited(scan());
    }
  }

  @override
  void dispose() {
    ScrapedLibraryStore.revision.removeListener(load);
    query.dispose();
    super.dispose();
  }

  Future<void> scan() =>
      ScrapedLibraryScanner.of(config!.id).start(config!, widget.prefs);
  Future<void> load() async {
    final request = ++generation;
    final term = query.text.trim();
    try {
      final store = await ScrapedLibraryStore.open();
      final result = config == null
          ? await store.search(term)
          : await store.works(config!.id);
      if (mounted && request == generation) {
        setState(() {
          works = result;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && request == generation) {
        setState(() => error = e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final term = query.text.trim().toLowerCase();
    final results =
        works
            .where(
              (w) =>
                  (kind == 0 || w.kind.index == kind - 1) &&
                  '${w.title} ${w.originalTitle ?? ''}'.toLowerCase().contains(
                    term,
                  ),
            )
            .toList()
          ..sort(
            (a, b) => switch (sort) {
              '年份' => (b.year ?? 0).compareTo(a.year ?? 0),
              '评分' => (b.rating ?? 0).compareTo(a.rating ?? 0),
              '标题' => a.title.compareTo(b.title),
              _ => b.addedAt.compareTo(a.addedAt),
            },
          );
    final columns = (MediaQuery.sizeOf(context).width / 116).floor().clamp(
      2,
      9,
    );
    return CoveCupertinoPage(
      title: config?.name ?? '本地与 NAS 媒体库',
      role: CoveCupertinoPageRole.standard,
      onRefresh: config == null ? load : scan,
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
          onChanged: (_) {
            if (config == null) {
              load();
            } else {
              setState(() {});
            }
          },
        ),
        Row(
          children: [
            Expanded(
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: kind,
                children: const {0: Text('全部'), 1: Text('电影'), 2: Text('剧集')},
                onValueChanged: (v) => setState(() => kind = v ?? 0),
              ),
            ),
            CoveMenuButton(
              builder: (context, open, _) =>
                  CupertinoButton(onPressed: open, child: Text(sort)),
              actions: [
                for (final label in ['添加时间', '年份', '评分', '标题'])
                  CoveMenuAction(
                    label: label,
                    selected: sort == label,
                    onPressed: () => setState(() => sort = label),
                  ),
              ],
            ),
          ],
        ),
        if (config != null) ScanProgress(config!.id),
        if (error != null)
          LibraryNotice(error!)
        else if (loading)
          const CupertinoActivityIndicator()
        else if (results.isEmpty)
          const LibraryNotice('暂无影片'),
        for (var i = 0; i < results.length; i += columns)
          Row(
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
      ],
    );
  }

  Widget poster(ScrapedWork work) => CupertinoButton(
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
