part of '../../main_windows_fixture.dart';

AppPreferences? _cinemaPreferences;
late final Server _cinemaServer;

Future<void> _startCinemaFixture() async {
  // 此独立测试入口必须隔离真实凭据和偏好。
  // ignore: invalid_use_of_visible_for_testing_member
  FlutterSecureStorage.setMockInitialValues({});
  MediaSnapshotStore.configure(enabled: false, maximumAge: Duration.zero);
  final prefs = AppPreferences();
  await prefs.setDesktopNavigation(
    DesktopNavigation.values.byName(
      Platform.environment['COVE_FIXTURE_NAVIGATION']!,
    ),
  );
  await prefs.setThemeMode(
    Platform.environment['COVE_FIXTURE_THEME'] == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light,
  );
  _cinemaPreferences = prefs;
  final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final url = 'http://127.0.0.1:${http.port}';
  _cinemaServer = windowsUiFixtureServers.first.copyWith(
    url: url,
    originUrl: url,
  );
  final pictures = <int, Future<Uint8List>>{};
  http.listen((request) async {
    final response = request.response;
    final path = request.uri.path;
    final index =
        int.tryParse(RegExp(r'film-(\d+)').firstMatch(path)?.group(1) ?? '') ??
        0;
    if (path.contains('/Images/')) {
      response.headers.contentType = ContentType('image', 'png');
      response.add(
        await pictures.putIfAbsent(index, () => _cinemaArtwork(index)),
      );
    } else {
      response.headers.contentType = ContentType.json;
      final empty =
          path.endsWith('/NextUp') ||
          [
            'Playlist',
            'BoxSet',
          ].contains(request.uri.queryParameters['IncludeItemTypes']);
      final items = empty
          ? []
          : [
              for (var i = 0; i < 10; i++)
                if (path.endsWith('/Resume'))
                  {
                    ..._movie(i),
                    'UserData': {
                      'PlaybackPositionTicks': 5000000000 * (i + 1),
                      'Played': false,
                      'LastPlayedDate': DateTime.utc(
                        2026,
                        1,
                        i + 1,
                      ).toIso8601String(),
                    },
                  }
                else
                  _movie(i),
            ];
      response.write(
        jsonEncode(
          path.endsWith('/film-$index')
              ? _movie(index)
              : path.endsWith('/PlaybackInfo')
              ? {'MediaSources': _movie(index)['MediaSources']}
              : path.endsWith('/Counts')
              ? {'MovieCount': 10, 'SeriesCount': 0, 'EpisodeCount': 0}
              : path.endsWith('/Views') || path.endsWith('/UserViews')
              ? {
                  'Items': [
                    for (final (index, title) in ['电影', '剧集', '动漫'].indexed)
                      {
                        'Id': 'library-$index',
                        'Name': title,
                        'IsFolder': true,
                        'Type': 'CollectionFolder',
                        'CollectionType': index == 0 ? 'movies' : 'tvshows',
                        'ImageTags': {'Primary': 'cover$index'},
                      },
                  ],
                }
              : {'Items': items, 'TotalRecordCount': items.length},
        ),
      );
    }
    await response.close();
  });
}

Map<String, Object> _movie(int i) => {
  'Id': 'film-$i',
  'Name': const [
    '远岸',
    '昼与夜之间的最后一班渡轮与从未抵达的信件',
    '日落之后',
    '群山回声',
    '北纬四十度',
    '月升',
    '夏日飞行',
    '水与沙',
    '边界',
    '冬日旅人',
  ][i],
  'Type': 'Movie',
  'IsFolder': false,
  'ProductionYear': 2025 - i,
  'CommunityRating': 8.9 - i * .2,
  'ImageTags': {'Primary': 'art$i'},
  'BackdropImageTags': ['sky$i'],
  'Genres': ['剧情', '冒险'],
  'Overview': '海岸线在暮色里逐渐消失。一艘小船离开熟悉的港湾，沿着古老的航线寻找一座没有名字的岛屿。',
  'RunTimeTicks': 70500000000,
  'MediaSources': [
    for (final height in [2160, 1080, 720])
      {
        'Id': 'source-$height',
        'Name': '$height P',
        'Container': 'mkv',
        'Height': height,
        'Width': height * 16 ~/ 9,
        'Bitrate': height * 12000,
        'Size': height * 9500000,
        'MediaStreams': [
          {
            'Type': 'Video',
            'Index': 0,
            'Height': height,
            'Width': height * 16 ~/ 9,
            'Codec': 'hevc',
            'RealFrameRate': 24,
          },
          {
            'Type': 'Audio',
            'Index': 1,
            'DisplayTitle': '中文 · 5.1',
            'IsDefault': true,
          },
          {
            'Type': 'Subtitle',
            'Index': 2,
            'DisplayTitle': '简体中文',
            'IsDefault': true,
          },
        ],
      },
  ],
};

Future<Uint8List> _cinemaArtwork(int i) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final hue = (205 + i * 47) % 360;
  Color color(double light) =>
      HSLColor.fromAHSL(1, hue.toDouble(), .34, light).toColor();
  canvas.drawPaint(
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(0, 620),
        [color(.25), color(.72), const Color(0xffffc89d)],
        const [0, .55, 1],
      ),
  );
  canvas.drawCircle(
    Offset(850 - i * 44, 190 + i * 13),
    100,
    Paint()..color = const Color(0xffffedcc),
  );
  for (var layer = 0; layer < 5; layer++) {
    final path = Path()..moveTo(0, 720);
    for (var step = 0; step <= 18; step++) {
      path.lineTo(
        step * 72,
        240 + layer * 72 + ((step + layer + i) * 137 % 169).toDouble(),
      );
    }
    path.lineTo(1300, 720);
    canvas.drawPath(path, Paint()..color = color(.42 - layer * .08));
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(1280, 720);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

extension _CinemaFixturePages on _WindowsUiFixtureShellState {
  Widget _cinemaPage(AppPreferences preferences) {
    final session = _fixtureSessionController;
    final server = _cinemaServer;
    final body = switch (_page) {
      'library' => LibraryPage(
        server: server,
        preferences: preferences,
        library: const MediaItem(
          id: 'films',
          name: '电影',
          type: 'CollectionFolder',
          isFolder: true,
        ),
      ),
      'detail' => MediaDetailPage(
        server: server,
        item: const MediaItem(
          id: 'film-0',
          name: '远岸',
          type: 'Movie',
          isFolder: false,
        ),
        preferences: preferences,
      ),
      'search' => AggregateSearchPage(
        servers: [server],
        session: session,
        preferences: preferences,
        initialQuery: '远岸',
        searchHistoryEnabled: false,
      ),
      'settings' => WindowsSettingsRoutePage(
        preferences: preferences,
        sessionController: session,
      ),
      _ => ServerHomePage(
        server: server,
        preferences: preferences,
        sessionController: session,
        embedWindowsNavigation: true,
      ),
    };
    return AppDisplayLayoutScope(
      media: MediaBrowseLayout.fromPreferences(preferences),
      imageQuality: ImageQuality.standard,
      child: body,
    );
  }
}
