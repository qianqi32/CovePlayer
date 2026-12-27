import 'dart:convert';

import 'package:cove_player/features/library/remote_media_connection.dart';
import 'package:cove_player/features/library/smb_media_source_io.dart';
import 'package:cove_player/features/library/webdav_media_source.dart';
import 'package:cove_player/features/scraped_library/scraped_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Smb extends SmbConnectBackend {
  _Smb(super.connection);
  @override
  Future<List<SmbEntry>> list(String path) async => [
    SmbEntry(
      path: '$path/movie.nfo',
      name: 'movie.nfo',
      isDirectory: false,
      size: 8,
      lastModified: 12345,
    ),
  ];
  @override
  Future<List<int>> readBytes(String path, {required int maximumBytes}) async =>
      utf8.encode('<movie/>');
}

void main() {
  test('SMB 保留浏览页过滤的 NFO 和修改时间', () async {
    final connection = RemoteMediaConnection(
      protocol: RemoteMediaProtocol.smb,
      name: 'NAS',
      endpoint: 'nas.test',
      rootPath: '/movies',
    );
    final source = ScrapedSource(
      SmbMediaSource(connection: connection, backend: _Smb(connection)),
    );
    addTearDown(source.dispose);
    final file = (await source.list('/movies')).single;
    expect(file.modified!.millisecondsSinceEpoch, 12345);
    expect(utf8.decode(await source.read(file.path, 256)), '<movie/>');
    await expectLater(source.list('/outside'), throwsA(isA<Exception>()));
  });
  test('WebDAV PROPFIND 获取文件日期、排除目录自身、保留海报路径', () async {
    final connection = RemoteMediaConnection(
      protocol: RemoteMediaProtocol.webDav,
      name: 'NAS',
      endpoint: 'https://dav.example.test/media/',
    );
    final transport = HttpWebDavTransport(
      root: connection.webDavRoot,
      username: '',
      password: '',
      client: MockClient((request) async {
        expect(request.method, 'PROPFIND');
        expect(request.body, contains('getlastmodified'));
        return http.Response('''<d:multistatus xmlns:d="DAV:">
 <d:response><d:href>/media/</d:href><d:resourcetype><d:collection/></d:resourcetype></d:response>
 <d:response><d:href>/media/poster.jpg</d:href><d:getcontentlength>100</d:getcontentlength><d:getlastmodified>Wed, 21 Oct 2015 07:28:00 GMT</d:getlastmodified></d:response>
 </d:multistatus>''', 207);
      }),
    );
    addTearDown(transport.dispose);
    final source = ScrapedSource(
      WebDavMediaSource(connection: connection, transport: transport),
    );
    addTearDown(source.dispose);
    final file = (await source.list(connection.webDavRoot.toString())).single;
    expect(file.name, 'poster.jpg');
    expect(file.size, 100);
    expect(file.modified?.toUtc(), DateTime.utc(2015, 10, 21, 7, 28));
  });
}
