import '../library/episode_numbering.dart';
import '../library/local_media_policy.dart';

class ScrapedFilenameParser {
  const ScrapedFilenameParser(
    this.title,
    this.year,
    this.season,
    this.episode,
    this.versionLabel,
  );
  final String title, versionLabel;
  final int? year, season, episode;
  static ScrapedFilenameParser parse(
    String name, {
    String folder = '',
    bool disc = false,
  }) {
    final stem =
        disc ||
            !LocalMediaPolicy.videoExtensions.contains(
              LocalMediaPolicy.extensionFor(name),
            )
        ? name
        : name.replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '');
    final text = stem.replaceAll('_', ' ');
    final numbering = EpisodeNumbering.parse(text);
    final episodePattern = RegExp(
      r'S\d{1,3}E\d{1,4}|第\s*[零〇一二两兩三四五六七八九十百千\d]+\s*[集季话話]|\b(?:EPISODE|EP|SP|OVA|OAD|Special)\s*\d+|\s+-\s*(\d{1,4})(?=\D|$)|\[\d{1,3}\]',
      caseSensitive: false,
    ).firstMatch(text);
    final fallback = int.tryParse(episodePattern?.group(1) ?? '');
    final yearMatch = RegExp(r'(?:^|[^0-9])((?:19|20)\d{2})(?!\d)')
        .firstMatch(text);
    final tags = <String>[];
    int end = text.length;
    void cut(int? offset) {
      if (offset != null && offset < end) end = offset;
    }

    cut(episodePattern?.start);
    if (yearMatch != null && yearMatch.start > 0) cut(yearMatch.start);
    for (final entry in const {
      r'2160p?|\b4k\b': '4K',
      r'1080p?': '1080P',
      r'720p?': '720P',
      r'web[ .-]?dl': 'WEB-DL',
      r'blu[ .-]?ray': 'BluRay',
      r'remux': 'Remux',
      r'dolby[ .-]?vision|\bdv\b': 'DV',
      r'hdr(?:10\+?)?': 'HDR',
      r'hevc|[hx]\.?265': 'HEVC',
      r'avc|[hx]\.?264': 'H.264',
      r'\bAV1\b': 'AV1',
      r'\bAtmos\b': 'Atmos',
    }.entries) {
      final match = RegExp(entry.key, caseSensitive: false).firstMatch(text);
      if (match != null) {
        cut(match.start);
        tags.add(entry.value);
      }
    }
    var title = text
        .substring(0, end)
        .replaceAll(RegExp(r'\[[^\]]*\]|【[^】]*】'), ' ')
        .replaceAll(RegExp(r'[.\s_]+'), ' ')
        .replaceAll(RegExp(r'^[\s(-]+|[\s(\[（-]+$'), '')
        .trim();
    final episode =
        numbering.episode ??
        (fallback != null && EpisodeNumbering.validEpisode(fallback)
            ? fallback
            : null);
    if (title.isEmpty || episode != null && int.tryParse(title) != null) {
      title = folder.isEmpty ? stem : folder;
    }
    return ScrapedFilenameParser(
      title,
      int.tryParse(yearMatch?.group(1) ?? ''),
      numbering.season ?? EpisodeNumbering.parse(folder).season,
      episode,
      tags.join(' · '),
    );
  }
}
