import 'dart:convert';

import '../../core/storage/playback_records.dart';
import '../servers/server.dart';
import 'media_item.dart';

/// 只记录用户确认的单集，绝不把单集偏移扩展到整季。
class EpisodeMapping {
  EpisodeMapping(Server server, String showId)
    : _key =
          'episode_mapping_v1_${base64Url.encode(utf8.encode(jsonEncode([server.id, server.userId, showId])))}';

  final String _key;
  static Future<void> _writing = Future.value();

  Future<Map<String, dynamic>> _read() => PlaybackRecords(_key).read();

  Future<String?> target(int season, int episode) async {
    await _writing;
    return (await _read())['$season/$episode'] as String?;
  }

  Future<({int season, int episode})?> source(MediaItem item) async {
    await _writing;
    final entries = await _read();
    final mapped = entries.entries
        .where((row) => row.value == item.id)
        .singleOrNull;
    if (mapped != null) {
      final parts = mapped.key.split('/');
      return (season: int.parse(parts.first), episode: int.parse(parts.last));
    }
    if (!item.hasUnambiguousEpisodeNumber ||
        item.numbering.ambiguous ||
        entries.containsKey('${item.parentIndexNumber}/${item.indexNumber}')) {
      return null;
    }
    return (season: item.parentIndexNumber!, episode: item.indexNumber!);
  }

  Future<void> confirm(int season, int episode, String? id) {
    final next = _writing.then((_) async {
      final entries = Map<String, dynamic>.of(await _read());
      entries.removeWhere(
        (key, value) => value == id || key == '$season/$episode',
      );
      if (id != null) entries['$season/$episode'] = id;
      await PlaybackRecords(_key).save(entries);
    });
    _writing = next.catchError((Object _) {});
    return next;
  }
}
