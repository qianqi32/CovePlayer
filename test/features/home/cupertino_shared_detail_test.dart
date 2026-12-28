import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:cove_player/features/home/cupertino_public_detail.dart';
import 'package:cove_player/features/library/cupertino_detail_components.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('公开详情复用媒体详情壳并遵循 $brightness', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = ServerAuthenticator();
      final session = SessionController(SessionStore(), auth);
      addTearDown(session.dispose);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: CupertinoPublicDetail(
            item: const TmdbDiscoveryItem(
              id: 0,
              title: '公开作品',
              overview: '简介',
              isMovie: true,
            ),
            session: session,
            tmdbToken: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoDetailShell), findsOneWidget);
      expect(find.byType(CupertinoDetailNavigation), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(CupertinoDetailIdentity)))
            .brightness,
        brightness,
      );
      expect(find.text('暂无可播放资源'), findsOneWidget);
      expect(find.text('连接服务器后可自动匹配可播源'), findsOneWidget);
    });
  }
}
