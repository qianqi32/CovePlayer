import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show ZipDirectory, ZipFileHeader, InputMemoryStream, getCrc32;

import 'batch_server_import.dart';
import 'server.dart';

class ServerBatchImporter {
  static const limit = 4 * 1024 * 1024;
  static Future<List<BatchServerParseResult>> decode(Uint8List input) async {
    if (input.isEmpty || input.length > limit) {
      throw const FormatException('文件为空或超过 4 MiB');
    }
    var budget = limit;
    final results = <BatchServerParseResult>[];
    Future<void> read(
      Uint8List bytes, {
      ZLibDecoder? decoder,
      ZipFileHeader? header,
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
      _collect(jsonDecode(utf8.decode(bytes)), 0, results);
    }

    if (input[0] == 0x50) {
      final zip = ZipDirectory()..read(InputMemoryStream(input));
      if (zip.fileHeaders.length > 64) throw const FormatException('文件数量过多');
      for (final entry in zip.fileHeaders) {
        if (!entry.filename.toLowerCase().endsWith('.json')) continue;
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
        );
      }
    } else {
      await read(input, decoder: input[0] == 0x1f ? gzip.decoder : null);
    }
    if (results.isEmpty) throw const FormatException('未识别服务器配置');
    return results;
  }

  static void _collect(
    Object? node,
    int depth,
    List<BatchServerParseResult> results,
  ) {
    if (depth > 10 || results.length >= 100) {
      throw const FormatException('配置层级或条目过多');
    }
    if (node is List) {
      for (final entry in node) {
        _collect(entry, depth + 1, results);
      }
      return;
    }
    if (node is! Map) return;
    final fields = {
      for (final e in node.entries)
        e.key.toString().toLowerCase().replaceAll('_', ''): e.value,
    };
    String? pick(List<String> keys) {
      for (final key in keys) {
        final v = fields[key];
        if (v is String && v.isNotEmpty) return v;
      }
      return null;
    }

    final user = pick(['username', 'user', 'account', 'loginname']);
    final url = pick([
      'serverurl',
      'baseurl',
      'address',
      'url',
      'host',
      'hostname',
      'serveraddress',
      'server',
    ]);
    final urls = <String>{};
    void add(String link) {
      final secure =
          fields['https'] == true ||
          fields['ssl'] == true ||
          fields['usessl'] == true ||
          fields['protocol'] == 'https';
      final route = serverImportUrl(
        link.contains('://') ? link : '${secure ? "https" : "http"}://$link',
        port: fields['port']?.toString(),
        path: pick(['path', 'basepath']),
      );
      if (route != null) urls.add(route);
    }

    if (url != null) add(url);
    for (final key in [
      'routes',
      'lines',
      'addresses',
      'urls',
      'serverurls',
      'connections',
      'domains',
    ]) {
      final entries = fields[key];
      if (entries is! List) continue;
      for (final entry in entries) {
        final address = entry is Map
            ? entry['url'] ?? entry['address'] ?? entry['host']
            : entry;
        if (address is String) add(address);
      }
    }
    if (urls.isNotEmpty && user != null) {
      final kind = pick(['type', 'servertype', 'kind'])?.toLowerCase();
      results.add(
        BatchServerParseResult(
          draft: BatchServerDraft(
            line: results.length + 1,
            url: urls.first,
            username: user,
            password: pick(['password', 'passwd', 'pwd']) ?? '',
            kind: kind == 'jellyfin' ? ServerKind.jellyfin : ServerKind.emby,
            routes: urls.skip(1).toList(),
          ),
        ),
      );
      return;
    }
    for (final child in fields.values) {
      if (child is Map || child is List) _collect(child, depth + 1, results);
    }
  }
}
