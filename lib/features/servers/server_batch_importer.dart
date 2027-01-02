import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show ZipDirectory, ZipFileHeader, InputMemoryStream, getCrc32;

import 'batch_server_import.dart';
import 'external_backup_crypto.dart';
import 'external_backup_decoders.dart';

class ServerBatchImporter {
  static const limit = 4 * 1024 * 1024;
  static Future<List<BatchServerParseResult>> decode(
    Uint8List input, {
    Map<BackupFormat, BackupRule> rules = const {},
    String fileName = '',
  }) async {
    if (input.isEmpty || input.length > limit) {
      throw const FormatException('文件为空或超过 4 MiB');
    }
    var budget = limit;
    final results = <BatchServerParseResult>[];
    Future<void> read(
      Uint8List bytes, {
      ZLibDecoder? decoder,
      ZipFileHeader? header,
      bool rodel = false,
    }) async {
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
      final text = utf8.decode(bytes);
      if (rodel) {
        final entries = await decodeRodelConfig(
          text,
          rules[BackupFormat.rodel],
        );
        if (!entries.any(
          (e) => e is Map && e['Type'] == 3 && e.containsKey('DetailJson'),
        )) {
          throw const FormatException('小幻影视备份中没有 Emby 连接器');
        }
        await decodeExternalBackup(entries, results, rules);
      } else {
        await decodeExternalBackup(jsonDecode(text), results, rules);
      }
    }

    if (fileName.toLowerCase().endsWith('.rpb') && input[0] != 0x50) {
      throw const FormatException('无效的 RPB 文件');
    }
    if (input[0] == 0x50) {
      final zip = ZipDirectory()..read(InputMemoryStream(input));
      if (zip.fileHeaders.length > 64) throw const FormatException('文件数量过多');
      final rodel =
          fileName.toLowerCase().endsWith('.rpb') ||
          zip.fileHeaders.any(
                (e) => e.filename.toLowerCase() == 'config.json',
              ) &&
              zip.fileHeaders.any(
                (e) => const {
                  'history.json',
                  'materials.json',
                  'subtitlelinks.json',
                }.contains(e.filename.toLowerCase()),
              );
      final entries = rodel
          ? zip.fileHeaders
                .where((e) => e.filename.toLowerCase() == 'config.json')
                .toList()
          : zip.fileHeaders;
      if (rodel && entries.length != 1) {
        throw const FormatException('RPB 配置不唯一或缺失');
      }
      for (final entry in entries) {
        if (!RegExp(
          r'\.(json|lpbak)$',
          caseSensitive: false,
        ).hasMatch(entry.filename)) {
          continue;
        }
        if (entry.filename.split('/').length > 6 ||
            entry.uncompressedSize > budget ||
            entry.generalPurposeBitFlag.isOdd ||
            !{0, 8}.contains(entry.compressionMethod)) {
          throw const FormatException('不支持的压缩内容');
        }
        await read(
          entry.file!.getRawContent(),
          decoder: entry.compressionMethod == 8 ? ZLibDecoder(raw: true) : null,
          header: entry,
          rodel: rodel,
        );
      }
    } else {
      await read(input, decoder: input[0] == 0x1f ? gzip.decoder : null);
    }
    if (results.isEmpty) throw const FormatException('未识别服务器配置');
    return results;
  }
}
