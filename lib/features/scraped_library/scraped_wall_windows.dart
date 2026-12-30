part of 'scraped_library_pages.dart';

extension _DesktopWall on _WallState {
  Widget _desktopWall() {
    final library = config;
    return CoveDesktopPage(
      title: library?.name ?? '本地与 NAS 媒体库',
      actions: [
        if (library != null)
          _LibraryMenu(library, widget.prefs, allowRelink: false),
        m.IconButton(
          tooltip: '刷新',
          onPressed: wall.refresh,
          icon: const Icon(m.Icons.refresh),
        ),
      ],
      child: CustomScrollView(
        controller: scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showLibraries)
                    ScrapedLibrariesSection(
                      widget.prefs,
                      empty: const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text('在本地或远程文件夹菜单中选择“加入媒体库”开始刮削。'),
                      ),
                    ),
                  if (library != null) ScanProgress(library.id),
                  _toolbar(),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 204,
                crossAxisSpacing: 16,
                mainAxisSpacing: 18,
                childAspectRatio: .51,
              ),
              itemCount: wall.works.length,
              itemBuilder: (context, index) => _card(wall.works[index]),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: wall.error != null
                    ? m.TextButton.icon(
                        onPressed: wall.retry,
                        icon: const Icon(m.Icons.refresh),
                        label: const Text('读取媒体库失败，重试'),
                      )
                    : wall.loading
                    ? const m.CircularProgressIndicator()
                    : wall.works.isEmpty
                    ? const Text('暂无影片')
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar() => Wrap(
    spacing: 8,
    runSpacing: 10,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 248,
        child: CoveDesktopField(
          child: m.TextField(
            controller: query,
            onChanged: (_) => _change(search: true),
            decoration: desktopInputDecoration(
              context,
              '搜索影片',
              const Icon(m.Icons.search),
              null,
            ),
          ),
        ),
      ),
      for (final (index, label) in ['全部', '电影', '剧集'].indexed)
        CoveDesktopPill(
          selected: index == (wall.query.kind?.index ?? -1) + 1,
          onPressed: () => _change(kind: index),
          child: Text(label),
        ),
      CoveMenuButton(
        builder: (context, open, _) => m.TextButton.icon(
          onPressed: open,
          icon: const Icon(m.Icons.sort),
          label: Text(wall.query.sort.label),
        ),
        actions: [
          for (final sort in ScrapedWallSort.values)
            CoveMenuAction(
              label: sort.label,
              selected: sort == wall.query.sort,
              onPressed: () => _change(sort: sort),
            ),
        ],
      ),
    ],
  );

  Widget _card(ScrapedWork work) => m.InkWell(
    key: ValueKey('poster-${work.id}'),
    borderRadius: BorderRadius.circular(14),
    onTap: () => openScrapedPage<void>(
      context,
      widget.prefs,
      ScrapedWorkDetailPage(work, widget.prefs),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ScrapedArtwork(work),
              if (work.rating case final rating?)
                Positioned(
                  right: 8,
                  top: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: m.Colors.black87,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '★ ${rating.toStringAsFixed(1)}',
                        style: const TextStyle(
                          color: m.Colors.amberAccent,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          work.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: m.Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          [
            if (work.year != null) '${work.year}',
            work.kind == ScrapedKind.movie ? '电影' : '剧集',
            ...work.genres.take(2),
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: m.Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}
