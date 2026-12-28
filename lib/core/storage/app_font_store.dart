import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import 'app_data_directory.dart';

abstract final class AppFontStore {
  static Future<String> import(XFile file) async {
    final ext = file.name.split('.').last.toLowerCase();
    if (!const {'ttf', 'otf', 'ttc'}.contains(ext) ||
        await file.length() > 64 * 1024 * 1024) {
      throw const FormatException('请选择 64 MB 以内的 TTF、OTF 或 TTC 字体');
    }
    final root = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = await Directory('${root.path}/app_fonts')
        .create(recursive: true);
    final path =
        '${directory.path}/ui-${DateTime.now().microsecondsSinceEpoch}.$ext';
    await file.saveTo(path);
    try {
      await AppFontRuntime.load(path);
    } on Object {
      try {
        await File(path).delete();
      } on Object {
        // Ignore cleanup failure for invalid imported font.
      }
      rethrow;
    }
    return path;
  }
}

abstract final class AppFontRuntime {
  static bool loaded(String path) => path == _loadedPath;
  static String get family => _family;
  static String _family = 'Cove Custom App';
  static int _nextFamily = 0;
  static int _loadGeneration = 0;
  static String? _loadedPath;

  static Future<void> load(String path) async {
    final generation = ++_loadGeneration;
    if (path.isEmpty || _loadedPath == path) return;
    final bytes = await File(path).readAsBytes();
    if (bytes.length < 12 ||
        !const {
          0x10000,
          0x4f54544f,
          0x74746366,
          0x74727565,
        }.contains(ByteData.sublistView(bytes).getUint32(0))) {
      throw const FormatException('字体文件损坏');
    }
    final nextFamily = 'Cove Custom App ${++_nextFamily}';
    final loader = FontLoader(nextFamily)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
    if (generation != _loadGeneration) return;
    _loadedPath = path;
    _family = nextFamily;
  }

  static void restore(String path, String family) {
    _loadGeneration++;
    _loadedPath = path.isEmpty ? null : path;
    _family = family;
  }
}
