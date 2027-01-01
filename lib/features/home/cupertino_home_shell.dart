import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/router.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_navigation_dock.dart';
import '../../ui/apple_material.dart';
import '../../ui/apple_theme.dart';
import '../../ui/typography.dart';
import '../library/media_detail_page.dart' show resumeServerMedia;
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/remote_media_connection.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'apple_home_scene.dart';
import 'apple_home_layout.dart';
import 'apple_home_source_control.dart';
import 'home_artwork_palette.dart';
import 'cupertino_home_components.dart';
import 'carousel_exclusion.dart';
import 'cupertino_home_page_coordinator.dart';
import 'cupertino_home_page_management.dart'
    show
        CupertinoHomeManagerAction,
        CupertinoHomeManagerActionType,
        CupertinoServerPageIcon,
        CupertinoHomePageIconArtwork;
import 'cupertino_custom_home_page.dart';
import 'cupertino_library_controller.dart';
import 'cupertino_public_home.dart';
import 'cupertino_resources_page.dart';
import 'cupertino_search_coordinator.dart';
import 'watching_page.dart';

part 'cupertino_server_home.dart';

class CupertinoHomeShell extends StatefulWidget {
  const CupertinoHomeShell({
    super.key,
    required this.session,
    required this.preferences,
    required this.settings,
    required this.onAdd,
    required this.onAddServer,
    required this.onBatchImport,
    required this.onAddLocal,
    required this.onLocal,
    required this.onRemote,
    required this.onEditServer,
    required this.onChangeServerIcon,
    required this.onShowServerStatistics,
    required this.onServerRoutes,
    required this.onChangeServerPassword,
    required this.onReauthenticate,
    required this.onNote,
    required this.onFolder,
    required this.onPrivate,
    required this.onDeleteServer,
    required this.initialTab,
    required this.onTabChanged,
  });
  final SessionController session;
  final AppPreferences preferences;
  final Widget settings;
  final VoidCallback onAdd;
  final Future<void> Function(ServerKind kind) onAddServer;
  final Future<void> Function() onBatchImport;
  final Future<void> Function() onAddLocal;
  final Future<void> Function() onLocal;
  final Future<void> Function({RemoteMediaProtocol? addProtocol}) onRemote;
  final Future<void> Function(Server server) onEditServer;
  final Future<void> Function(Server server) onChangeServerIcon;
  final Future<void> Function(Server server) onShowServerStatistics;
  final Future<void> Function(Server server) onServerRoutes;
  final Future<void> Function(Server server) onChangeServerPassword;
  final Future<void> Function(Server server) onReauthenticate;
  final Future<void> Function(Server server) onNote;
  final Future<void> Function(Server server) onFolder;
  final Future<void> Function(Server server, bool value) onPrivate;
  final Future<void> Function(Server server) onDeleteServer;
  final int initialTab;
  final ValueChanged<int> onTabChanged;

  @override
  State<CupertinoHomeShell> createState() => _CupertinoHomeShellState();
}

class _CupertinoHomeShellState extends State<CupertinoHomeShell> {
  late final _data = CupertinoLibraryController(
    widget.session,
    preferences: widget.preferences,
  );
  late final _heroController = AppleHomeCarouselController(
    onAdvance: _advanceHero,
  );
  final _backdropKey = BackdropKey();
  late int _selectedIndex =
      widget.initialTab == 0 && widget.preferences.autoOpenLastLibraryOnStartup
      ? 2
      : widget.initialTab;
  late final Set<int> _visitedTabs = {_selectedIndex};
  var _heroIndex = 0;
  late String _lastCarouselExclusionRules =
      widget.preferences.carouselExclusionRules;
  final Map<String, ({Color lower, Color? upper, ImageProvider provider})>
  _appleHeroColors = {};
  final Set<String> _appleHeroColorRequests = {};
  final _dockCollapsed = ValueNotifier(false);
  final _homeArtwork = ValueNotifier(const CoveCupertinoArtwork(null, null));
  final _dockBackdrop = ValueNotifier<(String, bool)?>(null);
  final _homeSceneRevision = ValueNotifier(0);
  final _homeScrollControllers = <String, ScrollController>{};
  Object? _lastHomeArtworkIdentity;
  Object? _lastDefaultArtworkSignature;

  CupertinoHomePageSelection? get _pageSelection =>
      widget.preferences.cupertinoHomePageSelection;

  List<CupertinoHomePageConfiguration> get _availablePages =>
      widget.preferences.availableHomePages(
        widget.session.servers.map((server) => server.id).toSet(),
      );

  CupertinoHomePageConfiguration? get _activeCustomPage {
    final selection = _pageSelection;
    final pages = _availablePages;
    final selected = selection?.type == CupertinoHomePageSelectionType.custom
        ? pages.where((page) => page.id == selection?.id).firstOrNull
        : null;
    return selected ??
        (widget.session.servers.isEmpty ? pages.firstOrNull : null);
  }

  CupertinoHomePageConfiguration? get _activeSourcePage {
    final server = _data.server;
    return server == null ||
            !widget.session.servers.any((s) => s.id == server.id)
        ? null
        : widget.preferences.cupertinoSourceHomePages[server.id];
  }

  String get _activeHomePageKey {
    final customPage = _activeCustomPage;
    if (customPage != null) return 'custom:${customPage.id}';
    final serverId = _data.server?.id;
    return serverId == null ? 'public' : 'server:$serverId';
  }

  ScrollController get _homeScrollController => _homeScrollControllers
      .putIfAbsent(_activeHomePageKey, ScrollController.new);

  Object get _homeArtworkIdentity => (
    _activeCustomPage,
    _activeSourcePage,
    _data.server?.id,
    _data.server?.url,
    _data.server?.userId,
    widget.session.isLoading,
    widget.preferences.showFeaturedCarousel,
    widget.preferences.cupertinoBackgroundStyle,
    Theme.of(context).brightness,
  );

  void _updateHomeArtwork(ImageProvider? image, Color? color) {
    final current = _homeArtwork.value;
    if (current.image == image && current.color == color) return;
    _homeArtwork.value = CoveCupertinoArtwork(image, color);
  }

  void _scheduleHomeArtworkReset(Object identity) {
    if (_lastHomeArtworkIdentity == identity) return;
    _lastHomeArtworkIdentity = identity;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _homeArtworkIdentity != identity) return;
      if (!widget.session.isLoading &&
          widget.preferences.showFeaturedCarousel &&
          _activeCustomPage == null &&
          _activeSourcePage == null &&
          _data.server != null) {
        final featured = _appleFeaturedItems();
        if (featured.isNotEmpty) {
          final item = featured[_heroIndex.clamp(0, featured.length - 1)];
          final colors = _appleHeroColors[_appleHeroPaletteKey(context, item)];
          if (colors != null) {
            _updateHomeArtwork(colors.provider, _appleHomeBackground(context));
            return;
          }
        }
      }
      _updateHomeArtwork(null, null);
    });
  }

  void _scheduleDefaultArtworkSync(
    String? key,
    ({Color lower, Color? upper, ImageProvider provider})? colors,
    Color background,
  ) {
    final identity = _homeArtworkIdentity;
    final signature = (identity, key, colors?.provider, background);
    if (_lastDefaultArtworkSignature == signature) return;
    _lastDefaultArtworkSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _homeArtworkIdentity != identity ||
          _activeCustomPage != null ||
          _activeSourcePage != null ||
          _data.server == null) {
        return;
      }
      final featured = _appleFeaturedItems();
      final currentKey =
          !widget.preferences.showFeaturedCarousel || featured.isEmpty
          ? null
          : _appleHeroPaletteKey(
              context,
              featured[_heroIndex.clamp(0, featured.length - 1)],
            );
      if (key != currentKey) return;
      if (colors == null) {
        _updateHomeArtwork(null, null);
      } else {
        _updateHomeArtwork(colors.provider, background);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onCarouselRulesChanged);
    unawaited(_restoreSelectedSource());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCarousel();
  }

  void _syncCarousel() {
    _heroController.active =
        _selectedIndex == 0 &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false &&
        CoveMotion.spatial(context);
  }

  void _advanceHero() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final items = _appleFeaturedItems();
    if (_selectedIndex != 0 ||
        items.length < 2 ||
        _heroController.positions.length != 1) {
      return;
    }
    final next = (_heroIndex + 1) % items.length;
    _heroController.animateToPage(
      next,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeInOutCubic,
    );
  }

  void _activateServer(Server server) {
    _heroIndex = 0;
    if (_heroController.positions.length == 1) _heroController.jumpToPage(0);
    _data.select(server);
  }

  Future<void> _restoreSelectedSource() async {
    final selection = _pageSelection;
    if (selection?.type != CupertinoHomePageSelectionType.server) return;
    final server = widget.session.servers
        .where((entry) => entry.id == selection?.id)
        .firstOrNull;
    if (server == null || server.id == widget.session.activeServer?.id) return;
    await widget.session.select(server);
    if (!mounted ||
        !widget.session.servers.any((entry) => entry.id == server.id)) {
      return;
    }
    _activateServer(server);
  }

  @override
  void dispose() {
    widget.preferences.removeListener(_onCarouselRulesChanged);
    _heroController.dispose();
    _dockCollapsed.dispose();
    _homeArtwork.dispose();
    _dockBackdrop.dispose();
    _homeSceneRevision.dispose();
    for (final controller in _homeScrollControllers.values) {
      controller.dispose();
    }
    _data.dispose();
    super.dispose();
  }

  void _onCarouselRulesChanged() {
    final rules = widget.preferences.carouselExclusionRules;
    if (_lastCarouselExclusionRules == rules) return;
    _lastCarouselExclusionRules = rules;
    _heroIndex = 0;
    if (_heroController.positions.length == 1) _heroController.jumpToPage(0);
  }

  bool _resuming = false;

  Future<void> _resume(Server server, MediaItem item) async {
    if (_resuming) return;
    _resuming = true;
    try {
      await resumeServerMedia(
        context,
        repository: _data.repository,
        preferences: widget.preferences,
        session: widget.session,
        server: server,
        item: item,
      );
    } finally {
      _resuming = false;
    }
  }

  void _open(MediaItem item, {bool play = false, Rect? origin}) {
    final server = _data.server!;
    _openFor(server, item, play: play, origin: origin);
  }

  void _openFor(
    Server server,
    MediaItem item, {
    bool play = false,
    Rect? origin,
  }) {
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: server,
        item: item,
        autoplay: play,
        originRect: origin,
      ),
    );
  }

  Future<void> _openResource(Server server) async {
    if (!widget.session.servers.any((entry) => entry.id == server.id)) return;
    await widget.session.select(server);
    if (!mounted ||
        !widget.session.servers.any((entry) => entry.id == server.id)) {
      return;
    }
    _activateServer(server);
    await widget.preferences.setCupertinoHomePageSelection(
      CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: server.id,
      ),
    );
    if (!mounted) return;
    _selectTab(0);
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
      _visitedTabs.add(index);
    });
    _syncCarousel();
    CoveHaptics.selection();
    widget.onTabChanged(index);
  }

  Widget _editPageButton() => Center(
    child: CupertinoButton(
      onPressed: () {
        final custom = _activeCustomPage;
        final id = custom?.id ?? _data.server?.id;
        if (id == null) return;
        _showPageManager(
          CupertinoHomeManagerAction(
            custom == null
                ? CupertinoHomeManagerActionType.editServer
                : CupertinoHomeManagerActionType.editCustom,
            id,
          ),
        );
      },
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.pencil, size: 18),
          SizedBox(width: 6),
          Text('编辑页面'),
        ],
      ),
    ),
  );

  Future<void> _showPageManager([CupertinoHomeManagerAction? action]) async {
    final activation = await coordinateCupertinoHomePages(
      context,
      directAction: action,
      onAdd: widget.onAdd,
      onLocal: widget.onLocal,
      preferences: widget.preferences,
      session: widget.session,
      data: _data,
    );
    if (!mounted || activation == null) return;
    setState(() {});
  }

  void _openSearch() => openCupertinoSearch(
    context,
    session: widget.session,
    preferences: widget.preferences,
    backgroundColor: _homeSearchBackground(context),
    artwork: _homeArtwork,
  );

  bool _onHomeScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        _selectedIndex != 0) {
      return false;
    }
    final started = notification is ScrollStartNotification;
    if (started) AppleMaterialDiagnostics.beginScrollWindow(context);
    final behavior = widget.preferences.cupertinoBottomBarBehavior;
    final wasCollapsed = _dockCollapsed.value;
    if (behavior != CupertinoBottomBarBehavior.alwaysVisible) {
      if (notification.metrics.pixels <= 0 && _dockCollapsed.value) {
        _dockCollapsed.value = false;
      } else if (notification is ScrollUpdateNotification &&
          notification.dragDetails != null) {
        final delta = notification.scrollDelta ?? 0;
        if (!_dockCollapsed.value &&
            delta > 0 &&
            notification.metrics.pixels > 96) {
          _dockCollapsed.value = true;
        } else if (_dockCollapsed.value && delta < 0) {
          _dockCollapsed.value = false;
        }
      }
    }
    if (started || wasCollapsed != _dockCollapsed.value) {
      final collapsed = _dockCollapsed.value;
      final pixels = notification.metrics.pixels;
      final backgroundStyle = widget.preferences.cupertinoBackgroundStyle.name;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppleMaterialDiagnostics.publishHomeScroll(
          behavior: behavior.name,
          backgroundStyle: backgroundStyle,
          collapsed: collapsed,
          pixels: pixels,
          trigger: started ? 'scroll_start' : 'shape_change',
        );
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value:
        (Theme.of(context).brightness == Brightness.light
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(statusBarColor: const Color(0x00000000)),
    child: material.BackdropGroup(
      backdropKey: _backdropKey,
      child: _buildShell(context),
    ),
  );

  Widget _buildShell(BuildContext context) => CupertinoTheme(
    data: CupertinoThemeData(
      brightness: Theme.of(context).brightness,
      primaryColor: Theme.of(context).colorScheme.primary,
      primaryContrastingColor: Theme.of(context).colorScheme.onPrimary,
    ),
    child: IconTheme(
      data: Theme.of(context).iconTheme,
      child: AnimatedBuilder(
        animation: widget.preferences,
        builder: (context, _) => ColoredBox(
          color: CoveCupertinoColors.baseBackground(context),
          child: CoveCupertinoGeneralScope(
            preferences: widget.preferences,
            notifier:
                widget.preferences.cupertinoBackgroundStyle ==
                    CupertinoBackgroundStyle.artwork
                ? _homeArtwork
                : null,
            child: Builder(
              builder: (context) => Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top:
                          !CoveCupertinoLayout.isAndroidPad(context) &&
                              CoveCupertinoLayout.topNavigation(context) &&
                              _selectedIndex != 0
                          ? 56
                          : 0,
                    ),
                    child: RepaintBoundary(
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: [
                          TickerMode(
                            enabled: _selectedIndex == 0,
                            child: CoveCupertinoGeneralScope(
                              preferences: widget.preferences,
                              notifier: _homeArtwork,
                              child: AnimatedBuilder(
                                animation: _data.structureListenable,
                                builder: (context, _) {
                                  final artworkIdentity = _homeArtworkIdentity;
                                  _scheduleHomeArtworkReset(artworkIdentity);
                                  return KeyedSubtree(
                                    key: ValueKey(_activeHomePageKey),
                                    child: CoveCupertinoArtworkOwner(
                                      isCurrent: () =>
                                          mounted &&
                                          _homeArtworkIdentity ==
                                              artworkIdentity &&
                                          (ModalRoute.of(this.context)
                                                  ?.isCurrent ??
                                              true),
                                      child:
                                          NotificationListener<
                                            ScrollNotification
                                          >(
                                            onNotification: _onHomeScroll,
                                            child:
                                                NotificationListener<
                                                  AppleHomeDockBackdropNotification
                                                >(
                                                  onNotification:
                                                      (notification) {
                                                        _dockBackdrop.value = (
                                                          _activeHomePageKey,
                                                          notification.onMedia,
                                                        );
                                                        return true;
                                                      },
                                                  child: _home(context),
                                                ),
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          if (_visitedTabs.contains(1))
                            TickerMode(
                              enabled: _selectedIndex == 1,
                              child: CupertinoWatchingPage(
                                key: ValueKey(
                                  widget.session.servers
                                      .map(
                                        (server) =>
                                            '${server.id}/${server.userId}',
                                      )
                                      .join('|'),
                                ),
                                session: widget.session,
                                trakt: widget.preferences.trakt,
                                onResume: _resume,
                                preferences: widget.preferences,
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          if (_visitedTabs.contains(2))
                            TickerMode(
                              enabled: _selectedIndex == 2,
                              child: CupertinoResourcesPage(
                                session: widget.session,
                                preferences: widget.preferences,
                                onOpen: _openResource,
                                onAddServer: widget.onAddServer,
                                onBatchImport: widget.onBatchImport,
                                onAddLocal: widget.onAddLocal,
                                onLocal: widget.onLocal,
                                onRemote: widget.onRemote,
                                onEditServer: widget.onEditServer,
                                onChangeServerIcon: widget.onChangeServerIcon,
                                onShowServerStatistics:
                                    widget.onShowServerStatistics,
                                onServerRoutes: widget.onServerRoutes,
                                onChangeServerPassword:
                                    widget.onChangeServerPassword,
                                onReauthenticate: widget.onReauthenticate,
                                onNote: widget.onNote,
                                onFolder: widget.onFolder,
                                onPrivate: widget.onPrivate,
                                onDeleteServer: widget.onDeleteServer,
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          if (_visitedTabs.contains(3))
                            TickerMode(
                              enabled: _selectedIndex == 3,
                              child: widget.settings,
                            )
                          else
                            const SizedBox.shrink(),
                        ],
                      ),
                    ),
                  ),
                  if (!CoveCupertinoLayout.topNavigation(context))
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: MediaQuery.viewPaddingOf(context).bottom + 94,
                      child: IgnorePointer(
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            _dockCollapsed,
                            _dockBackdrop,
                            _data.structureListenable,
                          ]),
                          builder: (context, _) {
                            if (_selectedIndex == 0 &&
                                _dockCollapsed.value &&
                                widget.preferences.cupertinoBottomBarBehavior !=
                                    CupertinoBottomBarBehavior.alwaysVisible) {
                              return const SizedBox.shrink();
                            }
                            final color =
                                _selectedIndex == 0 &&
                                    _dockBackdrop.value ==
                                        (_activeHomePageKey, true)
                                ? const Color(0xFF101218)
                                : CoveCupertinoColors.background(context);
                            return DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    color.withValues(alpha: 0),
                                    color.withValues(alpha: .22),
                                    color.withValues(alpha: .78),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  if (CoveCupertinoLayout.topNavigation(context))
                    ValueListenableBuilder(
                      valueListenable: _dockBackdrop,
                      builder: (context, backdrop, _) =>
                          CoveCupertinoTabletNavigation(
                            onMedia:
                                _selectedIndex == 0 &&
                                backdrop == (_activeHomePageKey, true),
                            index: _selectedIndex,
                            onSearch: _openSearch,
                            onChanged: (index) {
                              _selectTab(index);
                            },
                          ),
                    )
                  else
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        _dockCollapsed,
                        _dockBackdrop,
                        _data.structureListenable,
                      ]),
                      builder: (context, _) => AppleNavigationDock(
                        index: _selectedIndex,
                        onMedia:
                            _selectedIndex == 0 &&
                            AppleHomeCanvas.usesPhoneLayout(context) &&
                            !widget.session.isLoading &&
                            _dockBackdrop.value == (_activeHomePageKey, true),
                        collapsed:
                            _selectedIndex == 0 &&
                            _dockCollapsed.value &&
                            widget.preferences.cupertinoBottomBarBehavior ==
                                CupertinoBottomBarBehavior.collapse,
                        hidden:
                            _selectedIndex == 0 &&
                            _dockCollapsed.value &&
                            widget.preferences.cupertinoBottomBarBehavior ==
                                CupertinoBottomBarBehavior.hide,
                        onExpand: () => _dockCollapsed.value = false,
                        onSearch: _openSearch,
                        onChanged: _selectTab,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _sourcePill(BuildContext context) {
    final custom = _activeCustomPage;
    final server = _data.server;
    final label = custom?.name ?? server?.displayName ?? '页面管理';
    final leading = custom != null
        ? CupertinoHomePageIconArtwork(
            icon: custom.icon,
            artwork: custom.iconArtwork,
            image: custom.iconImage,
            size: 28,
          )
        : server == null
        ? null
        : CupertinoServerPageIcon(server: server, size: 28);
    if (!CoveCupertinoLayout.usesAndroidStyle(context) ||
        (_data.sources.isEmpty && _availablePages.isEmpty)) {
      return AppleHomeSourceControl(
        label: label,
        onPressed: _showPageManager,
        leading: leading,
      );
    }
    return Builder(
      builder: (anchorContext) => AppleHomeSourceControl(
        label: label,
        leading: leading,
        onPressed: () async {
          final action = await showCoveCupertinoAnchoredMenu<VoidCallback>(
            anchorContext,
            anchorContext: anchorContext,
            barrierLabel: anchorContext.l10n.text('关闭选项'),
            onMedia: AppleHomeSourceBackdrop.of(anchorContext),
            items: [
              for (final page in _availablePages)
                CoveCupertinoAnchoredMenuItem(
                  value: () async {
                    if (!_availablePages.any((p) => p.id == page.id)) return;
                    await widget.preferences.setCupertinoHomePageSelection(
                      CupertinoHomePageSelection(
                        type: CupertinoHomePageSelectionType.custom,
                        id: page.id,
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                  label: page.name,
                  selected: page.id == custom?.id,
                  leading: CupertinoHomePageIconArtwork(
                    icon: page.icon,
                    artwork: page.iconArtwork,
                    image: page.iconImage,
                    size: 24,
                  ),
                ),
              for (final source in _data.sources)
                CoveCupertinoAnchoredMenuItem(
                  value: () => unawaited(_selectAppleHomeSource(source)),
                  label: source.displayName,
                  selected: custom == null && source.id == server?.id,
                  leading: CupertinoServerPageIcon(server: source, size: 24),
                ),
              CoveCupertinoAnchoredMenuItem(
                value: _showPageManager,
                label: anchorContext.l10n.text('页面管理'),
                icon: CupertinoIcons.slider_horizontal_3,
                separatorBefore: true,
              ),
            ],
          );
          if (mounted) action?.call();
        },
      ),
    );
  }

  Widget _home(BuildContext context) {
    if (widget.session.isLoading && _data.server == null) {
      return const AppleMaterialTheme(child: AppleHomeLoadingScene());
    }
    final customPage = _activeCustomPage;
    final noServers = widget.session.servers.isEmpty;
    final tmdb = widget.preferences.tmdbReadAccessToken.trim().isNotEmpty;
    final hasContent =
        customPage != null &&
        (customPage.carouselEnabled ||
            customPage.components.any((c) => !c.hidden));
    if (customPage != null &&
        (!noServers || (hasContent && (tmdb || !usesOnlyTmdb(customPage))))) {
      return _customHome(context, customPage);
    }
    if (noServers) {
      return CupertinoPublicHome(
        key: ValueKey(tmdb),
        preferences: widget.preferences,
        sourceControl: _sourcePill(context),
      );
    }
    if (_data.server == null) {
      return AppleMaterialTheme(
        child: AppleHomeUnselectedSourceScene(
          onOpenSources: () => _selectTab(2),
        ),
      );
    }
    final sourcePage = _activeSourcePage;
    if (sourcePage != null) {
      return _customHome(context, sourcePage, sourcePage: true);
    }
    return _appleDefaultServerHome(context);
  }

  Widget _customHome(
    BuildContext context,
    CupertinoHomePageConfiguration page, {
    bool sourcePage = false,
  }) => CupertinoCustomHomePage(
    data: _data,
    scrollController: _homeScrollController,
    page: page,
    session: widget.session,
    tmdbToken: widget.preferences.tmdbReadAccessToken,
    preferences: widget.preferences,
    defaultServerId: _data.server?.id,
    sourcePage: sourcePage,
    sourceFooter: Column(
      children: [if (sourcePage) _homeFooter(context), _editPageButton()],
    ),
    sourceControl: _sourcePill(context),
    onOpen: _openFor,
    onResume: _resume,
    onOpenLibrary: (server, library) =>
        _libraryOpener(context, server)(library),
  );
}

void _openLibraryPage(BuildContext context, Server server, MediaItem library) {
  Navigator.of(context).pushNamed(
    AppRoutes.library,
    arguments: ServerLibraryArguments(server: server, library: library),
  );
}

ValueChanged<MediaItem> _libraryOpener(BuildContext context, Server server) =>
    (library) => _openLibraryPage(context, server, library);
