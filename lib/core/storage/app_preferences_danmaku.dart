part of 'app_preferences.dart';

extension AppPreferencesDanmaku on AppPreferences {
  Future<void> setDanmakuEnabled(bool value) async {
    if (_danmakuEnabled == value) return;
    _danmakuEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setDanmakuFontSize(double value) async {
    if (!AppPreferences._validDanmakuFontSize(value) ||
        _danmakuFontSize == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuFontSizeKey,
      value,
      () => _danmakuFontSize,
      (next) => _danmakuFontSize = next,
    );
  }

  Future<void> setDanmakuArea(double value) async {
    if (!AppPreferences._danmakuAreaValues.contains(value) ||
        _danmakuArea == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuAreaKey,
      value,
      () => _danmakuArea,
      (next) => _danmakuArea = next,
    );
  }

  Future<void> setDanmakuVerticalPosition(double value) async {
    if (!value.isFinite ||
        value < 0 ||
        value > .2 ||
        _danmakuVerticalPosition == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuVerticalPositionKey,
      value,
      () => _danmakuVerticalPosition,
      (next) => _danmakuVerticalPosition = next,
    );
  }

  Future<void> setDanmakuDuration(double value) async {
    if (!AppPreferences._validDanmakuDuration(value) ||
        _danmakuDuration == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuDurationKey,
      value,
      () => _danmakuDuration,
      (next) => _danmakuDuration = next,
    );
  }

  Future<void> setDanmakuShowTop(bool value) async {
    if (_danmakuShowTop == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuShowTopKey,
      value,
      () => _danmakuShowTop,
      (next) => _danmakuShowTop = next,
    );
  }

  Future<void> setDanmakuShowBottom(bool value) async {
    if (_danmakuShowBottom == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuShowBottomKey,
      value,
      () => _danmakuShowBottom,
      (next) => _danmakuShowBottom = next,
    );
  }

  Future<void> setDanmakuShowScroll(bool value) async {
    if (_danmakuShowScroll == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuShowScrollKey,
      value,
      () => _danmakuShowScroll,
      (next) => _danmakuShowScroll = next,
    );
  }

  Future<void> setDanmakuMaxRows(int value) async {
    if (!AppPreferences._validDanmakuMaxRows(value) ||
        _danmakuMaxRows == value) {
      return;
    }
    _danmakuMaxRows = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._danmakuMaxRowsKey, value.toString());
  }

  Future<void> setDanmakuScrollMaxRows(int value) async {
    if (!AppPreferences._validDanmakuMaxRows(value) ||
        _danmakuScrollMaxRows == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuScrollMaxRowsKey,
      value,
      () => _danmakuScrollMaxRows,
      (next) => _danmakuScrollMaxRows = next,
    );
  }

  Future<void> setDanmakuTopMaxRows(int value) async {
    if (!AppPreferences._validDanmakuMaxRows(value) ||
        _danmakuTopMaxRows == value) {
      return;
    }
    _danmakuTopMaxRows = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._danmakuTopMaxRowsKey,
      value.toString(),
    );
  }

  Future<void> setDanmakuBottomMaxRows(int value) async {
    if (!AppPreferences._validDanmakuMaxRows(value) ||
        _danmakuBottomMaxRows == value) {
      return;
    }
    _danmakuBottomMaxRows = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._danmakuBottomMaxRowsKey,
      value.toString(),
    );
  }

  Future<void> setDanmakuHeatmapEnabled(bool value) async {
    if (_danmakuHeatmapEnabled == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuHeatmapEnabledKey,
      value,
      () => _danmakuHeatmapEnabled,
      (next) => _danmakuHeatmapEnabled = next,
    );
  }

  Future<void> setDanmakuConvertToSimplified(bool value) async {
    if (_danmakuConvertToSimplified == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuConvertToSimplifiedKey,
      value,
      () => _danmakuConvertToSimplified,
      (next) => _danmakuConvertToSimplified = next,
    );
  }

  Future<void> setDanmakuMatchPolicy(DanmakuMatchPolicy value) async {
    if (_danmakuMatchPolicy == value) return;
    _danmakuMatchPolicy = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuMatchPolicyKey,
      value: value.name,
    );
  }

  Future<void> setDanmakuOpacity(double value) async {
    if (!AppPreferences._validDanmakuOpacity(value) ||
        _danmakuOpacity == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuOpacityKey,
      value,
      () => _danmakuOpacity,
      (next) => _danmakuOpacity = next,
    );
  }

  Future<void> setDanmakuBold(bool value) async {
    if (_danmakuBold == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuBoldKey,
      value,
      () => _danmakuBold,
      (next) => _danmakuBold = next,
    );
  }

  Future<void> setDanmakuStrokeWidth(double value) async {
    if (!AppPreferences._danmakuStrokeWidthValues.contains(value) ||
        _danmakuStrokeWidth == value) {
      return;
    }
    _danmakuStrokeWidth = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuStrokeWidthKey,
      value: '$value',
    );
  }

  Future<void> setDanmakuShadow(double value) async {
    if (!AppPreferences._danmakuShadowValues.contains(value) ||
        _danmakuShadow == value) {
      return;
    }
    _danmakuShadow = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuShadowKey,
      value: '$value',
    );
  }

  Future<void> setDanmakuOnBlackBars(bool value) async {
    if (_danmakuOnBlackBars == value) return;
    _danmakuOnBlackBars = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuOnBlackBarsKey,
      value: '$value',
    );
  }

  Future<void> setDanmakuLineHeight(double value) async {
    if (!AppPreferences._validDanmakuLineHeight(value) ||
        _danmakuLineHeight == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuLineHeightKey,
      value,
      () => _danmakuLineHeight,
      (next) => _danmakuLineHeight = next,
    );
  }

  Future<void> setDanmakuAvoidOverlap(bool value) async {
    if (_danmakuAvoidOverlap == value) return;
    _danmakuAvoidOverlap = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmakuAvoidOverlapKey,
      value: '$value',
    );
  }

  Future<void> setDanmakuMergeDuplicates(bool value) async {
    if (_danmakuMergeDuplicates == value) return;
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuMergeDuplicatesKey,
      value,
      () => _danmakuMergeDuplicates,
      (next) => _danmakuMergeDuplicates = next,
    );
  }

  Future<void> setDanmakuFilterRules(Iterable<DanmakuFilterRule> values) async {
    final normalized = AppPreferences._normalizeDanmakuFilterRules(values);
    if (AppPreferences._sameFilterRules(_danmakuFilterRules, normalized)) {
      return;
    }
    await _writeDebounced(
      AppPreferences._danmakuFilterRulesKey,
      jsonEncode(normalized.map((rule) => rule.toJson()).toList()),
    );
    _danmakuFilterRules = normalized;
    notifyListeners();
  }

  Future<void> setDanmakuTimeOffsetMilliseconds(int value) async {
    if (value < AppPreferences._danmakuTimeOffsetMinimum ||
        value > AppPreferences._danmakuTimeOffsetMaximum ||
        _danmakuTimeOffsetMilliseconds == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      AppPreferences._danmakuTimeOffsetKey,
      value,
      () => _danmakuTimeOffsetMilliseconds,
      (next) => _danmakuTimeOffsetMilliseconds = next,
    );
  }
}
