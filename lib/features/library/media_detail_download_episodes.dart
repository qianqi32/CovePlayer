part of 'media_detail_page.dart';

class _DownloadEpisodes extends StatefulWidget {
  const _DownloadEpisodes({
    required this.episodes,
    required this.server,
    required this.pick,
  });
  final List<MediaItem> episodes;
  final Server server;
  final Future<_OtherPlaybackSourceSelection?> Function(MediaItem) pick;
  @override
  State<_DownloadEpisodes> createState() => _DownloadEpisodesState();
}

class _DownloadEpisodesState extends State<_DownloadEpisodes> {
  final selected = <String>{};
  final versions = <String, _OtherPlaybackSourceSelection>{};
  String? loading;
  static const _size = 20;
  int page = 0;
  List<MediaItem> get visible =>
      widget.episodes.skip(page * _size).take(_size).toList();
  bool get allSelected => visible.every((item) => selected.contains(item.id));
  void _togglePage() {
    final ids = visible.map((item) => item.id);
    setState(() {
      if (allSelected) {
        selected.removeAll(ids);
      } else {
        selected.addAll(ids);
      }
    });
  }

  void _select(bool unseen) {
    setState(() {
      selected
        ..clear()
        ..addAll(
          widget.episodes
              .where((item) => !unseen || !item.isPlayed)
              .map((e) => e.id),
        );
    });
  }

  Future<void> _pick(MediaItem item) async {
    setState(() => loading = item.id);
    try {
      final result = await widget.pick(item);
      if (result != null && mounted) {
        versions[item.id] = result;
        selected.add(item.id);
      }
    } on Object {
      if (mounted) showCoveFeedback(context, '无法获取下载版本，请重试');
    } finally {
      if (mounted) setState(() => loading = null);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CoveModalHeader(title: '选择下载分集'),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          cupertino.CupertinoButton(
            onPressed: () => _select(false),
            child: const Text('全选本季'),
          ),
          cupertino.CupertinoButton(
            onPressed: () => _select(true),
            child: const Text('仅选未看'),
          ),
          cupertino.CupertinoButton(
            onPressed: () => setState(selected.clear),
            child: const Text('清空'),
          ),
        ],
      ),
      if (widget.episodes.length > _size)
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int i = 0; i * _size < widget.episodes.length; i++)
                      cupertino.CupertinoButton(
                        onPressed: () => setState(() => page = i),
                        child: Text(
                          '${i * _size + 1}–${((i + 1) * _size).clamp(1, widget.episodes.length)}',
                          style: TextStyle(
                            fontWeight: i == page
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            cupertino.CupertinoButton(
              onPressed: _togglePage,
              child: Text(allSelected ? '取消本页' : '全选本页'),
            ),
          ],
        ),
      Flexible(
        child: ListView.builder(
          key: ValueKey(page),
          primary: true,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: visible.length,
          itemBuilder: (context, i) {
            final item = visible[i];
            final version = versions[item.id];
            return CoveCupertinoGroupedRow(
              first: i == 0,
              last: i == visible.length - 1,
              child: cupertino.CupertinoListTile(
                leading: selected.contains(item.id)
                    ? const CoveCupertinoSelectionBadge()
                    : const Icon(cupertino.CupertinoIcons.circle),
                title: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    version?.entry.server.displayName ??
                        widget.server.displayName,
                    version?.mediaSource?.versionMenuLabel.title ?? '默认版本',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: loading == item.id
                    ? const cupertino.CupertinoActivityIndicator()
                    : cupertino.CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: loading == null ? () => _pick(item) : null,
                        child: const Text('选版本'),
                      ),
                onTap: () => setState(() {
                  if (!selected.add(item.id)) selected.remove(item.id);
                }),
              ),
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: cupertino.CupertinoButton.filled(
              onPressed: selected.isEmpty || loading != null
                  ? null
                  : () => Navigator.pop(context, [
                      for (final item in widget.episodes)
                        if (selected.contains(item.id))
                          versions[item.id] ??
                              _OtherPlaybackSourceSelection(
                                entry: OtherPlaybackSource(
                                  server: widget.server,
                                  item: item,
                                  mediaSources: const [],
                                ),
                              ),
                    ]),
              child: Text('下一步（${selected.length} 集）'),
            ),
          ),
        ),
      ),
    ],
  );
}
