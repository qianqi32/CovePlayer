import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/network/trusted_certificate_store.dart';

void main() {
  test(
    'TOFU isolates ports, rejects replacement and honors revocation',
    () async {
      final store = TrustedCertificateStore();
      final now = DateTime.now();
      final data = [1, 2, 3];
      expect(
        store.verify('nas', 443, data).status,
        CertificateStatus.untrusted,
      );
      await store.trust(
        TrustedServerCertificate(
          host: 'NAS',
          port: 443,
          sha256Fingerprint: certificateFingerprint(data),
          subject: 'NAS',
          issuer: 'NAS',
          validFrom: now,
          validUntil: now,
          trustedAt: now,
        ),
      );
      expect(store.verify('nas', 443, data).status, CertificateStatus.trusted);
      expect(
        store.verify('nas', 8443, data).status,
        CertificateStatus.untrusted,
      );
      final changed = store.verify('nas', 443, [4]);
      expect(changed.status, CertificateStatus.fingerprintChanged);
      expect(changed.current, isNot(changed.previous));
      await store.revoke('nas', 443);
      expect(
        store.verify('nas', 443, data).status,
        CertificateStatus.untrusted,
      );
    },
  );
}
