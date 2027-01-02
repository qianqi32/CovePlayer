import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/session_controller.dart';
import 'cupertino_custom_home_page.dart';
import 'cupertino_home_page_editor.dart';
import 'cupertino_library_controller.dart';
import 'recommended_home.dart';
import 'tmdb_settings_page.dart';

class TmdbDesktopHome extends StatefulWidget {
  const TmdbDesktopHome({
    super.key,
    required this.session,
    required this.preferences,
  });
  final SessionController session;
  final AppPreferences preferences;
  @override
  State<TmdbDesktopHome> createState() => _DesktopState();
}

class _DesktopState extends State<TmdbDesktopHome> {
  final _scroll = ScrollController();
  late final _data = CupertinoLibraryController(
    widget.session,
    preferences: widget.preferences,
    loadHome: false,
  );
  late var _page =
      widget.preferences.cupertinoHomePages
          .where((p) => p.id == 'recommended')
          .firstOrNull ??
      recommendedHomePage('recommended');

  @override
  void dispose() {
    _data.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _edit() {
    Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => CupertinoHomePageEditor(
          initialPage: _page,
          data: _data,
          preferences: widget.preferences,
          servers: _data.sources,
          tmdbToken: widget.preferences.tmdbReadAccessToken,
          onSave: (page) async {
            await widget.preferences.saveCupertinoHomeLayout(page);
            if (mounted) setState(() => _page = page);
          },
        ),
      ),
    );
  }

  Widget _setup() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.movie_outlined, size: 44),
        const SizedBox(height: 16),
        const Text('请先配置 TMDB API Key 或读取访问令牌，即可浏览推荐内容。'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    TmdbSettingsPage(preferences: widget.preferences),
              ),
            );
            if (mounted) setState(() {});
          },
          child: const Text('前往 TMDB 设置'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('TMDB 发现'),
      actions: [TextButton(onPressed: _edit, child: const Text('编辑页面'))],
    ),
    body: widget.preferences.tmdbReadAccessToken.trim().isEmpty
        ? _setup()
        : _content(),
  );

  Widget _content() => CupertinoCustomHomePage(
    page: _page,
    session: widget.session,
    preferences: widget.preferences,
    data: _data,
    scrollController: _scroll,
    tmdbToken: widget.preferences.tmdbReadAccessToken,
    sourceControl: const SizedBox.shrink(),
    onOpen: (server, item, {origin}) => Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(server: server, item: item),
    ),
    onResume: (server, item) async {
      await Navigator.of(context).pushNamed(
        AppRoutes.detail,
        arguments: ServerMediaItemArguments(
          server: server,
          item: item,
          autoplay: true,
        ),
      );
    },
    onOpenLibrary: (server, library) => Navigator.of(context).pushNamed(
      AppRoutes.library,
      arguments: ServerLibraryArguments(server: server, library: library),
    ),
  );
}
