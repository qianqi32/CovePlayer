import 'package:flutter/material.dart';

import '../../core/network/trusted_certificate_store.dart';

const certificateNotice =
    'MPV 网络层无法按单主机指纹校验，使用自签证书时遵循 MPV 证书验证开关。旧版忽略证书设置仅用于 MPV，其他连接请逐台核对。';

Future<bool> reviewCertificate(
  BuildContext context,
  TrustedServerCertificate cert, {
  bool revoke = false,
}) async {
  final store = TrustedCertificateStore.local;
  final previous = store.lookup(cert.host, cert.port);
  final changed =
      previous != null && previous.sha256Fingerprint != cert.sha256Fingerprint;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        changed ? '服务器证书指纹已变化' : cert.key,
        style: changed
            ? TextStyle(color: Theme.of(ctx).colorScheme.error)
            : null,
      ),
      content: SingleChildScrollView(
        child: SelectableText(
          [
            if (changed) cert.key,
            '主体  ${cert.subject}',
            '签发者  ${cert.issuer}',
            '有效期  ${cert.validFrom.toLocal()} 至 ${cert.validUntil.toLocal()}',
            'SHA-256\n${cert.sha256Fingerprint}',
            if (changed) '原指纹\n${previous.sha256Fingerprint}',
            if (revoke)
              '信任时间  ${cert.trustedAt.toLocal()}'
            else
              '请通过 NAS 管理界面核对指纹。无法核实时请取消。',
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(revoke ? '撤销信任' : '信任此服务器'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    if (revoke) {
      await store.revoke(cert.host, cert.port);
    } else {
      await store.trust(cert);
    }
    return true;
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('未能保存证书信任记录')));
    }
    return false;
  }
}

Future<bool> reviewRejectedServer(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  final cert = TrustedCertificateStore.local.challenge(uri);
  if (cert == null) return false;
  return reviewCertificate(context, cert);
}

class TrustedCertificatesPage extends StatelessWidget {
  const TrustedCertificatesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = TrustedCertificateStore.local;
    return Scaffold(
      appBar: AppBar(title: const Text('已信任的自签证书')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(certificateNotice),
            for (final c in store.pending)
              ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text(c.key),
                subtitle: Text(
                  store.lookup(c.host, c.port) == null ? '待核对' : '服务器证书指纹已变化',
                ),
                onTap: () => reviewCertificate(context, c),
              ),
            if (store.records.isEmpty) const ListTile(title: Text('本机暂无信任记录')),
            for (final c in store.records)
              ListTile(
                title: Text(c.key),
                subtitle: Text(c.issuer),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => reviewCertificate(context, c, revoke: true),
              ),
          ],
        ),
      ),
    );
  }
}
