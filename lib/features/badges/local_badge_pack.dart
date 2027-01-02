import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show ZipDirectory, ZipFileHeader, InputMemoryStream, getCrc32;

import 'badge_catalog.dart';

const badgeBudget = 4 * 1024 * 1024;

Future<BadgePack> parseLocalBadgePack((String, Uint8List) input) async {
  final (name, inputBytes) = input;
  if (inputBytes.isEmpty || inputBytes.length > badgeBudget) {
    throw const FormatException('徽章包不能超过 4 MiB');
  }
  final files = <String, Uint8List>{};
  var budget = badgeBudget;
  Future<Uint8List> decode(
    Uint8List bytes,
    ZipFileHeader? header,
    ZLibDecoder? decoder,
  ) async {
    final data = BytesBuilder(copy: false);
    if (decoder != null) {
      // 将输入分片，按实际输出计费，不能信任 ZIP 目录中的解压大小。
      final stream = Stream<List<int>>.fromIterable([
        for (var i = 0; i < bytes.length; i += 1024)
          Uint8List.sublistView(bytes, i, (i + 1024).clamp(0, bytes.length)),
      ]);
      await for (final piece in decoder.bind(stream)) {
        if (data.length + piece.length > budget) {
          throw const FormatException('解压数据过大');
        }
        data.add(piece);
      }
      bytes = data.takeBytes();
    }
    budget -= bytes.length;
    if (budget < 0 ||
        header != null &&
            (bytes.length != header.uncompressedSize ||
                getCrc32(bytes) != header.crc32)) {
      throw const FormatException('无效压缩文件');
    }
    return bytes;
  }

  if (name.toLowerCase().endsWith('.zip')) {
    final zip = ZipDirectory()..read(InputMemoryStream(inputBytes));
    if (zip.fileHeaders.length > 64) throw const FormatException('压缩包文件过多');
    for (final entry in zip.fileHeaders) {
      final path = entry.filename;
      if (path.startsWith('/') ||
          path.contains('\\') ||
          path.contains(':') ||
          path.split('/').contains('..') ||
          files.containsKey(path)) {
        throw const FormatException('徽章包路径无效');
      }
      if (!RegExp(
        r'\.(json|svg|png|webp|jpe?g)$',
        caseSensitive: false,
      ).hasMatch(path)) {
        continue;
      }
      if (entry.uncompressedSize > budget ||
          entry.generalPurposeBitFlag.isOdd ||
          !{0, 8}.contains(entry.compressionMethod)) {
        throw const FormatException('不支持的压缩内容');
      }
      files[path] = await decode(
        entry.file!.getRawContent(),
        entry,
        entry.compressionMethod == 8 ? ZLibDecoder(raw: true) : null,
      );
    }
  } else {
    files[name] = inputBytes;
  }
  final json = files.keys
      .where((p) => p.toLowerCase().endsWith('.json'))
      .toList();
  if (json.length != 1) throw const FormatException('请提供一份 JSON 规则');
  final path = json.single;
  final root = utf8.decode(files.remove(path)!);
  final value = jsonDecode(root.replaceFirst('\uFEFF', ''));
  final map = value is Map ? value : {'groups': value};
  final prefix = path.substring(0, path.lastIndexOf('/') + 1);
  map['_localIcons'] = {
    for (final e in files.entries)
      if (e.key.startsWith(prefix))
        e.key.substring(prefix.length): base64Encode(e.value),
  };
  final pack = BadgePack.parse((
    'local://badge/${DateTime.now().microsecondsSinceEpoch}/${Uri.encodeComponent(name)}',
    jsonEncode(map),
  ));
  if (pack.count == 0) throw const FormatException('没有有效的规则');
  return pack;
}
