import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../network/cove_user_agent.dart';
import '../network/cove_http_client.dart';

/// Checks only the canonical public release feed for this application.
///
/// It never consumes a download URL or invokes a package installer. The UI can
/// open [ReleaseUpdateCheck.releasePage], which is constructed locally from a
/// validated release tag.
abstract interface class ReleaseUpdateChecker {
  Future<ReleaseUpdateCheck> check({required String currentVersion});
}

enum ReleaseUpdateStatus {
  updateAvailable,
  upToDate,
  invalidCurrentVersion,
  unavailable,
}

class ReleaseUpdateCheck {
  const ReleaseUpdateCheck._(
    this.status, {
    this.currentVersion,
    this.latestVersion,
    this.releasePage,
    this.isPrerelease = false,
  });

  const ReleaseUpdateCheck.updateAvailable({
    required ReleaseVersion currentVersion,
    required ReleaseVersion latestVersion,
    required Uri releasePage,
    bool isPrerelease = false,
  }) : this._(
         ReleaseUpdateStatus.updateAvailable,
         currentVersion: currentVersion,
         latestVersion: latestVersion,
         releasePage: releasePage,
         isPrerelease: isPrerelease,
       );

  const ReleaseUpdateCheck.upToDate({
    required ReleaseVersion currentVersion,
    required ReleaseVersion latestVersion,
  }) : this._(
         ReleaseUpdateStatus.upToDate,
         currentVersion: currentVersion,
         latestVersion: latestVersion,
       );

  const ReleaseUpdateCheck.invalidCurrentVersion()
    : this._(ReleaseUpdateStatus.invalidCurrentVersion);

  const ReleaseUpdateCheck.unavailable()
    : this._(ReleaseUpdateStatus.unavailable);

  final ReleaseUpdateStatus status;
  final ReleaseVersion? currentVersion;
  final ReleaseVersion? latestVersion;
  final Uri? releasePage;
  final bool isPrerelease;

  bool get hasUpdate => status == ReleaseUpdateStatus.updateAvailable;
}

/// 正式版与尝鲜版均使用三段式标签，发布阶段由 GitHub 的 prerelease 标记区分。
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion._(this.major, this.minor, this.patch);

  static final _pattern = RegExp(
    r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
  );

  final int major;
  final int minor;
  final int patch;

  static ReleaseVersion? tryParse(String value) {
    final match = _pattern.firstMatch(value.trim());
    if (match == null) return null;
    return ReleaseVersion._(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  @override
  int compareTo(ReleaseVersion other) {
    final majorComparison = major.compareTo(other.major);
    if (majorComparison != 0) return majorComparison;
    final minorComparison = minor.compareTo(other.minor);
    if (minorComparison != 0) return minorComparison;
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';

  @override
  bool operator ==(Object other) =>
      other is ReleaseVersion &&
      major == other.major &&
      minor == other.minor &&
      patch == other.patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);
}

class GitHubReleaseUpdateChecker implements ReleaseUpdateChecker {
  GitHubReleaseUpdateChecker({
    this.client,
    this.includePrereleases = false,
    this.timeout = const Duration(seconds: 8),
  });

  static final latestReleaseEndpoint = Uri.https(
    'api.github.com',
    '/repos/qianqi32/CovePlayer/releases/latest',
  );
  static const _pageSize = 20;
  static final _releasesEndpoint = Uri.https(
    'api.github.com',
    '/repos/qianqi32/CovePlayer/releases',
    {'per_page': '$_pageSize'},
  );
  static const maxResponseBytes = 64 * 1024;

  final bool includePrereleases;

  final http.Client? client;
  final Duration timeout;

  @override
  Future<ReleaseUpdateCheck> check({required String currentVersion}) async {
    final current = ReleaseVersion.tryParse(currentVersion);
    if (current == null) {
      return const ReleaseUpdateCheck.invalidCurrentVersion();
    }

    final httpClient =
        client ??
        CoveNetworkSecurity.createClient(service: CoveNetworkService.updates);
    final abort = Completer<void>();
    final timer = Timer(timeout, () {
      if (!abort.isCompleted) abort.complete();
    });
    try {
      final request =
          http.AbortableRequest(
              'GET',
              includePrereleases ? _releasesEndpoint : latestReleaseEndpoint,
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..maxRedirects = 0
            ..headers.addAll(
              withCovePlayerUserAgent({
                'Accept': 'application/vnd.github+json',
                'X-GitHub-Api-Version': '2022-11-28',
              }),
            );
      final response = await httpClient.send(request);
      if (response.statusCode != 200) {
        await _discard(response);
        return const ReleaseUpdateCheck.unavailable();
      }

      final payload = await _readPayload(response, abort);
      final latest = _latestRelease(payload);
      if (latest == null) return const ReleaseUpdateCheck.unavailable();
      final release = latest.version;
      if (release.compareTo(current) <= 0) {
        return ReleaseUpdateCheck.upToDate(
          currentVersion: current,
          latestVersion: release,
        );
      }
      return ReleaseUpdateCheck.updateAvailable(
        currentVersion: current,
        latestVersion: release,
        isPrerelease: latest.isPrerelease,
        releasePage: Uri.https(
          'github.com',
          '/qianqi32/CovePlayer/releases/tag/v$release',
        ),
      );
    } on TimeoutException {
      return const ReleaseUpdateCheck.unavailable();
    } on http.RequestAbortedException {
      return const ReleaseUpdateCheck.unavailable();
    } on http.ClientException {
      return const ReleaseUpdateCheck.unavailable();
    } on FormatException {
      return const ReleaseUpdateCheck.unavailable();
    } on _InvalidReleaseResponse {
      return const ReleaseUpdateCheck.unavailable();
    } finally {
      timer.cancel();
      if (client == null) httpClient.close();
    }
  }

  Future<Object?> _readPayload(
    http.StreamedResponse response,
    Completer<void> abort,
  ) async {
    final limit = includePrereleases ? maxResponseBytes * _pageSize : maxResponseBytes;
    if (response.contentLength != null && response.contentLength! > limit) {
      if (!abort.isCompleted) abort.complete();
      throw const _InvalidReleaseResponse();
    }
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > limit) {
        if (!abort.isCompleted) abort.complete();
        throw const _InvalidReleaseResponse();
      }
      bytes.addAll(chunk);
    }
    return jsonDecode(utf8.decode(bytes));
  }

  ({ReleaseVersion version, bool isPrerelease})? _latestRelease(Object? payload) {
    if (includePrereleases && payload is! List) return null;
    final entries = includePrereleases ? payload as List : [payload];
    ({ReleaseVersion version, bool isPrerelease})? latest;
    for (final entry in entries) {
      if (entry is! Map || entry['draft'] != false) continue;
      final prerelease = entry['prerelease'];
      if (prerelease is! bool || (prerelease && !includePrereleases)) continue;
      final tag = entry['tag_name'];
      if (tag is! String || !tag.startsWith('v')) continue;
      final version = ReleaseVersion.tryParse(tag.substring(1));
      if (version == null || tag != 'v$version') continue;
      if (latest == null || version.compareTo(latest.version) > 0) {
        latest = (version: version, isPrerelease: prerelease);
      }
    }
    return latest;
  }

  Future<void> _discard(http.StreamedResponse response) async {
    final subscription = response.stream.listen(null, cancelOnError: true);
    await subscription.asFuture<void>();
  }
}

class _InvalidReleaseResponse implements Exception {
  const _InvalidReleaseResponse();
}
