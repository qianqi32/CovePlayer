part of 'media_server_repository.dart';

// 适配器只返回现有 MediaItem、MediaDetail 所需的字段，HTTP 响应留在协议层。
typedef _Row = Map<String, dynamic>;

abstract interface class _MediaCatalog {
  Future<_Row> items(Map<String, String> query);
  Future<_Row> detail(String id);
  Future<_Row> libraries();
  Future<_Row> episodes(String series, {String? seasonId, String? season});
}

class _BrowserCatalog implements _MediaCatalog {
  _BrowserCatalog(this.repo, this.server, this.abort);
  final MediaServerRepository repo;
  final Server server;
  final Future<void>? abort;
  @override
  Future<_Row> items(Map<String, String> query) async => repo._decode(
    await repo._browserItems(server, query, abortTrigger: abort),
  );
  @override
  Future<_Row> detail(String id) async => repo._decode(
    await repo._browserItems(
      server,
      {'Fields': MediaServerRepository._detailFields},
      suffix: '/$id',
      abortTrigger: abort,
    ),
  );
  @override
  Future<_Row> libraries() async {
    final modern = server.kind == ServerKind.jellyfin;
    return repo._decode(
      await repo._getWithEmbyBase(
        server,
        modern ? '/UserViews' : '/Users/${server.userId}/Views',
        modern ? {'UserId': server.userId} : null,
        abortTrigger: abort,
      ),
    );
  }

  @override
  Future<_Row> episodes(
    String series, {
    String? seasonId,
    String? season,
  }) async => repo._decode(
    await repo._getWithEmbyBase(server, '/Shows/$series/Episodes', {
      'UserId': server.userId,
      'seasonid': ?seasonId,
      'Season': ?season,
      'Fields': MediaServerRepository._detailFields,
      'EnableUserData': 'true',
      'EnableImages': 'true',
      'IsMissing': 'false',
      'Limit': '500',
    }, abortTrigger: abort),
  );
}

extension _CatalogAccess on MediaServerRepository {
  _MediaCatalog _catalog(Server server, [Future<void>? abort]) =>
      switch (server.kind) {
        ServerKind.plex => _Plex(this, server, abort),
        ServerKind.emby ||
        ServerKind.jellyfin ||
        ServerKind.fnos => _BrowserCatalog(this, server, abort),
      };
  Future<_Row> _getUserItems(
    Server server,
    Map<String, String> query, {
    Future<void>? abortTrigger,
  }) => _catalog(server, abortTrigger).items(query);
  MediaItemPage _catalogPage(Server server, _Row data) =>
      MediaItemPage.fromJson(
        data,
        imageBaseUrl: _resolvedImageBases[server.id] ?? server.url,
      );
}

extension CollectionCounts on MediaServerRepository {
  Future<int> desktopCollectionCount(Server server) async {
    if (server.kind == ServerKind.plex) {
      return (await collections(server))
          .where((item) => item.type == 'BoxSet')
          .length;
    }
    final data = await _getUserItems(server, {
      'Recursive': 'true',
      'IncludeItemTypes': 'BoxSet',
      'Limit': '1',
      'EnableTotalRecordCount': 'true',
    });
    if (data['TotalRecordCount'] is! int) {
      throw const FormatException('服务器未返回合集总数');
    }
    return data['TotalRecordCount'] as int;
  }
}
