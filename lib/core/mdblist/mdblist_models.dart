class MdblistRating {
  const MdblistRating({required this.source, required this.value, this.url});
  final String source;
  final String value;
  final String? url;
}

List<MdblistRating> parseMdblistRatings(Object? value) {
  if (value is! List) return const [];
  return [
    for (final entry in value.whereType<Map>())
      if ((entry['value'] ?? '').toString().trim().isNotEmpty)
        MdblistRating(source: entry['source'].toString(), value: entry['value'].toString(), url: entry['url']?.toString()),
  ];
}
