class AutoDownloadCandidate {
  const AutoDownloadCandidate({required this.itemId, required this.bytes, this.isSpecial = false, this.isAired = true});
  final String itemId;
  final int bytes;
  final bool isSpecial;
  final bool isAired;
}

class AutoDownloadPlanner {
  List<AutoDownloadCandidate> plan({required List<AutoDownloadCandidate> episodes, required int keepCount, required int usedBytes, required int budgetBytes, String? playingItemId}) {
    final result = <AutoDownloadCandidate>[];
    var remaining = (budgetBytes - usedBytes).clamp(0, budgetBytes);
    for (final episode in episodes) {
      if (result.length >= keepCount || !episode.isAired || episode.isSpecial) continue;
      if (episode.itemId == playingItemId) continue;
      if (episode.bytes > remaining) break;
      result.add(episode);
      remaining -= episode.bytes;
    }
    return result;
  }
}
