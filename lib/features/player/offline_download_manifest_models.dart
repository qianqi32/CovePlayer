import '../library/media_item.dart';

class OfflineDownloadManifestEntry {
  const OfflineDownloadManifestEntry({
    required this.downloadId,
    required this.serverId,
    required this.userId,
    required this.item,
    this.originalTitle,
    this.version,
    this.subscription,
  });

  final String downloadId;
  final String serverId;
  final String userId;
  final MediaItem item;
  final String? originalTitle;
  final String? version;
  final String? subscription;

  String? get _versionSummary {
    final detail = item;
    if (detail is! MediaDetail || detail.mediaVersions.length != 1) {
      return version;
    }
    final source = detail.mediaVersions.single;
    return [
      source.versionMenuLabel.title,
      ?source.versionMenuLabel.detail,
      for (final track in [...source.audioTracks, ...source.subtitleTracks])
        if (!track.isExternal) track.label,
    ].join(' · ');
  }

  Map<String, Object?> toJson() => {
    'downloadId': downloadId,
    'serverId': serverId,
    'userId': userId,
    'item': item.toItemSnapshotJson(),
    'originalTitle': ?(item is MediaDetail
        ? (item as MediaDetail).originalTitle
        : originalTitle),
    'version': ?_versionSummary,
    'subscription': ?subscription,
  };

  factory OfflineDownloadManifestEntry.fromJson(Map<String, dynamic> json) {
    final downloadId = json['downloadId'];
    final serverId = json['serverId'];
    final userId = json['userId'];
    final item = json['item'];
    if (downloadId is! String ||
        downloadId.isEmpty ||
        serverId is! String ||
        serverId.isEmpty ||
        userId is! String ||
        userId.isEmpty ||
        item is! Map) {
      throw const FormatException('Invalid offline download manifest entry.');
    }
    return OfflineDownloadManifestEntry(
      downloadId: downloadId,
      serverId: serverId,
      userId: userId,
      item: MediaItem.fromSnapshotJson(
        Map<String, dynamic>.from(item['item'] as Map? ?? item),
      ),
      originalTitle:
          (json['originalTitle'] ?? item['originalTitle']) as String?,
      version: json['version'] as String?,
      subscription: json['subscription'] as String?,
    );
  }
}

class OfflineDownloadManifestSnapshot {
  const OfflineDownloadManifestSnapshot({
    required this.entries,
    this.isCorrupted = false,
  });

  final Map<String, OfflineDownloadManifestEntry> entries;
  final bool isCorrupted;
}
