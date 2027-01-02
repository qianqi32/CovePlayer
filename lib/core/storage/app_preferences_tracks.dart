part of 'app_preferences.dart';

extension AppPreferencesTracks on AppPreferences {
  Future<void> setAudioLanguage(TrackLanguagePreference value) async {
    if (_audioLanguage == value) return;
    _audioLanguage = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._audioLanguageKey,
      value: value.name,
    );
  }

  Future<void> setSubtitleLanguage(TrackLanguagePreference value) async {
    if (_subtitleLanguage == value) return;
    _subtitleLanguage = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._subtitleLanguageKey,
      value: value.name,
    );
  }

  Future<void> setSubtitleChineseConversion(
    SubtitleChineseConversionPreference value,
  ) async {
    if (_subtitleChineseConversion == value) return;
    _subtitleChineseConversion = value;
    notifyListeners();
    final ready = _subtitleChineseConversionWriteQueue.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then(
      (_) => _storage.write(
        key: AppPreferences._subtitleChineseConversionKey,
        value: value.name,
      ),
    );
    _subtitleChineseConversionWriteQueue = operation;
    try {
      await operation;
      _savedSubtitleChineseConversion = value;
    } on Object {
      if (_subtitleChineseConversion == value) {
        _subtitleChineseConversion = _savedSubtitleChineseConversion;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setSecondarySubtitleLanguage(
    TrackLanguagePreference value,
  ) async {
    if (_secondarySubtitleLanguage == value) return;
    _secondarySubtitleLanguage = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._secondarySubtitleLanguageKey,
      value: value.name,
    );
  }

  Future<void> setSecondarySubtitlePosition(int value) async {
    if (value < 0 || value > 150 || _secondarySubtitlePosition == value) return;
    _secondarySubtitlePosition = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._secondarySubtitlePositionKey,
      value: '$value',
    );
  }

  Future<void> setPrimaryAssOverride(SubtitleAssOverride value) async {
    if (_primaryAssOverride == value) return;
    _primaryAssOverride = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._primaryAssOverrideKey,
      value: value.name,
    );
  }

  Future<void> setSecondaryAssOverride(SubtitleAssOverride value) async {
    if (_secondaryAssOverride == value) return;
    _secondaryAssOverride = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._secondaryAssOverrideKey,
      value: value.name,
    );
  }

  Future<void> setSubtitleScale(double value) async {
    if (!AppPreferences._isSubtitleScale(value) || _subtitleScale == value) {
      return;
    }
    _subtitleScale = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleScaleKey, value.toString());
  }

  Future<void> setSecondarySubtitleScale(double value) async {
    if (!AppPreferences._isSubtitleScale(value) ||
        _secondarySubtitleScale == value) {
      return;
    }
    _secondarySubtitleScale = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._secondarySubtitleScaleKey,
      value.toString(),
    );
  }

  Future<void> setSubtitleBottomPadding(double value) async {
    if (!AppPreferences._isSubtitleBottomPadding(value) ||
        _subtitleBottomPadding == value) {
      return;
    }
    _subtitleBottomPadding = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._subtitleBottomPaddingKey,
      value.toString(),
    );
  }

  Future<void> setSubtitleTopPadding(double value) async {
    if (value < 0 || value > .3 || _subtitleTopPadding == value) return;
    _subtitleTopPadding = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleTopPaddingKey, '$value');
  }

  Future<void> setSubtitleBackgroundColor(int value) async {
    if (!AppPreferences._isSubtitleColor(value) ||
        _subtitleBackgroundColor == value) {
      return;
    }
    _subtitleBackgroundColor = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleBackgroundColorKey, '$value');
  }

  Future<void> setSubtitleBackgroundOpacity(double value) async {
    if (value < 0 || value > 1 || _subtitleBackgroundOpacity == value) return;
    _subtitleBackgroundOpacity = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._subtitleBackgroundOpacityKey,
      '$value',
    );
  }

  Future<void> setSubtitleDelayMilliseconds(int value) async {
    if (!AppPreferences._isSubtitleDelay(value) ||
        _subtitleDelayMilliseconds == value) {
      return;
    }
    _subtitleDelayMilliseconds = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleDelayKey, value.toString());
  }

  Future<void> setSubtitleColor(int value) async {
    if (!AppPreferences._isSubtitleColor(value) || _subtitleColor == value) {
      return;
    }
    _subtitleColor = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleColorKey, '$value');
  }

  Future<void> setSubtitleOpacity(double value) async {
    if (!AppPreferences._isSubtitleOpacity(value) ||
        _subtitleOpacity == value) {
      return;
    }
    _subtitleOpacity = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._subtitleOpacityKey, value.toString());
  }

  Future<void> setSubtitleOutlineSize(double value) async {
    if (!AppPreferences._isSubtitleOutlineSize(value) ||
        _subtitleOutlineSize == value) {
      return;
    }
    _subtitleOutlineSize = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._subtitleOutlineSizeKey,
      value.toString(),
    );
  }

  Future<void> setSubtitleShadowOffset(double value) async {
    if (!AppPreferences._isSubtitleShadowOffset(value) ||
        _subtitleShadowOffset == value) {
      return;
    }
    _subtitleShadowOffset = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._subtitleShadowOffsetKey,
      value.toString(),
    );
  }

  Future<void> setSubtitleFont({
    required String path,
    required String family,
    required String fileName,
  }) async {
    if (_subtitleFontPath == path &&
        _subtitleFontFamily == family &&
        _subtitleFontFileName == fileName) {
      return;
    }
    _subtitleFontPath = path;
    _subtitleFontFamily = family;
    _subtitleFontFileName = fileName;
    notifyListeners();
    await Future.wait([
      _storage.write(key: AppPreferences._subtitleFontPathKey, value: path),
      _storage.write(key: AppPreferences._subtitleFontFamilyKey, value: family),
      _storage.write(
        key: AppPreferences._subtitleFontFileNameKey,
        value: fileName,
      ),
    ]);
  }

  Future<void> clearSubtitleFont() async {
    if (_subtitleFontPath == null &&
        _subtitleFontFamily == null &&
        _subtitleFontFileName == null) {
      return;
    }
    _subtitleFontPath = null;
    _subtitleFontFamily = null;
    _subtitleFontFileName = null;
    notifyListeners();
    await Future.wait([
      _storage.delete(key: AppPreferences._subtitleFontPathKey),
      _storage.delete(key: AppPreferences._subtitleFontFamilyKey),
      _storage.delete(key: AppPreferences._subtitleFontFileNameKey),
    ]);
  }

  Future<void> applySubtitleStyle({
    required int subtitleColor,
    required double subtitleOpacity,
    required double subtitleOutlineSize,
    required double subtitleShadowOffset,
    required int subtitleBackgroundColor,
    required double subtitleBackgroundOpacity,
    required double subtitleScale,
  }) async {
    if (!AppPreferences._isSubtitleColor(subtitleColor) ||
        !AppPreferences._isSubtitleColor(subtitleBackgroundColor) ||
        !AppPreferences._isSubtitleOpacity(subtitleOpacity) ||
        !AppPreferences._isSubtitleScale(subtitleScale) ||
        !AppPreferences._isSubtitleOutlineSize(subtitleOutlineSize) ||
        !AppPreferences._isSubtitleShadowOffset(subtitleShadowOffset) ||
        !subtitleBackgroundOpacity.isFinite ||
        subtitleBackgroundOpacity < 0 ||
        subtitleBackgroundOpacity > 1) {
      throw ArgumentError('字幕样式无效');
    }
    _subtitleColor = subtitleColor;
    _subtitleOpacity = subtitleOpacity;
    _subtitleOutlineSize = subtitleOutlineSize;
    _subtitleShadowOffset = subtitleShadowOffset;
    _subtitleBackgroundColor = subtitleBackgroundColor;
    _subtitleBackgroundOpacity = subtitleBackgroundOpacity;
    _subtitleScale = subtitleScale;
    notifyListeners();
    await Future.wait([
      _writeDebounced(
        AppPreferences._subtitleColorKey,
        subtitleColor.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleOpacityKey,
        subtitleOpacity.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleOutlineSizeKey,
        subtitleOutlineSize.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleShadowOffsetKey,
        subtitleShadowOffset.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleBackgroundColorKey,
        subtitleBackgroundColor.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleBackgroundOpacityKey,
        subtitleBackgroundOpacity.toString(),
      ),
      _writeDebounced(
        AppPreferences._subtitleScaleKey,
        subtitleScale.toString(),
      ),
    ]);
  }

  Future<void> resetSubtitleStyle() async {
    if (_subtitleScale == 1 &&
        _secondarySubtitleScale == 1 &&
        _subtitleBottomPadding == .08 &&
        _subtitleTopPadding == .05 &&
        _subtitleBackgroundColor == 0xFF000000 &&
        _subtitleBackgroundOpacity == 0 &&
        _subtitleColor == 0xFFFFFFFF &&
        _subtitleOpacity == 1.0 &&
        _subtitleOutlineSize == 2.5 &&
        _subtitleShadowOffset == 1.0) {
      return;
    }
    _secondarySubtitleScale = 1;
    _subtitleBottomPadding = .08;
    _subtitleTopPadding = .05;
    await Future.wait([
      applySubtitleStyle(
        subtitleColor: 0xFFFFFFFF,
        subtitleOpacity: 1,
        subtitleOutlineSize: 2.5,
        subtitleShadowOffset: 1,
        subtitleBackgroundColor: 0xFF000000,
        subtitleBackgroundOpacity: 0,
        subtitleScale: 1,
      ),
      _writeDebounced(AppPreferences._secondarySubtitleScaleKey, '1.0'),
      _writeDebounced(AppPreferences._subtitleBottomPaddingKey, '0.08'),
      _writeDebounced(AppPreferences._subtitleTopPaddingKey, '0.05'),
    ]);
  }

  Future<void> setWifiMaxBitrateMbps(int value) async {
    if (!AppPreferences._maxBitrateMbpsValues.contains(value) ||
        _wifiMaxBitrateMbps == value) {
      return;
    }
    _wifiMaxBitrateMbps = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._wifiMaxBitrateMbpsKey,
      value.toString(),
    );
  }

  Future<void> setMobileMaxBitrateMbps(int value) async {
    if (!AppPreferences._maxBitrateMbpsValues.contains(value) ||
        _mobileMaxBitrateMbps == value) {
      return;
    }
    _mobileMaxBitrateMbps = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._mobileMaxBitrateMbpsKey,
      value.toString(),
    );
  }

  Future<void> setBufferPreset(BufferPreset value) async {
    if (_bufferPreset == value) return;
    _bufferPreset = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._bufferPresetKey,
      value: value.name,
    );
  }

  Future<void> setDecoderPreference(DecoderPreference value) async {
    if (_decoderPreference == value) return;
    _decoderPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._decoderPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setMpvDecoderPreference(DecoderPreference value) async {
    if (_mpvDecoderPreference == value) return;
    _mpvDecoderPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvDecoderPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setExoVideoDecoderPreference(DecoderPreference value) async {
    if (_exoVideoDecoderPreference == value) return;
    _exoVideoDecoderPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoVideoDecoderPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setExoAudioDecoderPreference(DecoderPreference value) async {
    if (_exoAudioDecoderPreference == value) return;
    _exoAudioDecoderPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoAudioDecoderPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setMpvBufferPreset(BufferPreset value) async {
    if (_mpvBufferPreset == value) return;
    _mpvBufferPreset = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvBufferPresetKey,
      value: value.name,
    );
  }

  Future<void> setExoBufferPreset(BufferPreset value) async {
    if (_exoBufferPreset == value) return;
    _exoBufferPreset = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoBufferPresetKey,
      value: value.name,
    );
  }

  Future<void> setExoStartupBufferSeconds(int value) async {
    if (!AppPreferences._exoStartupBufferSecondsValues.contains(value) ||
        _exoStartupBufferSeconds == value) {
      return;
    }
    _exoStartupBufferSeconds = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoStartupBufferSecondsKey,
      value: '$value',
    );
  }

  Future<void> setExoHlsPrefetchEnabled(bool value) async {
    if (_exoHlsPrefetchEnabled == value) return;
    _exoHlsPrefetchEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoHlsPrefetchEnabledKey,
      value: '$value',
    );
  }

  Future<void> setExoAssRenderMode(ExoAssRenderMode mode) async {
    await _storage.write(key: AppPreferences._exoAssModeKey, value: mode.name);
    _exoAssRenderMode = mode;
    notifyListeners();
  }

  Future<void> setExoAssMaxRenderPixels(int pixels) async {
    if (!AppPreferences._assPixels.contains(pixels)) throw ArgumentError.value(pixels);
    await _storage.write(key: AppPreferences._exoAssPixelsKey, value: '$pixels');
    _exoAssMaxRenderPixels = pixels;
    notifyListeners();
  }

  Future<void> setExoLibassEnabled(bool value) async {
    if (_exoLibassEnabled == value) return;
    _exoLibassEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoLibassEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setBufferTimeLimit(BufferTimeLimit value) async {
    if (_bufferTimeLimit == value) return;
    _bufferTimeLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._bufferTimeLimitKey,
      value: value.name,
    );
  }

  Future<void> setBufferByteLimit(BufferByteLimit value) async {
    if (_bufferByteLimit == value) return;
    _bufferByteLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._bufferByteLimitKey,
      value: value.name,
    );
  }

  Future<void> setMpvBufferTimeLimit(BufferTimeLimit value) async {
    if (_mpvBufferTimeLimit == value) return;
    _mpvBufferTimeLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvBufferTimeLimitKey,
      value: value.name,
    );
  }

  Future<void> setMpvBufferByteLimit(BufferByteLimit value) async {
    if (_mpvBufferByteLimit == value) return;
    _mpvBufferByteLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvBufferByteLimitKey,
      value: value.name,
    );
  }

  Future<void> setExoBufferTimeLimit(BufferTimeLimit value) async {
    if (_exoBufferTimeLimit == value) return;
    _exoBufferTimeLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoBufferTimeLimitKey,
      value: value.name,
    );
  }

  Future<void> setExoBufferByteLimit(BufferByteLimit value) async {
    if (_exoBufferByteLimit == value) return;
    _exoBufferByteLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoBufferByteLimitKey,
      value: value.name,
    );
  }

  Future<void> setAudioOutputMode(AudioOutputMode value) async {
    if (_audioOutputMode == value) return;
    _audioOutputMode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._audioOutputModeKey,
      value: value.name,
    );
  }

  Future<void> setMusicReplayGainMode(MusicReplayGainMode value) async {
    if (_musicReplayGainMode == value) return;
    await _storage.write(
      key: AppPreferences._musicReplayGainModeKey,
      value: value.name,
    );
    _musicReplayGainMode = value;
    notifyListeners();
  }

  Future<void> setMusicSoundPreferences(MusicSoundPreferences value) async {
    await _storage.write(
      key: AppPreferences._musicSoundPreferencesKey,
      value: jsonEncode(value.toJson()),
    );
    _musicSoundPreferences = value;
    notifyListeners();
  }

  Future<void> setMusicCacheEnabled(bool value) async {
    if (_musicCacheEnabled == value) return;
    await _storage.write(
      key: AppPreferences._musicCacheEnabledKey,
      value: '$value',
    );
    _musicCacheEnabled = value;
    notifyListeners();
  }

  Future<void> setMusicCacheSize(MusicCacheSize value) async {
    if (_musicCacheSize == value) return;
    await _storage.write(
      key: AppPreferences._musicCacheSizeKey,
      value: value.name,
    );
    _musicCacheSize = value;
    notifyListeners();
  }
}
