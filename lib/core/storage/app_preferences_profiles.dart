part of 'app_preferences.dart';

extension AppPreferencesProfiles on AppPreferences {
  Future<void> _saveProfiles(
    List<({String url, String model, String key})> profiles,
  ) async {
    if (_savingProfiles) throw const FormatException('正在保存服务，请稍后重试');
    _savingProfiles = true;
    try {
      await _storage.write(
        key: AppPreferences._aiProfilesKey,
        value: jsonEncode([
          for (final p in profiles) [p.url, p.model, p.key],
        ]),
      );
      _aiProfiles = profiles;
      _aiSubtitleApiBaseUrl = profiles.first.url;
      _aiSubtitleModel = profiles.first.model;
      _aiSubtitleApiKey = profiles.first.key;
      notifyListeners();
      await _storage.delete(key: AppPreferences._aiSubtitleApiKeyKey);
    } finally {
      _savingProfiles = false;
    }
  }

  Future<void> selectAiProfile(int index, {bool remove = false}) async {
    final next = [..._aiProfiles];
    final profile = next.removeAt(index);
    if (!remove) next.insert(0, profile);
    if (next.isEmpty) throw const FormatException('请至少保留一个服务');
    await _saveProfiles(next);
  }

  Future<void> setAiSubtitleTranslationService({
    bool add = false,
    required String apiBaseUrl,
    required String model,
    String? apiKey,
  }) async {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (!AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri)) {
      throw const FormatException('请输入有效的 HTTPS 或本地 HTTP API 地址');
    }
    final normalizedUrl = uri!.toString().replaceFirst(RegExp(r'/+$'), '');
    final normalizedModel = model.trim();
    if (normalizedModel.isEmpty ||
        normalizedModel.length > 128 ||
        normalizedUrl.length > 512 ||
        (apiKey?.length ?? 0) > 2048) {
      throw const FormatException('AI 翻译服务参数无效');
    }
    final key =
        apiKey?.trim() ??
        (!add && normalizedUrl == _aiSubtitleApiBaseUrl
            ? _aiSubtitleApiKey
            : '');
    if (apiKey == null &&
        (add || normalizedUrl != _aiSubtitleApiBaseUrl) &&
        AiSubtitleEndpointPolicy.requiresApiKey(uri)) {
      throw const FormatException('请输入新服务的 API Key');
    }
    final others = _aiProfiles.skip(add ? 0 : 1);
    if (others.any(
      (p) => p.url == normalizedUrl && p.model == normalizedModel,
    )) {
      throw const FormatException('该地址和模型已保存，请直接切换');
    }
    await _saveProfiles([
      (url: normalizedUrl, model: normalizedModel, key: key),
      ...others,
    ]);
  }

  Future<void> setAiSubtitlePresentation({
    required String targetLanguage,
    required bool bilingual,
    required String customPrompt,
  }) async {
    if (!const {'简体中文', '繁體中文', 'English', '日本語'}.contains(targetLanguage) ||
        customPrompt.length > 2000) {
      throw const FormatException('AI 字幕显示参数无效');
    }
    await _storage.write(
      key: AppPreferences._aiSubtitleTargetLanguageKey,
      value: targetLanguage,
    );
    await _storage.write(
      key: AppPreferences._aiSubtitleBilingualKey,
      value: '$bilingual',
    );
    await _storage.write(
      key: AppPreferences._aiSubtitleCustomPromptKey,
      value: customPrompt,
    );
    _aiSubtitleTargetLanguage = targetLanguage;
    _aiSubtitleBilingual = bilingual;
    _aiSubtitleCustomPrompt = customPrompt;
    notifyListeners();
  }

  Future<void> setAiSubtitleBatchSize(int value) async {
    if (!const {10, 20, 30, 40}.contains(value)) {
      throw const FormatException('不支持的翻译批量大小');
    }
    await _storage.write(
      key: AppPreferences._aiSubtitleBatchSizeKey,
      value: '$value',
    );
    _aiSubtitleBatchSize = value;
    notifyListeners();
  }

  Future<void> addAiSubtitleUsage(int tokens) {
    if (tokens <= 0) return Future.value();
    final write = _aiSubtitleUsageWrite.then((_) async {
      final next = _aiSubtitleUsedTokens + tokens;
      await _storage.write(
        key: AppPreferences._aiSubtitleUsedTokensKey,
        value: '$next',
      );
      _aiSubtitleUsedTokens = next;
      notifyListeners();
    });
    _aiSubtitleUsageWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> resetAiSubtitleUsage() {
    final write = _aiSubtitleUsageWrite.then((_) async {
      await _storage.write(
        key: AppPreferences._aiSubtitleUsedTokensKey,
        value: '0',
      );
      _aiSubtitleUsedTokens = 0;
      notifyListeners();
    });
    _aiSubtitleUsageWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> setTmdbUserToken(String token) async {
    final value = token.trim();
    if (value.length > 1024) throw const FormatException('TMDB 密钥过长');
    if (_tmdbUserToken == value) return;
    if (value.isEmpty) {
      await _storage.delete(key: AppPreferences._tmdbUserTokenKey);
    } else {
      await _storage.write(key: AppPreferences._tmdbUserTokenKey, value: value);
    }
    _tmdbUserToken = value;
    notifyListeners();
  }

  Future<void> setTmdbApiBaseUrl(String value) async {
    final normalized = AppPreferences._validTmdbBaseUrl(
      value,
      defaultValue: 'https://api.themoviedb.org',
    );
    if (_tmdbApiBaseUrl == normalized) return;
    await _storage.write(
      key: AppPreferences._tmdbApiBaseUrlKey,
      value: normalized,
    );
    _tmdbApiBaseUrl = normalized;
    notifyListeners();
  }

  Future<void> setTmdbImageBaseUrl(String value) async {
    final normalized = AppPreferences._validTmdbBaseUrl(
      value,
      defaultValue: 'https://image.tmdb.org/t/p',
    );
    if (_tmdbImageBaseUrl == normalized) return;
    await _storage.write(
      key: AppPreferences._tmdbImageBaseUrlKey,
      value: normalized,
    );
    _tmdbImageBaseUrl = normalized;
    notifyListeners();
  }

  Future<void> setTmdbLanguage(String value) async {
    if (!const {'', 'zh-CN', 'en-US', 'ja-JP'}.contains(value)) {
      throw const FormatException('不支持的 TMDB 资料语言');
    }
    if (_tmdbLanguage == value) return;
    await _storage.write(key: AppPreferences._tmdbLanguageKey, value: value);
    _tmdbLanguage = value;
    notifyListeners();
  }
}
