import 'package:flutter/material.dart';

import '../../app/cove_modal.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../library/media_item.dart';
import '../library/tmdb_api.dart';
import 'moviepilot_service.dart';
import 'moviepilot_settings_page.dart';
import 'subscription_webhook_models.dart';
import 'subscription_webhook_service.dart';

class SubscriptionButton extends StatefulWidget {
  const SubscriptionButton({
    super.key,
    required this.item,
    this.season,
    this.seasons = const [],
    this.originalTitle,
    this.imdbId,
    this.tvdbId,
  });
  final TmdbDiscoveryItem item;
  final int? season, tvdbId;
  final List<int> seasons;
  final String? originalTitle, imdbId;
  static Widget forDetail(MediaDetail detail) {
    final movie = detail.type == 'Movie';
    final child = detail.type == 'Episode' || detail.isSeason;
    if (!movie && !detail.isSeries && !child) return const SizedBox.shrink();
    final ids = child ? detail.seriesProviderIds : detail.providerIds;
    String? lookup(String key) =>
        ids.entries.where((e) => e.key.toLowerCase() == key).firstOrNull?.value;
    final id = int.tryParse(lookup('tmdb') ?? '');
    if (id == null || id <= 0) return const SizedBox.shrink();
    final seasons = detail.seasons
        .map((s) => s.indexNumber)
        .nonNulls
        .where((n) => n > 0)
        .toList();
    final season = detail.isSeason
        ? detail.indexNumber
        : detail.parentIndexNumber;
    return SubscriptionButton(
      key: ValueKey((movie, id, season)),
      item: TmdbDiscoveryItem(
        id: id,
        title: child ? detail.seriesName ?? detail.name : detail.name,
        overview: '',
        isMovie: movie,
        date: detail.year == null ? null : '${detail.year}-01-01',
      ),
      season: season,
      seasons: seasons,
      originalTitle: child ? null : detail.originalTitle,
      imdbId: lookup('imdb'),
      tvdbId: int.tryParse(lookup('tvdb') ?? ''),
    );
  }

  @override
  State<SubscriptionButton> createState() => _SubscriptionState();
}

class _SubscriptionState extends State<SubscriptionButton> {
  bool busy = false;
  late Future<(bool, List<SubscriptionWebhook>)> services = _load();
  Future<(bool, List<SubscriptionWebhook>)> _load() async {
    final mp = await MoviePilotService.read();
    mp?.close();
    final hooks = await SubscriptionWebhookStore.list();
    return (
      mp != null,
      hooks
          .where(
            (h) =>
                h.enabled &&
                !(h.preset == WebhookPreset.sonarr && widget.item.isMovie) &&
                !(h.preset == WebhookPreset.radarr && !widget.item.isMovie),
          )
          .toList(),
    );
  }

  Future<List<int>?> _chooseSeasons() async {
    if (widget.item.isMovie) return [];
    final options = {
      ...widget.seasons,
      ?widget.season,
    }.where((n) => n >= 0).toList()..sort();
    final chosen = <int>{
      if (options.isNotEmpty) widget.season ?? options.first,
    };
    return showCoveDialog<List<int>>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) => CoveDialog(
          title: const Text('选择订阅季'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (options.isEmpty)
                    CoveTextField(
                      placeholder: '季号，如 1,2',
                      onChanged: (value) => update(() {
                        final numbers = value
                            .split(RegExp('[,，]'))
                            .map((s) => int.tryParse(s.trim()));
                        chosen.clear();
                        if (numbers.every(
                          (n) => n != null && n >= 0 && n <= 999,
                        )) {
                          chosen.addAll(numbers.nonNulls);
                        }
                      }),
                    ),
                  for (final n in options)
                    CheckboxListTile(
                      title: Text('第 $n 季'),
                      value: chosen.contains(n),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          chosen.add(n);
                        } else {
                          chosen.remove(n);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(ctx)),
            CoveDialogAction(
              label: '订阅',
              onPressed: () => Navigator.pop(ctx, chosen.toList()..sort()),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _send(bool mp, List<SubscriptionWebhook> hooks) async {
    if (busy) return;
    setState(() => busy = true);
    final choices = [
      if (mp) const CoveChoiceOption(value: 'moviepilot', label: 'MoviePilot'),
      for (final h in hooks) CoveChoiceOption(value: h.id, label: h.name),
    ];
    var completed = 0;
    try {
      final id = choices.length == 1
          ? choices.single.value
          : await showCoveChoiceDialog<String>(
              context,
              title: '选择订阅服务',
              value: null,
              choices: choices,
            );
      if (!mounted || id == null) return;
      final seasons = await _chooseSeasons();
      if (seasons == null || !mounted) return;
      final item = widget.item;
      if (!item.isMovie && seasons.isEmpty) {
        throw const FormatException('请选择有效的季号');
      }
      if (id == 'moviepilot') {
        final service = await MoviePilotService.read();
        if (service == null) throw const FormatException('请重新配置 MoviePilot');
        try {
          final rows = await service.subscriptions();
          for (final n in item.isMovie ? <int?>[null] : seasons) {
            if (!rows.any((row) => MoviePilotService.matches(row, item, n))) {
              await service.subscribe(item, n);
            }
            completed++;
          }
        } finally {
          service.close();
        }
      } else {
        final hook = hooks.firstWhere((h) => h.id == id);
        final media = SubscriptionMedia(
          title: item.title,
          originalTitle: widget.originalTitle,
          tmdbId: item.id,
          movie: item.isMovie,
          year: int.tryParse(item.date?.split('-').first ?? ''),
          imdbId: widget.imdbId,
          tvdbId: widget.tvdbId,
          seasons: seasons,
        );
        await const SubscriptionWebhookService().send(
          hook,
          media,
          apiKey: await SubscriptionWebhookStore.keyFor(hook),
        );
      }
      if (mounted) {
        showCoveFeedback(context, id == 'moviepilot' ? '已确认订阅' : '订阅请求已发送');
      }
    } catch (error) {
      final reason = error is FormatException && error.source == null
          ? error.message
          : '订阅失败，请检查服务配置';
      if (mounted) {
        showCoveFeedback(
          context,
          completed == 0 ? reason : '已完成 $completed 季，$reason',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(bool, List<SubscriptionWebhook>)>(
        future: services,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return TextButton(
              onPressed: () => setState(() => services = _load()),
              child: const Text('订阅配置读取失败，重试'),
            );
          }
          final data = snapshot.data;
          if (data == null || (!data.$1 && data.$2.isEmpty)) {
            return const SizedBox.shrink();
          }
          if (data.$2.isEmpty && widget.item.isMovie) {
            return MoviePilotButton(item: widget.item, season: null);
          }
          return TextButton.icon(
            onPressed: busy ? null : () => _send(data.$1, data.$2),
            icon: const Icon(Icons.bookmark_add_outlined, size: 17),
            label: Text(busy ? '正在订阅…' : '订阅'),
          );
        },
      );
}
