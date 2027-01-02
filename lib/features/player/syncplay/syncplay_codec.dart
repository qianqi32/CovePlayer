import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'syncplay_models.dart';

class SyncplayCodec {
  static const maxLineBytes = 32 * 1024;
  static String line(Map<String, dynamic> value) => '${jsonEncode(value)}\r\n';

  static Map<String, dynamic> startTls() => {'TLS': {'startTLS': 'send'}};

  static Map<String, dynamic> hello(SyncplayConfig config) => {
    'Hello': {
      'username': config.username,
      if (config.password?.isNotEmpty == true) 'password': md5.convert(utf8.encode(config.password!)).toString(),
      'room': {'name': config.room},
      'version': '1.2.255', 'realversion': '1.7.3',
      'features': {'sharedPlaylists': false, 'chat': true, 'featureList': true, 'readiness': true, 'managedRooms': false},
    },
  };

  static Map<String, dynamic> setFile(String name, double duration) => {'Set': {'file': {'name': _safeName(name), 'size': 0, 'duration': duration}}};
  static Map<String, dynamic> setReady(bool ready) => {'Set': {'ready': {'isReady': ready, 'manuallyInitiated': true}}};
  static Map<String, dynamic> setRoom(String room) => {'Set': {'room': {'name': room}}};
  static Map<String, dynamic> state({required double position, required bool paused, bool? doSeek, int? clientIgnore, int? serverIgnore, double? latency, double clientRtt = 0}) => {
    'State': {'playstate': {'position': position, 'paused': paused, 'doSeek': ?doSeek}, 'ping': {'latencyCalculation': latency, 'clientLatencyCalculation': clientRtt, 'clientRtt': clientRtt}, 'ignoringOnTheFly': {'client': ?clientIgnore, 'server': ?serverIgnore}},
  };
  static Map<String, dynamic> chat(String message) => {'Chat': message};

  static SyncplayEnvelope decode(Map<String, dynamic> value) {
    if (value['TLS'] is Map) return SyncplayEnvelope.tls((value['TLS'] as Map)['startTLS']?.toString() == 'true');
    if (value['Chat'] is String) return SyncplayEnvelope.chat('', value['Chat'] as String);
    if (value['Chat'] is Map) { final chat = value['Chat'] as Map; return SyncplayEnvelope.chat(chat['username']?.toString() ?? '', chat['message']?.toString() ?? ''); }
    if (value['Error'] != null) return SyncplayEnvelope.error(value['Error'].toString());
    if (value['List'] is Map) return SyncplayEnvelope.peers(_peers((value['List'] as Map)['users']));
    if (value['State'] is Map) return SyncplayEnvelope.remoteState(_state(value['State'] as Map));
    return const SyncplayEnvelope.unknown();
  }

  static List<SyncplayPeer> _peers(Object? raw) => raw is Map ? raw.entries.map((e) { final item = e.value is Map ? e.value as Map : const {}; return SyncplayPeer(username: e.key.toString(), fileName: item['file'] is Map ? (item['file'] as Map)['name']?.toString() : null, durationSeconds: (item['file'] is Map ? (item['file'] as Map)['duration'] as num? : null)?.toDouble(), isReady: item['ready'] is Map ? (item['ready'] as Map)['isReady'] as bool? : null); }).toList() : const [];
  static SyncplayRemoteState _state(Map value) { final play = value['playstate'] as Map? ?? const {}; final ping = value['ping'] as Map? ?? const {}; final ignore = value['ignoringOnTheFly'] as Map? ?? const {}; return SyncplayRemoteState(position: (play['position'] as num?)?.toDouble() ?? 0, paused: play['paused'] == true, doSeek: play['doSeek'] == true, setBy: play['setBy']?.toString(), serverIgnore: (ignore['server'] as num?)?.toInt(), clientRtt: (ping['clientRtt'] as num?)?.toDouble() ?? 0, serverRtt: (ping['serverRtt'] as num?)?.toDouble() ?? 0); }
  static String _safeName(String value) {
    final title = value.trim().split(RegExp(r'[?#]')).first;
    // 直链的最后一段也可能是签名或访问令牌。
    if (title.contains('://') || title.startsWith('//')) return '视频';
    final name = title.split(RegExp(r'[/\\]')).last.trim();
    if (name.isEmpty || RegExp(
      r'(token|api[_-]?key|password|authorization)\s*[:=]',
      caseSensitive: false,
    ).hasMatch(name)) {
      return '视频';
    }
    return String.fromCharCodes(name.runes.take(512));
  }
}

class SyncplayEnvelope {
  const SyncplayEnvelope._(this.kind, {this.tls, this.sender, this.message, this.error, this.peers, this.remote});
  const SyncplayEnvelope.tls(bool value) : this._('tls', tls: value);
  const SyncplayEnvelope.chat(String sender, String message) : this._('chat', sender: sender, message: message);
  const SyncplayEnvelope.error(String error) : this._('error', error: error);
  const SyncplayEnvelope.peers(List<SyncplayPeer> peers) : this._('peers', peers: peers);
  const SyncplayEnvelope.remoteState(SyncplayRemoteState remote) : this._('state', remote: remote);
  const SyncplayEnvelope.unknown() : this._('unknown');
  final String kind; final bool? tls; final String? sender; final String? message; final String? error; final List<SyncplayPeer>? peers; final SyncplayRemoteState? remote;
}

class SyncplayRemoteState {
  const SyncplayRemoteState({required this.position, required this.paused, required this.doSeek, this.setBy, this.serverIgnore, required this.clientRtt, required this.serverRtt});
  final double position; final bool paused; final bool doSeek; final String? setBy; final int? serverIgnore; final double clientRtt; final double serverRtt;
}
