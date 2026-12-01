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
    await SharedPrefsRepository().setBool(SharedPrefsKeys.hasShownStartGuide, true);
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
        // 새 설치는 숫자 포맷을 기록하기 전에 자동 감지한 언어를 저장합니다.
        prefs.setString(SharedPrefsKeys.kLanguage, language.code);
      }
      return language;
    } catch (e) {
      Logger.error('OS language detection failed: $e');
    }

    // 기본값은 영어
    return AppLanguage.en;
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
  /// 이미 저장된 값이 있으면 해당 값을 사용하고, 없으면 시스템 locale에서 유추하여 저장합니다.
  void _initializeNumberFormatFromLocale(SharedPrefsRepository prefs) {
    NumberFormatPreset preset;

    if (prefs.isContainsKey(SharedPrefsKeys.kNumberFormatPreset)) {
      preset = NumberFormatPreset.fromCode(prefs.getString(SharedPrefsKeys.kNumberFormatPreset));
    } else {
      final locale = WidgetsBinding.instance.platformDispatcher.locale;
      final localeName = Intl.canonicalizedLocale(locale.toLanguageTag());
      preset = NumberFormatPreset.fromLocale(localeName);
      prefs.setString(SharedPrefsKeys.kNumberFormatPreset, preset.name);
    }

    _numberFormatPreset = preset;
    NumberFormatConfig.instance.applyPreset(preset);
  }

  /// 설정 화면에서 사용자가 숫자 포맷 preset을 변경할 때 사용합니다.
  Future<void> changeNumberFormatPreset(NumberFormatPreset preset) async {
    _numberFormatPreset = preset;
    NumberFormatConfig.instance.applyPreset(preset);

    final prefs = SharedPrefsRepository();
    await prefs.setString(SharedPrefsKeys.kNumberFormatPreset, preset.name);
    notifyListeners();
  }

  Future<void> changeLanguage(AppLanguage language) async {
    final prefs = SharedPrefsRepository();

    // SharedPreferences에 먼저 저장
    await prefs.setString(SharedPrefsKeys.kLanguage, language.code);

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
