import 'dart:async';

import 'package:coconut_vault/config/number_format_config.dart';
import 'package:coconut_vault/constants/app_language.dart';
import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/enums/number_format_preset.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:coconut_vault/utils/date_format_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Test-only access to the store already installed with shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => LocaleSettings.instance.loadAllLocales());

  tearDown(() async {
    binding.platformDispatcher.clearLocaleTestValue();
    await LocaleSettings.setLocale(AppLocale.en);
    NumberFormatConfig.instance.applyPreset(NumberFormatPreset.dotDecimal);
  });

  Future<VisibilityProvider> initialize(
    bool signingOnly,
    Map<String, Object> values, {
    Future<AppLocale> Function(AppLocale) setLocale = LocaleSettings.setLocale,
  }) async {
    SharedPreferences.setMockInitialValues(values);
    await SharedPrefsRepository().init();
    final provider = VisibilityProvider(isSigningOnlyMode: signingOnly, setLocale: setLocale);
    // Deferred translations are already loaded; finish the constructor's async locale initialization.
    await Future<void>.delayed(Duration.zero);
    return provider;
  }

  const languageNames = {
    'ko': '한국어',
    'en': 'English',
    'ja': '日本語',
    'es': 'Español',
    'de': 'Deutsch',
    'th': 'ไทย',
    'id': 'Bahasa Indonesia',
  };

  test('all seven selectable languages have their own locale, autonym and word order', () async {
    expect(AppLanguage.displayValues.map((language) => language.code), orderedEquals(languageNames.keys));
    expect(AppLocale.values.map((locale) => locale.languageCode), unorderedEquals(languageNames.keys));
    for (final locale in AppLocale.values) {
      await LocaleSettings.setLocale(locale);
      for (final entry in languageNames.entries) {
        final language = AppLanguage.fromCode(entry.key);
        expect(language.appLocale.languageCode, entry.key);
        expect(language.displayName, entry.value);
        expect(language.hasEnglishWordOrder, !const {'ko', 'ja'}.contains(entry.key));
      }
    }
    expect(AppLanguage.fromCode('unsupported'), AppLanguage.en);
  });

  test('Thai translations load asynchronously and keep Gregorian ASCII dates', () async {
    final locale = AppLocale.values.firstWhere((locale) => locale.languageCode == 'th');
    await LocaleSettings.setLocale(locale);
    expect(LocaleSettings.currentLocale, locale);
    expect(t.confirm, matches(RegExp(r'[\u0E00-\u0E7F]')));
    for (final date in [DateTime(2026, 6, 5, 0, 5), DateTime(2026, 6, 5, 12, 30)]) {
      final formatted = DateFormatUtil.formatLocalizedDateTime(date, AppLanguage.fromCode('th'));
      expect(formatted, contains('2026'));
      expect(formatted, isNot(contains('2569')));
      expect(formatted, contains(date.minute.toString().padLeft(2, '0')));
      expect(formatted, isNot(matches(RegExp(r'[\u0E50-\u0E59]'))));
    }
  });

  const newlySupportedDeviceLocales = [
    (Locale('es', 'ES'), NumberFormatPreset.commaDecimal),
    (Locale('de', 'DE'), NumberFormatPreset.commaDecimal),
    (Locale('th', 'TH'), NumberFormatPreset.dotDecimal),
    (Locale('id', 'ID'), NumberFormatPreset.commaDecimal),
  ];

  for (final signingOnly in [false, true]) {
    group(signingOnly ? 'Lite / signing-only' : 'Full / secure storage', () {
      for (final (deviceLocale, preset) in newlySupportedDeviceLocales) {
        final code = deviceLocale.languageCode;

        group('$deviceLocale device', () {
          setUp(() {
            binding.platformDispatcher.localeTestValue = deviceLocale;
          });

          test('first startup saves the chosen language before the number-format preset', () async {
            final originalStore = SharedPreferencesStorePlatform.instance;
            addTearDown(() {
              SharedPreferences.resetStatic();
              SharedPreferencesStorePlatform.instance = originalStore;
            });
            SharedPreferences.setMockInitialValues({});
            final store = _RecordingPreferencesStore();
            SharedPreferencesStorePlatform.instance = store;
            await SharedPrefsRepository().init();
            final provider = VisibilityProvider(isSigningOnlyMode: signingOnly, setLocale: (locale) async => locale);
            addTearDown(provider.dispose);

            expect(store.writes, [
              'flutter.${SharedPrefsKeys.kLanguage}=$code',
              'flutter.${SharedPrefsKeys.kNumberFormatPreset}=${preset.name}',
            ]);
          });

          test('first startup saves the language while translations are still loading', () async {
            SharedPreferences.setMockInitialValues({});
            await SharedPrefsRepository().init();
            final loading = Completer<AppLocale>();
            final requestedLocales = <AppLocale>[];
            final provider = VisibilityProvider(
              isSigningOnlyMode: signingOnly,
              setLocale: (locale) {
                requestedLocales.add(locale);
                return loading.future;
              },
            );
            addTearDown(() async {
              loading.complete(AppLocale.en);
              await Future<void>.delayed(Duration.zero);
              provider.dispose();
            });

            expect(loading.isCompleted, isFalse);
            expect(requestedLocales.map((locale) => locale.languageCode), [code]);
            expect(provider.appLanguage.code, code);
            expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), code);
          });

          test('first startup saves the language and restores it after restart', () async {
            final provider = await initialize(signingOnly, {});
            addTearDown(provider.dispose);
            expect(provider.appLanguage.code, code);
            expect(LocaleSettings.currentLocale.languageCode, code);
            expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), code);
            expect(provider.numberFormatPreset, preset);
            expect(provider.isBtcUnit, isTrue);

            await LocaleSettings.setLocale(AppLocale.en);
            final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly);
            addTearDown(restarted.dispose);
            await Future<void>.delayed(Duration.zero);
            expect(restarted.appLanguage.code, code);
            expect(LocaleSettings.currentLocale.languageCode, code);
            expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), code);
          });

          for (final legacyPrefs in <Map<String, Object>>[
            {SharedPrefsKeys.kNumberFormatPreset: 'dotDecimal'},
            {SharedPrefsKeys.hasShownStartGuide: true},
            {SharedPrefsKeys.hasShownStartGuide: false},
          ]) {
            test('existing automatic English is preserved with $legacyPrefs', () async {
              final provider = await initialize(signingOnly, legacyPrefs);
              addTearDown(provider.dispose);
              expect(provider.appLanguage, AppLanguage.en);
              expect(LocaleSettings.currentLocale, AppLocale.en);
              expect(SharedPrefsRepository().isContainsKey(SharedPrefsKeys.kLanguage), isFalse);
            });
          }

          test('failed locale initialization retains the requested language for restart', () async {
            final requestedCodes = <String>[];
            final provider = await initialize(
              signingOnly,
              {},
              setLocale: (locale) async {
                requestedCodes.add(locale.languageCode);
                if (locale.languageCode == code) throw StateError('$code locale load failed');
                return LocaleSettings.setLocale(locale);
              },
            );
            addTearDown(provider.dispose);
            expect(requestedCodes, [code, 'en']);
            expect(provider.appLanguage, AppLanguage.en);
            expect(LocaleSettings.currentLocale, AppLocale.en);
            expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), code);

            final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly);
            addTearDown(restarted.dispose);
            await Future<void>.delayed(Duration.zero);
            expect(restarted.appLanguage.code, code);
            expect(LocaleSettings.currentLocale.languageCode, code);
            expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), code);
          });

          testWidgets('switching to $code preserves number format and unit across restart', (tester) async {
            final provider = await tester.runAsync(
              () => initialize(signingOnly, {
                SharedPrefsKeys.kLanguage: 'en',
                SharedPrefsKeys.kNumberFormatPreset: 'commaDecimal',
                SharedPrefsKeys.kIsBtcUnit: false,
              }),
            );
            addTearDown(provider!.dispose);
            await provider.changeLanguage(AppLanguage.fromCode(code));
            tester.binding.scheduleFrame();
            await tester.pump();
            expect(provider.appLanguage.code, code);
            expect(provider.numberFormatPreset, NumberFormatPreset.commaDecimal);
            expect(provider.isBtcUnit, isFalse);

            binding.platformDispatcher.localeTestValue = const Locale('ja', 'JP');
            final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly);
            addTearDown(restarted.dispose);
            await tester.pump();
            expect(restarted.appLanguage.code, code);
            expect(restarted.numberFormatPreset, NumberFormatPreset.commaDecimal);
            expect(restarted.isBtcUnit, isFalse);
          });
        });
      }

      for (final saved in languageNames.keys) {
        test('saved $saved takes precedence over OS locale and installation markers', () async {
          binding.platformDispatcher.localeTestValue =
              saved == 'th' ? const Locale('id', 'ID') : const Locale('th', 'TH');
          final provider = await initialize(signingOnly, {
            SharedPrefsKeys.kLanguage: saved,
            SharedPrefsKeys.kNumberFormatPreset: 'swiss',
            SharedPrefsKeys.kIsBtcUnit: false,
          });
          addTearDown(provider.dispose);
          expect(provider.appLanguage.code, saved);
          expect(LocaleSettings.currentLocale.languageCode, saved);
          expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), saved);
          expect(provider.numberFormatPreset, NumberFormatPreset.swiss);
          expect(provider.isBtcUnit, isFalse);
        });
      }

      const legacyDeviceLanguages = {'ko': 'ko', 'ja': 'ja', 'en': 'en', 'fr': 'en'};
      for (final entry in legacyDeviceLanguages.entries) {
        test('automatic ${entry.key} follows the device language on restart', () async {
          binding.platformDispatcher.localeTestValue = Locale(entry.key);
          final provider = await initialize(signingOnly, {});
          addTearDown(provider.dispose);
          expect(provider.appLanguage.code, entry.value);
          expect(LocaleSettings.currentLocale.languageCode, entry.value);
          expect(SharedPrefsRepository().isContainsKey(SharedPrefsKeys.kLanguage), isFalse);

          final nextCode = entry.key == 'ja' ? 'ko' : 'ja';
          binding.platformDispatcher.localeTestValue = Locale(nextCode);
          final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly);
          addTearDown(restarted.dispose);
          await Future<void>.delayed(Duration.zero);
          expect(restarted.appLanguage.code, nextCode);
          expect(LocaleSettings.currentLocale.languageCode, nextCode);
          expect(SharedPrefsRepository().isContainsKey(SharedPrefsKeys.kLanguage), isFalse);
        });
      }
    });
  }

  test('the legacy Android locale code in starts and saves Indonesian', () async {
    binding.platformDispatcher.localeTestValue = const Locale('in', 'ID');
    final provider = await initialize(true, {});
    addTearDown(provider.dispose);
    expect(provider.appLanguage.code, 'id');
    expect(LocaleSettings.currentLocale.languageCode, 'id');
    expect(SharedPrefsRepository().getString(SharedPrefsKeys.kLanguage), 'id');
  });
}

class _RecordingPreferencesStore extends InMemorySharedPreferencesStore {
  _RecordingPreferencesStore() : super.empty();

  final writes = <String>[];

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    writes.add('$key=$value');
    return super.setValue(valueType, key, value);
  }
}
