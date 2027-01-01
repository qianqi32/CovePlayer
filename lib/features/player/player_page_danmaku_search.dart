part of 'player_page.dart';

extension _PlayerPageDanmakuSearch on _PlayerPageState {
  Future<void> _showManualDanmakuSearch() async {
    final endpoints = widget.danmuApiEndpoints
        .where(
          (endpoint) =>
              endpoint.enabled && endpoint.protocol != DanmuApiProtocol.fongmi,
        )
        .toList(growable: false);
    if (endpoints.isEmpty) {
      _showDanmakuFeedback(
        context.l10n.text('请先在设置中添加并启用支持关键词搜索的弹幕 API'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final item = _currentItem;
    if (item == null || !mounted) return;
    final playback = _playbackRuns.snapshot();
    final initialKeyword =
        (item.seriesName?.trim().isNotEmpty == true
                ? item.seriesName!
                : item.name)
            .trim();
    final chosen = await showCoveAdaptiveSheet<_DanmakuChoice>(
      _playerModalContext,
      interfaceStyle: _playerModalStyle(context),
      builder: (sheetContext) => _ManualDanmakuSearchSheet(
        endpoints: endpoints,
        initialKeyword: initialKeyword.isNotEmpty
            ? initialKeyword
            : _source.title,
        episodeHint: item.indexNumber,
      ),
    );
    if (chosen == null || !mounted || _isLeaving) return;
    if (!_playbackRuns.isCurrent(playback) || _currentItem?.id != item.id) {
      return;
    }
    await _runApiDanmakuLoad(
      item: item,
      endpoints: endpoints,
      interactive: true,
      forceRematch: false,
      manual: chosen,
    );
  }
}

class _ManualDanmakuSearchSheet extends StatefulWidget {
  const _ManualDanmakuSearchSheet({
    required this.endpoints,
    required this.initialKeyword,
    this.episodeHint,
  });

  final List<DanmuApiEndpoint> endpoints;
  final String initialKeyword;
  final int? episodeHint;

  @override
  State<_ManualDanmakuSearchSheet> createState() =>
      _ManualDanmakuSearchSheetState();
}

class _ManualDanmakuSearchSheetState extends State<_ManualDanmakuSearchSheet> {
  late final TextEditingController _keywordController;
  final DanmuApiClient _client = DanmuApiClient();
  bool _searching = false;
  bool _loadingEpisodes = false;
  String? _error;
  List<({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})> _animeResults =
      const [];
  ({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})? _selectedAnime;
  List<({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})>
  _episodeResults = const [];

  @override
  void initState() {
    super.initState();
    _keywordController = TextEditingController(text: widget.initialKeyword);
    if (widget.initialKeyword.trim().isNotEmpty) {
      unawaited(_search());
    }
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _search() async {
    final keyword = _keywordController.text.trim();
    if (keyword.isEmpty || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
      _selectedAnime = null;
      _animeResults = const [];
      _episodeResults = const [];
    });
    try {
      final fetched = await Future.wait([
        for (final endpoint in widget.endpoints)
          _searchEndpoint(endpoint, keyword),
      ]);
      if (!mounted) return;
      final animes = <({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})>[
        for (final entry in fetched)
          for (final anime in entry.animes)
            (endpoint: entry.endpoint, anime: anime),
      ];
      final directEpisodes =
          <({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})>[
            for (final entry in fetched)
              for (final candidate in entry.fallbackEpisodes)
                (endpoint: entry.endpoint, candidate: candidate),
          ];
      final firstError = fetched
          .map((entry) => entry.error)
          .whereType<DanmuApiException>()
          .firstOrNull;
      setState(() {
        _animeResults = animes;
        if (animes.isEmpty) {
          _episodeResults = directEpisodes;
          if (directEpisodes.isEmpty) {
            _error = firstError?.message ?? '未找到匹配的番剧或剧集';
          }
        }
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<
    ({
      DanmuApiEndpoint endpoint,
      List<DanmuApiAnimeResult> animes,
      List<DanmuApiMatchCandidate> fallbackEpisodes,
      DanmuApiException? error,
    })
  >
  _searchEndpoint(DanmuApiEndpoint endpoint, String keyword) async {
    try {
      final animes = await _client.searchAnimes(
        endpoint: endpoint,
        keyword: keyword,
      );
      if (animes.isNotEmpty) {
        return (
          endpoint: endpoint,
          animes: animes,
          fallbackEpisodes: const <DanmuApiMatchCandidate>[],
          error: null,
        );
      }
      final fallback = await _client.searchByKeyword(
        endpoint: endpoint,
        keyword: keyword,
        episode: widget.episodeHint,
      );
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: fallback,
        error: null,
      );
    } on DanmuApiException catch (error) {
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: const <DanmuApiMatchCandidate>[],
        error: error,
      );
    } on Object {
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: const <DanmuApiMatchCandidate>[],
        error: const DanmuApiException('服务没有返回有效的搜索结果'),
      );
    }
  }

  Future<void> _openAnime(
    ({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime}) selection,
  ) async {
    setState(() {
      _selectedAnime = selection;
      _loadingEpisodes = true;
      _error = null;
      _episodeResults = const [];
    });
    try {
      final episodes = await _client.bangumiEpisodes(
        endpoint: selection.endpoint,
        bangumiId: selection.anime.lookupId,
        animeTitle: selection.anime.animeTitle,
      );
      if (!mounted) return;
      setState(() {
        _episodeResults = [
          for (final episode in episodes)
            (endpoint: selection.endpoint, candidate: episode),
        ];
        if (episodes.isEmpty) {
          _error = '该番剧暂无可用剧集弹幕';
        }
      });
    } on DanmuApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '无法获取剧集列表');
    } finally {
      if (mounted) setState(() => _loadingEpisodes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final selected = _selectedAnime;
    return _PlayerOverlayPanel(
      title: selected == null ? text.text('搜索弹幕') : selected.anime.animeTitle,
      subtitle: selected == null
          ? text.text('输入番剧或影片关键词选择对应集数')
          : selected.endpoint.displayName,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: text.text('返回搜索结果'),
                    onPressed: () => setState(() {
                      _selectedAnime = null;
                      _episodeResults = const [];
                      _error = null;
                    }),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              Expanded(
                child: CoveTextField(
                  controller: _keywordController,
                  label: text.text('关键词'),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_search()),
                ),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _searching ? null : () => unawaited(_search()),
                child: Text(text.text('搜索')),
              ),
            ],
          ),
        ),
        if (_searching || _loadingEpisodes)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_error != null &&
            _animeResults.isEmpty &&
            _episodeResults.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Text(
              text.text(_error!),
              style: const TextStyle(color: Colors.white70),
            ),
          )
        else if (selected == null && _animeResults.isNotEmpty)
          for (final entry in _animeResults)
            _PlayerOverlayPanelAction(
              icon: Icons.movie_filter_outlined,
              label: entry.anime.animeTitle,
              detail: [
                entry.endpoint.displayName,
                if (entry.anime.typeDescription != null)
                  entry.anime.typeDescription!,
                if (entry.anime.episodeCount != null)
                  '${entry.anime.episodeCount} 集',
              ].join(' · '),
              onTap: () => unawaited(_openAnime(entry)),
            )
        else
          for (final entry in _episodeResults)
            _PlayerOverlayPanelAction(
              icon: Icons.subtitles_outlined,
              label: entry.candidate.label,
              detail: [
                entry.endpoint.displayName,
                if (entry.candidate.description != null)
                  entry.candidate.description!,
              ].join(' · '),
              onTap: () => Navigator.of(context).pop(entry),
            ),
      ],
    );
  }
}
