part of 'watching_page.dart';

extension _WatchingSources on _CupertinoWatchingPageState {
  Widget _serverPickerButton(BuildContext context) => cupertino.CupertinoButton(
    minimumSize: const Size.square(CoveCupertinoTokens.controlSize),
    padding: EdgeInsets.zero,
    onPressed: _showServerPicker,
    foregroundColor: CoveCupertinoColors.primaryText(context),
    child: CoveCupertinoFloatingSurface(
      shape: BoxShape.circle,
      child: SizedBox.square(
        dimension: CoveCupertinoTokens.controlSize,
        child: Center(
          child: _selectedServer == null
              ? const Icon(cupertino.CupertinoIcons.cloud, size: 21)
              : _serverIcon(_selectedServer!, 25),
        ),
      ),
    ),
  );

  Widget _serverGroup(BuildContext context, Server server) =>
      FutureBuilder<List<MediaItem>>(
        key: _sourceViewKey(server),
        future: _futureFor(server),
        initialData: _cachedItems[_sourceKey(_section, server)],
        builder: (context, snapshot) {
          final key = _sourceKey(_section, server);
          final hasCachedValue = _cachedItems.containsKey(key);
          final items = hasCachedValue
              ? _cachedItems[key]!
              : snapshot.data ?? const <MediaItem>[];
          final expanded = _expandedServerIds.contains(server.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sourceHeading(
                context,
                server,
                count:
                    hasCachedValue ||
                        (snapshot.connectionState == ConnectionState.done &&
                            !snapshot.hasError)
                    ? items.length
                    : null,
                expanded: expanded,
                onPressed: () => _refreshView(() {
                  if (expanded) {
                    _expandedServerIds.remove(server.id);
                  } else {
                    _expandedServerIds.add(server.id);
                  }
                }),
              ),
              if (expanded && hasCachedValue && _failedSources.contains(key))
                _cachedSourceFailure(server),
              if (expanded)
                _serverContent(
                  context,
                  server,
                  snapshot,
                  hasCachedValue: hasCachedValue,
                ),
              const SizedBox(height: 6),
            ],
          );
        },
      );

  Widget _selectedServerContent(BuildContext context) {
    final server = _selectedServer;
    if (server == null) {
      return const CoveCupertinoStatus(message: '没有可用的媒体服务器');
    }
    return FutureBuilder<List<MediaItem>>(
      key: _sourceViewKey(server),
      future: _futureFor(server),
      initialData: _cachedItems[_sourceKey(_section, server)],
      builder: (context, snapshot) {
        final key = _sourceKey(_section, server);
        final hasCachedValue = _cachedItems.containsKey(key);
        final items = hasCachedValue
            ? _cachedItems[key]!
            : snapshot.data ?? const <MediaItem>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sourceHeading(context, server),
            if (hasCachedValue && _failedSources.contains(key))
              _cachedSourceFailure(server),
            if (_section == _CupertinoWatchingSection.favorites &&
                (snapshot.connectionState == ConnectionState.done ||
                    hasCachedValue) &&
                (!snapshot.hasError || hasCachedValue) &&
                items.isNotEmpty)
              _favoriteGroups(context, server, items)
            else
              _serverContent(
                context,
                server,
                snapshot,
                hasCachedValue: hasCachedValue,
              ),
          ],
        );
      },
    );
  }

  Widget _mergedContinueWatching(List<Server> servers) {
    final sources = <ResumeSource>[];
    final completed = <ResumeSource>[];
    final failedServers = <Server>[];
    var loading = false;
    for (final server in servers) {
      if (server.isPrivate || !server.includeInAggregation) continue;
      final key = _sourceKey(
        _CupertinoWatchingSection.continueWatching,
        server,
      );
      for (final item in _completedRows[key] ?? const <MediaItem>[]) {
        completed.add((server: server, item: item));
      }
      loading = loading || _refreshingSources.contains(key);
      if (_failedSources.contains(key)) failedServers.add(server);
      final items = _cachedItems[key];
      if (items != null) {
        sources.addAll(items.map((item) => (server: server, item: item)));
      }
    }
    final entries = groupResume(sources, completed: completed);
    Widget row(List<ResumeSource> group, bool featured) {
      final primary = group.first;
      final card = _landscapeRow(
        primary.server,
        primary.item,
        featured: featured,
      );
      if (group.length == 1) return card;
      return Column(
        children: [
          card,
          cupertino.CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () async {
              final choice = await showCoveChoiceDialog<ResumeSource>(
                context,
                title: context.l10n.text('选择播放来源'),
                value: primary,
                choices: [
                  for (final source in group)
                    CoveChoiceOption(
                      value: source,
                      label: [
                        source.server.label,
                        if ((source.item.resumeTicks ?? 0) > 0)
                          _watchingDurationLabel(source.item.resumeTicks),
                        if ((source.item.runtimeTicks ?? 0) > 0)
                          '/ ${_watchingDurationLabel(source.item.runtimeTicks)}',
                      ].join(' '),
                    ),
                ],
              );
              if (!mounted ||
                  choice == null ||
                  !widget.session.servers.any(
                    MediaChange(choice.server, libraryChanged: false).matches,
                  )) {
                return;
              }
              await _open(choice.server, choice.item, resume: true);
            },
            child: Text(
              '${primary.server.displayName} · ${group.length} ↔',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final server in failedServers) _mergedSourceFailureStatus(server),
        if (CoveCupertinoLayout.isAndroidPad(context) && _padGrid)
          LayoutBuilder(
            builder: (context, constraints) {
              final count = (constraints.maxWidth / 280).round().clamp(2, 4);
              final width = (constraints.maxWidth - (count - 1) * 16) / count;
              return Wrap(
                spacing: 16,
                children: [
                  for (final entry in entries)
                    SizedBox(width: width, child: row(entry, true)),
                ],
              );
            },
          )
        else
          for (var i = 0; i < entries.length; i++)
            row(
              entries[i],
              i == 0 && CoveCupertinoLayout.usesAndroidPhoneLayout(context),
            ),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: cupertino.CupertinoActivityIndicator()),
          ),
        if (entries.isEmpty && !loading && failedServers.isEmpty)
          const CoveCupertinoStatus(message: '暂无继续观看内容'),
      ],
    );
  }

  Widget _cachedSourceFailure(Server server) => CoveCupertinoStatus(
    message: '${server.displayName} 刷新失败，显示上次结果',
    onRetry: () => _retrySource(server),
  );

  Widget _mergedSourceFailureStatus(Server server) {
    final key = _sourceKey(_CupertinoWatchingSection.continueWatching, server);
    final message = _cachedItems.containsKey(key)
        ? context.l10n.text('加载失败，显示上次结果')
        : context.l10n.text('加载失败');
    return Row(
      children: [
        Expanded(
          child: Text(
            '${server.displayName} $message',
            style: CoveCupertinoTypography.metadata(context),
          ),
        ),
        cupertino.CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          onPressed: () => _startSourceLoad(
            _CupertinoWatchingSection.continueWatching,
            server,
          ),
          child: Text(context.l10n.text('重试')),
        ),
      ],
    );
  }

  Widget _sourceHeading(
    BuildContext context,
    Server server, {
    int? count,
    bool? expanded,
    VoidCallback? onPressed,
  }) {
    final key = _sourceKey(_section, server);
    final heading = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _serverIcon(server, 30),
          const SizedBox(width: 11),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: server.displayName,
                children: [
                  if (count != null)
                    TextSpan(
                      text: '  ($count)',
                      style: TextStyle(
                        color: cupertino.CupertinoColors.secondaryLabel
                            .resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cupertino.CupertinoColors.label.resolveFrom(context),
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (_failedSources.contains(key))
            Semantics(
              label: '${server.displayName} 加载失败，重试',
              button: true,
              child: cupertino.CupertinoButton(
                minimumSize: const Size.square(44),
                padding: EdgeInsets.zero,
                onPressed: () => _retrySource(server),
                child: const Icon(cupertino.CupertinoIcons.refresh, size: 18),
              ),
            )
          else if (_refreshingSources.contains(key))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 7),
              child: cupertino.CupertinoActivityIndicator(radius: 8),
            )
          else if (expanded != null)
            Icon(
              expanded
                  ? cupertino.CupertinoIcons.chevron_down
                  : cupertino.CupertinoIcons.chevron_forward,
              size: 16,
              color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                context,
              ),
            ),
        ],
      ),
    );
    if (onPressed == null) return heading;
    return cupertino.CupertinoButton(
      minimumSize: const Size(0, 44),
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
      onPressed: onPressed,
      child: heading,
    );
  }

  Widget _serverIcon(Server server, double size) {
    final icon = server.icon?.trim();
    return ClipOval(
      child: ColoredBox(
        color: cupertino.CupertinoColors.systemGrey5.resolveFrom(context),
        child: SizedBox.square(
          dimension: size,
          child: icon == null || icon.isEmpty
              ? _defaultServerIcon(server, size)
              : icon.startsWith('asset:')
              ? Image.asset(
                  icon.substring('asset:'.length),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _defaultServerIcon(server, size),
                )
              : CovePosterImage(
                  imageUrl: icon,
                  httpHeaders: ServerIconCache.headersFor(server, icon),
                  cacheKey: ServerIconCache.keyFor(icon),
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => _defaultServerIcon(server, size),
                  errorWidget: (_, _, _) => _defaultServerIcon(server, size),
                ),
        ),
      ),
    );
  }

  Widget _defaultServerIcon(Server server, double size) => Padding(
    padding: EdgeInsets.all(size * .19),
    child: ServerKindIcon(server.kind),
  );

  Widget _serverContent(
    BuildContext context,
    Server server,
    AsyncSnapshot<List<MediaItem>> snapshot, {
    required bool hasCachedValue,
  }) {
    if (snapshot.connectionState != ConnectionState.done && !hasCachedValue) {
      return const SizedBox(
        height: 116,
        child: Center(child: cupertino.CupertinoActivityIndicator()),
      );
    }
    if (snapshot.hasError && !hasCachedValue) {
      return CoveCupertinoStatus(
        message: '暂时无法加载此来源',
        onRetry: () => _retrySource(server),
      );
    }
    final items = hasCachedValue
        ? _cachedItems[_sourceKey(_section, server)]!
        : snapshot.data ?? const <MediaItem>[];
    if (items.isEmpty) {
      return CoveCupertinoStatus(
        message: switch (_section) {
          _CupertinoWatchingSection.continueWatching => '此来源暂无继续观看内容',
          _CupertinoWatchingSection.following => '暂无追更内容',
          _CupertinoWatchingSection.statistics => '暂无观看统计',
          _CupertinoWatchingSection.favorites => '此来源暂无收藏内容',
        },
      );
    }
    return Column(
      children: [for (final item in items) _landscapeRow(server, item)],
    );
  }
}
