import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../network/cove_user_agent.dart';
import '../network/cove_http_client.dart';

enum UpdateChannel { stable, preview }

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
    this.notes = '',
    this.apk,
    this.windows,
  });

  const ReleaseUpdateCheck.updateAvailable({
    required ReleaseVersion currentVersion,
    required ReleaseVersion latestVersion,
    required Uri releasePage,
    bool isPrerelease = false,
    String notes = '',
    ApkAsset? apk,
    WindowsAsset? windows,
  }) : this._(
         ReleaseUpdateStatus.updateAvailable,
         currentVersion: currentVersion,
         latestVersion: latestVersion,
         releasePage: releasePage,
         isPrerelease: isPrerelease,
         notes: notes,
         apk: apk,
         windows: windows,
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
  final String notes;
  final ApkAsset? apk;
  final WindowsAsset? windows;

  bool get hasUpdate => status == ReleaseUpdateStatus.updateAvailable;
}

class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion._(this.major, this.minor, this.patch, this.dev);

  static final _pattern = RegExp(
    r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})(?:-dev\.(0|[1-9]\d{0,8}))?(?:\+[a-zA-Z0-9.-]+)?$',
  );

  final int major;
  final int minor;
  final int patch;
  final int? dev;

  static ReleaseVersion? tryParse(String value) {
    final match = _pattern.firstMatch(value.trim());
    if (match == null) return null;
    return ReleaseVersion._(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      int.tryParse(match.group(4) ?? ''),
    );
  }

  @override
  int compareTo(ReleaseVersion other) {
    final majorComparison = major.compareTo(other.major);
    if (majorComparison != 0) return majorComparison;
    final minorComparison = minor.compareTo(other.minor);
    if (minorComparison != 0) return minorComparison;
    if (patch != other.patch) return patch.compareTo(other.patch);
    if (dev == other.dev) return 0;
    if (dev == null) return 1;
    return other.dev == null ? -1 : dev!.compareTo(other.dev!);
  }

  @override
  String toString() =>
      dev == null ? '$major.$minor.$patch' : '$major.$minor.$patch-dev.$dev';

  @override
  bool operator ==(Object other) =>
      other is ReleaseVersion &&
      major == other.major &&
      minor == other.minor &&
      patch == other.patch &&
      dev == other.dev;

  @override
  int get hashCode => Object.hash(major, minor, patch, dev);
}

class GitHubReleaseUpdateChecker implements ReleaseUpdateChecker {
  GitHubReleaseUpdateChecker({
    this.client,
    bool includePrereleases = false,
    UpdateChannel? channel,
    this.supportedAbis = const [],
    this.windowsPortable,
    this.timeout = const Duration(seconds: 8),
  }) : channel =
           channel ??
           (includePrereleases ? UpdateChannel.preview : UpdateChannel.stable);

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

  final UpdateChannel channel;
  final List<String> supportedAbis;
  final bool? windowsPortable;
  bool get includePrereleases => channel != UpdateChannel.stable;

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
        CoveNetworkSecurity.createClient(
          service: CoveNetworkService.updates,
          allowInvalidCertificates: false,
        );
    try {
      Map? data;
      if (includePrereleases) {
        try {
          final pointers = await _fetch(
            httpClient,
            Uri.https(
              'raw.githubusercontent.com',
              '/qianqi32/CovePlayer/channels/channels.json',
            ),
          );
          final raw = pointers is Map ? pointers[channel.name] : null;
          final version = raw is String ? ReleaseVersion.tryParse(raw) : null;
          if (version != null) {
            final entry = await _fetch(
              httpClient,
              Uri.https(
                'api.github.com',
                '/repos/qianqi32/CovePlayer/releases/tags/v$version',
              ),
            );
            if (entry is Map &&
                entry['tag_name'] == 'v$version' &&
                _latestRelease(entry) != null) {
              data = entry;
            }
          }
        } on Exception {
          // Preview channel falls back to listing releases when pointer fails.
        }
      }
      final payload =
          data ??
          await _fetch(
            httpClient,
            includePrereleases ? _releasesEndpoint : latestReleaseEndpoint,
          );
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
        notes: cleanNotes(latest.entry['body']),
        apk: ApkAsset.select(latest.entry['assets'], supportedAbis),
        windows: windowsPortable == null
            ? null
            : WindowsAsset.select(
                latest.entry['assets'],
                portable: windowsPortable!,
              ),
        releasePage: Uri.https(
          'github.com',
          '/qianqi32/CovePlayer/releases/tag/v$release',
        ),
      );
    } on Exception {
      return const ReleaseUpdateCheck.unavailable();
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<Object?> _fetch(http.Client httpClient, Uri endpoint) async {
    final abort = Completer<void>();
    final timer = Timer(timeout, () {
      if (!abort.isCompleted) abort.complete();
    });
    try {
      final request =
          http.AbortableRequest('GET', endpoint, abortTrigger: abort.future)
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
        throw const _InvalidReleaseResponse();
      }

      return await _readPayload(response, abort);
    } finally {
      timer.cancel();
    }
  }

  Future<Object?> _readPayload(
    http.StreamedResponse response,
    Completer<void> abort,
  ) async {
    final limit = includePrereleases
        ? maxResponseBytes * _pageSize
        : maxResponseBytes;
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

  ({ReleaseVersion version, bool isPrerelease, Map entry})? _latestRelease(
    Object? payload,
  ) {
    if (!includePrereleases && payload is List) return null;
    final entries = payload is List ? payload : [payload];
    ({ReleaseVersion version, bool isPrerelease, Map entry})? latest;
    for (final entry in entries) {
      if (entry is! Map || entry['draft'] != false) continue;
      final prerelease = entry['prerelease'];
      if (prerelease is! bool || (prerelease && !includePrereleases)) continue;
      final tag = entry['tag_name'];
      if (tag is! String || !tag.startsWith('v')) continue;
      final version = ReleaseVersion.tryParse(tag.substring(1));
      if (version == null ||
          tag != 'v$version' ||
          (version.dev != null && !includePrereleases)) {
        continue;
      }
      if (latest == null || version.compareTo(latest.version) > 0) {
        latest = (
          version: version,
          isPrerelease: prerelease || version.dev != null,
          entry: entry,
        );
      }
    }
    return latest;
  }

  Future<void> _discard(http.StreamedResponse response) async {
    final subscription = response.stream.listen(null, cancelOnError: true);
    await subscription.cancel();
  }
}

class _InvalidReleaseResponse implements Exception {
  const _InvalidReleaseResponse();
}

String cleanNotes(Object? body) {
  if (body is! String) return '';
  return body
      .split(RegExp(r'<table|## (?:下载|What.s Changed|New Contributors)'))
      .first
      .replaceAll(
        RegExp(r'!\[[^\]]*\]\([^)]*\)|<[^>]*>|\*\*|^#+\s*', multiLine: true),
        '',
      )
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .trim();
}

abstract interface class ReleaseAsset {
  Uri get url;
  int get size;
}

class WindowsAsset implements ReleaseAsset {
  const WindowsAsset._(this.url, this.size, this.sha256, this.portable);
  @override
  final Uri url;
  @override
  final int size;
  final String sha256;
  final bool portable;
  String get fileName => '$sha256.${portable ? 'zip' : 'exe'}';

  static WindowsAsset? select(Object? assets, {required bool portable}) {
    if (assets is! List) return null;
    final suffix = portable ? '_x64_portable.zip' : '_x64_installer.exe';
    for (final entry in assets.whereType<Map>()) {
      final name = entry['name'],
          size = entry['size'],
          digest = entry['digest'];
      final raw = entry['browser_download_url'];
      if (name is! String ||
          !name.startsWith('CovePlayer_windows_') ||
          !name.endsWith(suffix) ||
          name.length <= 'CovePlayer_windows_'.length + suffix.length ||
          size is! int ||
          size <= 0 ||
          size > 1024 * 1024 * 1024 ||
          digest is! String ||
          !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
          raw is! String) {
        continue;
      }
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.host == 'github.com' &&
          uri.userInfo.isEmpty &&
          uri.port == 443 &&
          uri.path.startsWith('/qianqi32/CovePlayer/releases/download/') &&
          uri.pathSegments.lastOrNull == name) {
        return WindowsAsset._(uri, size, digest.substring(7), portable);
      }
    }
    return null;
  }
}

class ApkAsset implements ReleaseAsset {
  const ApkAsset(this.url, this.size, this.sha256);
  @override
  final Uri url;
  @override
  final int size;
  final String? sha256;
  static ApkAsset? select(Object? assets, List<String> abis) {
    if (assets is! List) return null;
    for (final abi in ['arm64-v8a', 'armeabi-v7a'].where(abis.contains)) {
      for (final a in assets.whereType<Map>()) {
        final name = a['name'],
            size = a['size'],
            digest = a['digest'],
            raw = a['browser_download_url'];
        if (name is! String ||
            !RegExp(r'^CovePlayer_android_.+_(arm64-v8a|armeabi-v7a)\.apk$')
                .hasMatch(name) ||
            !name.endsWith('_$abi.apk') ||
            size is! int ||
            size <= 0 ||
            raw is! String) {
          continue;
        }
        if (digest != null &&
            (digest is! String ||
                !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest))) {
          continue;
        }
        final uri = Uri.tryParse(raw);
        if (uri != null &&
            uri.scheme == 'https' &&
            uri.host == 'github.com' &&
            uri.pathSegments.lastOrNull == name) {
          return ApkAsset(uri, size, (digest as String?)?.substring(7));
        }
      }
    }
    return null;
  }
}
