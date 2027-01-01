import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/cove_feedback.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/media_events.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'media_detail_page.dart';
import 'media_item.dart';
import 'media_server_repository.dart';

class LiveTvPage extends StatefulWidget {
  const LiveTvPage({
    super.key,
    required this.server,
    required this.preferences,
    required this.session,
  });

  final Server server;
  final AppPreferences preferences;
  final SessionController session;

  @override
  State<LiveTvPage> createState() => _LiveTvPageState();
}

class _LiveTvPageState extends State<LiveTvPage> {
  final _repository = MediaServerRepository();
  final _channels = <MediaItem>[];
  late final StreamSubscription<MediaChange> _changes;
  late Server _server = widget.server;
  bool _favoritesOnly = false;
  final _saving = <String>{};
  int _total = 0;
  bool _loading = false;
  String? _opening;
  String? _error;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _changes = MediaChange.events.listen((change) {
      if (change.matches(_server)) {
        unawaited(_load());
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    _repository.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _repository.liveChannels(
        _server,
        favoritesOnly: _favoritesOnly,
        startIndex: more ? _channels.length : 0,
      );
      if (!mounted || revision != _revision) return;
      if (!more) _channels.clear();
      _channels.addAll(page.items);
      _total = page.items.isEmpty ? _channels.length : page.total;
    } on Object catch (error) {
      if (!mounted || revision != _revision) return;
      _error = error is MediaServerException ? error.message : '无法加载直播频道';
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _favorite(MediaItem channel) async {
    final server = _server;
    if (!_saving.add(channel.id)) return;
    setState(() {});
    try {
      await _repository.setFavorite(server, channel.id, !channel.isFavorite);
      MediaChange(server, libraryChanged: false).publish();
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '频道收藏更新失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving.remove(channel.id));
    }
  }

  Future<void> _play(MediaItem channel) async {
    if (_opening != null) return;
    setState(() => _opening = channel.id);
    try {
      await startServerMediaPlayback(
        context,
        session: widget.session,
        repository: _repository,
        preferences: widget.preferences,
        targetServer: _server,
        item: channel,
        fromBeginning: true,
        queue: [channel],
        onNegotiated: (_) => unawaited(widget.session.markOpened(_server)),
        onError: (message) => showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _guide(MediaItem channel) async {
    final programs = _repository.livePrograms(_server, channel.id);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => FutureBuilder(
        future: programs,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('无法加载节目表'));
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (entries.isEmpty) {
            return const Center(child: Text('未来 24 小时暂无节目安排'));
          }
          final now = DateTime.now();
          return ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final program = entries[index];
              final date = MaterialLocalizations.of(context)
                  .formatShortDate(program.start);
              final start = TimeOfDay.fromDateTime(program.start)
                  .format(context);
              final end = TimeOfDay.fromDateTime(program.end).format(context);
              final current =
                  !program.start.isAfter(now) && program.end.isAfter(now);
              return ListTile(
                selected: current,
                title: Text(program.name),
                subtitle: Text('$date  $start – $end'),
                trailing: current ? const Text('正在播出') : null,
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('电视直播 · ${_server.displayName}'),
      actions: [
        if (widget.session.servers.length > 1)
          PopupMenuButton<Server>(
            enabled: _opening == null && _saving.isEmpty,
            tooltip: '切换直播服务器',
            icon: const Icon(Icons.dns_outlined),
            itemBuilder: (context) => [
              for (final server in widget.session.servers)
                if (server.id == _server.id || !server.isPrivate)
                  PopupMenuItem(
                    value: server,
                    enabled: !widget.session.loginExpired(server),
                    child: Text(server.label),
                  ),
            ],
            onSelected: (server) {
              if (_server.id == server.id) return;
              _server = server;
              _favoritesOnly = false;
              _channels.clear();
              unawaited(_load());
            },
          ),
        if (_server.kind.hasFavorites)
          IconButton(
            tooltip: _favoritesOnly ? '显示全部频道' : '仅显示收藏频道',
            icon: Icon(_favoritesOnly ? Icons.favorite : Icons.favorite_border),
            onPressed: () {
              _favoritesOnly = !_favoritesOnly;
              _channels.clear();
              unawaited(_load());
            },
          ),
        IconButton(
          tooltip: '刷新频道',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView.builder(
      itemCount: _channels.length + 1,
      itemBuilder: (context, index) {
        if (index == _channels.length) {
          if (_loading) return const LinearProgressIndicator();
          if (_error != null) {
            return ListTile(
              title: Text(_error!),
              trailing: TextButton(onPressed: _load, child: const Text('重试')),
            );
          }
          if (_channels.isEmpty) return const ListTile(title: Text('暂无可用频道'));
          if (index >= _total) return const SizedBox.shrink();
          return TextButton(
            onPressed: () => _load(more: true),
            child: const Text('更多频道'),
          );
        }
        final channel = _channels[index];
        return ListTile(
          leading: _opening == channel.id
              ? const CircularProgressIndicator.adaptive()
              : const Icon(Icons.live_tv_outlined),
          title: Text(channel.name),
          subtitle: channel.overview == null ? null : Text(channel.overview!),
          onTap: _opening == null ? () => _play(channel) : null,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_server.kind.hasFavorites)
                IconButton(
                  tooltip: channel.isFavorite ? '取消收藏' : '收藏频道',
                  onPressed: _saving.contains(channel.id)
                      ? null
                      : () => _favorite(channel),
                  icon: Icon(
                    channel.isFavorite ? Icons.favorite : Icons.favorite_border,
                  ),
                ),
              IconButton(
                tooltip: '节目表',
                onPressed: () => _guide(channel),
                icon: const Icon(Icons.calendar_view_day_outlined),
              ),
            ],
          ),
        );
      },
    ),
  );
}
