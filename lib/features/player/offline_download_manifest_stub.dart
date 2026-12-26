import 'dart:typed_data';

import '../library/playback_media_source.dart';
import '../servers/server.dart';
import 'playback_target.dart';
import 'offline_download_manifest_models.dart';

class OfflineDownloadManifestStore {
  OfflineDownloadManifestStore({Object? applicationSupportDirectory});

  static final shared = OfflineDownloadManifestStore();

  Future<OfflineDownloadManifestSnapshot> read() async =>
      const OfflineDownloadManifestSnapshot(entries: {});

  Future<void> pinSubtitles(
    OfflineDownloadManifestEntry entry,
    Server server,
    PlaybackMediaSource version,
    Map<String, String> headers,
  ) async {}
  Future<List<ExternalSubtitle>> subtitles(String id) async => [];
  Future<void> pinArtwork(
    OfflineDownloadManifestEntry entry,
    Server server,
  ) async {}
  Future<List<Uint8List>> artwork(String id, {bool coverOnly = false}) async =>
      [];
  Future<void> put(OfflineDownloadManifestEntry entry) async {}

  Future<void> remove(String downloadId) async {}
}
