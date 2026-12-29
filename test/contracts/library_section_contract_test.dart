import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/features/home/library_section.dart')
      .readAsStringSync();
  final repository = File('lib/features/library/media_catalog.dart')
      .readAsStringSync();

  test('桌面首页只创建一个媒体库视图，并把榜单插在概览与分区之间', () {
    final home = File('lib/features/home/server_home_page.dart')
        .readAsStringSync();
    final desktop = home.substring(
      home.indexOf('Widget _buildFluentWindowsHome('),
    );
    expect('LibrarySections('.allMatches(desktop), hasLength(1));
    expect(
      desktop,
      contains('betweenOverviewAndRails: _DesktopRecommendations('),
    );
    expect(
      desktop.indexOf('下一集'),
      lessThan(desktop.indexOf('LibrarySections(')),
    );
    expect(
      desktop.indexOf('LibrarySections('),
      lessThan(desktop.indexOf('播放列表与合集')),
    );
    final overview = source.indexOf('_LibraryOverviewRail(');
    final ranking = source.indexOf('widget.betweenOverviewAndRails');
    expect(overview, greaterThanOrEqualTo(0));
    expect(ranking, greaterThan(overview));
    expect(source.indexOf('_LibraryRail('), greaterThan(ranking));
  });

  test(
    'server home exposes a library overview before library content rails',
    () {
      final overview = source.indexOf('class _LibraryOverviewRail');
      final contentRail = source.indexOf('class _LibraryRail extends');

      expect(overview, greaterThanOrEqualTo(0));
      expect(contentRail, greaterThan(overview));
      expect(source, contains("title: context.l10n.text('媒体库')"));
      expect(source, contains('landscape: true'));
      expect(source, contains('ServerLibraryArguments('));
      expect(repository, contains("'/Users/\${server.userId}/Views'"));
    },
  );
}
