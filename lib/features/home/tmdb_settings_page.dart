import '../../app/cove_cupertino_design.dart';

import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../app/platform_interactions.dart';
import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';
import 'mdblist_settings.dart';
import 'cupertino_general_settings_page.dart'
    show cupertinoSettingsSectionDensity;

Future<void> editTmdbAddress(
  BuildContext context,
  AppPreferences preferences, {
  required bool image,
}) async {
  final current = image
      ? preferences.tmdbImageBaseUrl
      : preferences.tmdbApiBaseUrl;
  final input = TextEditingController(text: current);
  final value = await showCoveDialog<String>(
    context,
    builder: (dialogContext) => CoveDialog(
      title: Text(image ? 'TMDB 图片地址' : 'TMDB API 地址'),
      content: SizedBox(
        width: 480,
        child: CoveTextField(
          controller: input,
          label: image ? '海报与背景图前缀（HTTPS）' : '影片搜索与元数据接口（HTTPS）',
          autocorrect: false,
          enableSuggestions: false,
        ),
      ),
      actions: [
        CoveDialogAction(
          label: '重置为默认',
          onPressed: () => Navigator.pop(dialogContext, ''),
        ),
        CoveDialogAction(
          label: '取消',
          onPressed: () => Navigator.pop(dialogContext),
        ),
        CoveDialogAction(
          label: '保存',
          tone: CoveButtonTone.filled,
          onPressed: () => Navigator.pop(dialogContext, input.text),
        ),
      ],
    ),
  );
  input.dispose();
  if (value == null) return;
  try {
    if (image) {
      await preferences.setTmdbImageBaseUrl(value);
    } else {
      await preferences.setTmdbApiBaseUrl(value);
    }
  } on FormatException catch (error) {
    if (context.mounted) {
      showCoveFeedback(
        context,
        error.message,
        severity: CoveFeedbackSeverity.error,
      );
    }
  } on Object {
    if (context.mounted) {
      showCoveFeedback(
        context,
        '无法保存 TMDB 地址',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}

class TmdbSettingsPage extends StatefulWidget {
  const TmdbSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  State<TmdbSettingsPage> createState() => _TmdbSettingsPageState();
}

class _TmdbSettingsPageState extends State<TmdbSettingsPage> {
  bool _checking = false;

  Future<void> _editCredential() async {
    final input = TextEditingController();
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('TMDB 密钥'),
        content: SizedBox(
          width: 480,
          child: CoveTextField(
            controller: input,
            label: 'API Key 或读取访问令牌',
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 1024,
          ),
        ),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: '保存',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null || value.trim().isEmpty) return;
    try {
      await widget.preferences.setTmdbUserToken(value);
      if (mounted) {
        showCoveFeedback(
          context,
          'TMDB 密钥已保存',
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存 TMDB 密钥',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _checkConnection() async {
    if (_checking) return;
    setState(() => _checking = true);
    final client = TmdbClient(
      token: widget.preferences.tmdbReadAccessToken,
      preferences: widget.preferences,
    );
    try {
      await client.filterOptions(kind: 'genre', isMovie: true);
      if (mounted) {
        showCoveFeedback(
          context,
          'TMDB 连接成功',
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          'TMDB 连接失败，请检查密钥和网络',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      client.dispose();
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.preferences,
    builder: (context, _) {
      final cupertino =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      final sections = <Widget>[
        CoveSettingsSection(
          title: '访问凭据',
          children: [
            const MdblistSettings(),
            CoveSettingsTile(
              icon: Icons.key_outlined,
              title: 'API Key / 读取访问令牌',
              description: widget.preferences.hasTmdbUserToken
                  ? '使用自定义密钥'
                  : widget.preferences.tmdbReadAccessToken.isNotEmpty
                  ? '使用构建配置'
                  : '未设置',
              onTap: _editCredential,
            ),
            if (cupertino) ...[
              CoveCupertinoFormAction(
                '测试连接',
                busy: _checking,
                onPressed: widget.preferences.tmdbReadAccessToken.isEmpty
                    ? null
                    : _checkConnection,
              ),
              if (widget.preferences.hasTmdbUserToken)
                CoveCupertinoFormAction(
                  '恢复构建配置',
                  destructive: true,
                  onPressed: () => widget.preferences.setTmdbUserToken(''),
                ),
            ] else ...[
              if (widget.preferences.hasTmdbUserToken)
                CoveSettingsTile(
                  icon: Icons.restart_alt_outlined,
                  title: '恢复构建配置',
                  onTap: () => widget.preferences.setTmdbUserToken(''),
                ),
              CoveSettingsTile(
                icon: Icons.network_check_outlined,
                title: '测试连接',
                enabled:
                    !_checking &&
                    widget.preferences.tmdbReadAccessToken.isNotEmpty,
                onTap: _checkConnection,
              ),
            ],
          ],
        ),
        CoveSettingsSection(
          title: '访问地址',
          children: [
            CoveSettingsTile(
              icon: Icons.public_outlined,
              title: 'TMDB API 地址',
              description: widget.preferences.tmdbApiBaseUrl,
              onTap: () =>
                  editTmdbAddress(context, widget.preferences, image: false),
            ),
            CoveSettingsTile(
              icon: Icons.image_outlined,
              title: 'TMDB 图片地址',
              description: widget.preferences.tmdbImageBaseUrl,
              onTap: () =>
                  editTmdbAddress(context, widget.preferences, image: true),
            ),
            CoveSettingsChoiceTile<String>(
              icon: Icons.language_outlined,
              title: '资料语言',
              value: widget.preferences.tmdbLanguage,
              choices: const [
                CoveSettingsChoice(value: '', label: '跟随页面语言'),
                CoveSettingsChoice(value: 'zh-CN', label: '简体中文'),
                CoveSettingsChoice(value: 'en-US', label: 'English'),
                CoveSettingsChoice(value: 'ja-JP', label: '日本語'),
              ],
              onSelected: widget.preferences.setTmdbLanguage,
            ),
          ],
        ),
      ];
      final useCupertinoDensity =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
          !isWindowsDesktop;
      return CoveSettingsPage(
        title: 'TMDB 元数据',
        children: useCupertinoDensity
            ? sections.map(cupertinoSettingsSectionDensity).toList()
            : sections,
      );
    },
  );
}
