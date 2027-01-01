import '../../app/cove_cupertino_design.dart';

import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/xfile_text.dart';
import '../../core/storage/webdav_auto_sync_coordinator.dart';
import '../../core/storage/webdav_backup_service.dart';
import '../../core/storage/webdav_sync_service.dart';
import '../library/local_media_state_store.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import '../../player/platform_channel_contract.dart';
part 'webdav_backup_actions.dart';
part 'webdav_restore_actions.dart';

enum _BackupMode { local, webDav }

const _localConfigurationTypeGroup = XTypeGroup(
  label: 'CovePlayer preferences',
  extensions: ['json'],
  mimeTypes: ['application/json'],
  webWildCards: ['.json', 'application/json'],
);

enum DesktopBackupAction { exportLocal, importLocal, webDav }

class WebDavBackupPage extends StatefulWidget {
  const WebDavBackupPage({
    super.key,
    required this.preferences,
    required this.sessionController,
    this.initialAction,
  });

  final AppPreferences preferences;
  final SessionController sessionController;
  final DesktopBackupAction? initialAction;

  @override
  State<WebDavBackupPage> createState() => _WebDavBackupPageState();
}

class _WebDavBackupPageState extends State<WebDavBackupPage> {
  final _service = WebDavBackupService();
  final _formKey = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _userName = TextEditingController();
  final _password = TextEditingController();
  final _remotePath = TextEditingController(
    text: WebDavConfiguration.defaultRemoteDirectoryName,
  );
  var _mode = _BackupMode.local;
  var _busy = false;
  var _testingConnection = false;
  bool? _connectionResult;
  var _latestOnly = false;
  Set<WebDavBackupSection> _sections = {
    WebDavBackupSection.appPreferences,
    WebDavBackupSection.danmaku,
    WebDavBackupSection.serverSessions,
    WebDavBackupSection.playbackHistory,
  };

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.initialAction == DesktopBackupAction.webDav) {
      _mode = _BackupMode.webDav;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialAction == DesktopBackupAction.exportLocal) {
        _exportLocalPreferences();
      }
      if (widget.initialAction == DesktopBackupAction.importLocal) {
        _restoreLocalPreferencesFromFile();
      }
    });
  }

  Future<void> _load() async {
    try {
      final configuration = await _service.readConfiguration();
      final latestOnly = await _service.readLatestOnly();
      final sections = await _service.readBackupSections();
      if (!mounted) return;
      setState(() {
        _url.text = configuration.url;
        _userName.text = configuration.userName;
        _password.text = configuration.password;
        _remotePath.text = configuration.remotePath;
        _latestOnly = latestOnly;
        _sections = sections;
      });
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法读取 WebDAV 配置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  WebDavConfiguration _configuration() => WebDavConfiguration(
    url: _url.text,
    userName: _userName.text,
    password: _password.text,
    remotePath: _remotePath.text,
  );

  Future<T?> _run<T>(
    Future<T> Function(WebDavConfiguration configuration) action,
  ) async {
    if (!_formKey.currentState!.validate()) {
      _showMessage(
        context.l10n.text('请检查 WebDAV 配置'),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    }
    final l10n = context.l10n;
    final configuration = _configuration();
    setState(() => _busy = true);
    try {
      await _service.saveConfiguration(configuration);
      return await action(configuration);
    } on WebDavBackupException catch (error) {
      _showMessage(
        _localizedBackupError(l10n, error.message),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    } catch (error) {
      _showMessage(
        l10n.text('WebDAV 操作失败，请稍后重试'),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testConnection() async {
    final l10n = context.l10n;
    setState(() => _testingConnection = true);
    final connected = await _run((configuration) async {
      await _service.testConnection(configuration);
      return true;
    });
    if (!mounted) return;
    setState(() {
      _testingConnection = false;
      _connectionResult = connected == true;
    });
    if (connected == true) {
      _showMessage(l10n.text('连接成功'), severity: CoveFeedbackSeverity.success);
    }
  }

  void _updateState(VoidCallback change) => setState(change);

  void _showMessage(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
  }) {
    if (!mounted) return;
    showCoveFeedback(context, message, severity: severity);
  }

  @override
  void dispose() {
    _service.dispose();
    _url.dispose();
    _userName.dispose();
    _password.dispose();
    _remotePath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: CoveDesign.space16),
        child: CoveSegmentedControl<_BackupMode>(
          value: _mode,
          expanded: true,
          items: [
            CoveSegmentedItem(
              value: _BackupMode.local,
              label: context.l10n.text('本地备份'),
            ),
            const CoveSegmentedItem(value: _BackupMode.webDav, label: 'WebDAV'),
          ],
          onChanged: _busy ? null : (value) => setState(() => _mode = value),
        ),
      ),
      const SizedBox(height: CoveDesign.sectionGap),
      if (_mode == _BackupMode.local)
        ..._localBackupSections(context)
      else
        ..._webDavBackupSections(context),
    ];
    final body = Scrollbar(
      child: ListView(
        padding: CoveDesign.pagePadding.copyWith(bottom: CoveDesign.space32),
        children: children,
      ),
    );
    final title = context.l10n.text('备份与恢复');
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.cupertino) {
      return Form(
        key: _formKey,
        child: CoveSettingsPage(title: title, children: children),
      );
    }
    if (style == CoveInterfaceStyle.fluent) {
      return Form(
        key: _formKey,
        child: CovePageScaffold(title: title, body: body),
      );
    }
    return Form(
      key: _formKey,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: body,
      ),
    );
  }

  List<Widget> _localBackupSections(BuildContext context) => [
    CoveSettingsSection(
      title: context.l10n.text('本地备份'),
      children: [
        CoveSettingsTile(
          icon: Icons.save_alt_outlined,
          title: context.l10n.text('创建本地备份'),
          description: context.l10n.text('将外观、显示和播放偏好保存到文件'),
          enabled: !_busy,
          onTap: _busy ? null : _exportLocalPreferences,
        ),
        CoveSettingsTile(
          icon: Icons.folder_open_outlined,
          title: context.l10n.text('从本地备份恢复'),
          description: context.l10n.text('选择备份文件并恢复偏好'),
          enabled: !_busy,
          onTap: _busy ? null : _restoreLocalPreferencesFromFile,
        ),
      ],
    ),
    CoveSettingsSection(
      title: context.l10n.text('本地偏好'),
      children: [
        CoveSettingsTile(
          icon: Icons.copy_outlined,
          title: context.l10n.text('复制本地偏好'),
          description: context.l10n.text('将偏好复制到剪贴板'),
          enabled: !_busy,
          onTap: _busy ? null : _copyLocalPreferences,
        ),
        CoveSettingsTile(
          icon: Icons.content_paste_outlined,
          title: context.l10n.text('从剪贴板导入'),
          description: context.l10n.text('从剪贴板恢复偏好'),
          enabled: !_busy,
          onTap: _busy ? null : _restoreLocalPreferences,
        ),
      ],
    ),
  ];

  List<Widget> _webDavBackupSections(BuildContext context) => [
    CoveSettingsSection(
      title: context.l10n.text('WebDAV 连接'),
      children: [
        if (CoveDesignSystemScope.of(context) ==
            CoveInterfaceStyle.cupertino) ...[
          for (final (label, controller, hint) in [
            ('服务器地址', _url, 'https://dav.example.com/files'),
            ('用户名', _userName, '输入用户名'),
            ('密码（可选）', _password, '输入密码'),
            ('远端目录', _remotePath, '/CovePlayer'),
          ])
            CoveCupertinoInsetFieldRow(
              label: context.l10n.text(label),
              labelWidth: 96,
              child: cupertino.CupertinoTextFormFieldRow(
                padding: EdgeInsets.zero,
                controller: controller,
                enabled: !_busy,
                onChanged: (_) {
                  if (_connectionResult != null) {
                    setState(() => _connectionResult = null);
                  }
                },
                placeholder: hint,
                placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(
                  context,
                ),
                keyboardType: controller == _url
                    ? TextInputType.url
                    : TextInputType.text,
                obscureText: controller == _password,
                autocorrect: false,
                enableSuggestions: false,
                validator: controller == _password
                    ? null
                    : controller == _url
                    ? (value) => WebDavConfiguration.isSecureUrl(value ?? '')
                          ? null
                          : context.l10n.text('请输入有效的 HTTPS 地址')
                    : _required,
              ),
            ),
          _WebDavConnectionStatusTile(
            result: _connectionResult,
            testing: _testingConnection,
            onTest: _busy ? null : _testConnection,
          ),
        ] else
          Padding(
            padding: const EdgeInsets.all(CoveDesign.space16),
            child: Column(
              children: [
                CoveTextFormField(
                  controller: _url,
                  label: context.l10n.text('服务器地址'),
                  placeholder: 'https://dav.example.com/files',
                  keyboardType: TextInputType.url,
                  validator: (value) =>
                      WebDavConfiguration.isSecureUrl(value ?? '')
                      ? null
                      : context.l10n.text('请输入有效的 HTTPS 地址'),
                ),
                const SizedBox(height: CoveDesign.space12),
                CoveTextFormField(
                  controller: _userName,
                  label: context.l10n.text('用户名'),
                  validator: _required,
                ),
                const SizedBox(height: CoveDesign.space12),
                CoveTextFormField(
                  controller: _password,
                  obscureText: true,
                  label: context.l10n.text('密码（可选）'),
                ),
                const SizedBox(height: CoveDesign.space12),
                CoveTextFormField(
                  controller: _remotePath,
                  label: context.l10n.text('远端目录'),
                  validator: _required,
                ),
                const SizedBox(height: CoveDesign.space16),
                SizedBox(
                  width: double.infinity,
                  child: CoveButton(
                    tone: CoveButtonTone.outlined,
                    onPressed: _busy ? null : _testConnection,
                    icon: _testingConnection
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child:
                                CoveDesignSystemScope.of(context) ==
                                    CoveInterfaceStyle.cupertino
                                ? const cupertino.CupertinoActivityIndicator(
                                    radius: 9,
                                  )
                                : const CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                          )
                        : const Icon(Icons.link_outlined),
                    child: Text(context.l10n.text('测试连接')),
                  ),
                ),
              ],
            ),
          ),
        CoveSettingsSwitchTile(
          icon: Icons.sync_rounded,
          title: context.l10n.text('自动同步'),
          description: context.l10n.text('在设备间同步外观、播放和界面偏好'),
          value: WebDavAutoSyncScope.of(context).enabled,
          enabled: !_busy && !WebDavAutoSyncScope.of(context).isSyncing,
          onChanged: _setAutoSync,
        ),
        if (WebDavAutoSyncScope.of(context).enabled)
          CoveSettingsTile(
            icon: _autoSyncStatusIcon(WebDavAutoSyncScope.of(context).status),
            title: context.l10n.text('同步状态'),
            description: _autoSyncStatusDescription(
              context,
              WebDavAutoSyncScope.of(context),
            ),
            value: _autoSyncStatusLabel(
              context,
              WebDavAutoSyncScope.of(context).status,
            ),
          ),
        CoveSettingsTile(
          icon: Icons.sync_rounded,
          title: context.l10n.text('立即同步'),
          description: context.l10n.text('同步多设备间的应用偏好'),
          enabled: !_busy && !WebDavAutoSyncScope.of(context).isSyncing,
          onTap: _busy || WebDavAutoSyncScope.of(context).isSyncing
              ? null
              : _sync,
        ),
      ],
    ),
    CoveSettingsSection(
      title: context.l10n.text('云端操作'),
      description: '同步外观与播放偏好、媒体库与分集规则、组件及图标徽章订阅。增量同步不含密钥、登录令牌和本机字体文件。',
      children: [
        CoveSettingsTile(
          icon: Icons.inventory_2_outlined,
          title: context.l10n.text('备份内容'),
          description: context.l10n.text('逐项选择偏好、弹幕、服务器会话和观看记录'),
          value: '${_sections.length} 项',
          enabled: !_busy,
          onTap: _busy ? null : _selectBackupSections,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.history_toggle_off_outlined,
          title: context.l10n.text('仅保留最新一份'),
          description: context.l10n.text('下次备份成功后删除此目录内的历史备份'),
          value: _latestOnly,
          enabled: !_busy,
          onChanged: (value) async {
            if (value) {
              final confirmed = await showCoveConfirmationDialog(
                context,
                title: context.l10n.text('仅保留最新一份'),
                message: context.l10n.text(
                  '开启后，下次备份成功将删除 WebDAV 目录内 CovePlayer 的历史备份。',
                ),
                confirmLabel: context.l10n.text('开启'),
                icon: Icons.history_toggle_off_outlined,
              );
              if (!confirmed || !context.mounted) return;
            }
            try {
              await _service.setLatestOnly(value);
              if (context.mounted) setState(() => _latestOnly = value);
            } on Object {
              if (context.mounted) {
                _showMessage(
                  context.l10n.text('无法保存备份保留策略'),
                  severity: CoveFeedbackSeverity.error,
                );
              }
            }
          },
        ),
        CoveSettingsTile(
          icon: Icons.cloud_upload_outlined,
          title: context.l10n.text('备份到 WebDAV'),
          description: context.l10n.text('使用 WebDAV 密码加密所选内容'),
          enabled: !_busy,
          onTap: _busy ? null : _backup,
        ),
        CoveSettingsTile(
          icon: Icons.cloud_download_outlined,
          title: context.l10n.text('从 WebDAV 恢复'),
          description: context.l10n.text('恢复备份中的全部数据'),
          enabled: !_busy,
          onTap: _busy ? null : _restore,
        ),
        CoveSettingsTile(
          icon: Icons.history_rounded,
          title: context.l10n.text('历史备份'),
          description: _latestOnly
              ? context.l10n.text('查看最新备份')
              : context.l10n.format('查看并恢复最近 {count} 份历史备份', {
                  'count': WebDavBackupService.maxHistoryBackups,
                }),
          enabled: !_busy,
          onTap: _busy ? null : _restoreHistory,
        ),
      ],
    ),
  ];

  String? _required(String? value) =>
      value?.trim().isNotEmpty == true ? null : context.l10n.text('此项不能为空');

  IconData _autoSyncStatusIcon(WebDavAutoSyncStatus status) => switch (status) {
    WebDavAutoSyncStatus.disabled => Icons.sync_disabled_rounded,
    WebDavAutoSyncStatus.ready => Icons.cloud_done_outlined,
    WebDavAutoSyncStatus.pending => Icons.schedule_rounded,
    WebDavAutoSyncStatus.syncing => Icons.sync_rounded,
    WebDavAutoSyncStatus.requiresInitialChoice ||
    WebDavAutoSyncStatus.conflicts => Icons.warning_amber_rounded,
    WebDavAutoSyncStatus.configurationRequired => Icons.settings_outlined,
    WebDavAutoSyncStatus.failed => Icons.cloud_off_outlined,
  };

  String _autoSyncStatusLabel(
    BuildContext context,
    WebDavAutoSyncStatus status,
  ) => switch (status) {
    WebDavAutoSyncStatus.disabled => context.l10n.text('已关闭'),
    WebDavAutoSyncStatus.ready => context.l10n.text('已同步'),
    WebDavAutoSyncStatus.pending => context.l10n.text('等待同步'),
    WebDavAutoSyncStatus.syncing => context.l10n.text('正在同步'),
    WebDavAutoSyncStatus.requiresInitialChoice => context.l10n.text('需要首次选择'),
    WebDavAutoSyncStatus.conflicts => context.l10n.text('存在同步冲突'),
    WebDavAutoSyncStatus.configurationRequired => context.l10n.text('需要检查配置'),
    WebDavAutoSyncStatus.failed => context.l10n.text('同步失败'),
  };

  String _autoSyncStatusDescription(
    BuildContext context,
    WebDavAutoSyncCoordinator coordinator,
  ) {
    if (coordinator.status == WebDavAutoSyncStatus.requiresInitialChoice ||
        coordinator.status == WebDavAutoSyncStatus.conflicts) {
      return context.l10n.text('点击“立即同步”完成处理');
    }
    if (coordinator.status == WebDavAutoSyncStatus.configurationRequired) {
      return context.l10n.text('请检查连接信息后重新开启');
    }
    if (coordinator.status == WebDavAutoSyncStatus.failed) {
      return context.l10n.text('将在稍后自动重试，也可立即同步');
    }
    final lastSuccess = coordinator.lastSuccessAt;
    if (lastSuccess == null) {
      return context.l10n.text('尚未完成同步');
    }
    return context.l10n.format('上次同步：{date}', {
      'date': _backupCreatedAtLabel(lastSuccess),
    });
  }

  String _backupCreatedAtLabel(DateTime createdAt) {
    final local = createdAt.toLocal();
    String padded(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${padded(local.month)}-${padded(local.day)} '
        '${padded(local.hour)}:${padded(local.minute)}';
  }

  String _localizedBackupError(CoveLocalizations l10n, String source) {
    const responsePrefix = '服务器返回 HTTP ';
    const uploadPrefix = '上传失败，HTTP ';
    const downloadPrefix = '下载失败，HTTP ';
    const createDirectoryPrefix = '创建目录失败，HTTP ';
    if (source.startsWith(responsePrefix)) {
      return l10n.format('服务器返回 HTTP {status}', {
        'status': source.substring(responsePrefix.length),
      });
    }
    if (source.startsWith(uploadPrefix)) {
      return l10n.format('上传失败，HTTP {status}', {
        'status': source.substring(uploadPrefix.length),
      });
    }
    if (source.startsWith(downloadPrefix)) {
      return l10n.format('下载失败，HTTP {status}', {
        'status': source.substring(downloadPrefix.length),
      });
    }
    if (source.startsWith(createDirectoryPrefix)) {
      return l10n.format('创建目录失败，HTTP {status}', {
        'status': source.substring(createDirectoryPrefix.length),
      });
    }
    return l10n.text(source);
  }
}

class _WebDavConnectionStatusTile extends StatelessWidget {
  const _WebDavConnectionStatusTile({
    required this.result,
    required this.testing,
    required this.onTest,
  });
  final bool? result;
  final bool testing;
  final VoidCallback? onTest;

  @override
  Widget build(BuildContext context) => CoveCupertinoFormAction(
    context.l10n.text(switch (result) {
      null => '测试连接',
      true => '连接成功 · 再次测试',
      false => '连接失败 · 重试',
    }),
    busy: testing,
    onPressed: onTest,
  );
}
