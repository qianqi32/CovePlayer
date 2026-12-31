import 'package:flutter/material.dart';

import '../../app/cove_feedback.dart';
import 'series_downloads.dart';

class SeriesDownloadButton extends StatelessWidget {
  const SeriesDownloadButton({
    super.key,
    required this.id,
    required this.title,
  });
  final String title;
  final String id;

  Future<void> _edit(BuildContext context) async {
    final downloads = SeriesDownloads.shared;
    final rule = downloads.rule(id);
    var count = rule?.count ?? 2;
    var delayed = rule?.delayed ?? false;
    var specials = rule?.specials ?? false;
    var cleanPlayed = rule?.cleanPlayed ?? false;
    final result = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('追剧自动缓存'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('按季集顺序补充未看分集，遵循下载设置中的网络和空间限制。'),
              DropdownButton<int>(
                value: count,
                items: [
                  for (final n in [1, 2, 3, 4, 5])
                    DropdownMenuItem(value: n, child: Text('准备 $n 集未看内容')),
                ],
                onChanged: (value) => update(() => count = value!),
              ),
              SwitchListTile(
                title: const Text('包含特别篇'),
                value: specials,
                onChanged: (value) => update(() => specials = value),
              ),
              SwitchListTile(
                title: const Text('自动清理已看分集'),
                subtitle: const Text('仅清理本订阅下载且服务器已确认看完的分集'),
                value: cleanPlayed,
                onChanged: (value) => update(() => cleanPlayed = value),
              ),
              if (cleanPlayed)
                SwitchListTile(
                  title: const Text('看完 24 小时后清理'),
                  value: delayed,
                  onChanged: (value) => update(() => delayed = value),
                ),
            ],
          ),
          actions: [
            if (rule != null)
              TextButton(
                onPressed: () => Navigator.pop(context, 0),
                child: const Text('取消订阅'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('返回'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, count),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await downloads.save(
        id,
        result == 0
            ? null
            : (
                count: result,
                title: title,
                delayed: delayed,
                specials: specials,
                cleanPlayed: cleanPlayed,
              ),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '无法保存下载订阅',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloads = SeriesDownloads.shared;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final rule = downloads.rule(id);
        final error = downloads.error(id);
        if (downloads.loadFailed) {
          return TextButton(
            onPressed: () => downloads.refresh(),
            child: const Text('下载订阅读取失败，点击重试'),
          );
        }
        if (!downloads.ready) return const SizedBox.shrink();
        return Wrap(
          children: [
            TextButton.icon(
              onPressed: downloads.saving ? null : () => _edit(context),
              icon: const Icon(Icons.download_for_offline_outlined),
              label: Text(rule == null ? '追剧自动缓存' : '自动下载 · ${rule.count} 集未看'),
            ),
            if (error != null)
              TextButton(
                onPressed: () => downloads.refresh(only: id),
                child: Text('$error，重试'),
              ),
          ],
        );
      },
    );
  }
}

Future<void> showSeriesSubscriptions(BuildContext context) {
  final downloads = SeriesDownloads.shared;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('追剧自动缓存'),
      content: SizedBox(
        width: 420,
        child: ListenableBuilder(
          listenable: downloads,
          builder: (context, _) => ListView(
            shrinkWrap: true,
            children: [
              if (downloads.subscriptions.isEmpty) const Text('在剧集详情页开启追剧自动缓存'),
              for (final id in downloads.subscriptions)
                ListTile(
                  title: Text(downloads.rule(id)!.title),
                  subtitle: SeriesDownloadButton(
                    id: id,
                    title: downloads.rule(id)!.title,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    ),
  );
}
