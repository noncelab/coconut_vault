import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_lib/coconut_lib.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/model/taproot/stored_taproot_seed_info.dart';
import 'package:coconut_vault/model/taproot/taproot_vault_list_item.dart';
import 'package:coconut_vault/utils/migration/taproot_legacy_inheritance_migration.dart';
import 'package:coconut_vault/widgets/card/taproot/taproot_vault_item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/thai_test_font.dart';
import '../../fixtures/vault_followup_render.dart';
import '../../fixtures/vault_test_fonts.dart';
import '../../helpers/legacy_inheritance_fixtures.dart';

enum _Role { signer, cosigner, heir }

void main() {
  const highlightedRoles = {
    AppLocale.ko: ['서명자', '공동 서명자', '상속자'],
    AppLocale.en: ['signer', 'cosigner', 'heir'],
    AppLocale.ja: ['署名者', '共同署名者', '相続人'],
    AppLocale.es: ['firmante', 'cosignatario', 'heredero'],
    AppLocale.de: ['Unterzeichner', 'Mitunterzeichner', 'Erbe'],
    AppLocale.th: ['ผู้ลงนาม', 'ผู้ร่วมลงนาม', 'ผู้รับมรดก'],
    AppLocale.id: ['penanda tangan', 'penanda tangan bersama', 'ahli waris'],
  };
  late Map<_Role, TaprootVaultListItem> vaults;

  setUpAll(() async {
    NetworkType.setNetworkType(NetworkType.testnet);
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
    final singleOwner = legacyInheritanceFixtures.firstWhere((fixture) => fixture.parentMnemonics.length == 1);
    final sharedOwners = legacyInheritanceFixtures.firstWhere((fixture) => fixture.parentMnemonics.length == 2);
    vaults = {
      _Role.signer: _vaultItem(singleOwner, storeOwnerSeed: true),
      _Role.cosigner: _vaultItem(sharedOwners, storeOwnerSeed: true),
      _Role.heir: _vaultItem(singleOwner, storeOwnerSeed: false),
    };
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  for (final locale in AppLocale.values) {
    final hasLayoutFont = switch (locale) {
      AppLocale.ja => hasJapaneseTestFont,
      AppLocale.th => hasThaiTestFont,
      _ => true,
    };
    for (final role in _Role.values) {
      for (final scale in [1.0, 2.0]) {
        for (final bold in [false, true]) {
          final name = '${locale.languageCode}_${role.name}_320-${scale.toInt()}x${bold ? '_bold' : ''}';
          testWidgets('Taproot role $name follows system size and weight', (tester) async {
            const viewport = Size(320, 568);
            tester.view.physicalSize = viewport;
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(boldText: bold);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
            await LocaleSettings.setLocale(locale);
            final detail = t.taproot_vault_detail_screen;
            final description = switch (role) {
              _Role.signer => detail.signer,
              _Role.cosigner => detail.cosigner,
              _Role.heir => detail.heir,
            };
            await tester.pumpWidget(
              RepaintBoundary(
                key: vaultFollowupBoundaryKey,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: vaultLayoutTestTheme(japanese: locale == AppLocale.ja),
                  home: Scaffold(body: TaprootVaultItemCard(vaultItem: vaults[role]!, showTaprootWalletInfo: true)),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final descriptionText = find.byWidgetPredicate(
              (widget) => widget is RichText && widget.text.toPlainText() == description,
            );
            final paragraph = tester.renderObject<RenderParagraph>(descriptionText);
            final span = paragraph.text as TextSpan;
            expect(span.style!.leadingDistribution, TextLeadingDistribution.proportional);
            final emphasized = <String>[];
            span.visitChildren((child) {
              if (child is TextSpan && child.style?.fontWeight == FontWeight.bold) {
                emphasized.add(child.text!);
                expect(child.style!.letterSpacing, -0.02);
              }
              return true;
            });

            expect(emphasized, [highlightedRoles[locale]![role.index]]);
            expect(span.style!.fontWeight, bold ? FontWeight.bold : FontWeight.normal);
            final fontSize = paragraph.textScaler.scale(span.style!.fontSize!);
            final paintScale = paragraph.getTransformTo(null).entry(0, 0);
            expect(fontSize * paintScale, closeTo(CoconutTypography.body3_12.fontSize! * scale, 0.001));

            if (hasLayoutFont) {
              if (locale == AppLocale.th) expectThaiGlyphs(tester, descriptionText);
              final descriptionRect = tester.getRect(descriptionText);
              final cardRect = tester.getRect(find.byType(TaprootVaultItemCard));
              final boxes = RegExp(r'\S+')
                  .allMatches(description)
                  .expand(
                    (word) =>
                        paragraph.getBoxesForSelection(TextSelection(baseOffset: word.start, extentOffset: word.end)),
                  );
              expect(paragraph.didExceedMaxLines, isFalse);
              expect(boxes, isNotEmpty);
              // The selection box can include the trailing half of a letter-spacing interval.
              final clipped = boxes.where((box) => box.left < -0.5 || box.right > paragraph.size.width + 0.5);
              expect(clipped, isEmpty);
              expect(descriptionRect.intersect(cardRect), descriptionRect);
              expect(descriptionRect.intersect(Offset.zero & viewport), descriptionRect);
              await captureVaultFollowup(tester, 'taproot-card_$name');
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          });
        }
      }
    }
  }
}

TaprootVaultListItem _vaultItem(LegacyInheritanceFixture fixture, {required bool storeOwnerSeed}) {
  final descriptor = TaprootLegacyInheritanceMigration.migrateDescriptor(fixture.storedDescriptor).descriptor;
  final owner = TaprootVault.fromDescriptor(descriptor).keyStoreList.first;
  return TaprootVaultListItem(
    id: 1,
    name: 'Inheritance wallet',
    colorIndex: 0,
    iconIndex: 0,
    createdAt: DateTime(2026),
    descriptor: descriptor,
    keyPathSeedInfos: [
      if (storeOwnerSeed)
        StoredTaprootSeedInfo(extendedPublicKey: owner.extendedPublicKey.serialize(), isPassphraseSet: false),
    ],
    scriptPathSeedInfos: const [],
  );
}
