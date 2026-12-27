import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../core/storage/app_preferences.dart';
import '../home/forward_widgets.dart';
import '../library/tmdb_api.dart';
import '../servers/session_controller.dart';
import 'forward_widget_detail_page.dart';
import 'forward_widget_protocol.dart';

typedef ForwardSearchGroup = ({
  String name,
  List<ForwardDiscovery> items,
  bool failed,
});
String _id(String widgetId, WidgetJson module) =>
    'forward:$widgetId:${module['id']}';
Map<String, String> get forwardSearchSources => {
  for (final m in ForwardWidgets.instance.modules('search'))
    _id(m.id, m.module): '${m.title} · ${m.module['title']}',
};
Future<List<ForwardSearchGroup>> searchForward(
  String keyword,
  Set<String> selected,
  TmdbClient tmdb, {
  bool force = false,
}) async {
  final store = ForwardWidgets.instance;
  return Future.wait(
    store
        .modules('search')
        .where((m) => selected.contains(_id(m.id, m.module)))
        .map((m) async {
          try {
            final data = await store.execute(
              m.id,
              m.module['functionName'],
              {'keyword': keyword},
              tmdb,
              module: m.module,
              force: force,
            );
            return (
              name: m.title,
              items: store.discoveryRows(data, m.id),
              failed: false,
            );
          } on Exception {
            return (name: m.title, items: <ForwardDiscovery>[], failed: true);
          }
        }),
  );
}

List<ForwardSearchGroup> filterForwardSearch(
  List<ForwardSearchGroup> groups, {
  required bool movies,
  required bool series,
}) {
  if (!movies && !series) return groups;
  return [
    for (final group in groups)
      (
        name: group.name,
        failed: group.failed,
        items: group.items.where((item) => item.isMovie == movies).toList(),
      ),
  ];
}

class ForwardSearchSection extends StatelessWidget {
  const ForwardSearchSection(
    this.group,
    this.prefs,
    this.session,
    this.retry, {
    super.key,
  });
  final ForwardSearchGroup group;
  final AppPreferences prefs;
  final SessionController session;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    if (group.failed) {
      return CupertinoButton(
        onPressed: retry,
        child: Text('${group.name} · 重试搜索'),
      );
    }
    if (group.items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            group.name,
            style: CoveCupertinoTypography.settingsTitle(context),
          ),
        ),
        SizedBox(
          height: 194,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: group.items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = group.items[index].media;
              final url = tmdbImageUrl(
                item.poster.isEmpty ? item.backdrop : item.poster,
                preferences: prefs,
              );
              final fallback = ColoredBox(
                color: CupertinoColors.secondarySystemFill.resolveFrom(context),
                child: const Center(child: Icon(CupertinoIcons.film)),
              );
              return CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => openForwardItem(context, item, prefs, session),
                child: SizedBox(
                  width: 108,
                  child: Column(
                    children: [
                      SizedBox(
                        width: 108,
                        height: 162,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: url == null || widgetVideoUri(url) == null
                              ? fallback
                              : Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => fallback,
                                ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
