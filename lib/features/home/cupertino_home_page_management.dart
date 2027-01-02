import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show Theme, ReorderableDragStartListener, ReorderableListView;
import 'package:flutter/services.dart';

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/server.dart';
import '../servers/server_kind_icon.dart';
import '../servers/server_icon_cache.dart';
import 'cupertino_home_components.dart';

enum CupertinoHomeManagerActionType {
  selectCustom,
  selectServer,
  addBlank,
  addRecommended,
  addServer,
  localFiles,
  discover,
  importFile,
  importClipboard,
  editCustom,
  editServer,
}

class CupertinoHomeManagerAction {
  const CupertinoHomeManagerAction(this.type, [this.id]);

  final CupertinoHomeManagerActionType type;
  final String? id;
}

IconData cupertinoHomePageIconData(CupertinoHomePageIcon icon) =>
    switch (icon) {
      CupertinoHomePageIcon.sparkles => CupertinoIcons.sparkles,
      CupertinoHomePageIcon.film => CupertinoIcons.film_fill,
      CupertinoHomePageIcon.television => CupertinoIcons.tv_fill,
      CupertinoHomePageIcon.person => CupertinoIcons.person_fill,
      CupertinoHomePageIcon.star => CupertinoIcons.star_fill,
      CupertinoHomePageIcon.rectangleStack =>
        CupertinoIcons.rectangle_stack_fill,
      CupertinoHomePageIcon.house => CupertinoIcons.house_fill,
      CupertinoHomePageIcon.play => CupertinoIcons.play_rectangle_fill,
      CupertinoHomePageIcon.heart => CupertinoIcons.heart_fill,
      CupertinoHomePageIcon.clock => CupertinoIcons.clock_fill,
      CupertinoHomePageIcon.flame => CupertinoIcons.flame_fill,
      CupertinoHomePageIcon.moon => CupertinoIcons.moon_fill,
      CupertinoHomePageIcon.sun => CupertinoIcons.sun_max_fill,
      CupertinoHomePageIcon.music => CupertinoIcons.music_note,
      CupertinoHomePageIcon.headphones => CupertinoIcons.headphones,
      CupertinoHomePageIcon.book => CupertinoIcons.book_fill,
      CupertinoHomePageIcon.game => CupertinoIcons.game_controller_solid,
      CupertinoHomePageIcon.globe => CupertinoIcons.globe,
      CupertinoHomePageIcon.folder => CupertinoIcons.folder_fill,
      CupertinoHomePageIcon.photo => CupertinoIcons.photo_fill,
      CupertinoHomePageIcon.grid => CupertinoIcons.square_grid_2x2_fill,
      CupertinoHomePageIcon.sport => CupertinoIcons.sportscourt_fill,
      CupertinoHomePageIcon.bolt => CupertinoIcons.bolt_fill,
      CupertinoHomePageIcon.desktop => CupertinoIcons.desktopcomputer,
    };

class CupertinoHomePageIconArtwork extends StatelessWidget {
  const CupertinoHomePageIconArtwork({
    super.key,
    required this.icon,
    this.artwork,
    this.image,
    required this.size,
    this.color,
  });

  final CupertinoHomePageIcon icon;
  final String? artwork;
  final String? image;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => image != null
      ? ClipOval(
          child: Image.memory(
            base64Decode(image!),
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        )
      : artwork != null
      ? ClipOval(
          child: Image.asset(
            'assets/images/page_avatars/$artwork.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        )
      : Icon(cupertinoHomePageIconData(icon), size: size, color: color);
}

String cupertinoHomeComponentTitle(CupertinoHomeComponentSource source) =>
    switch (source) {
      CupertinoHomeComponentSource.featured => '推荐',
      CupertinoHomeComponentSource.resume => '继续观看',
      CupertinoHomeComponentSource.latest => '最近添加',
      CupertinoHomeComponentSource.library => '媒体库内容',
      CupertinoHomeComponentSource.libraries => '媒体库列表',
      CupertinoHomeComponentSource.statistics => '资源统计',
    };

String cupertinoHomeComponentViewLabel(CupertinoHomeComponentView view) =>
    switch (view) {
      CupertinoHomeComponentView.hero => '沉浸轮播',
      CupertinoHomeComponentView.resumeAggregate => '继续观看聚合',
      CupertinoHomeComponentView.categoryLandscape => '分类横向卡片（16:9）',
      CupertinoHomeComponentView.categoryPoster => '分类竖向卡片（2:3）',
      CupertinoHomeComponentView.categoryStack => '叠放媒体分类卡片',
      CupertinoHomeComponentView.landscape => '横向卡片（16:9）',
      CupertinoHomeComponentView.poster => '竖向卡片（2:3）',
      CupertinoHomeComponentView.sideInfo => '侧边信息卡',
      CupertinoHomeComponentView.topInfo => '顶部信息卡',
      CupertinoHomeComponentView.stack => '标准堆叠',
      CupertinoHomeComponentView.posterStack => '竖向海报堆叠',
      CupertinoHomeComponentView.playlist => '片单视图',
      CupertinoHomeComponentView.libraries => '媒体库卡片',
      CupertinoHomeComponentView.statistics => '资源统计卡片',
    };

String cupertinoHomeCardSizeLabel(CupertinoHomeCardSize size) => switch (size) {
  CupertinoHomeCardSize.small => '小',
  CupertinoHomeCardSize.medium => '中',
  CupertinoHomeCardSize.large => '大',
};

String cupertinoHomeTmdbQueryLabel(CupertinoHomeTmdbQuery query) =>
    switch (query) {
      CupertinoHomeTmdbQuery.trending => '趋势',
      CupertinoHomeTmdbQuery.nowPlaying => '热映',
      CupertinoHomeTmdbQuery.topRated => '高分榜',
      CupertinoHomeTmdbQuery.weeklyTrend => '本周趋势',
      CupertinoHomeTmdbQuery.dailyTrend => '今日趋势',
      CupertinoHomeTmdbQuery.upcoming => '即将上映',
      CupertinoHomeTmdbQuery.onTheAir => '正在热播',
      CupertinoHomeTmdbQuery.chineseDrama => '华语热剧',
      CupertinoHomeTmdbQuery.chineseAnimation => '国漫',
      CupertinoHomeTmdbQuery.japaneseAnimation => '日漫',
      CupertinoHomeTmdbQuery.variety => '热门综艺',
      CupertinoHomeTmdbQuery.animationDay => '追番日历',
      CupertinoHomeTmdbQuery.decade => '经典年代',
      CupertinoHomeTmdbQuery.movies => '热门电影',
      CupertinoHomeTmdbQuery.series => '热门剧集',
      CupertinoHomeTmdbQuery.animation => '动画',
      CupertinoHomeTmdbQuery.genre => '分类',
      CupertinoHomeTmdbQuery.watchProvider => '流媒体平台',
      CupertinoHomeTmdbQuery.company => '出品公司',
    };

String cupertinoHomeDataSourceLabel(
  CupertinoHomeDataSourceConfiguration source,
) {
  final filter = source.filterName?.trim();
  if (source.provider == CupertinoHomeDataProvider.script) {
    return filter ?? source.functionName ?? '组件';
  }
  if (source.provider == CupertinoHomeDataProvider.tmdb) {
    final label = cupertinoHomeTmdbQueryLabel(source.tmdbQuery);
    if (filter == null || filter.isEmpty) return 'TMDB · $label';
    final type = source.tmdbMediaType == CupertinoHomeTmdbMediaType.movie
        ? '电影'
        : '剧集';
    return 'TMDB · $type · $filter';
  }
  final label = cupertinoHomeComponentTitle(source.serverSource);
  return filter == null || filter.isEmpty ? label : '$label · $filter';
}

class CupertinoHomePageControl extends StatelessWidget {
  const CupertinoHomePageControl({
    super.key,
    required this.server,
    required this.customPage,
    required this.onPressed,
  });

  final Server? server;
  final CupertinoHomePageConfiguration? customPage;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => CoveCupertinoLiquidSurface(
    radius: CoveCupertinoTokens.floatingPillRadius,
    floating: true,
    child: CupertinoButton(
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.fromLTRB(6, 4, 11, 4),
      borderRadius: BorderRadius.circular(
        CoveCupertinoTokens.floatingPillRadius,
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          customPage == null && server != null
              ? CupertinoServerPageIcon(server: server!, size: 32)
              : SizedBox.square(
                  dimension: 32,
                  child: CupertinoHomePageIconArtwork(
                    icon: customPage?.icon ?? CupertinoHomePageIcon.sparkles,
                    artwork: customPage?.iconArtwork,
                    image: customPage?.iconImage,
                    color: CupertinoColors.label,
                    size:
                        customPage?.iconArtwork == null &&
                            customPage?.iconImage == null
                        ? 18
                        : 30,
                  ),
                ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 112),
            child: Text(
              customPage?.name ?? server?.displayName ?? '页面管理',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: CupertinoColors.label.resolveFrom(context),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Icon(
            CupertinoIcons.chevron_down,
            size: 11,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ],
      ),
    ),
  );
}

Future<CupertinoHomeManagerAction?> showCupertinoHomePageManager(
  BuildContext context, {
  required List<CupertinoHomePageConfiguration> pages,
  required List<Server> servers,
  bool canDiscover = false,
  bool showResources = false,
  required Map<String, CupertinoHomePageConfiguration> sourcePages,
  required String? activeCustomPageId,
  required String? activeServerId,
  required Future<void> Function(List<CupertinoHomePageConfiguration>)
  onReorder,
  required Future<void> Function(CupertinoHomePageConfiguration) onDelete,
}) {
  final manager = _CupertinoHomePageManagerSheet(
    pages: pages,
    servers: servers,
    sourcePages: sourcePages,
    activeCustomPageId: activeCustomPageId,
    activeServerId: activeServerId,
    onReorder: onReorder,
    onDelete: onDelete,
    canDiscover: canDiscover,
    showResources: showResources,
  );
  return showCoveAdaptiveSheet<CupertinoHomeManagerAction>(
    context,
    longList: true,
    builder: (_) => manager,
  );
}

class _CupertinoHomePageManagerSheet extends StatefulWidget {
  const _CupertinoHomePageManagerSheet({
    required this.pages,
    required this.servers,
    required this.sourcePages,
    required this.activeCustomPageId,
    required this.activeServerId,
    required this.onReorder,
    required this.onDelete,
    required this.canDiscover,
    required this.showResources,
  });

  final List<CupertinoHomePageConfiguration> pages;
  final List<Server> servers;
  final Map<String, CupertinoHomePageConfiguration> sourcePages;
  final String? activeCustomPageId;
  final String? activeServerId;
  final Future<void> Function(List<CupertinoHomePageConfiguration>) onReorder;
  final Future<void> Function(CupertinoHomePageConfiguration) onDelete;
  final bool canDiscover;
  final bool showResources;

  @override
  State<_CupertinoHomePageManagerSheet> createState() =>
      _CupertinoHomePageManagerSheetState();
}

class _CupertinoHomePageManagerSheetState
    extends State<_CupertinoHomePageManagerSheet> {
  late List<CupertinoHomePageConfiguration> _pages = List.of(widget.pages);
  var _savingOrder = false;
  String? _revealedPageId;
  String? _draggingPageId;
  String? _deletingPageId;
  double _swipeOffset = 0;
  var _customExpanded = true;
  var _sourcesExpanded = true;

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_savingOrder) return;
    final previous = List<CupertinoHomePageConfiguration>.of(_pages);
    setState(() {
      _pages.insert(newIndex, _pages.removeAt(oldIndex));
      _savingOrder = true;
    });
    try {
      await widget.onReorder(_pages);
    } on Object {
      if (!mounted) return;
      setState(() => _pages = previous);
      showCoveFeedback(
        context,
        '页面顺序保存失败，请重试',
        severity: CoveFeedbackSeverity.error,
      );
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  Future<void> _deletePage(CupertinoHomePageConfiguration page) async {
    if (_deletingPageId != null || _savingOrder) return;
    setState(() => _deletingPageId = page.id);
    try {
      final deleted = await showCoveConfirmationDialog(
        context,
        title: '删除“${page.name}”？',
        message: '页面配置会被移除，媒体内容不会受到影响。',
        confirmLabel: '删除',
        destructive: true,
        onConfirm: () => widget.onDelete(page),
        failureMessage: '页面删除失败，请重试',
      );
      if (!mounted) return;
      setState(() {
        _revealedPageId = null;
        _swipeOffset = 0;
        if (deleted) _pages.removeWhere((entry) => entry.id == page.id);
      });
    } finally {
      if (mounted) setState(() => _deletingPageId = null);
    }
  }

  Widget _swipeablePage(CupertinoHomePageConfiguration page, Widget row) =>
      ClipRSuperellipse(
        borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: CupertinoButton(
                  minimumSize: const Size(82, 62),
                  padding: EdgeInsets.zero,
                  color: CupertinoColors.systemRed,
                  onPressed: _deletingPageId == null
                      ? () => _deletePage(page)
                      : null,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        CupertinoIcons.delete,
                        color: CupertinoColors.white,
                        size: 19,
                      ),
                      Text(
                        '删除',
                        style: TextStyle(
                          color: CupertinoColors.white,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            GestureDetector(
              onHorizontalDragStart: (_) => setState(() {
                _swipeOffset = _revealedPageId == page.id ? -82 : 0;
                _draggingPageId = page.id;
              }),
              onHorizontalDragUpdate: (details) => setState(() {
                _swipeOffset = (_swipeOffset + details.delta.dx).clamp(
                  -82.0,
                  0.0,
                );
                _revealedPageId = page.id;
              }),
              onHorizontalDragEnd: (details) => setState(() {
                final velocity = details.primaryVelocity ?? 0;
                final open =
                    velocity < -250 || velocity <= 250 && _swipeOffset < -41;
                _revealedPageId = open ? page.id : null;
                _swipeOffset = open ? -82 : 0;
                _draggingPageId = null;
              }),
              onHorizontalDragCancel: () => setState(() {
                _draggingPageId = null;
                _revealedPageId = null;
                _swipeOffset = 0;
              }),
              child: AnimatedContainer(
                duration: _draggingPageId == page.id
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                transform: Matrix4.translationValues(
                  _revealedPageId == page.id ? _swipeOffset : 0,
                  0,
                  0,
                ),
                child: row,
              ),
            ),
          ],
        ),
      );

  Future<void> _import() async {
    final action = await showCoveActionSheet<CupertinoHomeManagerAction>(
      context: context,
      builder: (sheet) => CoveActionSheet(
        title: const Text('导入页面 JSON'),
        message: const Text('支持 CovePlayer 页面 JSON，外部组件需单独安装。'),
        actions: [
          for (final option in [
            (
              '从文件导入',
              const CupertinoHomeManagerAction(
                CupertinoHomeManagerActionType.importFile,
              ),
            ),
            (
              '从剪贴板导入',
              const CupertinoHomeManagerAction(
                CupertinoHomeManagerActionType.importClipboard,
              ),
            ),
          ])
            CoveSheetAction(
              onPressed: () => Navigator.pop(sheet, option.$2),
              child: Text(option.$1),
            ),
        ],
        cancelButton: CoveSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('取消'),
        ),
      ),
    );
    if (mounted && action != null) _finish(action);
  }

  Future<void> _copy(CupertinoHomePageConfiguration page) async {
    final copy = await showCoveActionSheet<bool>(
      context: context,
      builder: (sheet) => CoveActionSheet(
        title: Text(page.name),
        message: const Text('配置可能包含服务器标识、组件参数和自定义图片，分享前请检查。'),
        actions: [
          CoveSheetAction(
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('复制页面 JSON'),
          ),
        ],
        cancelButton: CoveSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('取消'),
        ),
      ),
    );
    if (copy != true) return;
    try {
      await Clipboard.setData(ClipboardData(text: jsonEncode(page.toJson())));
      if (mounted) showCoveFeedback(context, '已复制页面 JSON');
    } on PlatformException {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法写入剪贴板',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  void _finish(CupertinoHomeManagerAction action) =>
      Navigator.pop(context, action);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      CoveModalHeader(
        title: '页面管理',
        showDragHandle: true,
        cupertinoTrailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _import,
          child: const Text('导入 JSON'),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showResources) ...[
                _managerRow(
                  context,
                  icon: CupertinoIcons.plus,
                  title: '添加服务器',
                  subtitle: null,
                  last: false,
                  selected: false,
                  onTap: () => _finish(
                    const CupertinoHomeManagerAction(
                      CupertinoHomeManagerActionType.addServer,
                    ),
                  ),
                ),
                _managerRow(
                  context,
                  icon: CupertinoIcons.folder,
                  title: '本地文件',
                  subtitle: null,
                  first: false,
                  selected: false,
                  onTap: () => _finish(
                    const CupertinoHomeManagerAction(
                      CupertinoHomeManagerActionType.localFiles,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (widget.canDiscover) ...[
                _managerRow(
                  context,
                  icon: CupertinoIcons.compass_fill,
                  leading: _tintedBadge(
                    CupertinoIcons.compass_fill,
                    const Color(0xFFFF9500),
                  ),
                  title: '片单广场',
                  subtitle: '一键加入热门影视榜单',
                  selected: false,
                  onTap: () => _finish(
                    const CupertinoHomeManagerAction(
                      CupertinoHomeManagerActionType.discover,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              _sectionLabel(
                '自定义页面',
                _pages.length,
                expanded: _customExpanded,
                onTap: () => setState(() => _customExpanded = !_customExpanded),
              ),
              if (_customExpanded && _pages.isEmpty)
                _emptyCustomPages(context)
              else if (_customExpanded)
                ReorderableListView.builder(
                  primary: false,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _pages.length,
                  onReorderItem: _reorder,
                  proxyDecorator: (child, _, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return KeyedSubtree(
                      key: ValueKey(page.id),
                      child: GestureDetector(
                        onLongPress: () => _copy(page),
                        child: _swipeablePage(
                          page,
                          _managerRow(
                            context,
                            icon: cupertinoHomePageIconData(page.icon),
                            leading: Container(
                              width: CoveCupertinoTokens.rowIconSize,
                              height: CoveCupertinoTokens.rowIconSize,
                              decoration: BoxDecoration(
                                color: CupertinoColors.systemGrey5.resolveFrom(
                                  context,
                                ),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: CupertinoHomePageIconArtwork(
                                icon: page.icon,
                                artwork: page.iconArtwork,
                                image: page.iconImage,
                                size:
                                    page.iconArtwork == null &&
                                        page.iconImage == null
                                    ? 18
                                    : CoveCupertinoTokens.rowIconSize,
                              ),
                            ),
                            title: page.name,
                            first: index == 0,
                            last: index == _pages.length - 1,
                            subtitle: '${page.components.length} 个组件',
                            selected: widget.activeCustomPageId == page.id,
                            onTap: () => _finish(
                              CupertinoHomeManagerAction(
                                CupertinoHomeManagerActionType.selectCustom,
                                page.id,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_pages.length > 1)
                                  ReorderableDragStartListener(
                                    index: index,
                                    enabled:
                                        !_savingOrder &&
                                        _deletingPageId == null,
                                    child: SizedBox.square(
                                      dimension: 32,
                                      child: Icon(
                                        CupertinoIcons.line_horizontal_3,
                                        size: 18,
                                        color: CupertinoColors.tertiaryLabel
                                            .resolveFrom(context),
                                        semanticLabel: '拖动排序',
                                      ),
                                    ),
                                  ),
                                CupertinoButton(
                                  minimumSize: const Size.square(32),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => _finish(
                                    CupertinoHomeManagerAction(
                                      CupertinoHomeManagerActionType.editCustom,
                                      page.id,
                                    ),
                                  ),
                                  child: Icon(
                                    CupertinoIcons.ellipsis,
                                    size: 18,
                                    color: CupertinoColors.secondaryLabel
                                        .resolveFrom(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 14),
              _sectionLabel(
                '资源',
                widget.servers.length,
                expanded: _sourcesExpanded,
                onTap: () =>
                    setState(() => _sourcesExpanded = !_sourcesExpanded),
              ),
              if (_sourcesExpanded && widget.servers.isEmpty)
                _sourceEmpty(context)
              else if (_sourcesExpanded)
                for (final (index, server) in widget.servers.indexed)
                  _managerRow(
                    context,
                    first: index == 0,
                    last: index == widget.servers.length - 1,
                    icon: CupertinoIcons.play_rectangle_fill,
                    leading: CupertinoServerPageIcon(
                      server: server,
                      size: CoveCupertinoTokens.rowIconSize,
                    ),
                    title: server.displayName,
                    subtitle: widget.sourcePages.containsKey(server.id)
                        ? '已定制布局'
                        : server.routeName,
                    selected: widget.activeServerId == server.id,
                    onTap: () => _finish(
                      CupertinoHomeManagerAction(
                        CupertinoHomeManagerActionType.selectServer,
                        server.id,
                      ),
                    ),
                    trailing: CupertinoButton(
                      minimumSize: const Size.square(32),
                      padding: EdgeInsets.zero,
                      onPressed: () => _finish(
                        CupertinoHomeManagerAction(
                          CupertinoHomeManagerActionType.editServer,
                          server.id,
                        ),
                      ),
                      child: Icon(
                        CupertinoIcons.ellipsis,
                        size: 18,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 16),
              _sectionLabel('添加页面', null),
              _managerRow(
                context,
                icon: CupertinoIcons.plus,
                leading: _tintedBadge(
                  CupertinoIcons.plus,
                  Theme.of(context).colorScheme.primary,
                ),
                title: '空白页面',
                last: false,
                subtitle: '创建页面后自由添加内容组件',
                selected: false,
                onTap: () => _finish(
                  const CupertinoHomeManagerAction(
                    CupertinoHomeManagerActionType.addBlank,
                  ),
                ),
              ),
              _managerRow(
                context,
                icon: CupertinoIcons.sparkles,
                leading: _tintedBadge(
                  CupertinoIcons.sparkles,
                  const Color(0xFFAF52DE),
                ),
                first: false,
                title: '推荐页面',
                last: true,
                subtitle: '使用 TMDB 热映、电影、剧集和动画内容',
                selected: false,
                onTap: () => _finish(
                  const CupertinoHomeManagerAction(
                    CupertinoHomeManagerActionType.addRecommended,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _tintedBadge(IconData icon, Color color) => Container(
    width: CoveCupertinoTokens.rowIconSize,
    height: CoveCupertinoTokens.rowIconSize,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: Icon(icon, size: 17, color: CupertinoColors.white),
  );

  Widget _sectionLabel(
    String title,
    int? count, {
    bool? expanded,
    VoidCallback? onTap,
  }) => CupertinoButton(
    minimumSize: const Size(0, 32),
    padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
    onPressed: onTap,
    child: Row(
      children: [
        Expanded(
          child: Text(
            count == null ? title : '$title（$count）',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
        ),
        if (expanded != null)
          Icon(
            expanded ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
            size: 14,
            color: CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
      ],
    ),
  );

  Widget _emptyCustomPages(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
    child: Text('还没有自定义页面', style: CoveCupertinoTypography.status(context)),
  );

  Widget _sourceEmpty(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
    child: Text(
      '添加服务器后会在这里生成来源页面',
      style: CoveCupertinoTypography.status(context),
    ),
  );

  Widget _managerRow(
    BuildContext context, {
    required IconData icon,
    Widget? leading,
    required String title,
    required String? subtitle,
    bool first = true,
    bool last = true,
    required bool selected,
    required VoidCallback onTap,
    Widget? trailing,
  }) => CoveCupertinoGroupedRow(
    first: first,
    last: last,
    child: CupertinoButton(
      minimumSize: Size(0, subtitle == null ? 48 : 58),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
      onPressed: onTap,
      child: Row(
        children: [
          leading ??
              Container(
                width: CoveCupertinoTokens.rowIconSize,
                height: CoveCupertinoTokens.rowIconSize,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemGrey5.resolveFrom(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18),
              ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CupertinoColors.label.resolveFrom(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ],
            ),
          ),
          if (selected)
            Icon(
              CupertinoIcons.check_mark,
              size: 18,
              color: CoveCupertinoColors.selectionAccent(context),
            ),
          ?trailing,
        ],
      ),
    ),
  );
}

class CupertinoServerPageIcon extends StatelessWidget {
  const CupertinoServerPageIcon({
    super.key,
    required this.server,
    required this.size,
  });

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim();
    final fallback = ServerKindIcon(server.kind, size: size);
    return ClipOval(
      child: ColoredBox(
        color: CupertinoColors.systemGrey5.resolveFrom(context),
        child: SizedBox.square(
          dimension: size,
          child: icon == null || icon.isEmpty
              ? fallback
              : icon.startsWith('asset:')
              ? Image.asset(
                  icon.substring('asset:'.length),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : CovePosterImage(
                  imageUrl: icon,
                  httpHeaders: ServerIconCache.headersFor(server, icon),
                  cacheKey: ServerIconCache.keyFor(icon),
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => fallback,
                  errorWidget: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
