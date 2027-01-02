part of 'external_backup_decrypt_dialog.dart';

class BackupRulesPage extends StatefulWidget {
  const BackupRulesPage({super.key});
  @override
  State<BackupRulesPage> createState() => _RulesState();
}

class _RulesState extends State<BackupRulesPage> {
  late Future<Set<BackupFormat>> stored = _read();
  Future<Set<BackupFormat>> _read() async {
    final saved = <BackupFormat>{};
    for (final kind in BackupFormat.values) {
      if (await coveSecureStorage.read(key: _key(kind)) != null) {
        saved.add(kind);
      }
    }
    return saved;
  }

  Future<void> _edit(BackupFormat kind, bool exists) async {
    if (exists) {
      final action = await showCoveDialog<String>(
        context,
        builder: (context) => CoveDialog(
          title: Text(kind.label),
          content: const Text('已保存本机规则。删除后再次导入该格式时需重新提供参数。'),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(context),
            ),
            CoveDialogAction(
              label: '删除规则',
              onPressed: () => Navigator.pop(context, 'delete'),
            ),
            CoveDialogAction(
              label: '替换规则',
              onPressed: () => Navigator.pop(context, 'replace'),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return;
      if (action == 'delete') {
        await _save(kind, null);
        return;
      }
    }
    final choice = await showCoveDialog<_Choice>(
      context,
      builder: (_) => _RuleDialog(kind, false, manage: true),
    );
    if (choice != null && mounted) await _save(kind, choice.rule);
  }

  Future<void> _save(BackupFormat kind, BackupRule? rule) async {
    try {
      if (rule == null) {
        await coveSecureStorage.delete(key: _key(kind));
      } else {
        final bytes = await rule.deriveKey();
        if (kind == BackupFormat.rodel &&
            (bytes.length != 16 || rule.algorithm != BackupCipher.cbc)) {
          throw const FormatException();
        }
        await coveSecureStorage.write(
          key: _key(kind),
          value: jsonEncode(rule.toJson()),
        );
      }
      if (mounted) setState(() => stored = _read());
    } on FormatException {
      if (mounted) showCoveFeedback(context, '密钥或算法不符合格式要求');
    } on Object {
      if (mounted) showCoveFeedback(context, '无法更新本机安全存储');
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: '管理解密规则',
    children: [
      FutureBuilder<Set<BackupFormat>>(
        future: stored,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('无法读取本机安全存储'));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          return CoveSettingsSection(
            title: '本机规则',
            description: '密钥仅保存在当前设备，不会随备份同步。规则是否匹配将在导入备份时验证。',
            children: [
              for (final kind in BackupFormat.values)
                CoveSettingsTile(
                  icon: Icons.key_outlined,
                  title: kind.label,
                  subtitle: snapshot.data!.contains(kind)
                      ? '已保存 · 替换或删除'
                      : '未保存 · 添加规则',
                  onTap: () => _edit(kind, snapshot.data!.contains(kind)),
                ),
            ],
          );
        },
      ),
    ],
  );
}
