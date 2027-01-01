part of 'app_preferences.dart';

extension AppPreferencesAi on AppPreferences {
  Map<String, Object?> exportAiSubtitleBackupJson() => {
    'translationUrl': _aiSubtitleApiBaseUrl,
    'translationKey': _aiSubtitleApiKey,
    'translationModel': _aiSubtitleModel,
    'targetLanguage': _aiSubtitleTargetLanguage,
    'bilingual': _aiSubtitleBilingual,
    'batchSize': _aiSubtitleBatchSize,
    'customPrompt': _aiSubtitleCustomPrompt,
    'speechUrl': _aiSpeechApiBaseUrl,
    'speechKey': _aiSpeechApiKey,
    'speechModel': _aiSpeechModel,
    'speechLanguage': _aiSpeechLanguage,
    'translateAfterRecognition': _aiSpeechTranslateAfterRecognition,
  };

  void validateAiSubtitleBackupJson(Map<String, dynamic> value) {
    if (value.length != 12 ||
        value.keys.toSet().difference(const {
          'translationUrl',
          'translationKey',
          'translationModel',
          'targetLanguage',
          'bilingual',
          'batchSize',
          'customPrompt',
          'speechUrl',
          'speechKey',
          'speechModel',
          'speechLanguage',
          'translateAfterRecognition',
        }).isNotEmpty ||
        value['translationUrl'] is! String ||
        value['translationKey'] is! String ||
        value['translationModel'] is! String ||
        value['targetLanguage'] is! String ||
        value['bilingual'] is! bool ||
        value['batchSize'] is! int ||
        value['customPrompt'] is! String ||
        value['speechUrl'] is! String ||
        value['speechKey'] is! String ||
        value['speechModel'] is! String ||
        value['speechLanguage'] is! String ||
        value['translateAfterRecognition'] is! bool) {
      throw const FormatException('AI 字幕备份格式无效');
    }
    bool validUrl(String raw) {
      final uri = Uri.tryParse(raw);
      return AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri) &&
          raw.length <= 512;
    }

    final speechUrl = value['speechUrl'] as String;
    final speechModel = value['speechModel'] as String;
    if (!validUrl(value['translationUrl'] as String) ||
        (value['translationModel'] as String).trim().isEmpty ||
        (value['translationModel'] as String).length > 128 ||
        (value['translationKey'] as String).length > 2048 ||
        !const {
          '简体中文',
          '繁體中文',
          'English',
          '日本語',
        }.contains(value['targetLanguage']) ||
        !const {10, 20, 30, 40}.contains(value['batchSize']) ||
        (value['customPrompt'] as String).length > 2000 ||
        (speechUrl.isEmpty != speechModel.isEmpty) ||
        (speechUrl.isNotEmpty &&
            (!validUrl(speechUrl) ||
                Uri.parse(speechUrl).scheme != 'https' ||
                speechModel.trim().isEmpty)) ||
        speechModel.length > 128 ||
        (value['speechKey'] as String).length > 2048 ||
        !const {'', 'zh', 'en', 'ja', 'ko'}.contains(value['speechLanguage'])) {
      throw const FormatException('AI 字幕备份格式无效');
    }
  }

  Future<void> restoreAiSubtitleBackupJson(Map<String, dynamic> value) async {
    validateAiSubtitleBackupJson(value);
    final url = _endpoint((value['translationUrl'] as String).trim());
    final model = (value['translationModel'] as String).trim();
    final existing = _aiProfiles
        .where(
          (profile) => _endpoint(profile.url) == url && profile.model == model,
        )
        .firstOrNull;
    if (existing != null) {
      final key = (value['translationKey'] as String).trim();
      await _saveProfiles(
        [existing, ..._aiProfiles.where((p) => p != existing)],
        keys: {..._profileKeys, existing.keySlot: key, existing.fallback: key},
      );
    } else {
      await setAiSubtitleTranslationService(
        apiBaseUrl: url,
        model: model,
        apiKey: value['translationKey'] as String,
      );
    }
    await setAiSubtitlePresentation(
      targetLanguage: value['targetLanguage'] as String,
      bilingual: value['bilingual'] as bool,
      customPrompt: value['customPrompt'] as String,
    );
    await setAiSubtitleBatchSize(value['batchSize'] as int);
    final speechUrl = value['speechUrl'] as String;
    if (speechUrl.isEmpty) {
      await Future.wait([
        _storage.delete(key: AppPreferences._aiSpeechApiBaseUrlKey),
        _storage.delete(key: AppPreferences._aiSpeechApiKeyKey),
        _storage.delete(key: AppPreferences._aiSpeechModelKey),
      ]);
      _aiSpeechApiBaseUrl = '';
      _aiSpeechApiKey = '';
      _aiSpeechModel = '';
      notifyListeners();
    } else {
      await setAiSpeechService(
        apiBaseUrl: speechUrl,
        model: value['speechModel'] as String,
        apiKey: value['speechKey'] as String,
      );
    }
    await setAiSpeechLanguage(value['speechLanguage'] as String);
    await setAiSpeechTranslateAfterRecognition(
      value['translateAfterRecognition'] as bool,
    );
  }

  Future<void> setAiSpeechService({
    required String apiBaseUrl,
    required String model,
    String? apiKey,
  }) async {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.toString().length > 512 ||
        model.trim().isEmpty ||
        model.trim().length > 128 ||
        (apiKey?.length ?? 0) > 2048) {
      throw const FormatException('语音识别服务参数无效');
    }
    final normalizedUrl = uri.toString().replaceFirst(RegExp(r'/+$'), '');
    await _storage.write(
      key: AppPreferences._aiSpeechApiBaseUrlKey,
      value: normalizedUrl,
    );
    await _storage.write(
      key: AppPreferences._aiSpeechModelKey,
      value: model.trim(),
    );
    if (apiKey != null) {
      if (apiKey.trim().isEmpty) {
        await _storage.delete(key: AppPreferences._aiSpeechApiKeyKey);
      } else {
        await _storage.write(
          key: AppPreferences._aiSpeechApiKeyKey,
          value: apiKey.trim(),
        );
      }
      _aiSpeechApiKey = apiKey.trim();
    }
    _aiSpeechApiBaseUrl = normalizedUrl;
    _aiSpeechModel = model.trim();
    notifyListeners();
  }

  Future<void> setAiSpeechLanguage(String language) async {
    if (!const {'', 'zh', 'en', 'ja', 'ko'}.contains(language)) {
      throw const FormatException('不支持的影片语言');
    }
    await _storage.write(
      key: AppPreferences._aiSpeechLanguageKey,
      value: language,
    );
    _aiSpeechLanguage = language;
    notifyListeners();
  }

  Future<void> setAiSpeechTranslateAfterRecognition(bool value) async {
    await _storage.write(
      key: AppPreferences._aiSpeechTranslateAfterRecognitionKey,
      value: '$value',
    );
    _aiSpeechTranslateAfterRecognition = value;
    notifyListeners();
  }

  Future<void> setAiSpeechMode(String value) async {
    if (!const {'off', 'local', 'cloud'}.contains(value)) {
      throw const FormatException('不支持的语音识别模式');
    }
    await _storage.write(key: AppPreferences._aiSpeechModeKey, value: value);
    _aiSpeechMode = value;
    notifyListeners();
  }

  Future<void> setSkipAiSubtitleCostWarning(bool value) async {
    await _storage.write(
      key: AppPreferences._skipAiSubtitleCostWarningKey,
      value: '$value',
    );
    _skipAiSubtitleCostWarning = value;
    notifyListeners();
  }
}
