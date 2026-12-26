import 'package:cove_player/core/domain/danmaku_work_identity.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku_episode_matcher.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = 'https://danmu.example';
DanmakuMatchMemory _anchor({
  int season = 1,
  int episode = 2,
  DanmakuMatchSource source = DanmakuMatchSource.userConfirmed,
}) => DanmakuMatchMemory(
  endpointUrl: _endpoint,
  episodeId: 1000 + episode,
  userId: 'user-a',
  seasonId: 'season-$season',
  seasonVersionTag: 'web',
  mediaSourceId: 'source-$episode',
  candidateEpisodeUrl: 'https://v.qq.com/x/cover/demo/ep$episode.html',
  seriesId: 'series-a',
  seasonNumber: season,
  episodeNumber: episode,
  candidateLabel: '第 $episode 集',
  candidateAnimeTitle: 'Demo Series',
  candidateEpisodeNumber: episode,
  source: source,
);

const _item = MediaItem(
  id: 'episode-3',
  name: '第 3 集',
  type: 'Episode',
  isFolder: false,
  seriesId: 'series-a',
  seasonId: 'season-1',
  parentIndexNumber: 1,
  indexNumber: 3,
);

void main() {
  const matcher = DanmakuEpisodeMatcher();

  test('infers one adjacent candidate from an explicit same-series anchor', () {
    final expected = DanmuApiMatchCandidate(
      episodeId: 1003,
      workEpisode: DanmakuWorkEpisode.parse(
        'https://v.qq.com/x/cover/demo/ep1003.html',
      ),
      label: '第 3 集',
      animeTitle: 'Demo Series',
      episodeTitle: '第 3 集',
    );

    final selected = matcher.inferAdjacent(
      item: _item,
      endpointUrl: _endpoint,
      userId: 'user-a',
      versionTag: 'web',
      memories: [_anchor()],
      candidates: [
        DanmuApiMatchCandidate(
          episodeId: 9003,
          workEpisode: DanmakuWorkEpisode.parse(
            'https://v.qq.com/x/cover/other/ep9003.html',
          ),
          label: '第 3 集',
          animeTitle: 'Other Series',
          episodeTitle: '第 3 集',
        ),
        expected,
      ],
    );

    expect(selected?.episodeId, expected.episodeId);
  });

  test(
    'refuses ambiguous, chained, cross-season, and non-adjacent inference',
    () {
      final ambiguous = matcher.inferAdjacent(
        item: _item,
        endpointUrl: _endpoint,
        userId: 'user-a',
        versionTag: 'web',
        memories: [_anchor()],
        candidates: [
          DanmuApiMatchCandidate(
            episodeId: 1003,
            workEpisode: DanmakuWorkEpisode.parse(
              'https://v.qq.com/x/cover/demo/ep1003.html',
            ),
            label: 'EP03',
            animeTitle: 'Demo Series',
            episodeTitle: 'EP03',
          ),
          DanmuApiMatchCandidate(
            episodeId: 2003,
            workEpisode: DanmakuWorkEpisode.parse(
              'https://v.qq.com/x/cover/demo/ep2003.html',
            ),
            label: '第 3 集',
            animeTitle: 'Demo Series',
            episodeTitle: '第 3 集',
          ),
        ],
      );
      expect(ambiguous, isNull);

      for (final memory in [
        _anchor(source: DanmakuMatchSource.automatic),
        _anchor(source: DanmakuMatchSource.adjacentInference),
        _anchor(season: 2),
        _anchor(episode: 1),
      ]) {
        expect(
          matcher.inferAdjacent(
            item: _item,
            endpointUrl: _endpoint,
            userId: 'user-a',
            versionTag: 'web',
            memories: [memory],
            candidates: [
              DanmuApiMatchCandidate(
                episodeId: 1003,
                workEpisode: DanmakuWorkEpisode.parse(
                  'https://v.qq.com/x/cover/demo/ep1003.html',
                ),
                label: '第 3 集',
                animeTitle: 'Demo Series',
                episodeTitle: '第 3 集',
              ),
            ],
          ),
          isNull,
        );
      }
    },
  );

  test('parses only explicit episode-number title forms', () {
    for (final entry in const {
      'S01E03': 3,
      'Episode 03': 3,
      'EP03': 3,
      '第 3 集': 3,
      '004': 4,
    }.entries) {
      expect(
        matcher.candidateEpisodeNumber(
          DanmuApiMatchCandidate(episodeId: 1, label: entry.key),
        ),
        entry.value,
      );
    }
    expect(
      matcher.candidateEpisodeNumber(
        const DanmuApiMatchCandidate(episodeId: 1, label: 'Special 2026'),
      ),
      isNull,
    );
  });
}
