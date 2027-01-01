import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

enum AiModelKind { whisper, rife }

class AiModelSpec {
  const AiModelSpec({
    required this.id,
    required this.kind,
    required this.label,
    required this.sha256,
  });
  final String id;
  final AiModelKind kind;
  final String label;
  final String sha256;
}

class AiModelManager {
  AiModelManager._();
  static final shared = AiModelManager._();
  static const catalog = <AiModelSpec>[
    AiModelSpec(
      id: 'whisper-tiny-ggml',
      kind: AiModelKind.whisper,
      label: 'Whisper tiny（多语言）',
      sha256: '',
    ),
    AiModelSpec(
      id: 'whisper-base-ggml',
      kind: AiModelKind.whisper,
      label: 'Whisper base（多语言）',
      sha256: '',
    ),
    AiModelSpec(
      id: 'rife-v4.6',
      kind: AiModelKind.rife,
      label: 'RIFE v4.6',
      sha256: '',
    ),
  ];
  Future<Directory> _directory() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}models');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> fileOf(AiModelSpec spec) async => File(
    '${(await _directory()).path}${Platform.pathSeparator}${spec.id}.model',
  );
  Future<bool> exists(AiModelSpec spec) async => (await fileOf(spec)).exists();
  Future<File> importFile(AiModelSpec spec, XFile source) async {
    final target = await fileOf(spec);
    final temp = File('${target.path}.part');
    await temp.writeAsBytes(await source.readAsBytes(), flush: true);
    await _verify(temp, spec);
    return temp.rename(target.path);
  }

  Future<File> download(
    AiModelSpec spec,
    Uri url, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final target = await fileOf(spec);
    final part = File('${target.path}.part');
    final client = HttpClient();
    try {
      var offset = await part.exists() ? await part.length() : 0;
      final request = await client.getUrl(url);
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final response = await request.close();
      if (offset > 0 && response.statusCode != HttpStatus.partialContent) {
        offset = 0;
        await part.writeAsBytes(const []);
      }
      final sink = part.openWrite(
        mode: offset == 0 ? FileMode.write : FileMode.append,
      );
      var received = offset;
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(
          received,
          response.contentLength > 0 ? offset + response.contentLength : null,
        );
      }
      await sink.close();
      await _verify(part, spec);
      return await part.rename(target.path);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> delete(AiModelSpec spec) async {
    final file = await fileOf(spec);
    if (await file.exists()) await file.delete();
  }

  Future<void> _verify(File file, AiModelSpec spec) async {
    if (spec.sha256.isEmpty) return;
    final digest = await sha256.bind(file.openRead()).first;
    if (digest.toString().toLowerCase() != spec.sha256.toLowerCase()) {
      await file.delete();
      throw const FormatException('模型校验失败');
    }
  }
}
