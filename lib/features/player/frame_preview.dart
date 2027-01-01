import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_feedback.dart';
import '../../player/media3_video.dart';

Future<Uri> saveDesktopFrame(Uint8List data, String name) async {
  final folder =
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final path = '${folder.path}/$name';
  await XFile.fromData(data, mimeType: 'image/png', name: name).saveTo(path);
  return Uri.file(path, windows: true);
}

void showFramePreview(BuildContext context, Uint8List data, Uri uri) {
  final overlay = Overlay.of(context);
  final route = ModalRoute.of(context);
  late final OverlayEntry entry;
  late final Timer timer;
  void dismiss() {
    timer.cancel();
    entry.remove();
    entry.dispose();
  }

  Future<void> open(bool secondary) async {
    dismiss();
    try {
      if (uri.scheme == 'content') {
        await Media3Video.control.invokeMethod<void>('frameAction', {
          'uri': uri.toString(),
          'share': secondary,
        });
      } else if (!await launchUrl(secondary ? uri.resolve('.') : uri)) {
        throw StateError('无法打开截图');
      }
    } on Object {
      if (context.mounted) showCoveFeedback(context, '无法打开截图');
    }
  }

  entry = OverlayEntry(
    builder: (_) => Positioned(
      right: 20,
      bottom: 104,
      child: Material(
        color: const Color(0xE6202124),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(
                  data,
                  width: 96,
                  height: 54,
                  cacheWidth: 240,
                  fit: BoxFit.cover,
                ),
              ),
              TextButton(
                onPressed: () => open(false),
                child: const Text('打开', style: TextStyle(color: Colors.white)),
              ),
              TextButton(
                onPressed: () => open(true),
                child: Text(
                  uri.scheme == 'content' ? '分享' : '定位',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  final clock = Stopwatch()..start();
  timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
    if (!context.mounted ||
        route?.isCurrent == false ||
        clock.elapsed >= const Duration(seconds: 5)) {
      dismiss();
    }
  });
}
