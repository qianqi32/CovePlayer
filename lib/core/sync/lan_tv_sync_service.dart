import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

class LanTvPairing {
  const LanTvPairing({required this.baseUrl, required this.pairingId, required this.key});
  final Uri baseUrl;
  final String pairingId;
  final SecretKey key;

  factory LanTvPairing.fromQr(String raw) {
    final value = jsonDecode(raw) as Map<String, dynamic>;
    final uri = Uri.parse(value['url'] as String);
    if (!{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty || uri.hasQuery || uri.hasFragment) {
      throw const FormatException('配对地址无效');
    }
    if (!LanTvSyncService.isLanAddress(uri.host)) throw const FormatException('只允许局域网地址');
    final id = value['pairingId'] as String? ?? '';
    final encoded = value['key'] as String? ?? '';
    final key = base64Url.decode(base64Url.normalize(encoded));
    if (id.isEmpty || key.length != 32) throw const FormatException('配对二维码已损坏');
    return LanTvPairing(baseUrl: uri, pairingId: id, key: SecretKey(key));
  }
}

class LanTvSyncService {
  LanTvSyncService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _aead = AesGcm.with256bits();
  final _paired = <String, LanTvPairing>{};

  void dispose() => _client.close();
  List<String> get pairedTvIds => List.unmodifiable(_paired.keys);

  Future<String> pair(LanTvPairing pairing, {String deviceName = 'CovePlayer'}) async {
    final response = await _client.post(pairing.baseUrl.resolve('/pair'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({
      'pairingId': pairing.pairingId,
      'key': base64UrlEncode(await pairing.key.extractBytes()),
      'deviceName': deviceName,
    })).timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) throw StateError('电视拒绝配对（HTTP ${response.statusCode}）');
    final id = (jsonDecode(response.body) as Map<String, dynamic>)['deviceId'] as String?;
    if (id == null || id.isEmpty) throw const FormatException('电视返回的设备编号无效');
    _paired[id] = pairing;
    return id;
  }

  Future<Map<String, dynamic>> push(String deviceId, Map<String, dynamic> groups) async {
    final pairing = _paired[deviceId];
    if (pairing == null) throw StateError('电视尚未配对');
    final nonce = _randomNonce();
    final box = await _aead.encrypt(utf8.encode(jsonEncode(groups)), secretKey: pairing.key, nonce: nonce);
    final response = await _client.post(pairing.baseUrl.resolve('/sync'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({
      'deviceId': deviceId,
      'nonce': base64UrlEncode(nonce),
      'ciphertext': base64UrlEncode([...box.cipherText, ...box.mac.bytes]),
    })).timeout(const Duration(seconds: 8));
    if (response.statusCode == 401) { _paired.remove(deviceId); throw StateError('电视授权已撤销'); }
    if (response.statusCode != 200) throw StateError('同步失败（HTTP ${response.statusCode}）');
    return (jsonDecode(response.body) as Map).cast<String, dynamic>();
  }

  void revokeLocal(String deviceId) => _paired.remove(deviceId);
  List<int> _randomNonce() => List<int>.generate(12, (_) => Random.secure().nextInt(256));
  static bool isLanAddress(String host) {
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((part) => part == null || part < 0 || part > 255)) return host == 'localhost' || host == '::1';
    return parts[0] == 127 || parts[0] == 10 || parts[0] == 192 && parts[1] == 168 || parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31;
  }
}
