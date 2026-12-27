import 'dart:convert';

import 'scraped_filename_parser.dart';
import 'scraped_metadata.dart';
import 'scraped_ui.dart';

class ScrapedMatchManagerPage extends StatefulWidget {
  const ScrapedMatchManagerPage(this.config, this.preferences, {super.key});
  final ScrapedLibraryConfig config;
  final AppPreferences preferences;
  @override
  State<ScrapedMatchManagerPage> createState() => _ManagerState();
}

class _ManagerState extends State<ScrapedMatchManagerPage> {
  MatchStatus? filter;
  late var data = load();
  Future<List<ScrapedMatch>> load() async {
    final store = await ScrapedLibraryStore.open();
    final works = {
      for (final w in await store.works(widget.config.id)) w.id: w,
    };
    return [
      for (final f in await store.files(widget.config.id))
        if (works[f.workId] case final w?) (file: f, work: w),
    ];
  }

  Future<void> edit(ScrapedMatch item) async {
    final saved = await openScrapedPage<bool>(
      context,
      widget.preferences,
      _Correction(widget.config, widget.preferences, item),
    );
    if (mounted && saved == true) setState(() => data = load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (context, snapshot) {
      final files = snapshot.data ?? [];
      int count(MatchStatus s) =>
          files.where((m) => m.file.matchStatus == s).length;
      return CoveCupertinoPage(
        title: '匹配管理',
        role: CoveCupertinoPageRole.standard,
        children: [
          CupertinoSlidingSegmentedControl<int>(
            groupValue: filter?.index ?? -1,
            children: {
              -1: Text('全部 (${files.length})'),
              MatchStatus.conflict.index: Text(
                '待确认 (${count(MatchStatus.conflict)})',
              ),
              MatchStatus.unmatched.index: Text(
                '未匹配 (${count(MatchStatus.unmatched)})',
              ),
            },
            onValueChanged: (i) => setState(
              () => filter = i == null || i < 0 ? null : MatchStatus.values[i],
            ),
          ),
          if (snapshot.hasError)
            LibraryNotice('${snapshot.error}')
          else if (!snapshot.hasData)
            const CupertinoActivityIndicator(),
          for (final m in files)
            if (filter == null || m.file.matchStatus == filter)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: CoveCupertinoFormSection(
                  children: [
                    CupertinoListTile(
                      leading: Icon(
                        switch (m.file.matchStatus) {
                          MatchStatus.matched =>
                            CupertinoIcons.checkmark_circle_fill,
                          MatchStatus.conflict =>
                            CupertinoIcons.exclamationmark_triangle,
                          MatchStatus.unmatched =>
                            CupertinoIcons.question_circle,
                        },
                        color: m.file.matchStatus == MatchStatus.matched
                            ? CupertinoColors.systemGreen
                            : CupertinoColors.systemOrange,
                      ),
                      title: Text(m.work.title),
                      subtitle: Text(
                        '${m.file.fileName}\n${m.file.sourcePath}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const CupertinoListTileChevron(),
                      onTap: () => edit(m),
                    ),
                  ],
                ),
              ),
        ],
      );
    },
  );
}

class _Correction extends StatefulWidget {
  const _Correction(this.config, this.preferences, this.item);
  final ScrapedLibraryConfig config;
  final AppPreferences preferences;
  final ScrapedMatch item;
  @override
  State<_Correction> createState() => _CorrectionState();
}

class _CorrectionState extends State<_Correction> {
  late final metadata = ScrapedMetadata.forLibrary(
    widget.config,
    widget.preferences,
  );
  late final work = widget.item.work;
  late final file = widget.item.file;
  late var kind = work.kind;
  late final query = TextEditingController(text: work.title);
  late final season = TextEditingController(text: '${file.seasonNumber ?? 1}');
  late final episode = TextEditingController(
    text: '${file.episodeNumber ?? 1}',
  );
  late final offset = TextEditingController(text: '0');
  late List<Json> candidates = (jsonDecode(work.candidatesJson ?? '[]') as List)
      .cast<Json>();
  bool folder = false, busy = false;
  String? message;
  int? number(ScrapedMediaFile f) =>
      ScrapedFilenameParser.parse(f.fileName).episode ?? f.episodeNumber;
  @override
  void dispose() {
    for (final c in [query, season, episode, offset]) {
      c.dispose();
    }
    metadata.client.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } catch (e) {
      message = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> search() async {
    final term = query.text.trim();
    if (term.isEmpty) return;
    final id = int.tryParse(term);
    candidates = id != null
        ? [await metadata.details(kind, id)]
        : await metadata.search(kind, term);
    if (candidates.isEmpty) message = '没有找到匹配作品';
  }

  Future<void> apply(int? id) async {
    final store = await ScrapedLibraryStore.open();
    final config = await store.library(file.libraryId);
    if (config == null || ScrapedLibraryScanner.of(file.libraryId).running) {
      throw StateError('媒体库已移除或正在扫描');
    }
    if (!mounted) return;
    final series = kind == ScrapedKind.series;
    final s = int.tryParse(season.text);
    final ep = int.tryParse(episode.text);
    final delta = int.tryParse(offset.text);
    if (series &&
        (s == null ||
            s < 0 ||
            ep == null ||
            ep < 1 ||
            folder && delta == null)) {
      throw const FormatException('请检查季、集和偏移量');
    }
    final rule = series && folder
        ? ScrapedFolderRule(
            libraryId: file.libraryId,
            folderPath: file.folderPath,
            tmdbId: id!,
            startSeason: s!,
            startEpisode: ep!,
            episodeOffset: delta!,
          )
        : null;
    final targets = rule == null
        ? [file]
        : (await store.files(file.libraryId))
              .where((f) => f.folderPath == file.folderPath);
    final matches = <ScrapedMatch>[];
    final renumberOnly =
        rule == null &&
        id == work.tmdbId &&
        kind == work.kind &&
        work.matchStatus == MatchStatus.matched;
    for (final f in targets) {
      final raw = number(f);
      final mapped = rule == null
          ? ep
          : raw == null
          ? null
          : rule.mapEpisode(raw);
      if (series && (mapped == null || mapped < 1)) {
        throw FormatException('无法映射 ${f.fileName}，请检查文件编号和偏移量');
      }
      final edited = ScrapedMediaFile.fromJson({
        ...f.toJson(),
        'manual': true,
        'seasonNumber': series ? s : null,
        'episodeNumber': series ? mapped : null,
        'episodeTitle': null,
        'episodeOverview': null,
        'stillUrl': null,
      });
      final local = {
        'localPosterPath': work.localPosterPath,
        'localBackdropPath': work.localBackdropPath,
      };
      if (renumberOnly && !metadata.client.isConfigured || id == null) {
        matches.add((work: work, file: edited));
      } else {
        if (!metadata.client.isConfigured) throw StateError('请先配置 TMDB');
        matches.add(
          await metadata.match(
            edited,
            kind,
            work.title,
            work.year,
            forcedId: id,
            added: work.addedAt,
            local: local,
          ),
        );
      }
    }
    if (!mounted) return;
    if (ScrapedLibraryScanner.of(file.libraryId).running) {
      throw StateError('扫描中，请稍后重试');
    }
    await store.apply(
      config,
      works: matches.map((m) => m.work),
      files: matches.map((m) => m.file),
      rule: rule,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '修正匹配',
    role: CoveCupertinoPageRole.standard,
    children: [
      LibraryNotice(file.fileName),
      CupertinoSlidingSegmentedControl<ScrapedKind>(
        groupValue: kind,
        children: const {
          ScrapedKind.movie: Text('电影'),
          ScrapedKind.series: Text('剧集'),
        },
        onValueChanged: (v) {
          if (v != null && !busy) {
            setState(() {
              kind = v;
              candidates = [];
              folder = false;
            });
          }
        },
      ),
      const SizedBox(height: 16),
      CoveCupertinoFormSection(
        children: [
          CoveCupertinoInputRow(
            label: '作品',
            controller: query,
            placeholder: '名称或 TMDB ID',
            enabled: !busy,
            suffix: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: busy ? null : () => run(search),
              child: const Icon(CupertinoIcons.search),
            ),
          ),
          if (kind == ScrapedKind.series) ...[
            CoveCupertinoInputRow(
              label: '季',
              controller: season,
              enabled: !busy,
              keyboardType: TextInputType.number,
            ),
            CoveCupertinoInputRow(
              label: folder ? '起始集' : '集',
              controller: episode,
              enabled: !busy,
              keyboardType: TextInputType.number,
            ),
            LibrarySwitch('应用到整个文件夹并记住规则', folder, (v) {
              if (!busy) {
                setState(() {
                  folder = v;
                  offset.text = v ? '${1 - (number(file) ?? 1)}' : '0';
                });
              }
            }),
            if (folder)
              CoveCupertinoInputRow(
                label: '集数偏移',
                controller: offset,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
              ),
          ],
        ],
      ),
      if (folder)
        const LibraryNotice(
          '映射集数 = 起始集 + 文件集号 − 1 + 偏移。第 125 集映射到第 1 集时，起始集填 1，偏移填 -124。',
        ),
      if (busy) const CupertinoActivityIndicator(),
      if (message != null) LibraryNotice(message!),
      if ((work.matchStatus == MatchStatus.matched || work.tmdbId != null) &&
          kind == work.kind &&
          kind == ScrapedKind.series &&
          (!folder || work.tmdbId != null))
        CupertinoButton(
          onPressed: busy ? null : () => run(() => apply(work.tmdbId)),
          child: const Text('保留作品并更新季集'),
        ),
      if (candidates.isNotEmpty)
        CoveCupertinoFormSection(
          title: '选择作品并应用',
          children: [
            for (final c in candidates)
              CupertinoListTile(
                title: Text(c['title']),
                subtitle: Text('${c['year'] ?? ''} · TMDB ${c['tmdbId']}'),
                onTap: () => run(() => apply(c['tmdbId'])),
              ),
          ],
        ),
    ],
  );
}
