class EpisodeNumbering {
  const EpisodeNumbering({
    this.season,
    this.episode,
    this.end,
    this.part,
    this.special = false,
    this.extra = false,
    this.ambiguous = false,
  });

  final int? season;
  final int? episode;
  final int? end;
  final int? part;
  final bool special;
  final bool extra;
  final bool ambiguous;

  static bool validEpisode(int value) =>
      value > 0 &&
      value <= 9999 &&
      !(value >= 1900 && value <= 2099) &&
      !const {480, 720, 1080, 1440, 2160, 4320}.contains(value);

  factory EpisodeNumbering.parse(String raw) {
    final text = raw.replaceAll('_', ' ');
    final seasons = <int>{};
    final episodes = <int>{};
    final ends = <int>{};
    final extra = RegExp(
      r'预告|預告|花絮|\b(?:NCOP|NCED|trailer|teaser|PV|extra)\d*\b',
      caseSensitive: false,
    ).hasMatch(text);
    final special =
        extra ||
        RegExp(
          r'特别篇|特別篇|番外|\b(?:OVA|OAD|SP|Specials?)\d*\b',
          caseSensitive: false,
        ).hasMatch(text);
    final part = int.tryParse(
      RegExp(
            r'\bPart[ .-]*(\d{1,2})\b',
            caseSensitive: false,
          ).firstMatch(text)?.group(1) ??
          '',
    );
    for (final pattern in const [
      r'\bS(\d{1,3})(?=E\d|\b)',
      r'\bSeason\s*(\d{1,3})\b',
      r'\b(\d{1,3})(?:st|nd|rd|th)\s+Season\b',
      r'第\s*([零〇一二两兩三四五六七八九十百千\d]+)\s*季',
    ]) {
      for (final match in RegExp(
        pattern,
        caseSensitive: false,
      ).allMatches(text)) {
        final number = _parseOrdinal(match[1]!);
        if (number != null) seasons.add(number);
      }
    }
    for (final pattern in const [
      r'\bS\d{1,3}E(\d{1,4})(?:(?:\s*-\s*E?|E)(\d{1,4}))?\b',
      r'\b(?:EPISODE|EP|OVA|OAD|SP|Special)\s*(\d{1,4})\b',
      r'第\s*([零〇一二两兩三四五六七八九十百千\d]+)\s*[集话話]',
      r'^\s*(\d{1,4})\s*[集话話]?\s*$',
    ]) {
      for (final match in RegExp(
        pattern,
        caseSensitive: false,
      ).allMatches(text)) {
        final number = _parseOrdinal(match[1]!);
        if (number != null && validEpisode(number)) episodes.add(number);
        if (match.groupCount > 1 && match[2] != null) {
          ends.add(int.parse(match[2]!));
        }
      }
    }
    if (episodes.isEmpty) {
      for (final match in RegExp(r'\[(\d{1,3})\]').allMatches(text)) {
        if (match.start == 0 && match.end != text.length) continue;
        final number = int.parse(match[1]!);
        if (validEpisode(number) && number != 264 && number != 265) {
          episodes.add(number);
        }
      }
    }
    final ambiguous =
        seasons.length > 1 ||
        episodes.length > 1 ||
        ends.length > 1 ||
        (ends.isNotEmpty &&
            (episodes.length != 1 ||
                ends.first <= episodes.first ||
                !validEpisode(ends.first)));
    return EpisodeNumbering(
      season: seasons.singleOrNull ?? (special ? 0 : null),
      episode: ambiguous ? null : episodes.singleOrNull,
      end: ambiguous ? null : ends.singleOrNull,
      part: part,
      special: special || seasons.contains(0),
      extra: extra,
      ambiguous: ambiguous,
    );
  }
}

int? _parseOrdinal(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final direct = int.tryParse(trimmed);
  if (direct != null) return direct;
  const digits = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '兩': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  if (!RegExp(r'^[零〇一二两兩三四五六七八九十百千]+$').hasMatch(trimmed)) {
    return null;
  }
  if (!RegExp(r'[十百千]').hasMatch(trimmed)) {
    final text = trimmed.split('').map((c) => '${digits[c]}').join();
    return int.tryParse(text);
  }
  const units = {'十': 10, '百': 100, '千': 1000};
  var total = 0;
  var digit = 0;
  for (final ch in trimmed.split('')) {
    final unit = units[ch];
    if (unit != null) {
      total += (digit == 0 ? 1 : digit) * unit;
      digit = 0;
    } else {
      digit = digits[ch] ?? 0;
    }
  }
  final result = total + digit;
  return result > 0 ? result : null;
}
