part of 'cove_navigation.dart';

/// Keeps a Windows page inside the desktop shell while allowing its content
/// to use the existing Navigator 1.0 push/pop APIs. The stage is held by the
/// initial route so child pages resolve their nearest Navigator to this
/// content stack instead of the application root.
class CoveWindowsContentNavigator extends StatefulWidget {
  const CoveWindowsContentNavigator({
    super.key,
    required this.child,
    required this.onGenerateRoute,
    this.navigatorKey,
    this.observers = const <NavigatorObserver>[],
  });

  final Widget child;
  final RouteFactory onGenerateRoute;
  final GlobalKey<NavigatorState>? navigatorKey;
  final List<NavigatorObserver> observers;

  @override
  State<CoveWindowsContentNavigator> createState() =>
      _CoveWindowsContentNavigatorState();
}

class _CoveWindowsContentNavigatorState
    extends State<CoveWindowsContentNavigator> {
  late final ValueNotifier<Widget> _stage;

  @override
  void initState() {
    super.initState();
    _stage = ValueNotifier<Widget>(widget.child);
  }

  @override
  void didUpdateWidget(covariant CoveWindowsContentNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) _stage.value = widget.child;
  }

  @override
  void dispose() {
    _stage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: widget.navigatorKey,
    observers: widget.observers,
    onGenerateRoute: widget.onGenerateRoute,
    onGenerateInitialRoutes: (_, _) => [
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '_windows-shell-stage'),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            ValueListenableBuilder<Widget>(
              valueListenable: _stage,
              builder: (context, child, _) => child,
            ),
      ),
    ],
  );
}

class CoveWindowsNavigationView extends StatefulWidget {
  const CoveWindowsNavigationView({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    required this.child,
    this.title = 'CovePlayer',
    this.leading,
    this.preferences,
    this.onRefresh,
    this.onSearch,
    this.searchPlaceholder,
    this.servers = const [],
    this.serverSectionLabel,
    this.serverSectionDestinations = const [],
    this.mediaCategory,
    this.onMediaCategoryChanged,
    this.mediaSourceSectionLabel,
    this.mediaSourceDestinations = const [],
    this.onlineMediaActions = const [],
    this.fileServiceActions = const [],
    this.footerDestination,
    this.canNavigateBack,
    this.onNavigateBack,
    this.ambientColor,
    this.hideHeaderActions = false,
    this.commandActions = const [],
  });

  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final List<CoveNavigationDestination> destinations;
  final Widget child;
  final String title;
  final Widget? leading;
  final AppPreferences? preferences;
  final VoidCallback? onRefresh;
  final ValueChanged<String>? onSearch;
  final String? searchPlaceholder;
  final List<CoveWindowsServerDestination> servers;
  final String? serverSectionLabel;
  final List<CoveWindowsServerSectionDestination> serverSectionDestinations;
  final CoveWindowsMediaCategory? mediaCategory;
  final ValueChanged<CoveWindowsMediaCategory>? onMediaCategoryChanged;
  final String? mediaSourceSectionLabel;
  final List<CoveWindowsMediaSourceDestination> mediaSourceDestinations;
  final List<CoveMenuAction> onlineMediaActions;
  final List<CoveMenuAction> fileServiceActions;
  final CoveNavigationDestination? footerDestination;
  final ValueListenable<bool>? canNavigateBack;
  final VoidCallback? onNavigateBack;
  final Color? ambientColor;
  final bool hideHeaderActions;
  final List<CoveWindowsCommandAction> commandActions;

  @override
  State<CoveWindowsNavigationView> createState() =>
      _CoveWindowsNavigationViewState();
}

class _CoveWindowsNavigationViewState extends State<CoveWindowsNavigationView> {
  var _localMode = DesktopNavigation.islands;
  bool _scrolled = false;
  _CoveDesktopHeroMarkerState? _visibleHero;

  void _reportHero(_CoveDesktopHeroMarkerState hero, bool visible) {
    if (!mounted || visible == (_visibleHero == hero)) return;
    setState(() => _visibleHero = visible ? hero : null);
  }

  DesktopNavigation get _mode =>
      widget.preferences?.desktopNavigation ?? _localMode;
  void _switch(DesktopNavigation mode) {
    final prefs = widget.preferences;
    if (prefs != null) {
      unawaited(prefs.setDesktopNavigation(mode));
    } else {
      setState(() => _localMode = mode);
    }
  }

  static const _labels = ['浮岛', '无框', '侧栏'];
  void _openCommandPalette() {
    final l10n = CoveLocalizations.maybeOf(context);
    final commands = <CoveWindowsCommandAction>[
      for (final section in widget.serverSectionDestinations)
        CoveWindowsCommandAction(
          id: 'section-${section.id}',
          label: section.label,
          subtitle: widget.serverSectionLabel,
          icon: section.icon,
          onSelected: section.onSelected,
        ),
      for (var i = 0; i < widget.destinations.length; i++)
        CoveWindowsCommandAction(
          id: 'dest-$i',
          label: widget.destinations[i].label,
          subtitle: l10n?.text('导航页面') ?? '导航页面',
          icon: widget.destinations[i].icon,
          onSelected: () => widget.onSelected(i),
        ),
      for (final server in widget.servers)
        CoveWindowsCommandAction(
          id: 'server-${server.id}',
          label: '${l10n?.text('切换服务器') ?? '切换服务器'}: ${server.label}',
          subtitle: server.subtitle,
          icon: Icons.dns_rounded,
          onSelected: server.onSelected,
        ),
      ...widget.commandActions,
      for (final mode in DesktopNavigation.values)
        CoveWindowsCommandAction(
          id: 'navigation-${mode.name}',
          label: '切换导航 · ${_labels[mode.index]}',
          icon: Icons.view_sidebar_outlined,
          onSelected: () => _switch(mode),
        ),
    ];
    unawaited(
      showCoveWindowsCommandPalette(
        context,
        commands: commands,
        onSearch: widget.onSearch,
        searchPlaceholder: widget.searchPlaceholder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          _openCommandPalette,
    },
    child: Focus(
      autofocus: true,
      child: CoveWindowsFluentTheme(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.preferences,
            widget.canNavigateBack,
          ]),
          builder: (context, _) => _stage(context),
        ),
      ),
    ),
  );
  Widget _stage(BuildContext context) {
    final sidebar = _mode == DesktopNavigation.sidebar;
    final islands = _mode == DesktopNavigation.islands;
    final back = widget.canNavigateBack?.value ?? false;
    final edgeToEdge = back || _section('home')?.selected == true;
    final background = CoveWindowsFluentTokens.pageBackground(
      Theme.of(context).brightness,
    );
    return Material(
      color: background,
      child: Stack(
        children: [
          Positioned.fill(
            left: sidebar ? 220 : 0,
            child: NotificationListener<ScrollNotification>(
              onNotification: (event) {
                if (event.metrics.axis == Axis.vertical &&
                    _scrolled != (event.metrics.pixels > 40)) {
                  setState(() => _scrolled = event.metrics.pixels > 40);
                }
                return false;
              },
              child: Padding(
                padding: EdgeInsets.only(
                  top: edgeToEdge ? 0 : 68,
                  left: islands && !edgeToEdge ? 74 : 0,
                ),
                child: widget.child,
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: sidebar ? 220 : 0,
            right: 0,
            height: 92,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _scrolled ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        background.withValues(alpha: .85),
                        background.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 60,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
              onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
            ),
          ),
          if (sidebar) _sidebar(context),
          if (islands) ..._islands(),
          ..._header(context, back, _visibleHero != null),
        ],
      ),
    );
  }
}
