part of 'aggregate_search_page.dart';

extension _DesktopSearch on _AggregateSearchPageState {
  Widget _desktopField() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 12,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: TextField(
              controller: _query,
              autofocus: true,
              onSubmitted: (_) => _search(recordHistory: true),
              decoration: InputDecoration(
                fillColor: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .07),
                filled: true,
                hintText: '搜索影片、剧集',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.all(Radius.circular(32)),
                ),
              ),
            ),
          ),
        ),
        if (_tmdb != null)
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('TMDB')),
              ButtonSegment(value: false, label: Text('服务器')),
            ],
            selected: {_public},
            onSelectionChanged: (values) {
              _selectPublic(values.single);
            },
          ),
      ],
    ),
  );
  Widget _publicResults() {
    if (!_tmdb!.isConfigured) return const Center(child: Text('请先在设置中配置 TMDB'));
    if (_titles == null) return const SizedBox.shrink();
    return FutureBuilder(
      future: _titles,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(onPressed: _search, child: const Text('搜索失败，重试')),
          );
        }
        final items = snapshot.requireData;
        if (items.isEmpty) return const Center(child: Text('未找到影片'));
        return GridView.builder(
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 190,
            childAspectRatio: .54,
            mainAxisSpacing: 12,
            crossAxisSpacing: 14,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final url = tmdbImageUrl(
              item.posterPath,
              size: 'w342',
              preferences: widget.preferences,
            );
            return InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CupertinoPublicDetail(
                    item: item,
                    session: widget.session!,
                    preferences: widget.preferences,
                    tmdbToken: widget.preferences!.tmdbReadAccessToken,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: url == null
                          ? const Icon(Icons.movie_outlined)
                          : Image.network(
                              url,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
