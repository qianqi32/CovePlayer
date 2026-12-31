import 'mdblist_batch_queue.dart';
import 'mdblist_cache.dart';
import 'mdblist_client.dart';
import 'mdblist_models.dart';
import 'mdblist_credentials.dart';

class MdblistService {
  static Future<MdblistService> fromSecureStorage({MdblistCache? cache}) async {
    final credentials = await MdblistCredentials().read();
    return MdblistService(
      accessToken: credentials.accessToken,
      apiKey: credentials.apiKey,
      cache: cache,
    );
  }

  MdblistService({String? apiKey, String? accessToken, MdblistCache? cache})
      : _cache = cache ?? MdblistCache(),
        _client = (apiKey?.trim().isNotEmpty ?? false) || (accessToken?.trim().isNotEmpty ?? false)
            ? MdblistClient(apiKey: apiKey, accessToken: accessToken)
            : null;
  final MdblistCache _cache;
  final MdblistClient? _client;
  final MdblistBatchQueue _queue = MdblistBatchQueue();
  bool get enabled => _client != null;

  Future<List<MdblistRating>> detail(String mediaType, int tmdbId) async {
    final key = '$mediaType:$tmdbId';
    final cached = _cache.get(key);
    if (cached != null) return [for (final value in cached.ratings) MdblistRating(source: value['source']!, value: value['value']!, url: value['url'])];
    if (_client == null) return const [];
    final ratings = await _client.detail(mediaType: mediaType, tmdbId: tmdbId);
    _cache.put(key, [for (final rating in ratings) {'source': rating.source, 'value': rating.value, if (rating.url != null) 'url': rating.url!}]);
    return ratings;
  }

  Future<Map<int, List<MdblistRating>>> visibleBatch(String mediaType, Iterable<int> tmdbIds) async {
    if (_client == null) return const {};
    final requests = _queue.take(mediaType: mediaType, ids: tmdbIds, cache: _cache);
    final result = <int, List<MdblistRating>>{};
    for (final request in requests) {
      final values = await _client.batch(mediaType: request.mediaType, tmdbIds: request.ids);
      for (final item in values.entries) {
        result[item.key] = item.value;
        _cache.put('$mediaType:${item.key}', [for (final rating in item.value) {'source': rating.source, 'value': rating.value, if (rating.url != null) 'url': rating.url!}]);
      }
      for (final id in request.ids) {
        _cache.put('$mediaType:$id', [for (final rating in (values[id] ?? const [])) {'source': rating.source, 'value': rating.value, if (rating.url != null) 'url': rating.url!}]);
      }
    }
    return result;
  }
  void close() => _client?.close();
}
