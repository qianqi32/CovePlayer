import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/features/home/home_page.dart').readAsStringSync();
  final sections = File('lib/features/home/library_section.dart')
      .readAsStringSync();
  final localizations = File('lib/app/cove_localizations.dart')
      .readAsStringSync();

  test('startup opens the most recently opened server home', () {
    final startup = home.substring(
      home.indexOf('Future<void> _openLastServerHomeIfNeeded()'),
      home.indexOf('Server? _lastOpenedServer()'),
    );
    final settings = File('lib/features/home/display_preferences_page.dart')
        .readAsStringSync();
    expect(startup, contains('autoOpenLastLibraryOnStartup'));
    expect(home, contains('_lastOpenedServer()'));
    expect(home, contains('lastOpenedAt'));
    expect(startup, contains('_openServer(server)'));
    expect(startup, isNot(contains('LastLibraryStore.shared.readLibraryId')));
    expect(startup, isNot(contains('AppRoutes.library')));
    expect(settings, contains("title: l10n.text('启动时自动打开上次的服务器首页')"));
    expect(localizations, contains("'启动时自动打开上次的服务器首页':"));
  });

  test('library entry points do not change the startup server target', () {
    expect(sections, contains('void _openLibraryRoute'));
    expect(sections, contains('AppRoutes.library'));
    expect(sections, isNot(contains('LastLibraryStore.shared.writeLibraryId')));
  });
}
