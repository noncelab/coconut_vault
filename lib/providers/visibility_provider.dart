import 'dart:async';

import 'package:coconut_vault/config/number_format_config.dart';
import 'package:coconut_vault/constants/app_language.dart';
import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/enums/currency_enum.dart';
import 'package:coconut_vault/enums/number_format_preset.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class VisibilityProvider extends ChangeNotifier {
  late bool _isSigningOnlyMode;
  late bool _hasSeenGuide;
  late bool _isPassphraseUseEnabled;
  late bool _isAccountEditEnabled;
  late AppLanguage _language;
  late bool _isBtcUnit;
  late NumberFormatPreset _numberFormatPreset;
  AppLanguage? _detectedStartupLanguage;
  Future<bool>? _startupLanguageSave;
  bool _hasChosenNumberFormat = false;

  bool get hasSeenGuide => _hasSeenGuide;
  bool get isPassphraseUseEnabled => _isPassphraseUseEnabled;
  bool get isAccountEditEnabled => _isAccountEditEnabled;
  AppLanguage get appLanguage => _language;
  bool get isEnglishWordOrder => _language.hasEnglishWordOrder;

  bool get isBtcUnit => _isBtcUnit;
  BitcoinUnit get currentUnit => _isBtcUnit ? BitcoinUnit.btc : BitcoinUnit.sats;
  NumberFormatPreset get numberFormatPreset => _numberFormatPreset;
  String get decimalSeparator => _numberFormatPreset.decimalSeparator;
  String get groupingSeparator => _numberFormatPreset.groupingSeparator;

  VisibilityProvider({
    required bool isSigningOnlyMode,
    Future<AppLocale> Function(AppLocale) setLocale = LocaleSettings.setLocale,
  }) {
    final prefs = SharedPrefsRepository();
    _isSigningOnlyMode = isSigningOnlyMode;
    _hasSeenGuide = prefs.getBool(SharedPrefsKeys.hasShownStartGuide) == true;

    _isPassphraseUseEnabled =
        isSigningOnlyMode ? true : (prefs.getBool(SharedPrefsKeys.kPassphraseUseEnabled) ?? false);

    _isAccountEditEnabled = isSigningOnlyMode ? true : (prefs.getBool(SharedPrefsKeys.kChangeAccountEnabled) ?? false);

    _language = _initializeLanguageFromOS(prefs);
    _isBtcUnit = prefs.getBool(SharedPrefsKeys.kIsBtcUnit) ?? true;
    _initializeNumberFormatFromLocale(prefs);
    _initializeLanguage(setLocale);
  }

  Future<void> setHasSeenGuide() async {
    _hasSeenGuide = true;
    final prefs = SharedPrefsRepository();
    if (_startupLanguageSave != null) await _retryStartupLanguage(prefs);
    await prefs.setBool(SharedPrefsKeys.hasShownStartGuide, true);
    notifyListeners();
  }

  Future<void> setPassphraseUseEnabled(bool value) async {
    _isPassphraseUseEnabled = value;
    await SharedPrefsRepository().setBool(SharedPrefsKeys.kPassphraseUseEnabled, value);
    notifyListeners();
  }

  Future<void> setChangeAccountEnabled(bool value) async {
    _isAccountEditEnabled = value;
    await SharedPrefsRepository().setBool(SharedPrefsKeys.kChangeAccountEnabled, value);
    notifyListeners();
  }

  AppLanguage _initializeLanguageFromOS(SharedPrefsRepository prefs) {
    // 이미 저장된 언어 설정이 있으면 사용
    if (prefs.isContainsKey(SharedPrefsKeys.kLanguage)) {
      final savedLanguageCode = prefs.getString(SharedPrefsKeys.kLanguage);
      return _toSupportedAppLanguage(savedLanguageCode);
    }

    // OS 언어 감지 (Flutter의 표준 방식 사용)
    try {
      final languageCode = WidgetsBinding.instance.platformDispatcher.locale.languageCode.toLowerCase();
      final language = _toSupportedAppLanguage(languageCode);
      const languagesWithStartupMigration = {AppLanguage.es, AppLanguage.de, AppLanguage.th, AppLanguage.id};
      if (languagesWithStartupMigration.contains(language)) {
        // 자동 감지 언어를 저장하지 않던 버전에서 사용하던 영어를 보존합니다.
        if (prefs.isContainsKey(SharedPrefsKeys.kNumberFormatPreset) ||
            prefs.isContainsKey(SharedPrefsKeys.hasShownStartGuide)) {
          return AppLanguage.en;
        }
        _detectedStartupLanguage = language;
        _startupLanguageSave = _saveStartupLanguage(prefs, language);
      }
      return language;
    } catch (e) {
      Logger.error('OS language detection failed: $e');
    }

    // 기본값은 영어
    return AppLanguage.en;
  }

  Future<bool> _saveStartupLanguage(SharedPrefsRepository prefs, AppLanguage language) async {
    try {
      return await prefs.setString(SharedPrefsKeys.kLanguage, language.code);
    } catch (error) {
      Logger.error('Saving the detected language failed: $error');
      return false;
    }
  }

  /// 기존 설치 표식을 쓰기 전에 자동 감지 언어의 저장을 한 번 더 시도하고, 언어가 저장됐는지 돌려줍니다.
  Future<bool> _retryStartupLanguage(SharedPrefsRepository prefs) async {
    final previous = _startupLanguageSave;
    if (previous == null || await previous) return true;

    // 동시에 표식을 기록하는 호출은 같은 재시도를 기다립니다.
    final language = _detectedStartupLanguage;
    if (language != null && identical(_startupLanguageSave, previous)) {
      _startupLanguageSave = _saveStartupLanguage(prefs, language);
    }
    return _startupLanguageSave!;
  }

  /// UI에 실제 번역이 존재하는 언어인지 확인하고, 지원하지 않으면 영어로 fallback 합니다.
  AppLanguage _toSupportedAppLanguage(String languageCode) {
    final language = AppLanguage.fromCode(languageCode);
    if (AppLanguage.displayValues.contains(language)) {
      return language;
    }
    return AppLanguage.en;
  }

  Future<void> _initializeLanguage(Future<AppLocale> Function(AppLocale) setLocale) async {
    try {
      await setLocale(_language.appLocale);
    } catch (error) {
      Logger.error('Locale initialization for ${_language.code} failed: $error');
      // Fallback to English if the initial locale setting fails.
      try {
        await setLocale(AppLocale.en);
        _language = AppLanguage.en;
      } catch (fallbackError) {
        Logger.error('Fallback to English locale failed: $fallbackError');
        // Re-throw if even the fallback fails, to be caught by the framework.
        rethrow;
      }
    }
  }

  /// OS locale을 기반으로 숫자 포맷 preset을 초기화합니다.
  /// 이미 저장된 값이 있으면 해당 값을 사용하고, 없으면 시스템 locale에서 유추해 바로 적용합니다.
  /// 시작 언어 저장을 기다리는 중이면 언어가 저장된 뒤에만 저장하고, 그사이 사용자가 숫자 포맷을 고르면 저장하지 않습니다.
  void _initializeNumberFormatFromLocale(SharedPrefsRepository prefs) {
    NumberFormatPreset preset;

    if (prefs.isContainsKey(SharedPrefsKeys.kNumberFormatPreset)) {
      preset = NumberFormatPreset.fromCode(prefs.getString(SharedPrefsKeys.kNumberFormatPreset));
    } else {
      final locale = WidgetsBinding.instance.platformDispatcher.locale;
      final localeName = Intl.canonicalizedLocale(locale.toLanguageTag());
      preset = NumberFormatPreset.fromLocale(localeName);
      unawaited(_saveNumberFormatPreset(prefs, preset, isDefault: true));
    }

    _numberFormatPreset = preset;
    NumberFormatConfig.instance.applyPreset(preset);
  }

  Future<void> _saveNumberFormatPreset(
    SharedPrefsRepository prefs,
    NumberFormatPreset preset, {
    bool isDefault = false,
  }) async {
    final languageSaved = _startupLanguageSave == null || await _retryStartupLanguage(prefs);
    // 자동 감지 언어를 못 저장했으면 기본 숫자 형식을 남기지 않아, 이 기본값만으로 기존 설치로 판정되지 않게 합니다.
    if (isDefault && !languageSaved) return;
    // 언어 저장을 기다리는 사이 사용자가 고른 숫자 포맷을 기본값으로 덮지 않습니다.
    if (isDefault && _hasChosenNumberFormat) return;
    // 사용자가 고른 값은 늦게 끝난 저장도 가장 최근 선택을 씁니다.
    await prefs.setString(SharedPrefsKeys.kNumberFormatPreset, (isDefault ? preset : _numberFormatPreset).name);
  }

  /// 설정 화면에서 사용자가 숫자 포맷 preset을 변경할 때 사용합니다.
  Future<void> changeNumberFormatPreset(NumberFormatPreset preset) async {
    _hasChosenNumberFormat = true;
    _numberFormatPreset = preset;
    NumberFormatConfig.instance.applyPreset(preset);

    await _saveNumberFormatPreset(SharedPrefsRepository(), preset);
    notifyListeners();
  }

  Future<void> changeLanguage(AppLanguage language) async {
    // 수동 선택이 들어오면 새 자동 재시도를 취소하고, 이미 쓰는 중이면 완료된 뒤에 선택을 기록합니다.
    _detectedStartupLanguage = null;
    final prefs = SharedPrefsRepository();

    final startupSave = _startupLanguageSave;
    if (startupSave != null) {
      // 재시도와 수동 선택을 순서대로 기록해 뒤늦은 자동 저장이 선택을 덮지 않게 합니다.
      final selectedSave = startupSave.then((_) => prefs.setString(SharedPrefsKeys.kLanguage, language.code));
      _startupLanguageSave = selectedSave.then(
        (saved) async => saved || await startupSave,
        onError: (Object _, StackTrace _) => startupSave,
      );
      await selectedSave;
    } else {
      await prefs.setString(SharedPrefsKeys.kLanguage, language.code);
    }

    // slang을 사용하여 동적으로 언어 변경
    try {
      await LocaleSettings.setLocale(language.appLocale);
      _language = language;

      // 언어 변경 완료 후 상태 업데이트 및 UI 강제 업데이트
      notifyListeners();

      // 추가적인 UI 업데이트를 위한 post frame callback
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifyListeners();
      });
    } catch (e) {
      Logger.error('Language change failed: $e');
      // 실패 시 기본 언어(영어)로 설정 시도
      try {
        await LocaleSettings.setLocale(AppLocale.en);
        _language = AppLanguage.en;
        await prefs.setString(SharedPrefsKeys.kLanguage, AppLanguage.en.code);
      } catch (fallbackError) {
        Logger.error('Fallback language change failed: $fallbackError');
      }
      notifyListeners();
    }
  }

  Future<void> changeIsBtcUnit(bool isBtcUnit) async {
    _isBtcUnit = isBtcUnit;
    await SharedPrefsRepository().setBool(SharedPrefsKeys.kIsBtcUnit, isBtcUnit);
    notifyListeners();
  }

  Future<void> updateIsSigningOnlyMode(bool isSigningOnlyMode) async {
    if (_isSigningOnlyMode == isSigningOnlyMode) return;
    if (isSigningOnlyMode) {
      await setPassphraseUseEnabled(true);
      await setChangeAccountEnabled(true);
    } else {
      await setPassphraseUseEnabled(false);
      await setChangeAccountEnabled(false);
    }
    _isSigningOnlyMode = isSigningOnlyMode;
  }
}
