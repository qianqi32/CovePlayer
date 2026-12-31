import 'mdblist_cache.dart';

class MdblistBatchRequest {
  const MdblistBatchRequest(this.mediaType, this.ids);
  final String mediaType;
  final List<int> ids;
}

class MdblistBatchQueue {
  MdblistBatchQueue({this.batchSize = 200});
  final int batchSize;
  final _pending = <String>{};

  List<MdblistBatchRequest> take({
    required String mediaType,
    required Iterable<int> ids,
    required MdblistCache cache,
  }) {
    for (final id in ids) {
      final key = '$mediaType:$id';
      if (cache.get(key) == null) _pending.add(key);
    }
    final selected =
        _pending.where((key) => key.startsWith('$mediaType:')).toList()..sort();
    _pending.removeAll(selected);
    return [
      for (var offset = 0; offset < selected.length; offset += batchSize)
        MdblistBatchRequest(mediaType, [
          for (final key in selected.skip(offset).take(batchSize))
            int.parse(key.split(':').last),
        ]),
    ];
  }
}
