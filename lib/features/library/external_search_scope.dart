import '../../core/storage/app_preferences_models.dart';
import '../servers/server.dart';

List<Server> externalSearchScope(
  Iterable<Server> servers,
  PlayerUiPreferences settings, {
  Server? current,
  bool downloads = false,
}) {
  final candidates = {
    for (final s in servers)
      if (s.id != current?.id &&
          s.id.isNotEmpty &&
          s.token.trim().isNotEmpty &&
          !s.isPrivate &&
          s.includeInAggregation &&
          (!downloads || s.allowDownloads != false))
        s.id: s,
  };
  final ids = settings.externalSearchServerIds;
  final ordered = ids.isEmpty
      ? candidates.values
      : ids.toSet().map((id) => candidates[id]).nonNulls;
  final limit = settings.externalSearchMaxServers;
  return [?current, ...(limit > 0 ? ordered.take(limit) : ordered)];
}
