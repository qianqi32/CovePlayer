part of 'app_preferences.dart';

const _portableKeys = {
  'tmdbApiBaseUrl',
  'tmdbImageBaseUrl',
  'aiServices',
  'weTrakrSyncEnabled',
  'seasonSkipRules',
  'scrapedLibraries',
  'forwardSubscriptions',
  'badgeSubscriptions',
  'iconSubscriptions',
};
const _catalogKeys = {
  'scrapedLibraries',
  'forwardSubscriptions',
  'badgeSubscriptions',
  'iconSubscriptions',
};

abstract interface class PortableCatalogs {
  Map<String, List<Object?>> get snapshot;
  Future<void> refresh();
  void validate(Map<String, dynamic> data);
  Future<void> apply(Map<String, dynamic> data);
}

final _seasonKey = RegExp(
  r'^manual_skip_markers_v1_[a-zA-Z0-9._-]+_season-[a-zA-Z0-9_-]+={0,2}$',
);
bool _validRule(Object? data) =>
    data is Map &&
    data.keys.every(
      const {'introStartMs', 'introEndMs', 'outroStartMs'}.contains,
    ) &&
    data.values.every((v) => v == null || v is int && v >= 0);

extension _PortablePreferences on AppPreferences {
  Map<String, Object?> _portableJson() => {
    'tmdbApiBaseUrl': tmdbApiBaseUrl,
    'tmdbImageBaseUrl': tmdbImageBaseUrl,
    'weTrakrSyncEnabled': wetrakr.preferredSync,
    'seasonSkipRules': {..._seasonRules},
    for (final key in _catalogKeys) key: catalogs?.snapshot[key] ?? const [],
    'aiServices': {
      'language': _aiSubtitleTargetLanguage, 'bilingual': _aiSubtitleBilingual,
      // 服务按默认优先排序；现有服务协议为 OpenAI 兼容接口。
      'profiles': [
        for (final profile in _aiProfiles)
          if (_portableEndpoint(profile.url))
            {
              'url': profile.url,
              'model': profile.model,
              'name': Uri.parse(profile.url).host,
              'type': 'openai',
            },
      ],
    },
  };
  bool _portableEndpoint(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri);
  }

  void _validatePortable(Map<String, dynamic> data) {
    for (final key in ['tmdbApiBaseUrl', 'tmdbImageBaseUrl']) {
      if (!data.containsKey(key)) continue;
      final url = data[key];
      if (url is! String ||
          url.isEmpty ||
          AppPreferences._validTmdbBaseUrl(url, defaultValue: '') != url) {
        _invalidBackupValue(key);
      }
    }
    if (data.containsKey('weTrakrSyncEnabled') &&
        data['weTrakrSyncEnabled'] is! bool) {
      _invalidBackupValue('weTrakrSyncEnabled');
    }
    if (data.containsKey('seasonSkipRules')) {
      final rules = data['seasonSkipRules'];
      if (rules is! Map ||
          !rules.entries.every(
            (e) =>
                e.key is String &&
                _seasonKey.hasMatch(e.key) &&
                _validRule(e.value),
          )) {
        _invalidBackupValue('seasonSkipRules');
      }
    }
    if (data.containsKey('aiServices')) {
      final ai = data['aiServices'];
      if (ai is! Map ||
          ai.length != 3 ||
          ai['bilingual'] is! bool ||
          !const {'简体中文', '繁體中文', 'English', '日本語'}.contains(ai['language']) ||
          ai['profiles'] is! List) {
        _invalidBackupValue('aiServices');
      }
      for (final row in ai['profiles']) {
        if (row is! Map ||
            row.length != 4 ||
            row['url'] is! String ||
            !_portableEndpoint(row['url']) ||
            row['model'] is! String ||
            row['model'].trim().isEmpty ||
            row['model'].length > 128 ||
            row['url'].length > 512 ||
            row['name'] != Uri.parse(row['url']).host ||
            row['type'] != 'openai') {
          _invalidBackupValue('aiServices');
        }
      }
    }
    for (final key in _catalogKeys) {
      if (data.containsKey(key) &&
          (data[key] is! List ||
              catalogs == null && (data[key] as List).isNotEmpty)) {
        _invalidBackupValue(key);
      }
    }
    catalogs?.validate(data);
  }

  Future<void> _writeMarker({required String key, String? value}) async {
    if (value == null) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: value);
    }
    if (!_seasonKey.hasMatch(key)) return;
    if (value == null) {
      _seasonRules.remove(key);
    } else {
      _seasonRules[key] = jsonDecode(value);
    }
    notifyListeners();
  }

  Future<void> _restorePortable(Map<String, dynamic> data) async {
    final current = _portableJson();
    bool changed(String key) =>
        data.containsKey(key) &&
        jsonEncode(data[key]) != jsonEncode(current[key]);
    if (_catalogKeys.any(changed)) {
      await catalogs?.apply({
        for (final key in _catalogKeys)
          if (changed(key)) key: data[key],
      });
    }
    if (changed('tmdbApiBaseUrl')) {
      await setTmdbApiBaseUrl(data['tmdbApiBaseUrl']);
    }
    if (changed('tmdbImageBaseUrl')) {
      await setTmdbImageBaseUrl(data['tmdbImageBaseUrl']);
    }
    if (changed('weTrakrSyncEnabled')) {
      await wetrakr.setSync(data['weTrakrSyncEnabled']);
    }
    if (changed('aiServices')) {
      final ai = data['aiServices'];
      final profiles = [
        for (final row in ai['profiles'] as List)
          (
            url: row['url'] as String,
            model: row['model'] as String,
            key:
                _aiProfiles
                    .where(
                      (p) => p.url == row['url'] && p.model == row['model'],
                    )
                    .firstOrNull
                    ?.key ??
                '',
          ),
      ];
      if (profiles.isNotEmpty) await _saveProfiles(profiles);
      await setAiSubtitlePresentation(
        targetLanguage: ai['language'],
        bilingual: ai['bilingual'],
        customPrompt: _aiSubtitleCustomPrompt,
      );
    }
    if (changed('seasonSkipRules')) {
      final rules = Map<String, dynamic>.from(data['seasonSkipRules']);
      for (final key in _seasonRules.keys.toSet().difference(
        rules.keys.toSet(),
      )) {
        await _writeMarker(key: key);
      }
      for (final e in rules.entries) {
        await _writeMarker(key: e.key, value: jsonEncode(e.value));
      }
    }
  }
}
