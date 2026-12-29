part of '../cove_navigation.dart';

extension _Islands on _CoveWindowsNavigationViewState {
  CoveWindowsServerSectionDestination? _section(String id) =>
      widget.serverSectionDestinations.where((s) => s.id == id).firstOrNull;
  VoidCallback? _command(String id) =>
      widget.commandActions.where((c) => c.id == id).firstOrNull?.onSelected;
  Widget get _toggle => CinemaButton(
    Icons.view_sidebar_outlined,
    '切换导航',
    () => _switch(DesktopNavigation.values[(_mode.index + 1) % 3]),
    key: const ValueKey('windows-navigation-pane-toggle'),
  );
  Widget get _theme => CinemaButton(
    Theme.of(context).brightness == Brightness.dark
        ? Icons.light_mode_outlined
        : Icons.dark_mode_outlined,
    '切换明暗模式',
    _command('toggle-theme'),
  );
  Widget get _search => InkWell(
    key: const ValueKey('windows-title-bar-command-trigger'),
    onTap: _openCommandPalette,
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(Icons.search), SizedBox(width: 10), Text('Ctrl K')],
      ),
    ),
  );
  String get _source =>
      widget.servers.where((s) => s.selected).firstOrNull?.label ??
      widget.title;
  String get _page =>
      widget.mediaSourceDestinations
          .where((s) => s.selected)
          .firstOrNull
          ?.label ??
      widget.serverSectionDestinations
          .where((s) => s.selected)
          .firstOrNull
          ?.label ??
      (widget.selectedIndex == null
          ? '首页'
          : widget.destinations[widget.selectedIndex!].label);
  List<Widget> _header(BuildContext context, bool back, bool media) {
    final sidebar = _mode == DesktopNavigation.sidebar;
    final islands = _mode == DesktopNavigation.islands;
    return [
      if (!sidebar || back)
        Positioned(
          top: 12,
          left: sidebar ? 234 : 14,
          child: CoveDesktopGlassPill(
            onMedia: media,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (back)
                  CinemaButton(
                    Icons.arrow_back_ios_new,
                    '返回',
                    widget.onNavigateBack,
                    key: const ValueKey('windows-title-bar-back'),
                  ),
                if (islands)
                  InkWell(
                    key: const ValueKey('windows-active-server-pill'),
                    onTap: _sources,
                    child: Container(
                      height: 36,
                      constraints: BoxConstraints(
                        maxWidth: math.max(
                          110,
                          MediaQuery.sizeOf(context).width - 530,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'C  ',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              _source,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                          Flexible(
                            child: Text(
                              _page,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.expand_more),
                        ],
                      ),
                    ),
                  )
                else if (!sidebar) ...[
                  _toggle,
                  _search,
                ],
              ],
            ),
          ),
        ),
      Positioned(
        top: 12,
        right: 14,
        child: Row(
          spacing: 8,
          children: [
            if (islands)
              CoveDesktopGlassPill(
                onMedia: media,
                child: SizedBox(height: 36, child: _search),
              ),
            if (!sidebar) CoveDesktopGlassPill(onMedia: media, child: _theme),
            if (islands)
              CoveDesktopGlassPill(
                onMedia: media,
                child: CinemaButton(
                  Icons.person_outline,
                  '追剧同步',
                  _command('setting-trakt-sync') ?? _openCommandPalette,
                ),
              ),
            if (!sidebar && !islands)
              CoveDesktopGlassPill(
                onMedia: media,
                child: CinemaButton(
                  Icons.apps,
                  '恢复浮岛',
                  () => _switch(DesktopNavigation.islands),
                ),
              ),
            CoveDesktopWindowPill(onMedia: media),
          ],
        ),
      ),
    ];
  }

  List<Widget> _islands() {
    final home = _section('home');
    final favorite = _section('favorites');
    final library = widget.serverSectionDestinations.any(
      (s) => s.id.startsWith('library-') && s.selected,
    );
    return [
      Positioned(
        left: 14,
        top: 60,
        bottom: 148,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              CoveDesktopGlassPill(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    CinemaButton(
                      Icons.home_outlined,
                      '首页',
                      home?.onSelected ?? () => widget.onSelected(0),
                      selected: home?.selected ?? widget.selectedIndex == 0,
                    ),
                    CinemaButton(
                      home == null
                          ? Icons.explore_outlined
                          : Icons.video_library_outlined,
                      home == null ? '发现' : '媒体库',
                      home == null && widget.destinations.length > 1
                          ? () => widget.onSelected(1)
                          : _sources,
                      selected: library,
                    ),
                    for (final source in widget.mediaSourceDestinations.where(
                      (s) => s.id == 'scraped' || s.id == 'widgets',
                    ))
                      CinemaButton(
                        source.icon,
                        source.label,
                        source.onSelected,
                        selected: source.selected,
                      ),
                  ],
                ),
              ),
              CoveDesktopGlassPill(
                child: CinemaButton(
                  Icons.favorite_outline,
                  '追剧 / 收藏',
                  favorite?.onSelected ??
                      _command('setting-trakt-sync') ??
                      _sources,
                  key: const ValueKey('windows-server-section-favorites'),
                  selected: favorite?.selected ?? false,
                ),
              ),
            ],
          ),
        ),
      ),
      Positioned(
        left: 14,
        bottom: 14,
        child: CoveDesktopGlassPill(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _toggle,
              CinemaButton(
                Icons.refresh,
                '刷新',
                widget.onRefresh ??
                    home?.onSelected ??
                    () => widget.onSelected(0),
              ),
              if (widget.footerDestination != null)
                CinemaButton(
                  Icons.settings_outlined,
                  '设置',
                  () => widget.onSelected(widget.destinations.length - 1),
                ),
            ],
          ),
        ),
      ),
    ];
  }
}

/// 只由当前路由的实际海报区标记顶栏材质，返回栈深度无法区分详情和普通列表。
class CoveDesktopHeroMarker extends StatefulWidget {
  const CoveDesktopHeroMarker({super.key});

  @override
  State<CoveDesktopHeroMarker> createState() => _CoveDesktopHeroMarkerState();
}

class _CoveDesktopHeroMarkerState extends State<CoveDesktopHeroMarker> {
  _CoveWindowsNavigationViewState? _shell;
  ScrollPosition? _position;
  bool _active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = context.findAncestorStateOfType<_CoveWindowsNavigationViewState>();
    _active =
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled;
    _position?.removeListener(_measure);
    _position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    _position?.addListener(_measure);
    _measure();
  }

  void _measure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shell = _shell;
      if (!mounted || shell == null || !shell.mounted) return;
      final box = context.findRenderObject() as RenderBox;
      final top = box
          .localToGlobal(
            Offset.zero,
            ancestor: shell.context.findRenderObject(),
          )
          .dy;
      shell._reportHero(
        this,
        _active && top <= 10 && top + box.size.height > 60,
      );
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _shell?._reportHero(this, false),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    MediaQuery.sizeOf(context);
    return const SizedBox.expand();
  }
}
