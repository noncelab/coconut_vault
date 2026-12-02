import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/constants/external_links.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/screens/common/qrcode_bottom_sheet.dart';
import 'package:coconut_vault/screens/settings/app_info_license_screen.dart';
import 'package:coconut_vault/screens/settings/app_info_screen.dart';
import 'package:coconut_vault/widgets/bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../fixtures/qr_sheet_layout.dart';
import '../../fixtures/vault_followup_render.dart';
import '../../fixtures/vault_test_fonts.dart';

const _mitLicenseUrl = 'https://mit-license.org';
const _address = 'bc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vq3wa8a4';

void main() {
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  for (final locale in [AppLocale.en, AppLocale.id]) {
    for (final compact in [true, false]) {
      final suffix = '${locale.languageCode}_${compact ? '320-2x' : '390-1x'}';
      for (final (kind, label, value) in <(String, String Function(), String)>[
        ('discord', () => t.app_info_screen.ask_to_discord, DISCORD_COCONUT),
        ('x', () => t.app_info_screen.ask_to_x, X_POW),
        ('email', () => t.app_info_screen.ask_to_email, CONTACT_EMAIL_ADDRESS),
        ('github-lib', () => t.app_info_screen.coconut_lib, GITHUB_URL_COCONUT_LIBRARY),
        ('github-wallet', () => t.app_info_screen.coconut_wallet, GITHUB_URL_WALLET),
        ('github-vault', () => t.app_info_screen.coconut_vault, GITHUB_URL_VAULT),
        ('contribution', () => t.app_info_screen.contribution, CONTRIBUTING_URL),
      ]) {
        final name = 'qr-app-info-${kind}_$suffix';
        testWidgets(name, (tester) async {
          PackageInfo.setMockInitialValues(
            appName: 'Coconut Vault',
            packageName: 'test',
            version: '1',
            buildNumber: '1',
            buildSignature: '',
          );
          await _pump(tester, locale, compact, const AppInfoScreen());
          final button = find.text(label());
          await tester.scrollUntilVisible(button, 300, scrollable: find.byType(Scrollable).first);
          await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
          await expectQrSheetScrollable(
            tester,
            name,
            compact: compact,
            copyValue: value,
            caption: _inSheet(find.text(kind == 'email' ? t.scan_qr_email_link : t.scan_qr_url_link)),
          );
        });
      }

      for (final (kind, link) in [('mit', _mitLicenseUrl), ('email', CONTACT_EMAIL_ADDRESS)]) {
        final name = 'qr-license-${kind}_$suffix';
        testWidgets(name, (tester) async {
          await _pump(tester, locale, compact, const LicenseScreen());
          final linkParagraph =
              find.byWidgetPredicate((widget) => widget is RichText && widget.text.toPlainText().contains(link)).first;
          final paragraph = tester.renderObject<RenderParagraph>(linkParagraph);
          final start = paragraph.text.toPlainText().indexOf(link);
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: start + link.length),
          );
          await tester.tapAt(tester.getTopLeft(linkParagraph) + boxes.first.toRect().center);
          await tester.pumpAndSettle();

          final caption =
              kind == 'mit'
                  ? find.text(t.scan_qr_url_link)
                  : locale == AppLocale.en
                  ? find.textContaining('Please scan the QR code on a network-enabled device or send an email')
                  : find.text(t.scan_qr_email_link);
          await expectQrSheetScrollable(tester, name, compact: compact, copyValue: link, caption: _inSheet(caption));
        });
      }

      for (final kind in ['address-list', 'taproot-parent', 'taproot-import']) {
        final name = 'qr-${kind}_$suffix';
        testWidgets(name, (tester) async {
          await _pump(
            tester,
            locale,
            compact,
            Builder(
              builder: (context) {
                return Scaffold(
                  body: TextButton(
                    child: const Text('Open QR'),
                    onPressed: () {
                      MyBottomSheet.showBottomSheet_90(
                        context: context,
                        child: QrcodeBottomSheet(
                          qrData: _address,
                          title:
                              kind == 'address-list'
                                  ? t.address_list_screen.address_index(index: 0)
                                  : t.taproot.common.first_address,
                          qrcodeTopWidget: Text(
                            "m/86'/0'/0'/0/0",
                            style: CoconutTypography.body2_14.setColor(CoconutColors.gray800),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          );
          await tester.tap(find.text('Open QR'));
          await tester.pumpAndSettle();
          await expectQrSheetScrollable(tester, name, compact: compact, copyValue: _address);
        });
      }
    }
  }
}

Finder _inSheet(Finder child) => find.descendant(of: find.byType(QrcodeBottomSheet), matching: child);

Future<void> _pump(WidgetTester tester, AppLocale locale, bool compact, Widget screen) async {
  tester.view.physicalSize = compact ? const Size(320, 568) : const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = compact ? 2.0 : 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await LocaleSettings.setLocale(locale);
  await tester.pumpWidget(
    RepaintBoundary(
      key: vaultFollowupBoundaryKey,
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: vaultLayoutTestTheme(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}
