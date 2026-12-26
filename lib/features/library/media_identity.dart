import '../servers/server.dart';
import 'media_item.dart';

enum IdentityAgreement { same, conflict, insufficient }

Map<String, String> reliableIds(Map ids) {
  final values = <String, String>{};
  for (final entry in ids.entries) {
    final key = entry.key.toString().toLowerCase();
    final value = entry.value.toString().trim().toLowerCase();
    if (key == 'imdb' && RegExp(r'^tt[0-9]+$').hasMatch(value)) {
      values[key] = value;
    } else if (const {'tmdb', 'tvdb', 'anidb', 'tvmaze'}.contains(key) &&
        (int.tryParse(value) ?? 0) > 0) {
      values[key] = value;
    }
  }
  return values;
}

IdentityAgreement compareIds(Map left, Map right) {
  final a = reliableIds(left);
  final b = reliableIds(right);
  var result = IdentityAgreement.insufficient;
  for (final id in a.entries) {
    if (!b.containsKey(id.key)) continue;
    if (b[id.key] != id.value) return IdentityAgreement.conflict;
    result = IdentityAgreement.same;
  }
  return result;
}

bool sameMedia(MediaItem a, MediaItem b) {
  if (a.type != b.type) return false;
  final agreement = compareIds(a.providerIds, b.providerIds);
  if (agreement == IdentityAgreement.conflict) return false;
  if (a.type == 'Episode' || a.isSeason) {
    if (compareIds(a.seriesProviderIds, b.seriesProviderIds) ==
        IdentityAgreement.conflict) {
      return false;
    }
    if (a.type == 'Episode' &&
        agreement == IdentityAgreement.same &&
        a.numbering.end == null &&
        b.numbering.end == null &&
        !a.numbering.extra &&
        !b.numbering.extra) {
      return true;
    }
    if (a.indexNumber == null ||
        a.indexNumber != b.indexNumber ||
        a.indexNumberEnd != b.indexNumberEnd) {
      return false;
    }
    if (!a.isSeason &&
        (a.parentIndexNumber == null ||
            a.parentIndexNumber != b.parentIndexNumber)) {
      return false;
    }
    final shows = compareIds(a.seriesProviderIds, b.seriesProviderIds);
    if (!a.isSeason &&
        (!a.hasUnambiguousEpisodeNumber || !b.hasUnambiguousEpisodeNumber)) {
      return false;
    }
    return agreement == IdentityAgreement.same ||
        shows == IdentityAgreement.same;
  }
  return (a.type == 'Movie' || a.isSeries) &&
      agreement == IdentityAgreement.same;
}

bool compatibleRuntime(int? a, int? b) =>
    a != null &&
    b != null &&
    a > 0 &&
    b > 0 &&
    (a - b).abs() <= 1200000000 &&
    (a - b).abs() <= a * .05;

bool incomingWins(MediaItem item, DateTime? incoming) {
  final current = item.lastPlayedAt;
  if (current == null) return !item.isPlayed || (item.resumeTicks ?? 0) > 0;
  return incoming != null && incoming.isAfter(current);
}

typedef ResumeSource = ({Server server, MediaItem item});

List<List<ResumeSource>> groupResume(
  Iterable<ResumeSource> sources, {
  Iterable<ResumeSource> completed = const [],
}) {
  final rows = sources.toList()
    ..sort(
      (a, b) => (b.item.lastPlayedAt ?? DateTime(0)).compareTo(
        a.item.lastPlayedAt ?? DateTime(0),
      ),
    );
  final groups = <List<ResumeSource>>[];
  final ambiguous = <MediaItem>{};
  for (final row in rows) {
    if (rows.any(
      (other) =>
          row.server.id == other.server.id &&
          row.item.id != other.item.id &&
          sameMedia(row.item, other.item),
    )) {
      ambiguous.add(row.item);
    }
    final matching = groups
        .where(
          (group) => group.every(
            (other) =>
                !ambiguous.contains(other.item) &&
                other.server.id != row.server.id &&
                !(other.server.originUrl == row.server.originUrl &&
                    other.server.userId != row.server.userId) &&
                sameMedia(row.item, other.item),
          ),
        )
        .toList();
    if (ambiguous.contains(row.item) || matching.length != 1) {
      groups.add([row]);
    } else {
      final group = matching.single;
      final latest = group.first.item;
      final target = row.item;
      final ticks = latest.resumeTicks;
      final transfer =
          ticks != null &&
          ticks > 0 &&
          latest.lastPlayedAt != null &&
          !group
              .skip(1)
              .any(
                (source) =>
                    source.item.lastPlayedAt == latest.lastPlayedAt &&
                    (source.item.resumeTicks != ticks ||
                        !compatibleRuntime(
                          source.item.runtimeTicks,
                          latest.runtimeTicks,
                        )),
              ) &&
          incomingWins(target, latest.lastPlayedAt) &&
          compatibleRuntime(latest.runtimeTicks, target.runtimeTicks);
      group.add((
        server: row.server,
        item: transfer
            ? target.withActivityProgress(
                (ticks * target.runtimeTicks! / latest.runtimeTicks!).round(),
                latest.lastPlayedAt,
              )
            : target,
      ));
    }
  }
  groups.removeWhere((group) {
    final latest = group.first;
    return completed.any(
      (done) =>
          done.item.lastPlayedAt != null &&
          latest.item.lastPlayedAt != null &&
          done.item.lastPlayedAt!.isAfter(latest.item.lastPlayedAt!) &&
          done.item.isPlayed &&
          (done.item.resumeTicks ?? 0) <= 0 &&
          !ambiguous.contains(latest.item) &&
          group.every((row) {
            if (done.server.id == row.server.id) {
              return done.server.userId == row.server.userId &&
                  done.item.id == row.item.id;
            }
            return !(done.server.originUrl == row.server.originUrl &&
                    done.server.userId != row.server.userId) &&
                sameMedia(row.item, done.item) &&
                compatibleRuntime(
                  done.item.runtimeTicks,
                  row.item.runtimeTicks,
                );
          }),
    );
  });
  return groups;
}
