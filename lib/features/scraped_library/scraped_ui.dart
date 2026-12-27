import 'package:flutter/cupertino.dart';

import '../../app/cove_motion.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/cove_cupertino_switch.dart';
import 'scraped_library_scanner.dart';

export 'package:flutter/cupertino.dart';

export '../../app/cove_cupertino_design.dart';
export '../../core/storage/app_preferences.dart';
export '../home/cupertino_home_components.dart';
export 'scraped_library_models.dart';
export 'scraped_library_scanner.dart';
export 'scraped_library_store.dart';

Future<T?> openScrapedPage<T>(
  BuildContext context,
  AppPreferences prefs,
  Widget page,
) =>
    Navigator.of(context)
        .push(covePageRoute<T>(preferences: prefs, builder: (_) => page));

class LibrarySwitch extends StatelessWidget {
  const LibrarySwitch(this.title, this.value, this.changed, {super.key});
  final String title;
  final bool value;
  final ValueChanged<bool> changed;
  @override
  Widget build(BuildContext context) => CupertinoListTile(
    title: Text(title),
    trailing: CoveCupertinoSwitch(
      value: value,
      label: title,
      onChanged: changed,
    ),
  );
}

class LibraryNotice extends StatelessWidget {
  const LibraryNotice(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Text(
      message,
      style: TextStyle(
        fontSize: 14,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );
}

class ScanProgress extends StatelessWidget {
  const ScanProgress(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final job = ScrapedLibraryScanner.of(id);
    return ListenableBuilder(
      listenable: job,
      builder: (context, _) {
        if (!job.running) {
          return job.error.isEmpty
              ? const SizedBox.shrink()
              : LibraryNotice(job.error);
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${job.completed}/${job.total} · ${job.current}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '新增 ${job.added} · 待确认 ${job.conflicts} · 未匹配 ${job.unmatched}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: job.paused ? job.resume : job.pause,
                child: Icon(
                  job.paused ? CupertinoIcons.play : CupertinoIcons.pause,
                ),
              ),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: job.cancel,
                child: const Icon(CupertinoIcons.xmark),
              ),
            ],
          ),
        );
      },
    );
  }
}
