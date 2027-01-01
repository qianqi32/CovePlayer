import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../app/platform_interactions.dart';
import '../../core/domain/media_source.dart';
import '../../core/ai/ai_model_manager.dart';
import 'ai_model_manager_page.dart';
import '../../core/storage/app_preferences.dart';
import '../player/ai_subtitle_translator.dart';
import '../player/ai_speech_recognizer_stub.dart'
    if (dart.library.io) '../player/ai_speech_recognizer_io.dart';
import 'cupertino_general_settings_page.dart'
    show cupertinoSettingsSectionDensity;

class AiSubtitleSettingsPage extends StatefulWidget {
  const AiSubtitleSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  State<AiSubtitleSettingsPage> createState() => _AiSubtitleSettingsPageState();
}

class _AiSubtitleSettingsPageState extends State<AiSubtitleSettingsPage> {
  final _translator = AiSubtitleTranslator();
  bool _checkingService = false;

  Future<void> _recordUsage(int tokens) async {
    try {
      await widget.preferences.addAiSubtitleUsage(tokens);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '翻译已返回，但无法保存本机用量',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  @override
  void dispose() {
    _translator.dispose();
    super.dispose();
  }

  Future<void> _loadModels() async {
    if (_checkingService || !widget.preferences.isAiSubtitleConfigured) return;
    setState(() => _checkingService = true);
    try {
      final models = await _translator.availableModels(
        apiBaseUrl: Uri.parse(widget.preferences.aiSubtitleApiBaseUrl),
        apiKey: widget.preferences.aiSubtitleApiKey,
      );
      if (!mounted) return;
      final selected = await showCoveChoiceDialog<String>(
        context,
        title: '选择翻译模型',
        value: models.contains(widget.preferences.aiSubtitleModel)
            ? widget.preferences.aiSubtitleModel
            : models.first,
        choices: [
          for (final model in models)
            CoveChoiceOption(value: model, label: model),
        ],
      );
      if (selected == null || !mounted) return;
      await widget.preferences.setAiSubtitleTranslationService(
        apiBaseUrl: widget.preferences.aiSubtitleApiBaseUrl,
        model: selected,
      );
    } on AiSubtitleException catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法更新翻译模型',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _checkingService = false);
    }
  }

  Future<void> _testTranslation() async {
    if (_checkingService || !widget.preferences.isAiSubtitleConfigured) return;
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('测试翻译'),
        content: const Text('将发送一条真实翻译请求，服务商可能计费。'),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          CoveDialogAction(
            label: '开始测试',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _checkingService = true);
    final testTranslator = AiSubtitleTranslator();
    try {
      final translated = await testTranslator.translate(
        cues: const [
          MediaSubtitleCue(
            start: Duration.zero,
            end: Duration(seconds: 2),
            text: 'Hello, world.',
          ),
        ],
        apiBaseUrl: Uri.parse(widget.preferences.aiSubtitleApiBaseUrl),
        apiKey: widget.preferences.aiSubtitleApiKey,
        model: widget.preferences.aiSubtitleModel,
        targetLanguage: widget.preferences.aiSubtitleTargetLanguage,
        bilingual: false,
        batchSize: 1,
        customPrompt: widget.preferences.aiSubtitleCustomPrompt,
        onUsage: _recordUsage,
      );
      if (!mounted) return;
      await showCoveDialog<void>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('翻译成功'),
          content: Text(translated.single.text),
          actions: [
            CoveDialogAction(
              label: '关闭',
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      );
    } on AiSubtitleException catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '翻译测试失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      testTranslator.dispose();
      if (mounted) setState(() => _checkingService = false);
    }
  }

  Future<void> _testSpeechRecognition() async {
    if (_checkingService ||
        (widget.preferences.aiSpeechMode == 'cloud' &&
            !widget.preferences.hasAiSpeechApiKey) ||
        widget.preferences.aiSpeechMode == 'off') {
      return;
    }
    final selected = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '音视频', mimeTypes: ['audio/*', 'video/*']),
      ],
    );
    if (selected == null || !mounted) return;
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('测试语音识别'),
        content: Text(widget.preferences.aiSpeechMode == 'local'
            ? '将使用本机 Whisper 解码 ${selected.name} 的前 10 秒音频，音频不会上传。'
            : '将解码 ${selected.name} 的前 10 秒音频并发送到 '
                '${Uri.parse(widget.preferences.aiSpeechApiBaseUrl).host}，服务商可能计费。'),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          CoveDialogAction(
            label: '开始测试',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _checkingService = true);
    final recognizer = AiSpeechRecognizer();
    try {
      final isWindowsPath = RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(selected.path);
      final parsed = isWindowsPath ? null : Uri.tryParse(selected.path);
      final mediaUri = parsed?.hasScheme == true
          ? parsed!
          : Uri.file(selected.path);
      final cues = widget.preferences.aiSpeechMode == 'local'
          ? await _recognizeLocal(recognizer, mediaUri)
          : await recognizer.recognize(
        mediaUri: mediaUri,
        mediaHeaders: const {},
        start: Duration.zero,
        end: const Duration(seconds: 10),
        apiBaseUrl: Uri.parse(widget.preferences.aiSpeechApiBaseUrl),
        apiKey: widget.preferences.aiSpeechApiKey,
        model: widget.preferences.aiSpeechModel,
        language: widget.preferences.aiSpeechLanguage.isEmpty
            ? null
            : widget.preferences.aiSpeechLanguage,
            );
      if (!mounted) return;
      await showCoveDialog<void>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('识别成功'),
          content: Text(cues.map((cue) => cue.text).join('\n')),
          actions: [
            CoveDialogAction(
              label: '关闭',
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      );
    } on AiSubtitleException catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '语音识别测试失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      recognizer.dispose();
      if (mounted) setState(() => _checkingService = false);
    }
  }

  Future<List<MediaSubtitleCue>> _recognizeLocal(
    AiSpeechRecognizer recognizer,
    Uri mediaUri,
  ) async {
    final specs = AiModelManager.catalog.where((spec) => spec.kind == AiModelKind.whisper);
    for (final spec in specs) {
      final file = await AiModelManager.shared.fileOf(spec);
      if (await file.exists()) {
        return recognizer.recognizeLocal(
          mediaUri: mediaUri,
          mediaHeaders: const {},
          start: Duration.zero,
          end: const Duration(seconds: 10),
          modelPath: file.path,
          language: widget.preferences.aiSpeechLanguage.isEmpty
              ? null
              : widget.preferences.aiSpeechLanguage,
        );
      }
    }
    throw const AiSubtitleException('未安装 Whisper 模型，请先打开 AI 模型管理中心');
  }

  Future<void> _editSpeechService() async {
    final address = TextEditingController(
      text: widget.preferences.aiSpeechApiBaseUrl.isEmpty
          ? 'https://api.siliconflow.cn/v1'
          : widget.preferences.aiSpeechApiBaseUrl,
    );
    final model = TextEditingController(
      text: widget.preferences.aiSpeechModel.isEmpty
          ? 'FunAudioLLM/SenseVoiceSmall'
          : widget.preferences.aiSpeechModel,
    );
    final key = TextEditingController();
    final submitted = await showCoveDialog<bool>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('语音识别服务'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoveTextField(controller: address, label: 'API 基础地址'),
              const SizedBox(height: 12),
              CoveTextField(controller: model, label: '模型'),
              const SizedBox(height: 12),
              CoveTextField(
                controller: key,
                label: widget.preferences.hasAiSpeechApiKey
                    ? 'API Key（留空保持现有密钥）'
                    : 'API Key',
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ],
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
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (submitted == true) {
      try {
        await widget.preferences.setAiSpeechService(
          apiBaseUrl: address.text,
          model: model.text,
          apiKey: key.text.trim().isEmpty ? null : key.text,
        );
      } on FormatException catch (error) {
        if (mounted) {
          showCoveFeedback(
            context,
            error.message,
            severity: CoveFeedbackSeverity.error,
          );
        }
      } on Object {
        if (mounted) {
          showCoveFeedback(
            context,
            '无法保存语音识别服务',
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
    address.dispose();
    model.dispose();
    key.dispose();
  }

  Future<void> _chooseProfile(int index, {bool remove = false}) async {
    if (remove) {
      final confirmed = await showCoveConfirmationDialog(
        context,
        title: '删除翻译服务',
        message: '${widget.preferences.aiProfileLabels[index]}，同时清除此服务的本机密钥。',
        confirmLabel: '删除',
      );
      if (!confirmed || !mounted) return;
    }
    try {
      await widget.preferences.selectAiProfile(index, remove: remove);
    } on Object {
      if (mounted) showCoveFeedback(context, '服务配置保存失败，请重试');
    }
  }

  Future<void> _editService({bool add = false}) async {
    final address = TextEditingController(
      text: add ? '' : widget.preferences.aiSubtitleApiBaseUrl,
    );
    final model = TextEditingController(
      text: add ? '' : widget.preferences.aiSubtitleModel,
    );
    final key = TextEditingController();
    final submitted = await showCoveDialog<bool>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('AI 翻译服务'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoveTextField(
                controller: address,
                label: 'API 基础地址（HTTPS 或本地局域网 HTTP）',
              ),
              const SizedBox(height: 12),
              CoveTextField(controller: model, label: '模型'),
              const SizedBox(height: 12),
              CoveTextField(
                controller: key,
                label: !add && widget.preferences.hasAiSubtitleApiKey
                    ? 'API Key（留空保持现有密钥）'
                    : 'API Key（本地/局域网模型可留空）',
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ],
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
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (submitted == true) {
      try {
        await widget.preferences.setAiSubtitleTranslationService(
          add: add,
          apiBaseUrl: address.text,
          model: model.text,
          apiKey: key.text.trim().isEmpty ? null : key.text,
        );
      } on FormatException catch (error) {
        if (mounted) {
          showCoveFeedback(
            context,
            error.message,
            severity: CoveFeedbackSeverity.error,
          );
        }
      } on Object {
        if (mounted) {
          showCoveFeedback(
            context,
            '无法保存 AI 翻译服务',
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
    address.dispose();
    model.dispose();
    key.dispose();
  }

  Future<void> _editPrompt() async {
    final input = TextEditingController(
      text: widget.preferences.aiSubtitleCustomPrompt,
    );
    final submitted = await showCoveDialog<bool>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('翻译提示词'),
        content: SizedBox(
          width: 480,
          child: CoveTextField(controller: input, label: '附加要求', maxLines: 5),
        ),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: '保存',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (submitted == true) {
      try {
        await _setPresentation(customPrompt: input.text);
      } on FormatException catch (error) {
        if (mounted) {
          showCoveFeedback(
            context,
            error.message,
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
    input.dispose();
  }

  Future<void> _setPresentation({
    String? targetLanguage,
    bool? bilingual,
    String? customPrompt,
  }) => widget.preferences.setAiSubtitlePresentation(
    targetLanguage:
        targetLanguage ?? widget.preferences.aiSubtitleTargetLanguage,
    bilingual: bilingual ?? widget.preferences.aiSubtitleBilingual,
    customPrompt: customPrompt ?? widget.preferences.aiSubtitleCustomPrompt,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.preferences,
    builder: (context, _) {
      final profiles = widget.preferences.aiProfileLabels;
      final sections = <Widget>[
        CoveSettingsSection(
          title: '翻译服务 · OpenAI 兼容接口',
          children: [
            for (var i = 0; i < profiles.length; i++)
              CoveSettingsTile(
                icon: i == 0 ? Icons.check_circle : Icons.cloud_outlined,
                title: profiles[i],
                enabled: !_checkingService,
                onTap: i == 0 ? _editService : () => _chooseProfile(i),
                trailing: IconButton(
                  tooltip: '删除服务',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _checkingService
                      ? null
                      : () => _chooseProfile(i, remove: true),
                ),
              ),
            CoveSettingsTile(
              title: '添加翻译服务',
              icon: Icons.add_circle_outline,
              enabled: !_checkingService,
              onTap: () => _editService(add: true),
            ),
          ],
        ),
        CoveSettingsSection(
          title: '字幕翻译',
          children: [
            if (profiles.isEmpty)
              CoveSettingsTile(
                icon: Icons.cloud_outlined,
                title: '翻译服务',
                description: widget.preferences.isAiSubtitleConfigured
                    ? '已配置 · ${widget.preferences.aiSubtitleModel}'
                    : '未配置',
                onTap: _editService,
              ),
            if (widget.preferences.isAiSubtitleConfigured) ...[
              CoveSettingsTile(
                icon: Icons.list_alt_outlined,
                title: '读取模型列表',
                description: _checkingService ? '正在连接服务' : null,
                enabled: !_checkingService,
                onTap: _loadModels,
              ),
              CoveSettingsTile(
                icon: Icons.translate_outlined,
                title: '测试翻译',
                enabled: !_checkingService,
                onTap: _testTranslation,
              ),
            ],
            if (widget.preferences.hasAiSubtitleApiKey)
              CoveSettingsTile(
                icon: Icons.key_off_outlined,
                title: '移除 API Key',
                onTap: () => widget.preferences.setAiSubtitleTranslationService(
                  apiBaseUrl: widget.preferences.aiSubtitleApiBaseUrl,
                  model: widget.preferences.aiSubtitleModel,
                  apiKey: '',
                ),
              ),
            CoveSettingsChoiceTile<String>(
              icon: Icons.language_outlined,
              title: '翻译成',
              value: widget.preferences.aiSubtitleTargetLanguage,
              choices: const [
                CoveSettingsChoice(value: '简体中文', label: '简体中文'),
                CoveSettingsChoice(value: '繁體中文', label: '繁體中文'),
                CoveSettingsChoice(value: 'English', label: 'English'),
                CoveSettingsChoice(value: '日本語', label: '日本語'),
              ],
              onSelected: (value) => _setPresentation(targetLanguage: value),
            ),
            CoveSettingsSwitchTile(
              icon: Icons.subtitles_outlined,
              title: '双语字幕',
              value: widget.preferences.aiSubtitleBilingual,
              onChanged: (value) => _setPresentation(bilingual: value),
            ),
            CoveSettingsChoiceTile<int>(
              icon: Icons.format_list_numbered_outlined,
              title: '每次翻译行数',
              value: widget.preferences.aiSubtitleBatchSize,
              choices: const [
                CoveSettingsChoice(value: 10, label: '10 行'),
                CoveSettingsChoice(value: 20, label: '20 行'),
                CoveSettingsChoice(value: 30, label: '30 行'),
                CoveSettingsChoice(value: 40, label: '40 行'),
              ],
              onSelected: widget.preferences.setAiSubtitleBatchSize,
            ),
            CoveSettingsTile(
              icon: Icons.edit_note_outlined,
              title: '自定义提示词',
              description: widget.preferences.aiSubtitleCustomPrompt.isEmpty
                  ? '未设置'
                  : '已设置',
              onTap: _editPrompt,
            ),
            CoveSettingsTile(
              icon: Icons.data_usage_outlined,
              title: '服务报告的翻译用量',
              description: '未报告用量的请求不计入',
              value: '${widget.preferences.aiSubtitleUsedTokens} tokens',
              onTap: () async {
                final confirmed = await showCoveDialog<bool>(
                  context,
                  builder: (dialogContext) => CoveDialog(
                    title: const Text('清零翻译用量'),
                    content: const Text('只清除本机累计数字，不影响服务商账单。'),
                    actions: [
                      CoveDialogAction(
                        label: '取消',
                        onPressed: () => Navigator.pop(dialogContext, false),
                      ),
                      CoveDialogAction(
                        label: '清零',
                        onPressed: () => Navigator.pop(dialogContext, true),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  await widget.preferences.resetAiSubtitleUsage();
                } on Object {
                  if (context.mounted) {
                    showCoveFeedback(
                      context,
                      '无法清零本机用量',
                      severity: CoveFeedbackSeverity.error,
                    );
                  }
                }
              },
            ),
          ],
        ),
        CoveSettingsSection(
          title: '语音识别',
          children: [
            CoveSettingsTile(
              icon: Icons.model_training_outlined,
              title: 'AI 模型管理中心',
              description: '导入 Whisper 与 RIFE 模型，模型仅保存在本机',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AiModelManagerPage(),
                ),
              ),
            ),
            CoveSettingsTile(
              icon: Icons.record_voice_over_outlined,
              title: '识别服务',
              description: widget.preferences.aiSpeechMode == 'local'
                  ? '本地离线 Whisper · 音频不离开设备'
                  : widget.preferences.hasAiSpeechApiKey
                  ? '已配置 · ${widget.preferences.aiSpeechModel}'
                  : '未配置',
              onTap: _editSpeechService,
            ),
            CoveSettingsChoiceTile<String>(
              icon: Icons.shield_outlined,
              title: '语音识别模式',
              value: widget.preferences.aiSpeechMode,
              choices: const [
                CoveSettingsChoice(value: 'off', label: '关闭'),
                CoveSettingsChoice(value: 'local', label: '本地离线 Whisper'),
                CoveSettingsChoice(value: 'cloud', label: '自定义云端 API'),
              ],
              onSelected: widget.preferences.setAiSpeechMode,
            ),
            if (widget.preferences.hasAiSpeechApiKey)
              CoveSettingsTile(
                icon: Icons.mic_none_outlined,
                title: '测试语音识别',
                description: '选择本机音视频并识别前 10 秒',
                enabled: !_checkingService,
                onTap: _testSpeechRecognition,
              ),
            if (widget.preferences.hasAiSpeechApiKey)
              CoveSettingsTile(
                icon: Icons.key_off_outlined,
                title: '移除识别 API Key',
                onTap: () => widget.preferences.setAiSpeechService(
                  apiBaseUrl: widget.preferences.aiSpeechApiBaseUrl,
                  model: widget.preferences.aiSpeechModel,
                  apiKey: '',
                ),
              ),
            CoveSettingsChoiceTile<String>(
              icon: Icons.language_outlined,
              title: '影片语言',
              value: widget.preferences.aiSpeechLanguage,
              choices: const [
                CoveSettingsChoice(value: '', label: '自动识别'),
                CoveSettingsChoice(value: 'zh', label: '中文'),
                CoveSettingsChoice(value: 'en', label: 'English'),
                CoveSettingsChoice(value: 'ja', label: '日本語'),
                CoveSettingsChoice(value: 'ko', label: '한국어'),
              ],
              onSelected: widget.preferences.setAiSpeechLanguage,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.translate_outlined,
              title: '识别后翻译',
              description: '识别完成后继续调用翻译服务，可能额外计费',
              value: widget.preferences.aiSpeechTranslateAfterRecognition,
              onChanged:
                  widget.preferences.setAiSpeechTranslateAfterRecognition,
            ),
          ],
        ),
      ];
      final useCupertinoDensity =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
          !isWindowsDesktop;
      return CoveSettingsPage(
        title: 'AI 字幕',
        children: useCupertinoDensity
            ? sections.map(cupertinoSettingsSectionDensity).toList()
            : sections,
      );
    },
  );
}
