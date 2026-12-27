import 'package:cove_player/features/scraped_library/scraped_filename_parser.dart';
import 'package:cove_player/features/scraped_library/scraped_nfo_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('中英电影片名、年份和多版本', () {
    final movie = ScrapedFilenameParser.parse(
      'The.Wandering.Earth.II.2023.2160p.WEB-DL.HEVC.mkv',
    );
    expect(movie.title, 'The Wandering Earth II');
    expect(movie.year, 2023);
    expect(movie.versionLabel, '4K · WEB-DL · HEVC');
    expect(movie.episode, isNull);
    final second = ScrapedFilenameParser.parse('流浪地球2 (2023).1080p.H.264.mkv');
    expect(second.title, '流浪地球2');
    expect(second.versionLabel, '1080P · H.264');
  });
  for (final (name, title, season, episode) in [
    ('仙逆.第126集.4K.mp4', '仙逆', null, 126),
    ('[字幕组] 仙逆 - 125 [1080P].mkv', '仙逆', null, 125),
    ('Show.S02E05.1080p.mkv', 'Show', 2, 5),
    ('[Group] アニメ [08].mkv', 'アニメ', null, 8),
  ]) {
    test(name, () {
      final result = ScrapedFilenameParser.parse(name);
      expect(result.title, title);
      expect(result.season, season);
      expect(result.episode, episode);
    });
  }
  test('电影 NFO', () {
    final movie = ScrapedNfoParser.parse(
      '<movie><title>电影</title><originaltitle>Movie</originaltitle><year>2020</year><plot>A &amp; B</plot><rating>8.6</rating><genre>动作</genre><genre>冒险</genre><uniqueid type="tmdb">35</uniqueid><imdbid>tt01</imdbid></movie>',
    );
    expect(movie, {
      'tag': 'movie',
      'title': '电影',
      'originalTitle': 'Movie',
      'year': 2020,
      'overview': 'A & B',
      'rating': 8.6,
      'genres': ['动作', '冒险'],
      'tmdbId': 35,
      'imdbId': 'tt01',
    });
  });
  test('剧集、分集及不完整 NFO', () {
    expect(
      ScrapedNfoParser.parse('<tvshow><tmdbid>5</tmdbid></tvshow>')['tmdbId'],
      5,
    );
    final episode = ScrapedNfoParser.parse(
      '<episodedetails><season>0</season><episode>2</episode><year>?</year></episodedetails>',
    );
    expect(episode['season'], 0);
    expect(episode['episode'], 2);
    expect(episode['year'], isNull);
    expect(ScrapedNfoParser.parse('<movie>'), isEmpty);
  });
}
