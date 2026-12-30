import 'dart:async';

import '../library/android_document_tree_source.dart';
import '../library/local_media_source.dart';
import '../library/media_source.dart';
import '../library/smb_media_source_io.dart';
import '../library/webdav_media_source.dart';
import 'scraped_library_pages.dart';
import 'scraped_ui.dart';

bool canScrape(MediaSource source) =>
    source is LocalMediaSource ||
    source is AndroidDocumentTreeSource ||
    source is SmbMediaSource ||
    source is WebDavMediaSource;
Future<void> addScrapedLibrary(
  BuildContext context,
  AppPreferences prefs,
  MediaSource source, {
  MediaResourceRef? folder,
  String? name,
}) async {
  final root = switch (source) {
    LocalMediaSource s => s.rootPath,
    AndroidDocumentTreeSource s => s.treeUri,
    SmbMediaSource s => s.connection.normalizedSmbRoot,
    WebDavMediaSource s => s.connection.webDavRoot.toString(),
    _ => throw UnsupportedError('媒体源暂不支持'),
  };
  final kind = source is SmbMediaSource
      ? ScrapedSourceKind.smb
      : source is WebDavMediaSource
      ? ScrapedSourceKind.webdav
      : ScrapedSourceKind.local;
  final label =
      name ??
      folder?.resourceId.split('/').where((s) => s.isNotEmpty).lastOrNull ??
      (source is AndroidDocumentTreeSource && source.mediaStoreView == null
          ? Uri.decodeComponent(root.split('/').last).split(RegExp('[:/]')).last
          : source.descriptor.name);
  final config = ScrapedLibraryConfig(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    name: label,
    sourceKind: kind,
    rootPath:
        folder?.resourceId ?? (kind == ScrapedSourceKind.local ? '' : root),
    sourceRoot: root,
    rootName: label,
    connectionId: switch (source) {
      SmbMediaSource s => s.connection.id,
      WebDavMediaSource s => s.connection.id,
      _ => null,
    },
  );
  final store = await ScrapedLibraryStore.open();
  final pending = (await store.libraries())
      .where(
        (v) =>
            v.sourceRoot == '' &&
            v.sourceKind == kind &&
            (v.name == label || v.rootName == label),
      )
      .toList();
  if (!context.mounted) return;
  final selected = pending.length == 1
      ? ScrapedLibraryConfig.fromJson({
          ...pending.single.toJson(),
          'sourceRoot': root,
          'rootPath': config.rootPath,
          'connectionId': config.connectionId,
        })
      : config;
  final saved = await openScrapedPage<ScrapedLibraryConfig>(
    context,
    prefs,
    ScrapedAddLibrarySheet(selected, prefs),
  );
  if (context.mounted && saved != null) {
    await openScrapedPage<void>(
      context,
      prefs,
      ScrapedLibraryPage(saved, prefs, scanOnOpen: false),
    );
  }
}

class ScrapedAddLibrarySheet extends StatefulWidget {
  const ScrapedAddLibrarySheet(
    this.config,
    this.preferences, {
    this.edit = false,
    super.key,
  });
  final ScrapedLibraryConfig config;
  final AppPreferences preferences;
  final bool edit;
  @override
  State<ScrapedAddLibrarySheet> createState() => _AddState();
}

class _AddState extends State<ScrapedAddLibrarySheet> {
  late final values = widget.config.toJson();
  late final name = TextEditingController(text: widget.config.name);
  late final language = TextEditingController(
    text: widget.config.metadataLanguage,
  );
  String? error;
  bool saving = false;
  @override
  void dispose() {
    name.dispose();
    language.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || language.text.trim().isEmpty) {
      setState(() => error = '请填写名称与元数据语言');
      return;
    }
    setState(() => saving = true);
    try {
      final store = await ScrapedLibraryStore.open();
      if (!mounted) return;
      var config = ScrapedLibraryConfig.fromJson({
        ...values,
        'name': name.text.trim(),
        'metadataLanguage': language.text.trim(),
      });
      final job = ScrapedLibraryScanner.of(config.id);
      if (job.running) throw StateError('请等待扫描结束');
      final prefs = widget.preferences;
      final refresh = widget.edit;
      if (widget.edit) {
        config = await store.editSettings(widget.config, config);
      } else if ((await store.library(config.id))?.sourceRoot == '' &&
          config.sourceRoot != '') {
        await store.restoreDefinition(config, [
          for (final rule in await store.rules(config.id))
            ScrapedFolderRule.fromPortable(rule.toJson(), config),
        ]);
      } else {
        await store.save(config);
      }
      unawaited(job.start(config, prefs, refresh: refresh));
      if (mounted) Navigator.pop(context, config);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: widget.edit ? '编辑媒体库' : '加入媒体库',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoFormSection(
        children: [
          CoveCupertinoInputRow(
            label: '名称',
            controller: name,
            enabled: !saving,
          ),
          CoveCupertinoInputRow(
            label: '元数据语言',
            controller: language,
            enabled: !saving,
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: CupertinoSlidingSegmentedControl<String>(
              groupValue: values['contentType'],
              children: const {
                'auto': Text('自动识别'),
                'movie': Text('电影'),
                'series': Text('剧集'),
              },
              onValueChanged: (key) {
                if (key != null) setState(() => values['contentType'] = key);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      CoveCupertinoFormSection(
        children: [
          for (final entry in const {
            'recursive': '递归扫描子目录',
            'autoGroupVersions': '自动识别多版本',
            'preferLocalNfo': '优先读取本地 NFO',
            'autoUpdateOnOpen': '打开时增量更新',
          }.entries)
            LibrarySwitch(
              entry.value,
              values[entry.key],
              (v) => setState(() => values[entry.key] = v),
            ),
        ],
      ),
      if (widget.preferences.tmdbReadAccessToken.isEmpty)
        const LibraryNotice('尚未配置 TMDB，优先读取本地信息，其余文件可稍后匹配。'),
      if (error != null) LibraryNotice(error!),
      const SizedBox(height: 20),
      CupertinoButton.filled(
        onPressed: saving ? null : save,
        child: Text(widget.edit ? '保存并扫描' : '开始扫描'),
      ),
    ],
  );
}
