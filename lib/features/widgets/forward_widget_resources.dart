import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import 'forward_widget_playback.dart';
import 'forward_widget_protocol.dart';

class ForwardResourceCards extends StatefulWidget {
  const ForwardResourceCards(
    this.item,
    this.preferences, {
    this.season,
    this.episode,
    this.link,
    super.key,
  });
  final ForwardMediaItem item;
  final AppPreferences preferences;
  final int? season, episode;
  final String? link;
  static Widget server(
    AppPreferences prefs,
    MediaItem detail,
    MediaItem selected,
  ) {
    final tv = detail.isSeries || detail.isSeason || selected.type == 'Episode';
    if (!tv && detail.type != 'Movie') return const SizedBox.shrink();
    final ids = {
      for (final e in {
        ...detail.providerIds,
        ...selected.seriesProviderIds,
      }.entries)
        e.key.toLowerCase(): e.value,
    };
    return ForwardResourceCards(
      ForwardMediaItem({
        'title': selected.seriesName ?? detail.name,
        'mediaType': tv ? 'tv' : 'movie',
        for (final name in ['tmdb', 'imdb', 'tvdb']) '${name}Id': ids[name],
      }),
      prefs,
      season: tv ? selected.parentIndexNumber : null,
      episode: tv ? selected.indexNumber : null,
    );
  }

  @override
  State<ForwardResourceCards> createState() => _State();
}

class _State extends State<ForwardResourceCards> {
  late var future = load();
  Future<List<ForwardResource>> load({bool force = false}) => widgetResources(
    widget.item,
    widget.preferences,
    season: widget.season,
    episode: widget.episode,
    link: widget.link,
    force: force,
  );
  @override
  void didUpdateWidget(ForwardResourceCards old) {
    super.didUpdateWidget(old);
    if (old.season != widget.season ||
        old.episode != widget.episode ||
        old.link != widget.link ||
        old.item.ids.toString() != widget.item.ids.toString() ||
        old.item.id != widget.item.id) {
      future = load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if ((defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.windows) ||
        widget.item.ids.isEmpty && widget.item.link.isEmpty) {
      return const SizedBox.shrink();
    }
    return FutureBuilder(
      key: ObjectKey(future),
      future: future,
      builder: (context, s) {
        if (s.hasError) {
          return CupertinoButton(
            onPressed: () => setState(() => future = load(force: true)),
            child: const Text('重试组件资源'),
          );
        }
        final rows = s.data ?? [];
        if (rows.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: CupertinoButton(
                  color: CupertinoColors.secondarySystemGroupedBackground
                      .resolveFrom(context),
                  onPressed: () => playForward(
                    context,
                    widget.preferences,
                    widget.item,
                    line: row.source,
                  ),
                  child: SizedBox(
                    width: 144,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.source.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: CupertinoColors.label.resolveFrom(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          row.name,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
