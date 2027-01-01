import 'dart:convert';

import '../../core/storage/xfile_text.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_motion.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_page_editor.dart';
import 'cupertino_home_page_management.dart';
import 'cupertino_library_controller.dart';
import 'recommended_home.dart';

class CupertinoHomePageActivation {
  const CupertinoHomePageActivation(this.selection);

  final CupertinoHomePageSelection selection;
}

Future<CupertinoHomePageActivation?> coordinateCupertinoHomePages(
  BuildContext context, {
  required AppPreferences preferences,
  required SessionController session,
  CupertinoHomeManagerAction? directAction,
  VoidCallback? onAdd,
  VoidCallback? onLocal,
  required CupertinoLibraryController data,
}) async {
  final pages = preferences.availableHomePages(
    session.servers.map((s) => s.id).toSet(),
  );
  final selection = preferences.cupertinoHomePageSelection;
  final activePage = selection?.type == CupertinoHomePageSelectionType.custom
      ? pages.where((page) => page.id == selection?.id).firstOrNull?.id
      : null;
  final currentPage =
      activePage ?? (session.servers.isEmpty ? pages.firstOrNull?.id : null);
  final action =
      directAction ??
      await showCupertinoHomePageManager(
        context,
        canDiscover:
            preferences.tmdbReadAccessToken.trim().isNotEmpty &&
            (currentPage != null || data.server != null),
        showResources: onAdd != null && onLocal != null,
        pages: pages,
        servers: data.sources,
        sourcePages: preferences.cupertinoSourceHomePages,
        activeCustomPageId: currentPage,
        activeServerId: selection?.type == CupertinoHomePageSelectionType.server
            ? selection?.id
            : selection == null
            ? data.server?.id
            : null,
        onReorder: preferences.setCupertinoHomePages,
        onDelete: (page) async {
          await preferences.setCupertinoHomePages(
            preferences.cupertinoHomePages
                .where((entry) => entry.id != page.id)
                .toList(),
          );
          if (preferences.cupertinoHomePageSelection?.type !=
                  CupertinoHomePageSelectionType.custom ||
              preferences.cupertinoHomePageSelection?.id != page.id) {
            return;
          }
          await preferences.reconcileHomeReferences(session.storedServerIds);
        },
      );
  if (!context.mounted || action == null) return null;

  Future<CupertinoHomePageActivation?> activate(
    CupertinoHomePageSelection next, {
    Server? server,
    bool pageSaved = false,
  }) async {
    try {
      if (server != null) {
        if (!session.servers.any((item) => item.id == server.id)) return null;
        if (session.activeServer?.id != server.id) await session.select(server);
        if (!context.mounted ||
            !session.servers.any((item) => item.id == server.id)) {
          return null;
        }
        data.select(server);
      }
      await preferences.setCupertinoHomePageSelection(next);
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          pageSaved ? '页面已保存，切换失败。请从页面管理重试' : '页面切换失败，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return null;
    }
    return CupertinoHomePageActivation(next);
  }

  switch (action.type) {
    case CupertinoHomeManagerActionType.addServer:
      onAdd?.call();
      return null;
    case CupertinoHomeManagerActionType.localFiles:
      onLocal?.call();
      return null;
    case CupertinoHomeManagerActionType.discover:
      final current = preferences.cupertinoHomePageSelection;
      final server = current?.type == CupertinoHomePageSelectionType.custom
          ? null
          : data.server;
      final page = server == null
          ? preferences.cupertinoHomePages
                .where((p) => p.id == currentPage)
                .firstOrNull
          : preferences.cupertinoSourceHomePages[server.id] ??
                defaultCupertinoSourceHomePage(server);
      if (page == null) return null;
      await showListPlaza(context, page, (updated) async {
        if (server != null && !data.sources.any((s) => s.id == server.id)) {
          throw StateError('服务器已删除');
        }
        await preferences.saveCupertinoHomeLayout(
          updated,
          sourceServerId: server?.id,
        );
      });
      return null;
    case CupertinoHomeManagerActionType.selectCustom:
      if (!preferences.cupertinoHomePages.any((p) => p.id == action.id)) {
        return null;
      }
      final next = CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.custom,
        id: action.id!,
      );
      return activate(next);
    case CupertinoHomeManagerActionType.selectServer:
      final server = data.sources
          .where((entry) => entry.id == action.id)
          .firstOrNull;
      if (server == null) return null;
      final next = CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: server.id,
      );
      return activate(next, server: server);
    case CupertinoHomeManagerActionType.importFile:
    case CupertinoHomeManagerActionType.importClipboard:
    case CupertinoHomeManagerActionType.addBlank:
      if (preferences.cupertinoHomePages.length >= 12) {
        showCoveFeedback(context, '最多可添加 12 个自定义页面');
        return null;
      }
      var page = _newCustomPage(_HomePageTemplate.blank);
      if (action.type != CupertinoHomeManagerActionType.addBlank) {
        try {
          const limit = 256 * 1024;
          final String source;
          if (action.type == CupertinoHomeManagerActionType.importClipboard) {
            source =
                (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
          } else {
            final file = await openFile(
              acceptedTypeGroups: const [
                XTypeGroup(label: 'CovePlayer JSON', extensions: ['json']),
              ],
            );
            if (file == null) return null;
            if (await file.length() > limit) throw const FormatException();
            source = await readXFileText(file);
          }
          if (source.length > limit || utf8.encode(source).length > limit) {
            throw const FormatException();
          }
          final template = CupertinoHomePageConfiguration.fromJson(
            jsonDecode(source),
          );
          if (template == null) throw const FormatException();
          page = _fromTemplate(page.id, template);
        } on Object catch (error) {
          if (context.mounted) {
            showCoveFeedback(
              context,
              error is FormatException
                  ? '请选择 256 KB 以内的 CovePlayer 页面 JSON'
                  : '无法导入页面，请检查文件或剪贴板权限',
              severity: CoveFeedbackSeverity.error,
            );
          }
          return null;
        }
      }
      if (!context.mounted) return null;
      final saved = await _openEditor(
        context,
        preferences: preferences,
        data: data,
        page: page,
        isNew: true,
      );
      if (!saved || !context.mounted) return null;
      final next = CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.custom,
        id: page.id,
      );
      return activate(next, pageSaved: true);
    case CupertinoHomeManagerActionType.addRecommended:
      final page = _newCustomPage(_HomePageTemplate.tmdb);
      try {
        await preferences.saveCupertinoHomeLayout(page);
      } on Object {
        if (context.mounted) {
          showCoveFeedback(
            context,
            '推荐页面添加失败，请重试',
            severity: CoveFeedbackSeverity.error,
          );
        }
        return null;
      }
      if (!context.mounted) return null;
      final next = CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.custom,
        id: page.id,
      );
      return activate(next, pageSaved: true);
    case CupertinoHomeManagerActionType.editCustom:
      final page = preferences.cupertinoHomePages
          .where((entry) => entry.id == action.id)
          .firstOrNull;
      if (page == null) return null;
      final changed = await _openEditor(
        context,
        preferences: preferences,
        data: data,
        page: page,
      );
      if (!changed) return null;
      final exists = preferences.cupertinoHomePages.any(
        (entry) => entry.id == page.id,
      );
      if (exists) return null;
      if (selection?.type != CupertinoHomePageSelectionType.custom ||
          selection?.id != page.id) {
        return null;
      }
      await preferences.reconcileHomeReferences(session.storedServerIds);
      final next = preferences.cupertinoHomePageSelection;
      return next == null ? null : CupertinoHomePageActivation(next);
    case CupertinoHomeManagerActionType.editServer:
      final server = data.sources
          .where((entry) => entry.id == action.id)
          .firstOrNull;
      if (server == null) return null;
      final isFirstEdit = !preferences.cupertinoSourceHomePages.containsKey(
        server.id,
      );
      final page =
          preferences.cupertinoSourceHomePages[server.id] ??
          defaultCupertinoSourceHomePage(server);
      final changed = await _openEditor(
        context,
        preferences: preferences,
        data: data,
        page: page,
        sourceServer: server,
        initializeSourceLibraries: isFirstEdit,
      );
      if (!changed || !context.mounted) return null;
      final next = CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: server.id,
      );
      return activate(next, server: server, pageSaved: true);
  }
}

enum _HomePageTemplate { blank, tmdb }

CupertinoHomePageConfiguration _fromTemplate(
  String id,
  CupertinoHomePageConfiguration template,
) => CupertinoHomePageConfiguration(
  id: id,
  name: template.name,
  icon: template.icon,
  iconArtwork: template.iconArtwork,
  iconImage: template.iconImage,
  carouselEnabled: template.carouselEnabled,
  carouselSource: template.carouselSource,
  components: template.components,
);

CupertinoHomePageConfiguration _newCustomPage(_HomePageTemplate template) {
  final timestamp = DateTime.now().microsecondsSinceEpoch;
  return switch (template) {
    _HomePageTemplate.blank => CupertinoHomePageConfiguration(
      id: 'page_$timestamp',
      name: '空白页面',
      icon: CupertinoHomePageIcon.sparkles,
      iconArtwork: 'portrait_01',
      carouselEnabled: false,
      components: const [],
    ),
    _HomePageTemplate.tmdb => recommendedHomePage('page_$timestamp'),
  };
}

CupertinoHomePageConfiguration defaultCupertinoSourceHomePage(Server server) =>
    CupertinoHomePageConfiguration(
      id: 'source_page',
      name: server.displayName,
      icon: CupertinoHomePageIcon.rectangleStack,
      carouselEnabled: true,
      carouselSource: CupertinoHomeDataSourceConfiguration.server(
        CupertinoHomeComponentSource.featured,
        serverId: server.id,
      ),
      components: [
        CupertinoHomeComponentConfiguration(
          id: 'resume',
          source: CupertinoHomeComponentSource.resume,
          view: CupertinoHomeComponentView.landscape,
          showRating: false,
          dataSource: CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.resume,
            serverId: server.id,
          ),
        ),
        CupertinoHomeComponentConfiguration(
          id: 'libraries',
          source: CupertinoHomeComponentSource.libraries,
          view: CupertinoHomeComponentView.libraries,
          showRating: false,
          dataSource: CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.libraries,
            serverId: server.id,
          ),
        ),
        CupertinoHomeComponentConfiguration(
          id: 'latest',
          source: CupertinoHomeComponentSource.latest,
          view: CupertinoHomeComponentView.poster,
          showRating: false,
          dataSource: CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.latest,
            serverId: server.id,
          ),
        ),
      ],
    );

Future<bool> _openEditor(
  BuildContext context, {
  required AppPreferences preferences,
  required CupertinoLibraryController data,
  required CupertinoHomePageConfiguration page,
  bool isNew = false,
  Server? sourceServer,
  bool initializeSourceLibraries = false,
}) async {
  final changed = await Navigator.of(context).push<bool>(
    covePageRoute<bool>(
      preferences: preferences,
      builder: (_) => CupertinoHomePageEditor(
        initialPage: page,
        data: data,
        preferences: preferences,
        servers: data.sources,
        tmdbToken: preferences.tmdbReadAccessToken,
        sourceServer: sourceServer,
        initializeSourceLibraries: initializeSourceLibraries,
        onSave: (value) async {
          if (sourceServer != null &&
              !data.sources.any((item) => item.id == sourceServer.id)) {
            throw StateError('服务器已删除');
          }
          await preferences.saveCupertinoHomeLayout(
            value,
            sourceServerId: sourceServer?.id,
          );
        },
        onReset: sourceServer == null
            ? null
            : () =>
                  preferences.setCupertinoSourceHomePage(sourceServer.id, null),
        onDelete: isNew || sourceServer != null
            ? null
            : () => preferences.setCupertinoHomePages(
                preferences.cupertinoHomePages
                    .where((entry) => entry.id != page.id)
                    .toList(),
              ),
      ),
    ),
  );
  return changed == true;
}
