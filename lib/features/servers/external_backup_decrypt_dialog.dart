import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_feedback.dart';
import '../../core/storage/cove_secure_storage.dart';
import 'batch_server_import.dart';
import 'external_backup_crypto.dart';
import 'server_batch_importer.dart';

String _key(BackupFormat format) => 'local.backupRule.${format.name}';

Future<void> clearBackupRules(BuildContext context) async {
  try {
    for (final kind in BackupFormat.values) {
      await coveSecureStorage.delete(key: _key(kind));
    }
    if (context.mounted) showCoveFeedback(context, '已清除本机备份解密参数');
  } catch (_) {
    if (context.mounted) showCoveFeedback(context, '未能清除本机解密参数');
  }
}

typedef _Choice = ({BackupRule rule, bool save});

Future<List<BatchServerParseResult>?> decodeBackupWithPrompt(
  BuildContext context,
  Uint8List bytes,
) async {
  final rules = <BackupFormat, BackupRule>{};
  final tried = <BackupFormat>{};
  final save = <BackupFormat>{};
  while (context.mounted) {
    try {
      final rows = await ServerBatchImporter.decode(bytes, rules: rules);
      if (rows.any((e) => e.isValid)) {
        for (final kind in save) {
          try {
            await coveSecureStorage.write(
              key: _key(kind),
              value: jsonEncode(rules[kind]!.toJson()),
            );
          } catch (_) {
            if (context.mounted) showCoveFeedback(context, '本机安全保存失败，本次仅临时使用');
          }
        }
      }
      return rows;
    } on EncryptedBackupRequiredException catch (e) {
      final kind = e.formatKind;
      if (tried.add(kind)) {
        try {
          final stored = await coveSecureStorage.read(key: _key(kind));
          if (stored != null) {
            rules[kind] = BackupRule.fromJson(jsonDecode(stored));
            continue;
          }
        } catch (_) {
          if (context.mounted) showCoveFeedback(context, '无法读取本机解密参数，请重新输入');
        }
      }
      if (!context.mounted) return null;
      final choice = await showCoveDialog<_Choice>(
        context,
        builder: (_) => _RuleDialog(kind, rules.containsKey(kind)),
      );
      if (choice == null) return null;
      rules[kind] = choice.rule;
      if (choice.save) {
        save.add(kind);
      } else {
        save.remove(kind);
      }
    }
  }
  return null;
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog(this.kind, this.retry);
  final BackupFormat kind;
  final bool retry;
  @override
  State<_RuleDialog> createState() => _RuleState();
}

class _RuleState extends State<_RuleDialog> {
  final keyInput = TextEditingController(), iv = TextEditingController();
  var algorithm = BackupCipher.cbc;
  bool save = false, keyHex = false, ivHex = false, hashKey = false;
  String mode = 'direct';
  String? error;
  @override
  void dispose() {
    keyInput.dispose();
    iv.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: '解密规则',
            extensions: ['json'],
            mimeTypes: ['application/json', 'text/plain'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 32768) throw const FormatException();
      final rule = BackupRule.fromJson(jsonDecode(await file.readAsString()));
      if (!mounted) return;
      setState(() {
        algorithm = rule.algorithm;
        keyInput.text = rule.key;
        iv.text = rule.iv;
        keyHex = rule.keyHex;
        ivHex = rule.ivHex;
        hashKey = rule.hashKey;
        mode = rule.ivMode;
        error = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = '规则 JSON 无效或超过 32 KiB');
    }
  }

  Widget _secret(
    TextEditingController field,
    String label,
    bool hex,
    ValueChanged<bool> change,
  ) => Row(
    children: [
      Expanded(
        child: CoveTextField(
          controller: field,
          label: '$label · ${hex ? "Hex" : "UTF-8"}',
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
        ),
      ),
      Checkbox(value: hex, onChanged: (v) => setState(() => change(v == true))),
      const Text('Hex'),
    ],
  );

  void submit() {
    if (keyInput.text.isEmpty) {
      setState(() => error = '请输入密钥');
      return;
    }
    final rule = BackupRule(
      algorithm: algorithm,
      key: keyInput.text,
      iv: algorithm == BackupCipher.ecb ? '' : iv.text,
      keyHex: keyHex,
      ivHex: ivHex,
      hashKey: hashKey,
      ivMode: mode,
    );
    Navigator.pop(context, (rule: rule, save: save));
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text('检测到 ${widget.kind.label} 加密备份'),
    content: Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('CovePlayer 不内置第三方软件密钥。请输入有权使用的本机解密参数或导入规则 JSON。'),
              if (widget.retry) const Text('解密失败，请检查参数与备份完整性。'),
              if (error != null) Text(error!),
              DropdownButton<BackupCipher>(
                isExpanded: true,
                value: algorithm,
                items: const [
                  DropdownMenuItem(
                    value: BackupCipher.cbc,
                    child: Text('AES-256-CBC · PKCS#7'),
                  ),
                  DropdownMenuItem(
                    value: BackupCipher.gcm,
                    child: Text('AES-128/256-GCM'),
                  ),
                  DropdownMenuItem(
                    value: BackupCipher.ecb,
                    child: Text('AES-128/256-ECB · PKCS#7'),
                  ),
                ],
                onChanged: (v) => setState(() => algorithm = v!),
              ),
              _secret(keyInput, 'Key', keyHex, (v) => keyHex = v),
              CheckboxListTile(
                value: hashKey,
                title: const Text('使用 SHA-256 摘要（默认直接字节）'),
                onChanged: (v) => setState(() => hashKey = v == true),
              ),
              if (algorithm != BackupCipher.ecb) ...[
                _secret(iv, 'IV（留空从密文开头读取）', ivHex, (v) => ivHex = v),
                DropdownButton<String>(
                  isExpanded: true,
                  value: mode,
                  items: const [
                    DropdownMenuItem(value: 'direct', child: Text('IV 直接字节')),
                    DropdownMenuItem(
                      value: 'first',
                      child: Text('SHA-256 前 16 字节'),
                    ),
                    DropdownMenuItem(
                      value: 'last',
                      child: Text('SHA-256 后 16 字节'),
                    ),
                  ],
                  onChanged: (v) => setState(() => mode = v!),
                ),
              ],
              TextButton(onPressed: load, child: const Text('导入外部规则 JSON')),
              CheckboxListTile(
                value: save,
                title: const Text('本机安全保存该格式参数'),
                onChanged: (v) => setState(() => save = v == true),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
      CoveDialogAction(
        label: '解密并预览',
        onPressed: submit,
        tone: CoveButtonTone.filled,
      ),
    ],
  );
}
