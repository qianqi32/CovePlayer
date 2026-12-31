import '../storage/playback_records.dart';
import 'mdblist_models.dart';

class MdblistCache {
  MdblistCache(this.rows);
  final Map<String, dynamic> rows;
  static final store = PlaybackRecords('mdblist_ratings_v1');
  List<MdblistRating>? get(String key, {DateTime? now}) {
    final row = rows[key];
    if (row is! Map || row['at'] is! int) return null;
    final age = (now ?? DateTime.now()).difference(
      DateTime.fromMillisecondsSinceEpoch(row['at']),
    );
    if (age.isNegative || age >= const Duration(days: 7)) {
      rows.remove(key);
      return null;
    }
    return parseMdblistRatings(row['ratings']);
  }

  void put(String key, List<MdblistRating> ratings, {DateTime? now}) {
    rows[key] = {
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'ratings': [for (final r in ratings) r.toJson()],
    };
  }
}
