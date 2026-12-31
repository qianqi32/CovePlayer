class MdblistRating {
  const MdblistRating(this.source, this.score, this.url);
  final String source;
  final double score;
  final String? url;
  String get value => switch (source) {
    'tomatoes' || 'trakt' => '${score.round()}%',
    'letterboxd' => (score / 20).toStringAsFixed(1),
    _ => (score / 10).toStringAsFixed(1),
  };
  Map<String, dynamic> toJson() => {
    'source': source,
    'score': score,
    'url': url,
  };
}

List<MdblistRating> parseMdblistRatings(Object? value) {
  if (value is! List) return const [];
  final result = <MdblistRating>[];
  for (final row in value.whereType<Map>()) {
    final source = row['source'].toString().toLowerCase();
    final factor = switch (source) {
      'tmdb' || 'imdb' || 'douban' => 10,
      'letterboxd' => 20,
      'tomatoes' || 'trakt' => 1,
      _ => 0,
    };
    if (factor == 0) continue;
    final score =
        double.tryParse('${row['score']}') ??
        (double.tryParse('${row['value']}') ?? 0) * factor;
    if (!score.isFinite || score <= 0 || score > 100) continue;
    final uri = Uri.tryParse('${row['url']}');
    result.add(
      MdblistRating(
        source,
        score,
        uri?.scheme == 'https' && uri!.host.isNotEmpty ? uri.toString() : null,
      ),
    );
  }
  return result;
}
