import '../servers/private_space_controls.dart';
import '../servers/server_import_flow.dart';
import '../servers/server_configuration_page.dart' show chooseRetentionDays;

import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../scraped_library/scraped_library_pages.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../library/local_media_state_store.dart';
import '../library/media_server_repository.dart';
import '../library/remote_media_connection.dart';
import '../library/remote_media_page.dart'
    show openRemoteMediaConnection, showRemoteConnectionEditor;
import '../servers/server.dart';
import '../servers/server_kind_icon.dart';
import '../servers/server_icon_cache.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_components.dart';
import 'server_library_summary_controller.dart';
part 'resource_actions.dart';
part 'resource_toolbar.dart';
part 'resource_filters.dart';
part 'resource_folder_cards.dart';
part 'resource_server_cards.dart';

enum _ResourceLayout { grid, list, folder }

double _resourceTextScale(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  return math.max(
    1.0,
    math.max(scaler.scale(11.5) / 11.5, scaler.scale(15) / 15),
  );
}

double _resourceServerListHeight(BuildContext context, Server server) =>
    (server.note.trim().isEmpty ? 84.0 : 102.0) * _resourceTextScale(context);

double _resourceFileListHeight(BuildContext context) =>
    78.0 * _resourceTextScale(context);

const _resourceServerGridMainSpacing = 12.0;
const _resourceServerGridCrossSpacing = 12.0;

enum _ResourceMenuAction {
  privacy,
  grid,
  list,
  folder,
  search,
  hideFolderFilter,
  statistics,
  lastOpened,
  hiddenSpace,
  lockSettings,
  batchImport,
}

enum _ServerMenuAction {
  reauthenticate,
  edit,
  routes,
  icon,
  statistics,
  configuration,
  private,
  delete,
}

enum _RemoteCardAction { open, edit, delete }

enum _ResourceSettingsAction {
  reauthenticate,
  password,
  note,
  folder,
  aggregation,
  retention,
}

Widget _resourceDefaultIcon(Server server) => ServerKindIcon(server.kind);

enum _ResourceAddAction {
  webDav,
  smb,
  emby,
  jellyfin,
  plex,
  fnos,
  local,
  importMenu,
  importText,
  importFile,
}

class CupertinoResourcesPage extends StatefulWidget {
  const CupertinoResourcesPage({
    super.key,
    required this.session,
    required this.preferences,
    required this.onOpen,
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
  });

  final SessionController session;
  final AppPreferences preferences;
  final Future<void> Function(Server server) onOpen;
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

  @override
  State<CupertinoResourcesPage> createState() => _CupertinoResourcesPageState();
}

class _CupertinoResourcesPageState extends State<CupertinoResourcesPage>
    with WidgetsBindingObserver {
  void _refreshView(VoidCallback change) => setState(change);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted && state == AppLifecycleState.resumed) setState(() {});
  }

  static const _unclassifiedFolder = '__unclassified__';
  static const _filesFolder = '__files__';

  var _refreshing = false;
  var _supplementaryLoading = true;
  Object? _supplementaryError;
  late _ResourceLayout _layout;
  String? _selectedFolderKey;
  String? _quickFolderKey;
  final _searchController = TextEditingController();
  bool? _padSearchVisible;
  bool get _searchVisible => CoveCupertinoLayout.isAndroidPad(context)
      ? _padSearchVisible ?? false
      : _phoneSearchVisible;
  late bool _phoneSearchVisible;
  final _serverSummaries = <String, _ResourceServerSummary>{};
  List<String>? _dragServerOrder;
  String? _draggingServerId;
  final _localMediaStateStore = LocalMediaStateStore();
  final _remoteMediaConnectionStore = RemoteMediaConnectionStore();
  String? _localMediaRoot;
  List<RemoteMediaConnection> _remoteMediaConnections = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _layout = widget.preferences.serverListLayout == ServerListLayout.list
        ? _ResourceLayout.list
        : _ResourceLayout.grid;
    _phoneSearchVisible = widget.preferences.showResourceSearch;
    _loadSupplementarySources();
  }

  @override
  void didUpdateWidget(covariant CupertinoResourcesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _removeStaleSummaries();
  }

  @override
  void dispose() {
    for (final summary in _serverSummaries.values) {
      summary.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  void _removeStaleSummaries() {
    final servers = {
      for (final server in widget.session.servers) server.id: server,
    };
    _serverSummaries.removeWhere((id, summary) {
      final server = servers[id];
      if (server != null && summary.matches(server)) return false;
      summary.dispose();
      return true;
    });
  }

  Future<bool> _loadSupplementarySources({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() => _supplementaryLoading = true);
    }
    String? localRoot;
    List<RemoteMediaConnection>? remoteConnections;
    Object? error;
    var localLoaded = false;
    var remoteLoaded = false;
    try {
      localRoot = await _localMediaStateStore.readLastRoot();
      localLoaded = true;
    } on Object catch (caught) {
      error = caught;
    }
    try {
      remoteConnections = await _remoteMediaConnectionStore.read();
      remoteLoaded = true;
    } on Object catch (caught) {
      error ??= caught;
    }
    if (!mounted) return false;
    setState(() {
      if (localLoaded) _localMediaRoot = localRoot;
      if (remoteLoaded) _remoteMediaConnections = remoteConnections!;
      _supplementaryLoading = false;
      _supplementaryError = error;
    });
    return error == null;
  }

  Future<void> _openLocal() async {
    await widget.onLocal();
    await _loadSupplementarySources();
  }

  Future<void> _openRemoteConnection(RemoteMediaConnection connection) async {
    await openRemoteMediaConnection(
      context,
      connection: connection,
      preferences: widget.preferences,
    );
    await _loadSupplementarySources(showLoading: false);
  }

  Future<void> _editRemoteConnection({
    RemoteMediaProtocol? protocol,
    RemoteMediaConnection? connection,
  }) async {
    final targetProtocol = connection?.protocol ?? protocol!;
    final saved = await showRemoteConnectionEditor(
      context,
      protocol: targetProtocol,
      preferences: widget.preferences,
      initialValue: connection,
    );
    if (saved == null || !mounted) return;
    try {
      await _remoteMediaConnectionStore.upsert(saved);
      await _loadSupplementarySources(showLoading: false);
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(connection == null ? '远程媒体已添加' : '远程媒体已更新'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存远程媒体连接'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _removeRemoteConnection(RemoteMediaConnection connection) async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('删除远程媒体'),
      message: context.l10n.format('确定删除 {name}？本地收藏和观看记录不会自动合并到其他连接。', {
        'name': connection.name,
      }),
      confirmLabel: context.l10n.text('删除'),
      icon: material.Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    await _remoteMediaConnectionStore.remove(connection.id);
    await _loadSupplementarySources(showLoading: false);
  }

  void _beginServerDrag(String serverId) {
    setState(() {
      _draggingServerId = serverId;
      _dragServerOrder = [
        for (final server in widget.session.servers) server.id,
      ];
    });
  }

  void _previewServerReorder(String sourceId, String targetId) {
    final order = _dragServerOrder;
    if (_draggingServerId != sourceId || order == null) return;
    final sourceIndex = order.indexOf(sourceId);
    final targetIndex = order.indexOf(targetId);
    if (sourceIndex < 0 || targetIndex < 0 || sourceIndex == targetIndex) {
      return;
    }
    setState(() {
      final moved = order.removeAt(sourceIndex);
      order.insert(targetIndex, moved);
    });
  }

  void _cancelServerDrag() {
    if (_dragServerOrder == null && _draggingServerId == null) return;
    setState(() {
      _dragServerOrder = null;
      _draggingServerId = null;
    });
  }

  Future<void> _commitServerDrag() async {
    final order = _dragServerOrder;
    if (order == null) return;
    setState(() => _draggingServerId = null);
    try {
      await widget.session.setServerOrder(order);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存服务器顺序',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _dragServerOrder = null);
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await Future.wait(
        List<Server>.of(widget.session.servers).map((server) async {
          try {
            await widget.session.refresh(server);
          } on Object {
            // 单个服务器刷新失败由卡片各自展示状态。
          }
        }),
      );
      await _loadSupplementarySources(showLoading: false);
    } finally {
      if (mounted) {
        _removeStaleSummaries();
        for (final summary in _serverSummaries.values) {
          summary.refresh();
        }
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => material.Material(
    type: material.MaterialType.transparency,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const CoveCupertinoBackdrop(),
        DefaultTextStyle(
          style: CupertinoTheme.of(context).textTheme.textStyle
              .copyWith(decoration: TextDecoration.none),
          child: CovePinnedHeader(
            header: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _reminder(),
                    SizedBox(
                      height: CoveCupertinoLayout.isAndroidPad(context)
                          ? 10
                          : 6,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    CoveCupertinoLayout.isAndroidPad(context)
                                    ? CoveCupertinoLayout.headerSideWidth(
                                        context,
                                      )
                                    : double.infinity,
                              ),
                              child:
                                  _layout == _ResourceLayout.folder &&
                                      _selectedFolderKey != null
                                  ? _folderBreadcrumbHeader(context)
                                  : Text(
                                      context.l10n.text('资源库'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: CoveCupertinoTypography.rootTitle(
                                        context,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _resourceToolbar(context),
                      ],
                    ),
                    if (_searchVisible) ...[
                      const SizedBox(height: 12),
                      Align(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: CoveCupertinoLayout.isAndroidPad(context)
                                ? 520
                                : double.infinity,
                          ),
                          child: prism.SearchField(
                            controller: _searchController,
                            hintText: '搜索资源',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ),
                    ],
                    if (!widget.preferences.hideResourceFolderFilter &&
                        _layout != _ResourceLayout.folder &&
                        _folderEntries(applySearch: false).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _resourceFilters(context),
                    ],
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
            child: prism.RefreshScrollView(
              onRefresh: _refresh,
              refreshing: _refreshing,
              padding: EdgeInsets.zero,
              sliver: SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  CoveCupertinoLayout.pageHorizontalInset(context),
                  10,
                  CoveCupertinoLayout.pageHorizontalInset(context),
                  CoveCupertinoLayout.isAndroidPad(context)
                      ? CoveCupertinoLayout.bottomClearance(context)
                      : CoveCupertinoTokens.rootNavigationClearance +
                            MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: ScrapedLibrariesSection(
                        widget.preferences,
                        empty: _hasSources
                            ? const SizedBox.shrink()
                            : _supplementaryLoading
                            ? _loading(context)
                            : _supplementaryError != null
                            ? CoveCupertinoStatus(
                                message: '暂时无法读取媒体来源',
                                onRetry: _loadSupplementarySources,
                              )
                            : _empty(context),
                      ),
                    ),
                    if (_hasSources) _resourcesSliver(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
