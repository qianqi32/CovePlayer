import '../library/episode_numbering.dart';
import '../library/media_item.dart';
import 'danmaku/danmu_api.dart';
import 'player_setting_models.dart';

class DanmakuEpisodeMatcher {
  const DanmakuEpisodeMatcher();

  ({DanmuApiMatchCandidate? candidate, bool requiresManual}) inferSeason({
    required MediaItem item,
    required String? versionTag,
    required Iterable<DanmakuSeasonOffset> rules,
    required List<DanmuApiMatchCandidate> candidates,
  }) {
    final relevant = rules.toList(growable: false);
    if (relevant.isEmpty) return (candidate: null, requiresManual: false);
    final episode = item.indexNumber;
    final season = item.parentIndexNumber;
    if (episode == null ||
        episode <= 0 ||
        season == null ||
        season <= 0 ||
        isComplexMediaEpisode(item) ||
        versionTag == null ||
        versionTag.isEmpty) {
      return (candidate: null, requiresManual: true);
    }
    final identities = <(String, String, int, String, int)>{};
    for (final rule in relevant) {
      final work = rule.workEpisode;
      if (work == null) return (candidate: null, requiresManual: true);
      identities.add((
        work.provider,
        work.workId,
        rule.episodeOffset,
        rule.versionTag,
        rule.seasonNumber,
      ));
    }
    if (identities.length != 1) return (candidate: null, requiresManual: true);
    final (provider, workId, offset, expectedVersion, expectedSeason) =
        identities.single;
    if (versionTag != expectedVersion || season != expectedSeason) {
      return (candidate: null, requiresManual: true);
    }
    final expectedEpisode = episode + offset;
    if (expectedEpisode <= 0 || expectedEpisode > 9999) {
      return (candidate: null, requiresManual: true);
    }
    final matches = candidates
        .where((candidate) {
          final work = candidate.workEpisode;
          return work != null &&
              work.provider == provider &&
              work.workId == workId &&
              candidateSeasonNumber(candidate) == expectedSeason &&
              candidateEpisodeNumber(candidate) == expectedEpisode;
        })
        .toList(growable: false);
    return (
      candidate: matches.length == 1 ? matches.single : null,
      requiresManual: matches.length != 1,
    );
  }

  DanmuApiMatchCandidate? inferAdjacent({
    required MediaItem item,
    required String endpointUrl,
    required Iterable<DanmakuMatchMemory> memories,
    required List<DanmuApiMatchCandidate> candidates,
    String? userId,
    String? versionTag,
  }) => inferAdjacentResult(
    item: item,
    endpointUrl: endpointUrl,
    memories: memories,
    candidates: candidates,
    userId: userId,
    versionTag: versionTag,
  ).candidate;

  ({DanmuApiMatchCandidate? candidate, bool ambiguous}) inferAdjacentResult({
    required MediaItem item,
    required String endpointUrl,
    required Iterable<DanmakuMatchMemory> memories,
    required List<DanmuApiMatchCandidate> candidates,
    String? userId,
    String? versionTag,
  }) {
    final seriesId = item.seriesId?.trim();
    final seasonNumber = item.parentIndexNumber;
    final episodeNumber = item.indexNumber;
    if (isComplexMediaEpisode(item)) return (candidate: null, ambiguous: true);
    if (seriesId == null ||
        seriesId.isEmpty ||
        seasonNumber == null ||
        seasonNumber <= 0 ||
        episodeNumber == null ||
        episodeNumber <= 0 ||
        item.seasonId?.trim().isNotEmpty != true ||
        userId == null ||
        userId.isEmpty ||
        versionTag == null ||
        versionTag.isEmpty) {
      return (candidate: null, ambiguous: false);
    }
    final expected = <(String, String, int)>{};
    for (final anchor in memories) {
      if (!anchor.isTrustedSeriesAnchor ||
          anchor.endpointUrl != endpointUrl ||
          anchor.seriesId != seriesId ||
          anchor.seasonNumber != seasonNumber ||
          anchor.seasonId != item.seasonId ||
          anchor.userId != userId ||
          anchor.seasonVersionTag != versionTag) {
        continue;
      }
      final anchorCandidate = DanmuApiMatchCandidate(
        episodeId: anchor.episodeId,
        label: anchor.candidateLabel ?? '',
        animeTitle: anchor.candidateAnimeTitle,
        episodeTitle: anchor.candidateLabel,
      );
      final anchorSeason = candidateSeasonNumber(anchorCandidate);
      if (anchorSeason != null && anchorSeason != seasonNumber) continue;
      final delta = episodeNumber - anchor.episodeNumber!;
      if (delta.abs() != 1) continue;
      final work = anchor.workEpisode!;
      expected.add((
        work.provider,
        work.workId,
        anchor.candidateEpisodeNumber! + delta,
      ));
    }
    if (expected.length > 1) return (candidate: null, ambiguous: true);
    if (expected.isEmpty) return (candidate: null, ambiguous: false);
    final (provider, workId, number) = expected.single;
    final matches = candidates.where((candidate) {
      final candSeason = candidateSeasonNumber(candidate);
      return candidate.workEpisode?.provider == provider &&
          candidate.workEpisode?.workId == workId &&
          (candSeason == null || candSeason == seasonNumber) &&
          candidateEpisodeNumber(candidate) == number;
    }).toList();
    return (
      candidate: matches.length == 1 ? matches.single : null,
      ambiguous: matches.length != 1,
    );
  }

  int? candidateSeasonNumber(DanmuApiMatchCandidate candidate) {
    final found = <int>{};
    for (final raw in [
      candidate.episodeTitle,
      candidate.animeTitle,
      candidate.label,
    ]) {
      final text = raw?.trim();
      if (text == null || text.isEmpty) continue;
      final parsed = EpisodeNumbering.parse(text);
      if (parsed.ambiguous) return null;
      if (parsed.season != null) found.add(parsed.season!);
    }
    return found.length == 1 ? found.single : null;
  }

  bool isComplexMediaEpisode(MediaItem item) =>
      item.numbering.special ||
      item.numbering.ambiguous ||
      item.numbering.end != null ||
      (item.indexNumberEnd != null &&
          item.indexNumberEnd != item.indexNumber) ||
      isSpecialEpisodeText(item.name) ||
      RegExp(
        r'\bS\d{1,3}E\d{1,4}\s*E\d{1,4}\b',
        caseSensitive: false,
      ).hasMatch(item.name) ||
      RegExp(
        r'\d\s*[集话話]?\s*[-~～–—/＋+&、,]\s*(?:EP|E|第)?\s*\d',
        caseSensitive: false,
      ).hasMatch(item.name);

  bool isSpecialEpisodeText(String value) =>
      EpisodeNumbering.parse(value).special ||
      RegExp(
        r'特别篇|特別篇|番外|剧场版|劇場版|总集篇|總集篇|特别节目|特別節目|\b(?:special|ova|oad|ona|movie|trailer|extra|recap)\b',
        caseSensitive: false,
      ).hasMatch(value);

  bool isPreviewOrTrailer(DanmuApiMatchCandidate candidate) {
    for (final raw in [candidate.episodeTitle, candidate.label]) {
      final text = raw
          ?.replaceFirst(RegExp(r'^(?:\[[^\]]+\]|【[^】]+】)\s*'), '')
          .trim();
      if (text == null || text.isEmpty) continue;
      if (RegExp(
        r'^(?:精彩免费试看|免费试看|预告片|預告片|预告|預告|花絮|trailer|teaser|pv)(?:$|[\s:：\-0-9])',
        caseSensitive: false,
      ).hasMatch(text)) {
        return true;
      }
    }
    return false;
  }

  int? candidateEpisodeNumber(DanmuApiMatchCandidate candidate) {
    final rawTitle = candidate.episodeTitle?.trim();
    final title = rawTitle != null && rawTitle.isNotEmpty
        ? rawTitle
        : candidate.label.trim();
    if (title.isEmpty ||
        isSpecialEpisodeText(title) ||
        RegExp(
          r'\d\s*[集话話]?\s*(?:[-~～–—/＋+&、,]|and|和|与|至|到)\s*(?:第|EP|E)?\s*\d',
          caseSensitive: false,
        ).hasMatch(title) ||
        RegExp(
          r'\bS\d{1,3}E\d{1,4}\s*E\d',
          caseSensitive: false,
        ).hasMatch(title)) {
      return null;
    }
    final parsed = EpisodeNumbering.parse(title);
    return parsed.end == null ? parsed.episode : null;
  }

  /// Normalizes titles across Roman/Arabic numerals, fullwidth forms,
  /// provider tags, year suffixes, season suffixes, and punctuation.
  String normalizeTitle(String value) {
    var s = _fullwidthToHalfwidth(value.trim());
    s = _romanNumeralsToDigits(s);
    s = s
        .replaceAll(RegExp(r'^\[[^\]]+\]\s*'), '')
        .replaceAll(RegExp(r'[（(]\s*(?:别名|別名)\s*[:：]\s*[^（）()]+[)）]'), '')
        .replaceAll(
          RegExp(
            r'[（(\[]\s*(?:(?:19|20)\d{2}|N/A)\s*[）)\]]',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'【(?:[23]D)?(?:动漫|動畫|动画|TV|WEB|电影|电视剧|電視劇|剧场版|劇場版)】',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s*from\s+\S+\s*$', caseSensitive: false), '')
        .replaceAll(
          RegExp(
            r'(?:^|[^\w])(?:Season|S)\s*\d+(?=$|[^\w])',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'第?[一二三四五六七八九十百\d]+[季部期]'), '')
        .toLowerCase();
    return s.replaceAll(
      RegExp(
        r'[\s\-_:;,.，。、/\\\[\]()（）【】《》"'
        "'"
        r'“”‘’!！?？·]+',
      ),
      '',
    );
  }

  List<String> declaredAliases(String value) => [
    for (final match in RegExp(
      r'[（(]\s*(?:别名|別名)\s*[:：]\s*([^（）()]+)[)）]',
    ).allMatches(value))
      if ((match.group(1)?.trim() ?? '').isNotEmpty) match.group(1)!.trim(),
  ];

  double titleSimilarity(String query, String candidate) {
    final left = normalizeTitle(query);
    if (left.isEmpty) return 0;
    var best = 0.0;
    for (final form in [candidate, ...declaredAliases(candidate)]) {
      final right = normalizeTitle(form);
      if (right.isEmpty) continue;
      if (left == right) return 1.0;
      double score;
      final minLen = left.length < right.length ? left.length : right.length;
      final maxLen = left.length > right.length ? left.length : right.length;
      if (minLen >= 2 && (left.contains(right) || right.contains(left))) {
        score = 0.76 + 0.14 * (minLen / maxLen);
      } else {
        final leftBigrams = _bigrams(left);
        final rightBigrams = _bigrams(right);
        if (leftBigrams.isEmpty || rightBigrams.isEmpty) {
          score = 0.0;
        } else {
          final intersection = leftBigrams.intersection(rightBigrams).length;
          final union = leftBigrams.union(rightBigrams).length;
          score = union > 0 ? (intersection / union) * 0.68 : 0.0;
        }
      }
      if (score > best) best = score;
    }
    return best;
  }

  int? extractYear(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final match = RegExp(r'\b((?:19|20)\d{2})\b').firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// Selects the best automatic candidate using normalized title similarity,
  /// episode/season/year verification, and trailer filtering. Ambiguous results need confirmation.
  DanmuApiMatchCandidate? selectBestAutomaticCandidate({
    required DanmuApiRequest request,
    required List<DanmuApiMatchCandidate> candidates,
  }) {
    if (candidates.isEmpty || request.season == 0) return null;
    final hint = EpisodeNumbering.parse(
      [request.title, ?request.fileNameHint].join(' '),
    );
    if (hint.ambiguous || hint.special || hint.end != null) return null;
    final requestIsPreview = RegExp(
      r'预告|預告|trailer|teaser',
      caseSensitive: false,
    ).hasMatch(request.title);
    var pool = candidates;
    if (!requestIsPreview) {
      final filtered = candidates
          .where((candidate) => !isPreviewOrTrailer(candidate))
          .toList(growable: false);
      pool = filtered;
    }

    DanmuApiMatchCandidate? bestCandidate;
    var bestScore = double.negativeInfinity;
    var runnerUp = double.negativeInfinity;

    for (final candidate in pool) {
      final parsed = EpisodeNumbering.parse(
        [
          ?candidate.animeTitle,
          ?candidate.episodeTitle,
          candidate.label,
        ].join(' '),
      );
      if (parsed.ambiguous ||
          parsed.extra ||
          parsed.special ||
          parsed.end != null ||
          parsed.part != hint.part) {
        continue;
      }
      var score = 0.0;
      final reqEpisode = request.episode;
      final candEp = candidateEpisodeNumber(candidate);
      if (reqEpisode != null && reqEpisode > 0) {
        if (candEp != reqEpisode) continue;
        if (candEp == reqEpisode) score += 0.40;
      }

      final hasAnimeTitle = candidate.animeTitle?.trim().isNotEmpty == true;
      final hasEpTitle = candidate.episodeTitle?.trim().isNotEmpty == true;
      final double tScore;
      if (hasAnimeTitle) {
        tScore = titleSimilarity(request.title, candidate.animeTitle!);
      } else if (candidate.automaticMatch ||
          (candidates.length == 1 && !hasEpTitle)) {
        tScore = 0.68;
      } else if (hasEpTitle) {
        tScore = titleSimilarity(request.title, candidate.episodeTitle!);
      } else {
        tScore = 0.0;
      }
      score += tScore;

      final reqSeason = request.season;
      if (reqSeason != null && reqSeason > 0) {
        final candSeason = candidateSeasonNumber(candidate);
        if (candSeason == reqSeason) {
          score += 0.18;
        } else if (candSeason != null && candSeason != reqSeason) {
          continue;
        }
      }

      final reqYear = request.year;
      if (reqYear != null && reqYear > 0) {
        final candYear =
            extractYear(candidate.animeTitle) ?? extractYear(candidate.label);
        if (candYear == reqYear) {
          score += 0.12;
        } else if (candYear != null && candYear != reqYear) {
          continue;
        }
      }

      if (candidate.automaticMatch) score += 0.16;

      if (tScore < 0.80 && !(candidate.automaticMatch && !hasAnimeTitle)) {
        continue;
      }
      if (reqEpisode == null && reqYear == null && !candidate.automaticMatch) {
        continue;
      }
      if (reqSeason != null && reqSeason > 1 && parsed.season == null) continue;
      if (score > bestScore) {
        runnerUp = bestScore;
        bestScore = score;
        bestCandidate = candidate;
      } else if (score > runnerUp) {
        runnerUp = score;
      }
    }
    return bestScore - runnerUp < 0.10 ? null : bestCandidate;
  }

  static Set<String> _bigrams(String normalized) {
    if (normalized.isEmpty) return const {};
    if (normalized.length == 1) return {normalized};
    return {
      for (var i = 0; i < normalized.length - 1; i++)
        normalized.substring(i, i + 2),
    };
  }

  static String _fullwidthToHalfwidth(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x3000) {
        buffer.writeCharCode(0x20);
      } else if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buffer.writeCharCode(rune - 0xFEE0);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  static String _romanNumeralsToDigits(String input) {
    const map = <int, String>{
      0x2160: '1',
      0x2161: '2',
      0x2162: '3',
      0x2163: '4',
      0x2164: '5',
      0x2165: '6',
      0x2166: '7',
      0x2167: '8',
      0x2168: '9',
      0x2169: '10',
      0x216A: '11',
      0x216B: '12',
      0x2170: '1',
      0x2171: '2',
      0x2172: '3',
      0x2173: '4',
      0x2174: '5',
      0x2175: '6',
      0x2176: '7',
      0x2177: '8',
      0x2178: '9',
      0x2179: '10',
      0x217A: '11',
      0x217B: '12',
    };
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final mapped = map[rune];
      if (mapped != null) {
        buffer.write(mapped);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }
}
