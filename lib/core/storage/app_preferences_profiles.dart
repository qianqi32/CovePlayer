part of 'app_preferences.dart';

const _profileKeysKey = 'ai_profile_keys_v1';

String _endpoint(String url) =>
    (Uri.tryParse(url)?.toString() ?? url).replaceFirst(RegExp(r'/+$'), '');

String _newProfileId() {
  final random = Random.secure();
  return base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
}

class _AiProfile {
  _AiProfile(this.id, this.url, this.model);
  factory _AiProfile.legacy(String url, String model) => _AiProfile(
    'legacy-${base64Url.encode(utf8.encode(jsonEncode([_endpoint(url), model])))}',
    url,
    model,
  );
  factory _AiProfile.decode(Map row) => row['id'] == null
      ? _AiProfile.legacy(row['url'], row['model'])
      : _AiProfile(row['id'], row['url'], row['model']);
  final String id, url, model;
  // ID 绑定地址，避免同步记录更换主机后沿用旧密钥。
  String get keySlot => jsonEncode([id, _endpoint(url)]);
  String get fallback => _endpoint(url);
  Map<String, String> toJson() => {
    'id': id,
    'url': url,
    'model': model,
    'name': Uri.tryParse(url)?.host ?? '未知服务',
    'type': 'openai',
  };
}

extension AppPreferencesProfiles on AppPreferences {
  void _activate(List<_AiProfile> profiles) {
    _aiProfiles = profiles;
    final active = profiles.firstOrNull;
    _aiSubtitleApiBaseUrl = active?.url ?? 'https://api.deepseek.com/v1';
    _aiSubtitleModel = active?.model ?? 'deepseek-chat';
    _aiSubtitleApiKey = active == null
        ? ''
        : _profileKeys[active.keySlot] ?? _profileKeys[active.fallback] ?? '';
  }

  Future<void> _restoreProfiles(
    Map<String, String?> values,
    List<String> failures,
  ) async {
    final raw = values[AppPreferences._aiProfilesKey];
    final profiles = <_AiProfile>[];
    bool migrate = false;
    bool validEmpty = false;
    try {
      final keys = jsonDecode(values[_profileKeysKey] ?? '{}');
      if (keys is! Map || !keys.values.every((v) => v is String)) {
        throw const FormatException();
      }
      _profileKeys
        ..clear()
        ..addAll(keys.cast<String, String>());
    } on FormatException {
      failures.add(_profileKeysKey);
    }
    void legacy(String url, String model, String key) {
      final p = _portableEndpoint(url)
          ? _AiProfile.legacy(url, model)
          : _AiProfile(_newProfileId(), url, model);
      profiles.add(p);
      _profileKeys[p.keySlot] = key;
      if (key.isNotEmpty) _profileKeys.putIfAbsent(p.fallback, () => key);
      migrate = true;
    }

    if (raw != null) {
      try {
        final rows = jsonDecode(raw);
        if (rows is! List) throw const FormatException();
        validEmpty = rows.isEmpty;
        for (final row in rows) {
          if (row case [String url, String model, String key]
              when model.trim().isNotEmpty &&
                  AiSubtitleEndpointPolicy.isValidApiBaseUrl(
                    Uri.tryParse(url),
                  )) {
            legacy(url, model, key);
          } else if (row case {
            'id': String _,
            'model': String _,
            'url': String _,
          }) {
            profiles.add(_AiProfile.decode(row));
          } else {
            failures.add(AppPreferences._aiProfilesKey);
          }
        }
      } on FormatException {
        failures.add(AppPreferences._aiProfilesKey);
      }
    }
    final key = values[AppPreferences._aiSubtitleApiKeyKey] ?? '';
    final url = values[AppPreferences._aiSubtitleApiBaseUrlKey];
    if (profiles.isEmpty && !validEmpty && (key.isNotEmpty || url != null)) {
      legacy(
        url ?? 'https://api.deepseek.com/v1',
        values[AppPreferences._aiSubtitleModelKey] ?? 'deepseek-chat',
        key,
      );
    }
    _activate(profiles);
    if (migrate &&
        !failures.contains(_profileKeysKey) &&
        !failures.contains(AppPreferences._aiProfilesKey)) {
      try {
        await _saveProfiles(profiles, keys: _profileKeys, notify: false);
      } on Object {
        failures.add(AppPreferences._aiProfilesKey);
      }
    }
  }

  Future<void> _saveProfiles(
    List<_AiProfile> profiles, {
    Map<String, String>? keys,
    bool notify = true,
  }) async {
    if (_savingProfiles) throw const FormatException('正在保存服务，请稍后重试');
    _savingProfiles = true;
    try {
      if (keys != null) {
        await _storage.write(key: _profileKeysKey, value: jsonEncode(keys));
      }
      await _storage.write(
        key: AppPreferences._aiProfilesKey,
        value: jsonEncode(profiles),
      );
      if (keys != null && !identical(keys, _profileKeys)) {
        _profileKeys
          ..clear()
          ..addAll(keys);
      }
      _activate(profiles);
      if (notify) notifyListeners();
      if (keys != null) {
        await _storage.delete(key: AppPreferences._aiSubtitleApiKeyKey);
      }
    } finally {
      _savingProfiles = false;
    }
  }

  Future<void> selectAiProfile(int index, {bool remove = false}) async {
    final next = [..._aiProfiles];
    final profile = next.removeAt(index);
    if (!remove) return _saveProfiles([profile, ...next]);
    final keys = {..._profileKeys}
      ..remove(profile.keySlot)
      ..remove(profile.fallback);
    for (final other in next.where((p) => p.fallback == profile.fallback)) {
      final key = keys[other.keySlot];
      if (key != null && key.isNotEmpty) {
        keys.putIfAbsent(other.fallback, () => key);
      }
    }
    await _saveProfiles(next, keys: keys);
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
    final id = add || _aiProfiles.isEmpty
        ? _newProfileId()
        : _aiProfiles.first.id;
    final profile = _AiProfile(id, normalizedUrl, normalizedModel);
    final keys = {..._profileKeys, profile.keySlot: key, profile.fallback: key};
    await _saveProfiles([profile, ...others], keys: keys);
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
