import 'dart:io';

import 'package:cove_player/core/storage/media_database.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void usePlaybackStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cove-play-state-');
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => root.path);
  });
  tearDownAll(() async {
    await (await MediaDatabase.open(root)).close();
    await root.delete(recursive: true);
  });
}
