part of 'cupertino_search_page.dart';

extension _SearchResultSections on _CupertinoSearchPageState {
  Widget _content(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!CoveCupertinoLayout.isAndroidPad(context) &&
          _query.text.trim().isNotEmpty)
        CoveCupertinoSearchTypeSelector<_PublicSearchMode>(
          value: _mode,
          options: {
            _PublicSearchMode.titles: context.l10n.text('影视'),
            _PublicSearchMode.people: context.l10n.text('演员'),
          },
          onChanged: _switchMode,
        ),
      CoveCupertinoSearchFilters(
        hasMyMedia: _hasPrivateSearchScope,
        hasPublicContent: _hasPublicSearchScope,
        selectedScope: _scope,
        onScopeChanged: _switchScope,
        mediaType: _mediaType,
        onMediaTypeChanged: _switchMediaType,
        showMediaType:
            _mode == _PublicSearchMode.titles &&
            (_query.text.trim().isNotEmpty ||
                _mediaType != CoveCupertinoSearchMediaType.all),
        showScope: false,
        onMoreMediaTypes: _scope == CoveCupertinoSearchScope.myMedia
            ? _showMoreMediaTypes
            : null,
      ),
      CoveCupertinoSearchSuggestions(
        suggestions: _suggestions,
        onSelected: _useHistory,
      ),
      if (_mode == _PublicSearchMode.titles)
        ScrapedLibrariesSection(widget.preferences, query: _query),
      Expanded(child: _contentBody(context)),
    ],
  );

  Widget _contentBody(BuildContext context) {
    if (_availableSourceIds.isEmpty) {
      return const CoveCupertinoSearchEmptyState(
        message: '没有可搜索的媒体来源',
        icon: CupertinoIcons.square_stack_3d_up,
      );
    }
    if (_selectedSourceIds.isEmpty) {
      return Center(
        child: CupertinoButton(
          onPressed: _showSourcePicker,
          child: Text(context.l10n.text('请选择至少一个媒体来源')),
        ),
      );
    }
    final term = _query.text.trim();
    if (term.isEmpty) {
      final history = widget.preferences.searchHistoryEnabled
          ? _history
          : const <String>[];
      if (history.isEmpty) {
        return const CoveCupertinoSearchEmptyState(message: '输入关键词开始搜索');
      }
      return CoveCupertinoSearchHistoryList(
        history: history,
        onSelected: _useHistory,
        onClear: _clearHistory,
      );
    }
    final pending = _searching || _submittedQuery != term;
    if (pending) {
      final hasResults = _mode == _PublicSearchMode.titles
          ? (_mediaResults?.isNotEmpty ?? false) ||
                _serverResults.any((result) => result.items.isNotEmpty)
          : (_peopleResults?.isNotEmpty ?? false) ||
                _serverPeopleResults.any((result) => result.people.isNotEmpty);
      if (!hasResults) return const SizedBox.shrink();
    }
    return AbsorbPointer(
      absorbing: pending,
      child: ExcludeSemantics(
        excluding: pending,
        child: ExcludeFocus(
          excluding: pending,
          child: Opacity(
            opacity: pending ? .45 : 1,
            child: _results(context, _submittedQuery),
          ),
        ),
      ),
    );
  }

  Widget _results(BuildContext context, String term) {
    if (_searchError != null) {
      return CoveCupertinoStatus(
        message: '搜索失败',
        onRetry: () => unawaited(_search(retryFailed: true)),
      );
    }
    if (_mode == _PublicSearchMode.titles) {
      final items = _mediaResults ?? const <TmdbDiscoveryItem>[];
      final servers = _serverResults.where(
        (result) => result.items.isNotEmpty || result.error != null,
      );
      final failed =
          _tmdbError != null ||
          _serverResults.any((result) => result.error != null);
      if (items.isEmpty &&
          servers.isEmpty &&
          !_widgetGroups.any((g) => g.failed || g.items.isNotEmpty)) {
        final allFailed =
            failed &&
            (!_selectedSourceIds.contains(
                  _CupertinoSearchPageState._tmdbSource,
                ) ||
                _tmdbError != null) &&
            _serverResults.every((result) => result.error != null);
        return CoveCupertinoStatus(
          message: allFailed
              ? '搜索失败'
              : failed
              ? '部分来源搜索失败'
              : '没有匹配结果',
          onRetry: failed ? () => unawaited(_search(retryFailed: true)) : null,
        );
      }
      return _mediaResultsView(context, term, items, servers.toList(), failed);
    }
    final items = _peopleResults ?? const <TmdbPersonSearchItem>[];
    final servers = _serverPeopleResults
        .where((result) => result.people.isNotEmpty || result.error != null)
        .toList(growable: false);
    final failed =
        _tmdbError != null ||
        _serverPeopleResults.any((result) => result.error != null);
    if (items.isEmpty && servers.isEmpty) {
      final allFailed =
          failed &&
          (!_selectedSourceIds.contains(
                _CupertinoSearchPageState._tmdbSource,
              ) ||
              _tmdbError != null) &&
          _serverPeopleResults.every((result) => result.error != null);
      return CoveCupertinoStatus(
        message: allFailed
            ? '搜索失败'
            : failed
            ? '部分来源搜索失败'
            : '没有匹配结果',
        onRetry: failed ? () => unawaited(_search(retryFailed: true)) : null,
      );
    }
    return _peopleResultsView(context, term, items, servers, failed);
  }

  Widget _mediaResultsView(
    BuildContext context,
    String term,
    List<TmdbDiscoveryItem> items,
    List<_ServerSearchResult> servers,
    bool hasFailure,
  ) {
    final matches = <String, List<({Server server, MediaItem item})>>{};
    if (servers.length > 1) {
      for (final result in servers) {
        for (final item in result.items) {
          final type = item.type.toLowerCase();
          if (type != 'movie' && type != 'series') continue;
          final tmdb = int.tryParse(item.tmdbId ?? '', radix: 10);
          final imdb = item.imdbId?.toLowerCase() ?? '';
          final id = tmdb != null && tmdb > 0
              ? 'tmdb:$tmdb'
              : RegExp(r'^tt[0-9]{7,}$').hasMatch(imdb)
              ? imdb
              : null;
          if (id == null) continue;
          matches.putIfAbsent('$type:$id', () => []).add((
            server: result.server,
            item: item,
          ));
        }
      }
    }
    final groups = matches.values
        .where(
          (group) => group.map((entry) => entry.server.id).toSet().length > 1,
        )
        .toList();
    final grouped = {
      for (final group in groups)
        for (final entry in group) entry.item,
    };
    final remaining = [
      for (final result in servers)
        _ServerSearchResult(
          result.server,
          result.items.where((item) => !grouped.contains(item)).toList(),
          result.error,
        ),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(
        CoveCupertinoLayout.pageHorizontalInset(context),
        0,
        CoveCupertinoLayout.pageHorizontalInset(context),
        16,
      ),
      physics: const BouncingScrollPhysics(),
      children: [
        if (items.isNotEmpty) _publicMediaSearchSection(context, term, items),
        for (final group in _widgetGroups)
          ForwardSearchSection(
            group,
            widget.preferences,
            widget.session,
            () => unawaited(_search(retryFailed: true)),
          ),
        if (groups.isNotEmpty) ...[
          CoveCupertinoSearchSectionHeader(title: '多个来源', count: groups.length),
          _SearchPosterStrip(
            itemCount: groups.length,
            itemBuilder: (context, index, width) {
              final group = groups[index];
              final first = group.first;
              return _SearchPosterCard(
                width: width,
                image: CoveCupertinoMediaImage(
                  server: first.server,
                  item: first.item,
                ),
                title: first.item.name,
                metadata:
                    '${group.map((entry) => entry.server.id).toSet().length} 个服务器',
                rating: first.item.rating,
                progress: null,
                onTap: () async {
                  final selected = await showCoveChoiceDialog<int>(
                    context,
                    title: first.item.title,
                    value: null,
                    presentation: CoveChoicePresentation.adaptiveSheet,
                    choices: [
                      for (final entry in group.indexed)
                        CoveChoiceOption(
                          value: entry.$1,
                          label: entry.$2.server.displayName,
                          description: CoveCupertinoSearchMediaCard.metadataOf(
                            entry.$2.item,
                            showTechnicalTags:
                                widget.preferences.showSearchTechnicalTags,
                          ),
                        ),
                    ],
                  );
                  if (!context.mounted || selected == null) return;
                  final choice = group[selected];
                  Navigator.of(context).pushNamed(
                    AppRoutes.detail,
                    arguments: ServerMediaItemArguments(
                      server: choice.server,
                      item: choice.item,
                    ),
                  );
                },
              );
            },
          ),
        ],
        for (final result in remaining)
          if (result.items.isNotEmpty || result.error != null)
            _serverMediaSearchSection(context, term, result),
        if (_tmdbError != null)
          CoveCupertinoStatus(
            message: '公开内容搜索失败',
            onRetry: () => unawaited(_search(retryFailed: true)),
          ),
        if (hasFailure && _tmdbError == null)
          CoveCupertinoStatus(
            message: '部分来源搜索失败',
            onRetry: () => unawaited(_search(retryFailed: true)),
          ),
      ],
    );
  }

  Widget _peopleResultsView(
    BuildContext context,
    String term,
    List<TmdbPersonSearchItem> items,
    List<_ServerPeopleSearchResult> servers,
    bool hasFailure,
  ) => ListView(
    padding: EdgeInsets.fromLTRB(
      CoveCupertinoLayout.pageHorizontalInset(context),
      0,
      CoveCupertinoLayout.pageHorizontalInset(context),
      16,
    ),
    physics: const BouncingScrollPhysics(),
    children: [
      if (items.isNotEmpty) ...[
        CoveCupertinoSearchSectionHeader(
          leading: _publicSourceIcon(context, CupertinoIcons.person_2),
          title: 'TMDB',
          onViewAll: () => Navigator.of(context).push(
            coveCupertinoPageRoute<void>(
              context,
              builder: (_) => CupertinoPublicPeopleResultsPage(
                query: term,
                people: items,
                tmdbToken: widget.preferences.tmdbReadAccessToken,
                preferences: widget.preferences,
              ),
            ),
          ),
        ),
        if (DeviceLayout.isMediumOrWiderLayout(context))
          _CupertinoPublicPeopleGrid(
            people: items,
            tmdbToken: widget.preferences.tmdbReadAccessToken,
            preferences: widget.preferences,
          )
        else
          SizedBox(
            height:
                96 +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.footnote.size) *
                    CoveTextStyle.footnote.leading /
                    CoveTextStyle.footnote.size +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.caption1.size) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: items.length.clamp(0, 8).toInt(),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) => _CupertinoPublicPersonCard(
                person: items[index],
                preferences: widget.preferences,
                onTap: () => Navigator.of(context).push(
                  coveCupertinoPageRoute<void>(
                    context,
                    builder: (_) => CupertinoPublicPersonDetail(
                      person: items[index],
                      tmdbToken: widget.preferences.tmdbReadAccessToken,
                      preferences: widget.preferences,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
      for (final result in servers) ...[
        CoveCupertinoSearchSectionHeader(
          leading: CoveCupertinoServerIcon(server: result.server, size: 24),
          title: result.server.displayName,
          onViewAll: result.people.isEmpty
              ? null
              : () => Navigator.of(context).push(
                  coveCupertinoPageRoute<void>(
                    context,
                    builder: (_) => CupertinoServerPeopleResultsPage(
                      server: result.server,
                      query: term,
                      people: result.people,
                      preferences: widget.preferences,
                    ),
                  ),
                ),
        ),
        if (result.people.isEmpty && result.error != null)
          CoveCupertinoStatus(
            message: '此来源暂时无法搜索',
            onRetry: () => unawaited(_search(retryFailed: true)),
          )
        else if (DeviceLayout.isMediumOrWiderLayout(context))
          _CupertinoServerPeopleGrid(
            server: result.server,
            people: result.people,
            preferences: widget.preferences,
          )
        else
          SizedBox(
            height:
                96 +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.footnote.size) *
                    CoveTextStyle.footnote.leading /
                    CoveTextStyle.footnote.size +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.caption1.size) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: result.people.length.clamp(0, 8).toInt(),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final person = result.people[index];
                return _CupertinoServerPersonCard(
                  server: result.server,
                  person: person,
                  onTap: () =>
                      _openServerPerson(context, result.server, person),
                );
              },
            ),
          ),
      ],
      if (_tmdbError != null)
        CoveCupertinoStatus(
          message: '公开内容搜索失败',
          onRetry: () => unawaited(_search(retryFailed: true)),
        ),
      if (hasFailure && _tmdbError == null)
        CoveCupertinoStatus(
          message: '部分来源搜索失败',
          onRetry: () => unawaited(_search(retryFailed: true)),
        ),
    ],
  );

  void _openServerPerson(
    BuildContext context,
    Server server,
    MediaPerson person,
  ) {
    if (!person.hasId) return;
    Navigator.of(context).push(
      covePageRoute<void>(
        settings: const RouteSettings(name: '/person'),
        preferences: widget.preferences,
        builder: (_) => PersonPage(
          server: server,
          person: person,
          repository: _repository,
          tmdbClient: _client,
          onOpen: (item) => Navigator.of(context).pushNamed(
            AppRoutes.detail,
            arguments: ServerMediaItemArguments(server: server, item: item),
          ),
        ),
      ),
    );
  }

  Widget _publicSourceIcon(BuildContext context, IconData icon) => DecoratedBox(
    decoration: BoxDecoration(
      color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
      shape: BoxShape.circle,
    ),
    child: SizedBox.square(
      dimension: 24,
      child: Icon(
        icon,
        size: 14,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );
}
