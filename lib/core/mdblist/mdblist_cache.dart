class MdblistCacheEntry {
  const MdblistCacheEntry(this.ratings, this.savedAt);
  final List<Map<String, String>> ratings;
  final DateTime savedAt;
}

class MdblistCache {
  MdblistCache({this.ttl = const Duration(days: 7)});
  final Duration ttl;
  final _entries = <String, MdblistCacheEntry>{};
  MdblistCacheEntry? get(String key, {DateTime? now}) {
    final entry = _entries[key];
    if (entry == null) return null;
    if ((now ?? DateTime.now()).difference(entry.savedAt) > ttl) { _entries.remove(key); return null; }
    return entry;
  }
  void put(String key, List<Map<String, String>> ratings, {DateTime? now}) => _entries[key] = MdblistCacheEntry(ratings, now ?? DateTime.now());
}
