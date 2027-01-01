part of 'playback_target.dart';

extension _RemotePlaybackSources on PlaybackResolver {
  String? _remoteDirectSourceUrl(Map<String, dynamic> mediaSource) {
    final path = mediaSource['Path'] as String?;
    final uri = path == null ? null : Uri.tryParse(path);
    return uri != null && _isHttpUrl(uri) ? path : null;
  }

  bool _isRemoteMediaSource(Map<String, dynamic> mediaSource) {
    if (mediaSource['IsRemote'] == true) return true;
    final path = mediaSource['Path'] as String?;
    final uri = Uri.tryParse(path ?? '');
    final value = (uri?.path ?? path ?? '').trim().toLowerCase();
    return value.endsWith('.strm');
  }

  /// Emya exposes remote STRM media through this trusted server endpoint,
  /// which then redirects the media request to its provider. Treat it as a
  /// remote direct source so a first-open failure can request a transcode.
  bool _canUseServerRedirect(
    Server server,
    String? value, {
    required bool onlyRoute,
  }) {
    if (value == null || !_isEmyaRedirectSource(value)) return false;
    final raw = Uri.tryParse(value);
    if (raw == null ||
        raw.userInfo.isNotEmpty ||
        (raw.hasAuthority && !_isTrustedServerUrl(server, raw))) {
      return false;
    }
    final resolved = _authenticatedUrl(
      server,
      _withStreamPrefix(server, value),
    );
    return _isTrustedServerUrl(server, resolved) &&
        (onlyRoute || failedRedirect != resolved);
  }

  bool _isEmyaRedirectSource(String? value) {
    if (value == null || value.trim().isEmpty) return false;
    final segments = Uri.tryParse(value)?.pathSegments;
    return segments != null &&
        segments.length >= 3 &&
        segments[segments.length - 3].toLowerCase() == 'videos' &&
        segments.last.toLowerCase() == 'original.strm';
  }
}
