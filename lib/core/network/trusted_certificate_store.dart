import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../storage/cove_secure_storage.dart';

String certificateKey(String host, int port) => '${host.toLowerCase()}:$port';
String certificateFingerprint(List<int> der) => sha256
    .convert(der)
    .bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join(':')
    .toUpperCase();

class TrustedServerCertificate {
  const TrustedServerCertificate({
    required this.host,
    required this.port,
    required this.sha256Fingerprint,
    required this.subject,
    required this.issuer,
    required this.validFrom,
    required this.validUntil,
    required this.trustedAt,
  });
  final String host, sha256Fingerprint, subject, issuer;
  final int port;
  final DateTime validFrom, validUntil, trustedAt;
  String get key => certificateKey(host, port);
  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'fingerprint': sha256Fingerprint,
    'subject': subject,
    'issuer': issuer,
    'start': validFrom.millisecondsSinceEpoch,
    'end': validUntil.millisecondsSinceEpoch,
    'time': trustedAt.millisecondsSinceEpoch,
  };
  factory TrustedServerCertificate.fromJson(Map m) => TrustedServerCertificate(
    host: m['host'],
    port: m['port'],
    sha256Fingerprint: m['fingerprint'],
    subject: m['subject'],
    issuer: m['issuer'],
    validFrom: DateTime.fromMillisecondsSinceEpoch(m['start']),
    validUntil: DateTime.fromMillisecondsSinceEpoch(m['end']),
    trustedAt: DateTime.fromMillisecondsSinceEpoch(m['time'] ?? 0),
  );
}

enum CertificateStatus { trusted, untrusted, fingerprintChanged }

class TrustedCertificateStore extends ChangeNotifier {
  static final local = TrustedCertificateStore();
  static const _channel = MethodChannel('cove_player/trusted_certificates');
  static const _key = 'local.tls.pins.v1';
  final _records = <String, TrustedServerCertificate>{};
  final _pending = <String, TrustedServerCertificate>{};
  Iterable<TrustedServerCertificate> get records => _records.values;
  Iterable<TrustedServerCertificate> get pending => _pending.values;
  TrustedServerCertificate? lookup(String host, int port) =>
      _records[certificateKey(host, port)];
  TrustedServerCertificate? challenge(Uri uri) =>
      _pending[certificateKey(uri.host, uri.port)];
  ({CertificateStatus status, String? previous, String current}) verify(
    String host,
    int port,
    List<int> derBytes,
  ) {
    final old = lookup(host, port)?.sha256Fingerprint;
    final current = certificateFingerprint(derBytes);
    return (
      status: old == null
          ? CertificateStatus.untrusted
          : old == current
          ? CertificateStatus.trusted
          : CertificateStatus.fingerprintChanged,
      previous: old,
      current: current,
    );
  }

  void report(TrustedServerCertificate c) {
    if (_pending[c.key]?.sha256Fingerprint == c.sha256Fingerprint) return;
    if (_pending.length >= 24) _pending.remove(_pending.keys.first);
    _pending[c.key] = c;
    notifyListeners();
  }

  Future<void> initialize() async {
    if (kIsWeb) return;
    final data = await coveSecureStorage.read(key: _key);
    if (data != null) {
      for (final m in jsonDecode(data) as List) {
        final record = TrustedServerCertificate.fromJson(m);
        _records[record.key] = record;
      }
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'rejected') {
          report(TrustedServerCertificate.fromJson(call.arguments as Map));
        }
      });
      await _sync(_records);
    }
  }

  Future<void> _sync(Map<String, TrustedServerCertificate> values) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('replace', {
        for (final c in values.values) c.key: c.sha256Fingerprint,
      });
    }
  }

  Future<void> trust(TrustedServerCertificate c) => _change((next) {
    next[c.key] = TrustedServerCertificate.fromJson({
      ...c.toJson(),
      'time': DateTime.now().millisecondsSinceEpoch,
    });
  });
  Future<void> revoke(String host, int port) =>
      _change((next) => next.remove(certificateKey(host, port)));
  Future<void> clear() => _change((next) => next.clear());
  Future<void> _tail = Future.value();
  Future<void> _change(
    void Function(Map<String, TrustedServerCertificate>) edit,
  ) {
    final op = _tail.then((_) async {
      final next = {..._records};
      edit(next);
      if (identical(this, local)) {
        await coveSecureStorage.write(
          key: _key,
          value: jsonEncode(next.values.toList()),
        );
        try {
          await _sync(next);
        } on Object {
          await coveSecureStorage.write(
            key: _key,
            value: jsonEncode(_records.values.toList()),
          );
          rethrow;
        }
      }
      _records
        ..clear()
        ..addAll(next);
      _pending.removeWhere(
        (key, c) => next[key]?.sha256Fingerprint == c.sha256Fingerprint,
      );
      notifyListeners();
    });
    _tail = op.catchError((Object _) {
      /* 调用方通过 op 收到错误，队列仍可继续。 */
    });
    return op;
  }
}
