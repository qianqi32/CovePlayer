import 'dart:io';

import 'package:crypto/crypto.dart';

import 'apk_update_downloader.dart';
import 'release_update_checker.dart';

class WindowsUpdateDownloader extends UpdateDownloader {
  WindowsUpdateDownloader({super.client});
  static bool _busy = false;

  Future<bool> _verified(File file, WindowsAsset asset) async =>
      await file.length() == asset.size &&
      (await sha256.bind(file.openRead()).single).toString() == asset.sha256;

  Future<File> download({
    required WindowsAsset asset,
    required Directory cache,
    required void Function(int, int) progress,
  }) async {
    if (_busy) {
      close();
      throw const HttpException('已有下载任务');
    }
    _busy = true;
    try {
      final root = Directory('${cache.path}/windows-updates');
      await root.create(recursive: true);
      final target = File('${root.path}/${asset.fileName}');
      if (await target.exists()) {
        if (await _verified(target, asset)) {
          checkCancelled();
          return target;
        }
        await target.delete();
      }
      final part = File('${target.path}.part');
      var offset = await part.exists() ? await part.length() : 0;
      if (offset > asset.size) {
        await part.delete();
        offset = 0;
      }
      if (offset < asset.size) await transfer(part, asset, offset, progress);
      checkCancelled();
      if (!await _verified(part, asset)) {
        await part.delete();
        throw const HttpException('更新包完整性校验失败');
      }
      checkCancelled();
      return await part.rename(target.path);
    } finally {
      close();
      _busy = false;
    }
  }

  static Future<void> open(File file, WindowsAsset asset) async {
    final path = file.absolute.path.replaceAll('/', Platform.pathSeparator);
    if (asset.portable) {
      await Process.start('explorer.exe', [
        '/select,',
        path,
      ], mode: ProcessStartMode.detached);
    } else {
      await Process.start(path, [], mode: ProcessStartMode.detached);
    }
  }
}
