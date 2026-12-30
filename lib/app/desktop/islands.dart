part of '../cove_navigation.dart';

extension _Islands on _CoveWindowsNavigationViewState {
  CoveWindowsServerSectionDestination? _section(String id) =>
      widget.serverSectionDestinations.where((s) => s.id == id).firstOrNull;
  VoidCallback? _command(String id) =>
      widget.commandActions.where((c) => c.id == id).firstOrNull?.onSelected;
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
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (context) => CoveDockIcon.search(
              color: IconTheme.of(context).color!,
              size: 19,
            ),
          ),
          const SizedBox(width: 8),
          const Text('搜索  Ctrl K'),
        ],
      ),
    ),
  );
  String get _source =>
      widget.servers.where((s) => s.selected).firstOrNull?.label ??
      widget.title;
  static const _titles = ['首页', '聚合视界', '资源库', '设置'];
  Widget _dock(int index, {bool rail = false}) {
    final selected = widget.selectedIndex == index;
    final ink = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    final fill = Theme.of(context).colorScheme.primaryContainer;
    final color = selected
        ? Theme.of(context).colorScheme.onPrimaryContainer
        : ink;
    final label = widget.destinations.length == 3
        ? widget.destinations[index].label
        : _titles[index];
    return Tooltip(
      message: label,
      child: Material(
        color: selected ? fill : Colors.transparent,
        borderRadius: BorderRadius.circular(rail ? 12 : 24),
        child: InkWell(
          key: ValueKey('windows-dock-$index'),
          borderRadius: BorderRadius.circular(rail ? 12 : 24),
          onTap: () => widget.onSelected(index),
          child: Row(
            mainAxisSize: rail ? MainAxisSize.max : MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 42,
                child: Center(child: CoveDockIcon(index, color: color)),
              ),
              if (rail)
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _header(BuildContext context, bool back, bool media) {
    final sidebar = _mode == DesktopNavigation.sidebar;
    return [
      if (!sidebar || back)
        Positioned(
          top: 12,
          left: sidebar ? 234 : 14,
          child: CoveDesktopGlassPill(
            onMedia: media,
            child: Builder(
              builder: (anchor) => InkWell(
                key: ValueKey(
                  back
                      ? 'windows-title-bar-back'
                      : 'windows-active-server-pill',
                ),
                onTap: back ? widget.onNavigateBack : () => _sources(anchor),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  height: 36,
                  constraints: BoxConstraints(
                    maxWidth: math.max(
                      110,
                      MediaQuery.widthOf(context) - (sidebar ? 620 : 420),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: back
                        ? const [Icon(Icons.arrow_back_rounded), Text('返回')]
                        : [
                            const Text(
                              'C',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                _source,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.expand_more),
                          ],
                  ),
                ),
              ),
            ),
          ),
        ),
      Positioned(
        top: 12,
        right: 14,
        child: Row(
          spacing: 8,
          children: [
            CoveDesktopGlassPill(
              onMedia: media,
              child: SizedBox(height: 36, child: _search),
            ),
            if (!sidebar) CoveDesktopGlassPill(onMedia: media, child: _theme),
            CoveDesktopWindowPill(onMedia: media),
          ],
        ),
      ),
    ];
  }

  List<Widget> _islands() => [
    Positioned(
      left: 14,
      top: 68,
      bottom: 68,
      child: Center(
        child: CoveDesktopGlassPill(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (int i = 0; i < math.min(3, widget.destinations.length); i++)
                _dock(i),
            ],
          ),
        ),
      ),
    ),
    if (widget.destinations.length >= 4)
      Positioned(
        left: 14,
        bottom: 14,
        child: CoveDesktopGlassPill(child: _dock(3)),
      ),
  ];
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
