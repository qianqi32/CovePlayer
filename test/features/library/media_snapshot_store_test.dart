import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/cache/media_snapshot_store.dart';
import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

const _server = Server(
  id: 'server-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device',
);

void main() {
  late Directory root;
  late MediaSnapshotStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cove-media-snapshots-');
    store = MediaSnapshotStore(applicationSupportDirectory: () async => root);
  });

  tearDown(() async {
    if (await root.exists()) {
      await (await MediaDatabase.open(root)).close();
      await root.delete(recursive: true);
    }
  });

  test('replaces an existing snapshot without leaving partial files', () async {
    await store.write(_server, 'home/resume', {
      'items': ['older'],
    });
    await store.write(_server, 'home/resume', {
      'items': ['fresh'],
    });

    expect(await store.read(_server, 'home/resume'), {
      'items': ['fresh'],
    });

    final files = await root
        .list(recursive: true)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    expect(files, hasLength(1));
    expect(files.single.path, endsWith('cove_media.sqlite'));
  });

  for (final recovering in [false, true]) {
    test(
      recovering
          ? 'migrates an interrupted legacy replacement'
          : 'ignores an incomplete legacy write',
      () async {
        final directory = await Directory('${root.path}/browse-snapshots/v1')
            .create(recursive: true);
        final snapshot = File('${directory.path}/home.json');
        await snapshot.writeAsString(
          jsonEncode({
            'schemaVersion': 1,
            'serverId': _server.id,
            'userId': _server.userId,
            'resourceKey': 'home/resume',
            'savedAt': DateTime.now().toIso8601String(),
            'payload': {
              'items': ['saved'],
            },
          }),
        );
        if (recovering) {
          await snapshot.rename('${snapshot.path}.interrupted.bak');
        }
        await File('${snapshot.path}.interrupted.tmp').writeAsString('{');
        expect(await store.read(_server, 'home/resume'), {
          'items': ['saved'],
        });
        await directory.delete(recursive: true);
        expect(await store.read(_server, 'home/resume'), {
          'items': ['saved'],
        });
      },
    );
  }
}
