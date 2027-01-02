part of 'aggregate_home_page.dart';

extension _DesktopAggregatePage on _AggregateHomePageState {
  Widget _desktopAggregate(List<Server> servers, AppPreferences preferences) {
    final selected = servers
        .where((s) => s.id == _selectedServerId)
        .firstOrNull;
    const tabs = ['继续播放', '聚合收藏', '追剧日历'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 10, 28, 28),
      children: [
        Row(
          spacing: 10,
          children: [
            Text('聚合视界', style: Theme.of(context).textTheme.headlineMedium),
            for (final (i, label) in tabs.indexed)
              CoveDesktopPill(
                selected: _desktopTab == i,
                onPressed: () => _updateDesktop(() => _desktopTab = i),
                child: Text(label),
              ),
            const Spacer(),
            CoveMenuButton(
              actions: [
                for (final mixed in [false, true])
                  CoveMenuAction(
                    label: mixed ? '按时间混排' : '按服务器分组',
                    selected: _mixed == mixed,
                    onPressed: () => _updateDesktop(() {
                      _mixed = mixed;
                      _desktopTab = 0;
                    }),
                  ),
                CoveMenuAction(
                  label: '追剧账号同步',
                  separatorBefore: true,
                  onPressed: widget.onSync,
                ),
                CoveMenuAction(
                  label: 'TMDB 发现',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TmdbDesktopHome(
                        session: widget.sessionController,
                        preferences: preferences,
                      ),
                    ),
                  ),
                ),
                CoveMenuAction(label: '刷新', onPressed: _refresh),
              ],
              builder: (context, open, _) => CoveDesktopPill(
                onPressed: open,
                child: const Text('显示与排序  ⌄'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (_desktopTab == 2) ...[
          TraktCalendarView(trakt: preferences.trakt, preferences: preferences),
          const SizedBox(height: 16),
          CoveDesktopPill(
            onPressed: widget.onSync,
            child: const Text(
              '追剧同步   Trakt  ·  DuckLog  ·  Simkl  ·  WeTrakr  ·  Bangumi  ·  AniList   ›',
            ),
          ),
          const SizedBox(height: 16),
          WatchCalendar(servers: servers, onOpen: _open),
        ] else if (servers.isEmpty)
          const Center(child: Text('没有可显示的聚合媒体'))
        else if (_desktopTab == 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final server in <Server?>[null, ...servers])
                CoveDesktopPill(
                  selected: selected == server,
                  onPressed: () =>
                      _updateDesktop(() => _selectedServerId = server?.id),
                  child: Text(server?.displayName ?? '全部服务器'),
                ),
            ],
          ),
          ..._favoriteChildren(
            context,
            selected == null ? servers : [selected],
            horizontalPadding: 0,
          ),
        ] else if (!_mixed)
          ..._continueChildren(context, servers, horizontalPadding: 0)
        else
          ..._mixedResume(servers),
      ],
    );
  }

  List<Widget> _mixedResume(List<Server> servers) {
    final groups =
        groupResume(
          [
            for (final s in servers)
              for (final item in _resumeRows[s.id] ?? const <MediaItem>[])
                (server: s, item: item),
          ],
          completed: [
            for (final s in servers)
              for (final item in _completedRows[s.id] ?? const <MediaItem>[])
                (server: s, item: item),
          ],
        ).toList()..sort(
          (a, b) => (b.first.item.lastPlayedAt?.millisecondsSinceEpoch ?? 0)
              .compareTo(
                a.first.item.lastPlayedAt?.millisecondsSinceEpoch ?? 0,
              ),
        );
    if (groups.isEmpty) return _continueChildren(context, servers);
    return [
      if (_resumeFailures.isNotEmpty)
        TextButton(onPressed: _refresh, child: const Text('部分服务器连接失败，重试')),
      LayoutBuilder(
        builder: (context, constraints) {
          final count = (constraints.maxWidth / 280).ceil();
          final width = (constraints.maxWidth - 16 * (count - 1)) / count;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final group in groups)
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MediaPosterCard(
                        server: group.first.server,
                        item: group.first.item,
                        width: width,
                        showProgress: true,
                        landscape: true,
                        onTap: () => _resume(group.first),
                        onLongPress: () => _chooseSource(group),
                      ),
                      Text(
                        group.first.server.displayName,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }
}
