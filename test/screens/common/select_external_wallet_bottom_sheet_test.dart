import 'dart:ui' as ui;

import 'package:coconut_vault/enums/hardware_wallet_type_enum.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/screens/common/select_external_wallet_bottom_sheet.dart';
import 'package:coconut_vault/widgets/bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/vault_test_fonts.dart';

void main() {
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  const viewports = [Size(320, 568), Size(360, 800), Size(390, 844)];
  for (final locale in [AppLocale.en, AppLocale.ja, AppLocale.es, AppLocale.de]) {
    final hasLayoutFont = locale != AppLocale.ja || hasJapaneseTestFont;
    for (final fromSigningScreen in [false, true]) {
      final titleKey =
          fromSigningScreen
              ? 'multisig_sign_screen.select_signer_hardware_wallet'
              : 'multi_sig_setting_screen.add_signer.title';
      for (final viewport in viewports) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('${locale.languageCode}: $titleKey fits at ${viewport.width.toInt()}px ${scale}x', (
            tester,
          ) async {
            tester.view.physicalSize = viewport;
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await LocaleSettings.setLocale(locale);

            final signer = t.multi_sig_setting_screen.add_signer;
            final title = fromSigningScreen ? t.multisig_sign_screen.select_signer_hardware_wallet : null;
            if (locale == AppLocale.ja && fromSigningScreen) expect(title, '署名端末を選択');
            await tester.pumpWidget(
              MaterialApp(
                theme: vaultLayoutTestTheme(japanese: locale == AppLocale.ja, platform: TargetPlatform.iOS),
                home: Builder(
                  builder:
                      (context) => Scaffold(
                        body: TextButton(
                          child: const Text('Open signer sheet'),
                          onPressed: () {
                            MyBottomSheet.showDraggableBottomSheet<void>(
                              context: context,
                              showDragHandle: false,
                              maxChildSize: 0.5,
                              minChildSize: 0.2,
                              initialChildSize: 0.5,
                              childBuilder:
                                  (_) => SelectExternalWalletBottomSheet(
                                    title: title,
                                    externalWalletButtonList: [
                                      for (final (name, type) in [
                                        (signer.coconut_vault, HardwareWalletType.coconutVault),
                                        (signer.keystone3pro, HardwareWalletType.keystone),
                                        (signer.seed_signer, HardwareWalletType.seedSigner),
                                        (signer.jade, HardwareWalletType.jade),
                                        (signer.cold_card, HardwareWalletType.coldCard),
                                        (signer.krux, HardwareWalletType.krux),
                                      ])
                                        ExternalWalletButton(name: name, iconSource: type.iconPath),
                                    ],
                                    onSelected: (_) {},
                                  ),
                            );
                          },
                        ),
                      ),
                ),
              ),
            );
            await tester.tap(find.text('Open signer sheet'));
            await tester.pumpAndSettle();

            final sheet = find.byType(SelectExternalWalletBottomSheet);
            final appBar = find.descendant(of: sheet, matching: find.byType(AppBar));
            final expected = title ?? signer.title;
            final label = find.descendant(of: appBar, matching: find.text(expected));
            expect(label, findsOneWidget);
            if (hasLayoutFont) {
              final paragraph = tester.renderObject<RenderParagraph>(label);
              final glyphs = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: expected.length),
                boxHeightStyle: ui.BoxHeightStyle.max,
              );
              expect(paragraph.didExceedMaxLines, isFalse, reason: 'The complete signer title must fit.');
              expect(glyphs.map((glyph) => glyph.top).toSet(), hasLength(1));
              final rect = tester.getRect(label);
              expect(rect.intersect(tester.getRect(appBar)), rect);
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          });
        }
      }
    }
  }
}
