import 'dart:convert';

import 'package:coconut_vault/constants/build_config.dart';
import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/enums/number_format_preset.dart';
import 'package:coconut_vault/enums/vault_mode_enum.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/auth_provider.dart';
import 'package:coconut_vault/providers/preference_provider.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:coconut_vault/screens/settings/settings_screen.dart';
import 'package:coconut_vault/widgets/button/single_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fixtures/thai_test_font.dart';
import '../../fixtures/vault_followup_render.dart';
import '../../fixtures/vault_test_fonts.dart';

void main() {
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  const viewports = [(Size(320, 568), 2.0), (Size(390, 844), 1.0)];
  for (final locale in AppLocale.values) {
    for (final (size, scale) in viewports) {
      for (final signingOnly in [true, if (!kIsLiteBuild) false]) {
        final name =
            '${locale.languageCode}_${size.width.toInt()}-${scale.toInt()}x_${signingOnly ? 'sign' : 'secure'}';
        testWidgets(
          'settings values stay readable at the system text size $name',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await LocaleSettings.setLocale(locale);

            const preset = NumberFormatPreset.swiss;
            SharedPreferences.setMockInitialValues({
              SharedPrefsKeys.kLanguage: locale.languageCode,
              SharedPrefsKeys.kNumberFormatPreset: preset.name,
              SharedPrefsKeys.kVaultMode: (signingOnly ? VaultMode.signingOnly : VaultMode.secureStorage).name,
              SharedPrefsKeys.kIsBtcUnit: false,
            });
            await SharedPrefsRepository().init();
            final visibility = VisibilityProvider(isSigningOnlyMode: signingOnly);
            final preference = PreferenceProvider();
            final auth = AuthProvider();
            final controller = ScrollController();
            addTearDown(visibility.dispose);
            addTearDown(preference.dispose);
            addTearDown(auth.dispose);
            addTearDown(controller.dispose);
            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: visibility),
                  ChangeNotifierProvider.value(value: preference),
                  ChangeNotifierProvider.value(value: auth),
                ],
                child: RepaintBoundary(
                  key: vaultFollowupBoundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: vaultLayoutTestTheme(japanese: locale == AppLocale.ja),
                    home: Scaffold(body: SettingsScreen(scrollController: controller)),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final mode = t.vault_mode_selection_screen;
            final rows = [
              if (!kIsLiteBuild)
                ('mode', mode.change_mode, signingOnly ? mode.signing_only_mode : mode.secure_storage_mode),
              ('unit', t.bitcoin, t.sats),
              ('language', t.general.language, visibility.appLanguage.displayName),
              ('number', t.general.number_format, preset.displayLabel),
            ];
            final checks = <VoidCallback>[];
            final scrollable = find.byType(Scrollable).first;
            for (final (id, title, value) in rows) {
              final row = find.ancestor(of: find.text(title), matching: find.byType(SingleButton));
              await tester.scrollUntilVisible(row, 100, scrollable: scrollable);
              await Scrollable.ensureVisible(tester.element(row), alignment: 0.05);
              await tester.pumpAndSettle();

              final titleText = find.descendant(of: row, matching: find.text(title));
              final valueText = find.descendant(of: row, matching: find.text(value));
              final titleRect = tester.getRect(titleText);
              final valueRect = tester.getRect(valueText);
              final rowRect = tester.getRect(row);
              final stacked = valueRect.top >= titleRect.bottom - 0.01;
              final titleParagraph = tester.renderObject<RenderParagraph>(titleText);
              final valueParagraph = tester.renderObject<RenderParagraph>(valueText);
              final titlePaintScale = titleParagraph.getTransformTo(null).entry(0, 0);
              final valuePaintScale = valueParagraph.getTransformTo(null).entry(0, 0);
              final valueFontSize =
                  valueParagraph.textScaler.scale(valueParagraph.text.style!.fontSize!) * valuePaintScale;
              final overflows = valueParagraph.didExceedMaxLines || rowRect.intersect(valueRect) != valueRect;
              const evidence = String.fromEnvironment('VAULT_FOLLOWUP_RENDER_DIR');
              if (evidence.isNotEmpty) {
                final capture = 'settings-${id}_$name';
                debugPrint(
                  'VAULT_SETTING ${jsonEncode({
                    'case': capture,
                    'rect': [rowRect.left, rowRect.top, rowRect.right, rowRect.bottom],
                    'titleScale': titlePaintScale,
                    'valueScale': valuePaintScale,
                    'valueFontSize': valueFontSize,
                    'stacked': stacked,
                  })}',
                );
                await captureVaultFollowup(tester, capture);
              }
              checks.add(() {
                expect(overflows, isFalse, reason: id);
                expect(titlePaintScale, closeTo(1.0, 0.001), reason: '$id title must keep its font size.');
                expect(valueFontSize, closeTo(12.0 * scale, 0.001), reason: '$id value must keep its font size.');
                if (id == 'language' && locale == AppLocale.id && scale == 2.0) {
                  expect(stacked, isTrue, reason: 'The long language name belongs on a second line.');
                }
              });
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
            for (final check in checks) {
              check();
            }
          },
          skip: (locale == AppLocale.th && !hasThaiTestFont) || (locale == AppLocale.ja && !hasJapaneseTestFont),
        );
      }
    }
  }
}
