import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:cove_player/core/update/apk_update_downloader.dart';
import 'package:cove_player/core/update/windows_update_downloader.dart';

import 'package:cove_player/core/update/release_update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bytes = [1, 2, 3, 4];
  final digest = sha256.convert(bytes).toString();
  Map<String, Object> windowsPackage(bool portable) {
    final name =
        'CovePlayer_windows_1.2.3_x64_${portable ? 'portable.zip' : 'installer.exe'}';
    return {
      'name': name,
      'size': bytes.length,
      'digest': 'sha256:$digest',
      'browser_download_url':
          'https://github.com/qianqi32/CovePlayer/releases/download/v1.2.3/$name',
    };
  }

  for (final portable in [false, true]) {
    test('Windows 按便携模式 $portable 选择资产并校验续传和缓存', () async {
      final result = await GitHubReleaseUpdateChecker(
        windowsPortable: portable,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'tag_name': 'v1.2.3',
              'draft': false,
              'prerelease': false,
              'assets': [windowsPackage(true), windowsPackage(false)],
            }),
            200,
          ),
        ),
      ).check(currentVersion: '1.2.2');
      final asset = result.windows!;
      final extension = portable ? 'zip' : 'exe';
      expect(asset.fileName, '$digest.$extension');
      final cache = await Directory.systemTemp.createTemp();
      addTearDown(() => cache.delete(recursive: true));
      final part = File('${cache.path}/windows-updates/${asset.fileName}.part');
      await part.parent.create();
      await part.writeAsBytes(bytes.take(2).toList());
      var calls = 0;
      Future<File> download() => WindowsUpdateDownloader(
        client: MockClient((request) async {
          calls++;
          expect(request.headers['Range'], 'bytes=2-');
          return http.Response.bytes(
            [3, 4],
            206,
            headers: {'content-range': 'bytes 2-3/4'},
          );
        }),
      ).download(asset: asset, cache: cache, progress: (_, _) {});
      final file = await download();
      expect(await file.readAsBytes(), bytes);
      expect(await part.exists(), isFalse);
      expect((await download()).path, file.path);
      expect(calls, 1);
    });
  }
  test('Windows 拒绝无摘要、错误摘要及非白名单重定向', () async {
    final data = windowsPackage(false);
    expect(
      WindowsAsset.select([Map.of(data)..remove('digest')], portable: false),
      isNull,
    );
    expect(WindowsAsset.select([data], portable: true), isNull);
    final asset = WindowsAsset.select([data], portable: false)!;
    final cache = await Directory.systemTemp.createTemp();
    addTearDown(() => cache.delete(recursive: true));
    for (final response in [
      http.Response.bytes([4, 3, 2, 1], 200),
      http.Response(
        '',
        302,
        headers: {'location': 'https://example.org/test.exe'},
      ),
    ]) {
      final task = WindowsUpdateDownloader(
        client: MockClient((_) async => response),
      );
      await expectLater(
        task.download(asset: asset, cache: cache, progress: (_, _) {}),
        throwsA(isA<HttpException>()),
      );
      expect(
        await File('${cache.path}/windows-updates/${asset.fileName}').exists(),
        isFalse,
      );
    }
  });
  test('Windows 取消后保留已写入的分块，不生成可执行文件', () async {
    final cache = await Directory.systemTemp.createTemp();
    addTearDown(() => cache.delete(recursive: true));
    final chunk = List.filled(131072, 1);
    final asset = WindowsAsset.select([
      {
        ...windowsPackage(false),
        'size': chunk.length + 1,
        'digest': 'sha256:${sha256.convert([...chunk, 2])}',
      },
    ], portable: false)!;
    final task = WindowsUpdateDownloader(
      client: MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          Stream.fromIterable([chunk, [2]]),
          200,
        ),
      ),
    );
    await expectLater(
      task.download(
        asset: asset,
        cache: cache,
        progress: (_, _) => task.cancel(),
      ),
      throwsA(isA<HttpException>()),
    );
    final target = '${cache.path}/windows-updates/${asset.fileName}';
    expect(await File(target).exists(), isFalse);
    expect(await File('$target.part').length(), chunk.length);
  });

  for (final status in [206, 200, 416]) {
    test('取消保留分块后恢复 $status 并校验完整摘要', () async {
      final cache = await Directory.systemTemp.createTemp();
      addTearDown(() => cache.delete(recursive: true));
      final first = List.filled(131072, 1), full = [...first, 2, 3];
      final hash = sha256.convert(full).toString();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(apkChannel, (call) async {
        expect(call.arguments['fileName'], '$hash.apk');
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(apkChannel, null));
      final version = ReleaseVersion.tryParse('1.2.3')!;
      final asset = ApkAsset(
        Uri.parse('https://github.com/x'),
        full.length,
        hash,
      );
      final task = ApkUpdateDownloader(
        client: MockClient.streaming(
          (request, stream) async => http.StreamedResponse(
            Stream.fromIterable([
              first,
              [2, 3],
            ]),
            200,
          ),
        ),
      );
      await expectLater(
        task.download(
          asset: asset,
          cache: cache,
          version: version,
          progress: (_, _) => task.cancel(),
        ),
        throwsA(isA<Exception>()),
      );
      expect(
        await File('${cache.path}/apk-updates/v1.2.3.part').length(),
        first.length,
      );
      var calls = 0;
      final retry = ApkUpdateDownloader(
        client: MockClient((r) async {
          expect(r.headers['range'], calls++ == 0 ? 'bytes=131072-' : null);
          if (status == 416 && calls == 1) return http.Response('', 416);
          if (status == 206) {
            return http.Response.bytes(
              [2, 3],
              206,
              headers: {'content-range': 'bytes 131072-131073/131074'},
            );
          }
          return http.Response.bytes(full, 200);
        }),
      );
      final name = await retry.download(
        asset: asset,
        cache: cache,
        version: version,
        progress: (_, _) {},
      );
      expect(name, '$hash.apk');
      expect(
        await File('${cache.path}/apk-updates/$name').length(),
        full.length,
      );
    });
  }
  test('dev 版本数值排序，正式版优先，忽略 build', () {
    final versions = [
      '0.1.2-dev.41+99',
      '0.1.2-dev.42',
      '0.1.2',
    ].map((v) => ReleaseVersion.tryParse(v)!).toList();
    expect(versions.first.toString(), '0.1.2-dev.41');
    expect(versions[0].compareTo(versions[1]), isNegative);
    expect(versions[1].compareTo(versions[2]), isNegative);
  });
  test('正式版拒绝 dev，尝鲜版优先按指针并在失效时回退列表', () async {
    final stable = GitHubReleaseUpdateChecker(
      channel: UpdateChannel.stable,
      client: MockClient((r) async {
        final entry = {
          'tag_name': 'v0.1.2-dev.42',
          'draft': false,
          'prerelease': false,
        };
        return http.Response(jsonEncode(entry), 200);
      }),
    );
    expect(
      (await stable.check(currentVersion: '0.1.2-dev.41')).hasUpdate,
      isFalse,
    );

    final previewPointer = GitHubReleaseUpdateChecker(
      channel: UpdateChannel.preview,
      client: MockClient((r) async {
        if (r.url.host.startsWith('raw')) {
          return http.Response('{"preview":"0.1.2-dev.43"}', 200);
        }
        return http.Response(
          jsonEncode({
            'tag_name': 'v0.1.2-dev.43',
            'draft': false,
            'prerelease': true,
          }),
          200,
        );
      }),
    );
    final pointerResult = await previewPointer.check(
      currentVersion: '0.1.2-dev.41',
    );
    expect(pointerResult.hasUpdate, isTrue);
    expect(pointerResult.latestVersion.toString(), '0.1.2-dev.43');

    final previewFallback = GitHubReleaseUpdateChecker(
      channel: UpdateChannel.preview,
      client: MockClient((r) async {
        if (r.url.host.startsWith('raw')) {
          return http.Response('not found', 404);
        }
        return http.Response(
          jsonEncode([
            {
              'tag_name': 'v0.1.2-dev.42',
              'draft': false,
              'prerelease': true,
            },
          ]),
          200,
        );
      }),
    );
    final fallbackResult = await previewFallback.check(
      currentVersion: '0.1.2-dev.41',
    );
    expect(fallbackResult.hasUpdate, isTrue);
    expect(fallbackResult.latestVersion.toString(), '0.1.2-dev.42');
  });
  test('按 ABI 选择手机 APK 和摘要', () {
    final names = [
      'CovePlayer-TV-1-arm64-v8a.apk',
      'CovePlayer_android_x-test-release.apk',
      'CovePlayer_android_x_armeabi-v7a.apk',
      'CovePlayer_android_x_arm64-v8a.apk',
    ];
    final assets = [
      for (final name in names)
        {
          'name': name,
          'browser_download_url': 'https://github.com/$name',
          'size': 3,
          'digest': 'sha256:${'a' * 64}',
        },
    ];
    final apk = ApkAsset.select(assets, ['armeabi-v7a', 'arm64-v8a'])!;
    expect(apk.url.pathSegments.last, names.last);
    expect(apk.sha256, 'a' * 64);
    expect(ApkAsset.select(assets.take(2).toList(), ['arm64-v8a']), isNull);
  });
  test('拒绝降级和跨域重定向，摘要失败清理临时文件', () async {
    final cache = await Directory.systemTemp.createTemp();
    addTearDown(() => cache.delete(recursive: true));
    for (final to in [
      'http://github.com/x',
      'https://github.com.evil.example/x',
      '',
    ]) {
      var calls = 0;
      final task = ApkUpdateDownloader(
        client: MockClient((r) async {
          calls++;
          return to.isEmpty
              ? http.Response('abc', 200)
              : http.Response('', 302, headers: {'location': to});
        }),
      );
      await expectLater(
        task.download(
          asset: ApkAsset(Uri.parse('https://github.com/x'), 3, '0' * 64),
          cache: cache,
          version: ReleaseVersion.tryParse('1.2.3')!,
          progress: (_, _) {},
        ),
        throwsA(isA<HttpException>()),
      );
      expect(calls, 1);
      expect(
        Directory('${cache.path}/apk-updates')
            .listSync()
            .where((f) => f.path.endsWith('.part')),
        isEmpty,
      );
    }
  });
  test(
    'accepts a newer stable GitHub release and builds its canonical page',
    () async {
      late http.Request request;
      final checker = GitHubReleaseUpdateChecker(
        client: MockClient((value) async {
          request = value;
          return _releaseResponse(
            tag: 'v0.2.0',
            htmlUrl: 'https://bad.example',
          );
        }),
      );

      final result = await checker.check(currentVersion: '0.1.1');

      expect(result.status, ReleaseUpdateStatus.updateAvailable);
      expect(result.currentVersion.toString(), '0.1.1');
      expect(result.latestVersion.toString(), '0.2.0');
      expect(
        result.releasePage,
        Uri.parse('https://github.com/qianqi32/CovePlayer/releases/tag/v0.2.0'),
      );
      expect(request.url, GitHubReleaseUpdateChecker.latestReleaseEndpoint);
      expect(request.method, 'GET');
      expect(request.followRedirects, isFalse);
      expect(request.maxRedirects, 0);
      expect(request.headers['Accept'], 'application/vnd.github+json');
      expect(request.headers['User-Agent'], 'CovePlayer/0.1');
    },
  );

  test(
    'does not offer an update for the same or an older stable release',
    () async {
      final checker = GitHubReleaseUpdateChecker(
        client: MockClient((_) async => _releaseResponse(tag: 'v1.2.3')),
      );

      final result = await checker.check(currentVersion: '1.2.3');

      expect(result.status, ReleaseUpdateStatus.upToDate);
      expect(result.hasUpdate, isFalse);
      expect(result.releasePage, isNull);
    },
  );

  test(
    'rejects pre-release, draft, malformed and untrusted release tags',
    () async {
      for (final payload in <Map<String, Object?>>[
        {'tag_name': 'v1.2.4-beta', 'draft': false, 'prerelease': false},
        {'tag_name': 'v1.2.4', 'draft': true, 'prerelease': false},
        {'tag_name': 'v1.2.4', 'draft': false, 'prerelease': true},
        {
          'tag_name': 'https://bad.example/v1.2.4',
          'draft': false,
          'prerelease': false,
        },
        {'tag_name': 'v01.2.4', 'draft': false, 'prerelease': false},
      ]) {
        final checker = GitHubReleaseUpdateChecker(
          client: MockClient(
            (_) async => http.Response(jsonEncode(payload), 200),
          ),
        );

        final result = await checker.check(currentVersion: '1.2.3');

        expect(
          result.status,
          ReleaseUpdateStatus.unavailable,
          reason: '$payload',
        );
      }
    },
  );

  test('treats invalid current versions, failed requests and non-200 responses as non-updates', () async {
    final invalidCurrent = await GitHubReleaseUpdateChecker(
      client: MockClient((_) async => _releaseResponse(tag: 'v1.2.4')),
    ).check(currentVersion: '1.2.3-beta');
    expect(invalidCurrent.status, ReleaseUpdateStatus.invalidCurrentVersion);

    final unavailable = await GitHubReleaseUpdateChecker(
      client: MockClient((_) async => throw http.ClientException('offline')),
    ).check(currentVersion: '1.2.3');
    expect(unavailable.status, ReleaseUpdateStatus.unavailable);

    final nonSuccess = await GitHubReleaseUpdateChecker(
      client: MockClient((_) async => http.Response('', 302)),
    ).check(currentVersion: '1.2.3');
    expect(nonSuccess.status, ReleaseUpdateStatus.unavailable);
  });
}

http.Response _releaseResponse({required String tag, String? htmlUrl}) =>
    http.Response(
      jsonEncode({
        'tag_name': tag,
        'draft': false,
        'prerelease': false,
        'html_url': htmlUrl,
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
