import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../network/cove_http_client.dart';
import '../storage/app_data_directory.dart';
import 'release_update_checker.dart';

const apkChannel = MethodChannel('com.coveplayer.app/apk_update');
Future<Map> deviceInfo() async =>
    await apkChannel.invokeMapMethod('getDeviceInfo') ?? {};
Future<GitHubReleaseUpdateChecker> updateCheckerFor(
  UpdateChannel channel,
) async {
  List<String> abis = [];
  if (Platform.isAndroid) {
    try {
      abis = List<String>.from((await deviceInfo())['supportedAbis']);
    } on PlatformException {
      abis = [];
    }
  }
  return GitHubReleaseUpdateChecker(
    channel: channel,
    supportedAbis: abis,
    windowsPortable: Platform.isWindows
        ? AppDataDirectory.shared.portableRequested
        : null,
  );
}

abstract class UpdateDownloader {
  UpdateDownloader({http.Client? client})
    : _client =
          client ??
          CoveNetworkSecurity.createClient(
            service: CoveNetworkService.updates,
            allowInvalidCertificates: false,
          );
  final http.Client _client;
  void close() => _client.close();
  final _abort = Completer<void>();
  void cancel() {
    if (!_abort.isCompleted) _abort.complete();
    _client.close();
  }

  void checkCancelled() {
    if (_abort.isCompleted) throw const HttpException('已取消');
  }

  static bool allowed(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      const {
        'github.com',
        'objects.githubusercontent.com',
        'release-assets.githubusercontent.com',
        'codeload.github.com',
      }.contains(uri.host);
  Future<http.StreamedResponse> _open(Uri url, int offset) async {
    for (var i = 0; i <= 5; i++) {
      checkCancelled();
      if (!allowed(url)) throw const HttpException('下载地址不受信任');
      final request = http.AbortableRequest(
        'GET',
        url,
        abortTrigger: _abort.future,
      )..followRedirects = false;
      if (offset > 0) request.headers['Range'] = 'bytes=$offset-';
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (const [200, 206, 416].contains(response.statusCode)) return response;
      await response.stream.listen(null).cancel();
      final location = response.headers['location'];
      if (![301, 302, 303, 307, 308].contains(response.statusCode) ||
          location == null) {
        throw HttpException('下载失败 HTTP ${response.statusCode}');
      }
      url = url.resolve(location);
    }
    throw const HttpException('重定向次数过多');
  }

  Future<void> transfer(
    File part,
    ReleaseAsset asset,
    int offset,
    void Function(int, int) progress,
  ) async {
    var response = await _open(asset.url, offset);
    if (response.statusCode == 416 && offset > 0) {
      await response.stream.listen(null).cancel();
      await part.delete();
      offset = 0;
      response = await _open(asset.url, 0);
    }
    if (response.statusCode == 200) {
      offset = 0;
    } else if (response.statusCode != 206 ||
        offset == 0 ||
        response.headers['content-range'] !=
            'bytes $offset-${asset.size - 1}/${asset.size}') {
      await response.stream.listen(null).cancel();
      throw const HttpException('安装包续传范围无效');
    }
    if (response.contentLength != null &&
        response.contentLength != asset.size - offset) {
      await response.stream.listen(null).cancel();
      if (response.contentLength! > asset.size - offset &&
          await part.exists()) {
        await part.delete();
      }
      throw const HttpException('安装包长度不符');
    }
    var received = offset, last = offset;
    if (offset > 0) progress(offset, asset.size);
    final clock = Stopwatch()..start();
    final sink = await part.open(
      mode: offset > 0 ? FileMode.append : FileMode.write,
    );
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 45),
      )) {
        checkCancelled();
        received += chunk.length;
        if (received > asset.size) throw const HttpException('安装包超出预期大小');
        await sink.writeFrom(chunk);
        if (received - last >= 128 * 1024 ||
            clock.elapsedMilliseconds >= 100 ||
            received == asset.size) {
          progress(received, asset.size);
          last = received;
          clock.reset();
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
      if (received > asset.size) await part.delete();
    }
    checkCancelled();
    if (received != asset.size) throw const HttpException('下载中断，可继续下载');
  }
}

class ApkUpdateDownloader extends UpdateDownloader {
  ApkUpdateDownloader({super.client});
  static const maxApkBytes = 200 * 1024 * 1024;
  static bool _busy = false;

  Future<String> download({
    required ApkAsset asset,
    required Directory cache,
    required ReleaseVersion version,
    required void Function(int, int) progress,
  }) async {
    if (_busy) throw const HttpException('已有下载任务');
    _busy = true;
    final root = Directory('${cache.path}/apk-updates');
    final part = File('${root.path}/v$version.part');
    try {
      if (asset.size <= 0 || asset.size > maxApkBytes) {
        throw const HttpException('安装包大小超出限制');
      }
      await root.create(recursive: true);
      final marker = File('${root.path}/source');
      final source = asset.url.toString();
      final same =
          await marker.exists() && await marker.readAsString() == source;
      String? cached;
      await for (final file in root.list(followLinks: false)) {
        if (file is! File || file.uri.pathSegments.last == 'source') continue;
        if (file.uri.pathSegments.last == part.uri.pathSegments.last &&
            (same || !await marker.exists() && asset.sha256 != null) &&
            await file.length() <= asset.size) {
          continue;
        }
        final name = file.uri.pathSegments.last;
        if (RegExp(r'^[a-f0-9]{64}\.apk$').hasMatch(name) &&
            (asset.sha256 != null ? name == '${asset.sha256!}.apk' : same) &&
            await file.length() == asset.size &&
            (await sha256.bind(file.openRead()).first).toString() ==
                name.substring(0, 64)) {
          cached = name;
        } else {
          await file.delete();
        }
      }
      checkCancelled();
      if (cached != null) {
        try {
          await apkChannel.invokeMethod('verifyApk', {'fileName': cached});
        } catch (_) {
          await File('${root.path}/$cached').delete();
          rethrow;
        }
        return cached;
      }
      final offset = await part.exists() ? await part.length() : 0;
      if (!UpdateDownloader.allowed(asset.url)) {
        throw const HttpException('下载地址不受信任');
      }
      await marker.writeAsString(source);
      if (offset < asset.size) await transfer(part, asset, offset, progress);
      checkCancelled();
      final digest = await sha256.bind(part.openRead()).single;
      if (await part.length() != asset.size ||
          asset.sha256 != null && digest.toString() != asset.sha256) {
        await part.delete();
        await marker.delete();
        throw const HttpException('安装包完整性校验失败');
      }
      checkCancelled();
      final name = '$digest.apk';
      final apk = await part.rename('${root.path}/$name');
      try {
        await apkChannel.invokeMethod('verifyApk', {'fileName': name});
      } catch (_) {
        await apk.delete();
        rethrow;
      }
      checkCancelled();
      return name;
    } finally {
      close();
      _busy = false;
    }
  }
}
