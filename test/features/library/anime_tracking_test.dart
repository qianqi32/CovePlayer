import 'dart:convert';

import 'package:cove_player/features/library/anime_tracking.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('追番账号兼容旧令牌，分服务读取昵称及自动同步偏好', () async {
    const bgm = AnimeService.bangumi;
    const ani = AnimeService.anilist;
    FlutterSecureStorage.setMockInitialValues({
      bgm.key: 'legacy',
      ani.key: jsonEncode({'token': 'example', 'name': 'Cove'}),
      ani.automaticKey: 'false',
    });
    expect(await AnimeAccount.connected(), [bgm, ani]);
    expect((await AnimeAccount.read(bgm))?.token, 'legacy');
    expect((await AnimeAccount.read(ani))?.name, 'Cove');
    expect(await AnimeAccount.automatic(bgm), isTrue);
    expect(await AnimeAccount.automatic(ani), isFalse);
  });

  test('未配置令牌时没有可关联账号', () async {
    FlutterSecureStorage.setMockInitialValues({AnimeService.anilist.key: ''});
    expect(await AnimeAccount.connected(), isEmpty);
  });
}
