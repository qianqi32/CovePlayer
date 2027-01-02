import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../app/windows_window_controls.dart';
import '../../core/storage/app_preferences.dart';
import 'external_backup_decrypt_dialog.dart';
import 'server_import_flow.dart';
import 'session_controller.dart';

enum _Player {
  hills('Hills', 'V3 或明文 JSON', '选择 Hills 备份或已解密的 JSON。双表记录会按账号合并，并保留命名线路。'),
  yamby(
    'Yamby',
    '新版 configs 与旧版 servers',
    '选择 Yamby 导出的 JSON。优先读取 configs，合并已保存的同名同地址账号。',
  ),
  capyplayer('CapyPlayer', '加密或明文 JSON', '选择含服务器数据表的备份，支持备用线路和服务器图标。'),
  linplayer(
    'LinPlayer',
    'LPBAK 或 CommonConfig JSON',
    '选择带互通配置的备份文件，随文件提供的密钥会在本机读取。',
  ),
  wwplayer(
    'WWPlayer',
    'WebDAV 配置 V2 · JSON',
    '从 WebDAV 下载 wwplayer-config.json 后选择该文件。使用当前线路作为主线路，不迁移首页或应用设置。',
  ),
  rodel(
    '小幻影视',
    'Rodel · RPB 或明文 config.json',
    '选择原始或解密后的 RPB，也可选择已解密的 config.json。仅读取 Emby 连接器，不导入历史记录。',
  );

  const _Player(this.title, this.formats, this.help);
  final String title, formats, help;
}

Future<void> openPlayerMigration(
  BuildContext context,
  SessionController session,
  AppPreferences preferences, {
  VoidCallback? onText,
}) async {
  final text = await Navigator.of(context).push(
    covePageRoute<bool>(
      preferences: preferences,
      builder: (_) => _MigrationPage(session, preferences, onText != null),
    ),
  );
  if (text == true && context.mounted) onText?.call();
}

class _MigrationPage extends StatefulWidget {
  const _MigrationPage(this.session, this.preferences, this.showText);
  final SessionController session;
  final AppPreferences preferences;
  final bool showText;
  @override
  State<_MigrationPage> createState() => _MigrationState();
}

class _MigrationState extends State<_MigrationPage> {
  bool busy = false;
  bool dropEnabled = false;
  @override
  void initState() {
    super.initState();
    unawaited(_listenForDrop());
  }

  Future<void> _listenForDrop() async {
    final enabled = await CoveWindowsWindowControls.setBackupDropHandler((
      path,
    ) {
      if (mounted && !busy && ModalRoute.of(context)?.isCurrent == true) {
        if (!backupFileExtensions.contains(
          path.split('.').last.toLowerCase(),
        )) {
          showCoveFeedback(context, '请拖入一个支持的备份文件');
          return;
        }
        unawaited(_pick(XFile(path)));
      }
    });
    if (mounted && enabled) setState(() => dropEnabled = true);
  }

  @override
  void dispose() {
    unawaited(CoveWindowsWindowControls.setBackupDropHandler(null));
    super.dispose();
  }

  Future<void> _pick([XFile? dropped]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final parsed = await decodeBackupWithPrompt(context, dropped: dropped);
      if (parsed == null || !mounted) return;
      await confirmServerImport(
        context,
        parsed,
        widget.session,
        widget.preferences,
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _guide(_Player player) async {
    final choose = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text('从 ${player.title} 导入'),
        content: Text(player.help),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: '选择备份文件',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (choose == true && mounted) await _pick();
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: '从其他播放器导入',
    showCupertinoLeadingIcons: true,
    children: [
      CoveSettingsSection(
        description: '仅迁移服务器和账号。文件在本机解析，预览确认后才联网验证，已有服务器按身份合并。',
        children: [
          CoveSettingsTile(
            icon: Icons.file_upload_outlined,
            title: busy ? '正在读取备份…' : '选择备份文件',
            subtitle:
                '${dropEnabled ? "也可将文件拖入此窗口 · " : ""}自动识别 JSON、LPBAK、RPB、GZ、ZIP',
            leading: busy
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator.adaptive(),
                  )
                : null,
            enabled: !busy,
            onTap: () => _pick(),
          ),
          if (widget.showText)
            CoveSettingsTile(
              icon: Icons.paste_outlined,
              title: '从文本批量添加',
              enabled: !busy,
              onTap: () => Navigator.pop(context, true),
            ),
        ],
      ),
      CoveSettingsSection(
        title: '支持的播放器',
        children: [
          for (final player in _Player.values)
            CoveSettingsTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/importers/${player.name}.png',
                  width: 34,
                  height: 34,
                ),
              ),
              icon: Icons.movie_outlined,
              title: player.title,
              subtitle: player.formats,
              enabled: !busy,
              onTap: () => _guide(player),
            ),
        ],
      ),
      CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: Icons.key_outlined,
            title: '管理解密规则',
            subtitle: '仅在本机保存，不随备份同步',
            enabled: !busy,
            onTap: () => Navigator.of(context).push(
              covePageRoute<void>(
                preferences: widget.preferences,
                builder: (_) => const BackupRulesPage(),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
