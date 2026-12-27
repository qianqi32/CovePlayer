import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../library/local_media_page.dart';
import '../library/local_media_source.dart';
import '../scraped_library/scraped_add_library_sheet.dart';
import '../scraped_library/scraped_ui.dart';
import 'wifi_transfer_server.dart';

Future<void> openWifiTransfer(
  BuildContext context,
  AppPreferences preferences,
) => openScrapedPage<void>(context, preferences, WifiTransferPage(preferences));

class WifiTransferPage extends StatefulWidget {
  const WifiTransferPage(this.preferences, {super.key});
  final AppPreferences preferences;
  @override
  State<WifiTransferPage> createState() => _WifiState();
}

class _WifiState extends State<WifiTransferPage> {
  WifiTransferServer? server;
  String? error;
  bool copied = false;
  bool scanning = false;
  List<ScrapedLibraryConfig> libraries = [];
  String get videoRoot => '${server!.root.path}${Platform.pathSeparator}视频';
  @override
  void initState() {
    super.initState();
    start();
    ScrapedLibraryStore.revision.addListener(refresh);
  }

  @override
  void dispose() {
    ScrapedLibraryStore.revision.removeListener(refresh);
    final current = server;
    if (current != null) {
      unawaited(current.stop().whenComplete(current.dispose));
    }
    super.dispose();
  }

  Future<void> start() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final current = WifiTransferServer(
        Directory('${docs.path}${Platform.pathSeparator}CovePlayer'),
      );
      await current.start();
      if (!mounted) {
        await current.stop();
        current.dispose();
        return;
      }
      setState(() => server = current);
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> refresh() async {
    if (server == null) return;
    try {
      final store = await ScrapedLibraryStore.open();
      final all = await store.libraries();
      String normalize(String s) =>
          s.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');
      final target = normalize(videoRoot);
      final matches = all.where((c) {
        if (c.sourceKind != ScrapedSourceKind.local) return false;
        final path = normalize(
          c.sourceRoot == null ? c.rootPath : '${c.sourceRoot}/${c.rootPath}',
        );
        return path == target || c.recursive && target.startsWith('$path/');
      }).toList();
      if (mounted) setState(() => libraries = matches);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> scan() async {
    setState(() => scanning = true);
    for (final library in libraries) {
      final job = ScrapedLibraryScanner.of(library.id);
      await job.start(library, widget.preferences);
      if (!mounted) return;
      if (job.error.isNotEmpty) error = job.error;
    }
    if (mounted) setState(() => scanning = false);
  }

  @override
  Widget build(BuildContext context) {
    final current = server;
    return CoveCupertinoPage(
      title: 'Wi-Fi 传输',
      role: CoveCupertinoPageRole.standard,
      children: [
        if (error != null) LibraryNotice(error!),
        if (current == null && error == null)
          const CupertinoActivityIndicator(),
        if (current != null)
          ListenableBuilder(
            listenable: current,
            builder: (context, _) {
              if (!current.active) return const LibraryNotice('已停止传输');
              final url = current.url.toString();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: QrImageView(
                        data: current.url
                            .replace(fragment: current.code)
                            .toString(),
                        backgroundColor: CupertinoColors.white,
                        size: 194,
                        padding: const EdgeInsets.all(14),
                      ),
                    ),
                  ),
                  const LibraryNotice('用同一局域网内的设备扫码，或在浏览器输入地址和配对码。'),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: '$url\n配对码 ${current.code}'),
                      );
                      if (mounted) setState(() => copied = true);
                    },
                    child: Column(
                      children: [
                        Text(url),
                        Text('配对码 ${current.code} · ${copied ? '已复制' : '复制'}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CoveCupertinoFormSection(
                    title: '允许接收',
                    children: [
                      for (final type in UploadType.values)
                        LibrarySwitch(
                          type.label,
                          current.allowed.contains(type),
                          (v) => setState(() {
                            if (v) {
                              current.allowed.add(type);
                            } else {
                              current.allowed.remove(type);
                            }
                          }),
                        ),
                    ],
                  ),
                  LibraryNotice('保存位置 · ${current.root.path}'),
                  if (current.received.isNotEmpty) ...[
                    CupertinoButton(
                      onPressed: () => openScrapedPage<void>(
                        context,
                        widget.preferences,
                        LocalMediaPage(
                          preferences: widget.preferences,
                          initialRoot: current.root,
                          rememberInitialRoot: false,
                        ),
                      ),
                      child: const Text('浏览已接收文件'),
                    ),
                    CoveCupertinoFormSection(
                      title: '本次接收',
                      children: [
                        for (final file in current.received.reversed)
                          CupertinoListTile(
                            title: Text(file.name),
                            subtitle: Text(
                              '${file.type.label} · ${file.size < 1024 ? '${file.size} B' : '${(file.size / 1048576).toStringAsFixed(2)} MB'}',
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (current.received.any((f) => f.type == UploadType.video))
                    CupertinoButton(
                      onPressed: scanning
                          ? null
                          : libraries.isEmpty
                          ? () => addScrapedLibrary(
                              context,
                              widget.preferences,
                              LocalMediaSource(
                                root: Directory(videoRoot),
                                name: 'Wi-Fi 接收的视频',
                                sourceId: 'local-session',
                              ),
                            )
                          : scan,
                      child: Text(
                        libraries.isEmpty
                            ? '将接收目录加入媒体库'
                            : scanning
                            ? '扫描中…'
                            : '扫描新增影片',
                      ),
                    ),
                  CupertinoButton(
                    onPressed: () async {
                      await current.stop();
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text(
                      '停止传输',
                      style: TextStyle(color: CupertinoColors.systemRed),
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}
