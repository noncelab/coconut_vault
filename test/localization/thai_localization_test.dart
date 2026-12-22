import 'dart:async';

import 'package:coconut_vault/config/number_format_config.dart';
import 'package:coconut_vault/constants/app_language.dart';
import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/enums/number_format_preset.dart';
import 'package:coconut_vault/enums/vault_mode_enum.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/preference_provider.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:coconut_vault/utils/date_format_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/recording_preferences_store.dart';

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
            final store = await RecordingPreferencesStore.install();
            final languageWrite = Completer<bool>();
            store.onWriteLanguage = () => languageWrite.future;
            final provider = VisibilityProvider(isSigningOnlyMode: signingOnly, setLocale: (locale) async => locale);
            addTearDown(provider.dispose);

            expect(store.writes, ['flutter.${SharedPrefsKeys.kLanguage}=$code']);
            languageWrite.complete(true);
            await Future<void>.delayed(Duration.zero);
            expect(store.writes, [
              'flutter.${SharedPrefsKeys.kLanguage}=$code',
              'flutter.${SharedPrefsKeys.kNumberFormatPreset}=${preset.name}',
            ]);
          });

          for (final throwsOnWrite in [false, true]) {
            for (final recovers in [false, true]) {
              test('a ${throwsOnWrite ? 'throwing' : 'rejected'} language write preserves preferences '
                  '${recovers ? 'after a retry succeeds' : 'even when retries fail'}', () async {
                final store = await RecordingPreferencesStore.install();
                var attempts = 0;
                store.onWriteLanguage = () async {
                  if (++attempts > 1 && recovers) return true;
                  if (throwsOnWrite) throw StateError('test language write failure');
                  return false;
                };

                final provider = VisibilityProvider(isSigningOnlyMode: signingOnly);
                addTearDown(provider.dispose);
                final preferences = PreferenceProvider();
                addTearDown(preferences.dispose);
                final mode = signingOnly ? VaultMode.signingOnly : VaultMode.secureStorage;
                expect(provider.appLanguage.code, code);

                await provider.setHasSeenGuide();
                await preferences.setVaultMode(mode);
                await provider.changeNumberFormatPreset(NumberFormatPreset.swiss);
                final writtenBeforeRestart = await store.getAll();
                final writes = store.writes;
                expect(writes.take(2), List.filled(2, 'flutter.${SharedPrefsKeys.kLanguage}=$code'));
                const guide = 'flutter.${SharedPrefsKeys.hasShownStartGuide}';
                const numberFormat = 'flutter.${SharedPrefsKeys.kNumberFormatPreset}';
                const languageKey = 'flutter.${SharedPrefsKeys.kLanguage}';
                expect(writtenBeforeRestart[guide], isTrue);
                expect(writtenBeforeRestart[numberFormat], NumberFormatPreset.swiss.name);
                expect(writtenBeforeRestart[languageKey], recovers ? code : null);

                // A new process reads the underlying store, not SharedPreferences' optimistic cache.
                store.onWriteLanguage = null;
                SharedPreferences.resetStatic();
                await SharedPrefsRepository().init();
                final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly);
                final restartedPreferences = PreferenceProvider();
                addTearDown(restarted.dispose);
                addTearDown(restartedPreferences.dispose);
                await Future<void>.delayed(Duration.zero);

                expect(restarted.hasSeenGuide, isTrue);
                expect(restartedPreferences.getVaultMode(), mode);
                expect(restarted.numberFormatPreset, NumberFormatPreset.swiss);
                expect(restarted.appLanguage.code, recovers ? code : 'en');
                expect(LocaleSettings.currentLocale.languageCode, recovers ? code : 'en');
              });
            }
          }

          test('saving the guide retries language after a failed retry skipped the default number format', () async {
            final store = await RecordingPreferencesStore.install();
            store.onWriteLanguage = () async => false;
            final provider = VisibilityProvider(isSigningOnlyMode: signingOnly);
            addTearDown(provider.dispose);
            await Future<void>.delayed(Duration.zero);

            const languageKey = 'flutter.${SharedPrefsKeys.kLanguage}';
            expect(await store.getAll(), isEmpty);
            store.onWriteLanguage = null;
            await provider.setHasSeenGuide();
            expect(store.writes.reversed.take(2).toList().reversed, [
              '$languageKey=$code',
              'flutter.${SharedPrefsKeys.hasShownStartGuide}=true',
            ]);
            expect((await store.getAll())[languageKey], code);
          });

          for (final picks in const [
            [NumberFormatPreset.swiss],
            [NumberFormatPreset.swiss, NumberFormatPreset.frenchSpace],
          ]) {
            testWidgets('the last of ${picks.length} number formats picked during the first language write is saved', (
              tester,
            ) async {
              await tester.runAsync(() async {
                final store = await RecordingPreferencesStore.install();
                final firstWrite = Completer<bool>();
                var languageWrites = 0;
                store.onWriteLanguage = () => ++languageWrites == 1 ? firstWrite.future : Future.value(true);
                final provider = VisibilityProvider(
                  isSigningOnlyMode: signingOnly,
                  setLocale: (locale) async => locale,
                );
                addTearDown(provider.dispose);

                // The language change swaps the pending write that later picks wait on.
                final choices = [
                  for (final pick in picks.take(picks.length - 1)) provider.changeNumberFormatPreset(pick),
                  provider.changeLanguage(AppLanguage.en),
                  provider.changeNumberFormatPreset(picks.last),
                ];
                firstWrite.complete(false);
                await Future.wait(choices);
                await Future<void>.delayed(Duration.zero);

                final numberFormat = (await store.getAll())['flutter.${SharedPrefsKeys.kNumberFormatPreset}'];
                expect(numberFormat, picks.last.name);
                expect(provider.numberFormatPreset, picks.last);
              });
              // Run changeLanguage's post-frame notification before teardown disposes the provider.
              tester.binding.scheduleFrame();
              await tester.pump();
            });
          }

          for (final throwsOnWrite in [false, true]) {
            test('quitting before the guide after ${throwsOnWrite ? 'throwing' : 'rejected'} language writes '
                'keeps the device language on the next launch', () async {
              final store = await RecordingPreferencesStore.install();
              store.onWriteLanguage = () async {
                if (throwsOnWrite) throw StateError('test language write failure');
                return false;
              };
              final provider = VisibilityProvider(isSigningOnlyMode: signingOnly, setLocale: (locale) async => locale);
              await Future<void>.delayed(Duration.zero);
              provider.dispose();
              expect(await store.getAll(), isEmpty);

              // A new process reads the recovered store, not SharedPreferences' optimistic cache.
              store.onWriteLanguage = null;
              SharedPreferences.resetStatic();
              await SharedPrefsRepository().init();
              final restarted = VisibilityProvider(isSigningOnlyMode: signingOnly, setLocale: (locale) async => locale);
              addTearDown(restarted.dispose);
              await Future<void>.delayed(Duration.zero);

              expect(restarted.appLanguage.code, code);
              expect(await store.getAll(), {
                'flutter.${SharedPrefsKeys.kLanguage}': code,
                'flutter.${SharedPrefsKeys.kNumberFormatPreset}': preset.name,
              });
            });
          }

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

  testWidgets('an explicit language choice wins while the startup retry is still pending', (tester) async {
    binding.platformDispatcher.localeTestValue = const Locale('de', 'DE');
    final store = await RecordingPreferencesStore.install();
    final retry = Completer<bool>();
    var attempts = 0;
    store.onWriteLanguage =
        () async => switch (++attempts) {
          1 => false,
          2 => await retry.future,
          _ => true,
        };
    final provider = VisibilityProvider(isSigningOnlyMode: true);
    addTearDown(provider.dispose);
    await tester.pump();
    expect(attempts, 2);
    final selected = provider.changeLanguage(AppLanguage.id);
    retry.complete(true);
    await selected;
    tester.binding.scheduleFrame();
    await tester.pump();
    const language = 'flutter.${SharedPrefsKeys.kLanguage}';
    expect(store.writes.where((write) => write.startsWith('$language=')), [
      '$language=de',
      '$language=de',
      '$language=id',
    ]);
    expect((await store.getAll())[language], 'id');
    expect(provider.appLanguage, AppLanguage.id);
  });

  for (final throwsOnManualWrite in [false, true]) {
    testWidgets('a ${throwsOnManualWrite ? 'throwing' : 'rejected'} manual choice cancels further auto retries', (
      tester,
    ) async {
      binding.platformDispatcher.localeTestValue = const Locale('de', 'DE');
      final store = await RecordingPreferencesStore.install();
      final pendingRetry = Completer<bool>();
      var attempts = 0;
      store.onWriteLanguage = () async {
        switch (++attempts) {
          case 1:
            return false;
          case 2:
            return await pendingRetry.future;
          case 3:
            if (throwsOnManualWrite) throw StateError('test manual language write failure');
            return false;
          default:
            return true;
        }
      };
      final provider = VisibilityProvider(isSigningOnlyMode: true);
      addTearDown(provider.dispose);
      await tester.pump();
      expect(attempts, 2);

      final selected = provider.changeLanguage(AppLanguage.id);
      pendingRetry.complete(false);
      if (throwsOnManualWrite) {
        await expectLater(selected, throwsStateError);
      } else {
        await selected;
        tester.binding.scheduleFrame();
        await tester.pump();
        expect(provider.appLanguage, AppLanguage.id);
      }
      await provider.setHasSeenGuide();
      await provider.changeNumberFormatPreset(NumberFormatPreset.swiss);

      const language = 'flutter.${SharedPrefsKeys.kLanguage}';
      expect(store.writes.where((write) => write.startsWith('$language=')), [
        '$language=de',
        '$language=de',
        '$language=id',
      ]);
      final persisted = await store.getAll();
      expect(persisted[language], isNull);
      expect(persisted['flutter.${SharedPrefsKeys.hasShownStartGuide}'], isTrue);
      expect(persisted['flutter.${SharedPrefsKeys.kNumberFormatPreset}'], NumberFormatPreset.swiss.name);
    });
  }
}
