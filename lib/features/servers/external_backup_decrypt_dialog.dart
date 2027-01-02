import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../app/cove_feedback.dart';
import '../../core/storage/cove_secure_storage.dart';
import 'batch_server_import.dart';
import 'external_backup_crypto.dart';
import 'server_batch_importer.dart';

part 'external_backup_rules.dart';

String _key(BackupFormat format) =>
    'local.backupRule.${format == BackupFormat.yambyLegacyServers ? 'yambyEncrypted' : format.name}';

typedef _Choice = ({BackupRule rule, bool save});

const backupFileExtensions = ['json', 'lpbak', 'rpb', 'gz', 'zip'];

Future<List<BatchServerParseResult>?> decodeBackupWithPrompt(
  BuildContext context, {
  XFile? dropped,
}) async {
  try {
    final file =
        dropped ??
        await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(
              label: '播放器备份',
              extensions: backupFileExtensions,
              mimeTypes: ['*/*'],
            ),
          ],
        );
    if (file == null || !context.mounted) return null;
    if (await file.length() > ServerBatchImporter.limit) {
      if (context.mounted) showCoveFeedback(context, '备份文件超过 4 MiB');
      return null;
    }
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    return await _decode(context, bytes, fileName: file.name);
  } on Object {
    if (context.mounted) {
      showCoveFeedback(context, '无法读取服务器备份，请检查格式与解压后大小（上限 4 MiB）');
    }
    return null;
  }
}

Future<List<BatchServerParseResult>?> _decode(
  BuildContext context,
  Uint8List bytes, {
  required String fileName,
}) async {
  final rules = <BackupFormat, BackupRule>{};
  final tried = <BackupFormat>{};
  final save = <BackupFormat>{};
  while (context.mounted) {
    try {
      final rows = await ServerBatchImporter.decode(
        bytes,
        rules: rules,
        fileName: fileName,
      );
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
  const _RuleDialog(this.kind, this.retry, {this.manage = false});
  final bool manage;
  final BackupFormat kind;
  final bool retry;
  @override
  State<_RuleDialog> createState() => _RuleState();
}

class _RuleState extends State<_RuleDialog> {
  final keyInput = TextEditingController(), iv = TextEditingController();
  final salt = TextEditingController(), iterations = TextEditingController();
  bool pbkdf = false, saltHex = false;
  int? bits;
  var algorithm = BackupCipher.cbc;
  bool save = false, keyHex = false, ivHex = false, hashKey = false;
  String mode = 'direct';
  String? error;
  bool manual = false;
  @override
  void initState() {
    super.initState();
    if (widget.kind == BackupFormat.rodel) {
      bits = 128;
      keyHex = true;
      ivHex = true;
    }
  }

  @override
  void dispose() {
    keyInput.dispose();
    iv.dispose();
    salt.dispose();
    iterations.dispose();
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
        bits = rule.keyBits;
        salt.text = rule.salt;
        saltHex = rule.saltHex;
        pbkdf = rule.iterations != null;
        iterations.text = rule.iterations?.toString() ?? '';
        error = null;
        manual = false;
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
    final count = int.tryParse(iterations.text);
    if (pbkdf &&
        (salt.text.isEmpty || count == null || count < 1 || count > 600000)) {
      setState(() => error = '请填写盐值及 1 至 600000 的迭代次数');
      return;
    }
    final rule = BackupRule(
      keyBits: bits,
      iterations: pbkdf ? count : null,
      salt: pbkdf ? salt.text : '',
      saltHex: saltHex,
      algorithm: algorithm,
      key: keyInput.text,
      iv: algorithm == BackupCipher.ecb || mode == 'key-head16' ? '' : iv.text,
      keyHex: keyHex,
      ivHex: ivHex,
      hashKey: hashKey,
      ivMode: mode,
    );
    Navigator.pop(context, (rule: rule, save: widget.manage || save));
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text(
      widget.manage
          ? '${widget.kind.label} 解密规则'
          : '检测到 ${widget.kind.label} 加密备份',
    ),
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
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: load,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('导入本地解密规则 JSON'),
              ),
              if (keyInput.text.isNotEmpty && !manual)
                Text('已填写 ${algorithm.name.toUpperCase()} 规则'),
              TextButton.icon(
                icon: Icon(manual ? Icons.expand_less : Icons.expand_more),
                onPressed: () => setState(() => manual = !manual),
                label: const Text('手动配置解密参数'),
              ),
              if (manual) ..._parameters(),
              if (!widget.manage)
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
        label: widget.manage ? '保存到本机' : '解密并预览',
        onPressed: submit,
        tone: CoveButtonTone.filled,
      ),
    ],
  );
  List<Widget> _parameters() => [
    DropdownButton<BackupCipher>(
      isExpanded: true,
      value: algorithm,
      items: const [
        DropdownMenuItem(
          value: BackupCipher.cbc,
          child: Text('AES-128/256-CBC · PKCS#7'),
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
    DropdownButton<int>(
      isExpanded: true,
      value: bits ?? 0,
      items: const [
        DropdownMenuItem(value: 0, child: Text('自动位数（PBKDF2 默认 256）')),
        DropdownMenuItem(value: 128, child: Text('128 位')),
        DropdownMenuItem(value: 256, child: Text('256 位')),
      ],
      onChanged: (v) => setState(() => bits = v == 0 ? null : v),
    ),
    DropdownButton<String>(
      isExpanded: true,
      value: pbkdf
          ? 'pbkdf2'
          : hashKey
          ? 'sha256'
          : 'raw',
      items: const [
        DropdownMenuItem(value: 'raw', child: Text('直接字节')),
        DropdownMenuItem(value: 'sha256', child: Text('SHA-256 摘要')),
        DropdownMenuItem(value: 'pbkdf2', child: Text('PBKDF2-HMAC-SHA256')),
      ],
      onChanged: (v) => setState(() {
        pbkdf = v == 'pbkdf2';
        hashKey = v == 'sha256';
      }),
    ),
    if (pbkdf) ...[
      _secret(salt, '盐值', saltHex, (v) => saltHex = v),
      CoveTextField(controller: iterations, label: '迭代次数（1 至 600000）'),
    ],
    if (algorithm != BackupCipher.ecb) ...[
      if (mode != 'key-head16')
        _secret(iv, 'IV（留空从密文开头读取）', ivHex, (v) => ivHex = v),
      DropdownButton<String>(
        isExpanded: true,
        value: mode,
        items: const [
          DropdownMenuItem(value: 'key-head16', child: Text('派生密钥前 16 字节')),
          DropdownMenuItem(value: 'direct', child: Text('IV 直接字节')),
          DropdownMenuItem(value: 'first', child: Text('SHA-256 前 16 字节')),
          DropdownMenuItem(value: 'last', child: Text('SHA-256 后 16 字节')),
        ],
        onChanged: (v) => setState(() => mode = v!),
      ),
    ],
  ];
}
