import 'package:crypto/crypto.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/storage/app_data_directory.dart';
import '../core/domain/anime4k_policy.dart';

Future<String> materializeMirrorShader() async {
  final root = await AppDataDirectory.shared.applicationSupportDirectory();
  final file = File('${root.path}/Cove_HFlip.glsl');
  final code = await rootBundle.loadString('assets/shaders/Cove_HFlip.glsl');
  if (!await file.exists() || await file.readAsString() != code) {
    await file.writeAsString(code,flush:true);
  }
  return file.path;
}

Future<File> materializeAnime4kShader(Anime4kShaderAsset asset) async {
  final support = await AppDataDirectory.shared.applicationSupportDirectory();
  final directory = Directory(
    '${support.path}${Platform.pathSeparator}anime4k',
  );
  await directory.create(recursive: true);
  final file = File(
    '${directory.path}${Platform.pathSeparator}${asset.fileName}',
  );
  final bundleData = await rootBundle.load(asset.assetPath);
  final content = bundleData.buffer.asUint8List(
    bundleData.offsetInBytes,
    bundleData.lengthInBytes,
  );
  if (asset == Anime4kShaderAsset.fsr1 &&
      sha256.convert(content).toString().toUpperCase() != asset.sha256) {
    throw const FormatException('FSR1 着色器资源校验失败');
  }
  if (!await file.exists() || !listEquals(await file.readAsBytes(), content)) {
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsBytes(content, flush: true);
      await temporary.rename(file.path);
    } on Object {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }
  return file;
}
