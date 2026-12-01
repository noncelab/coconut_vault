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

import '../../helpers/legacy_inheritance_fixtures.dart';

enum _Role { signer, cosigner, heir }

void main() {
  const highlightedRoles = {
    AppLocale.ko: ['서명자', '공동 서명자', '상속자'],
    AppLocale.en: ['signer', 'cosigner', 'heir'],
    AppLocale.ja: ['署名者', '共同署名者', '相続人'],
  };
  late Map<_Role, TaprootVaultListItem> vaults;

  setUpAll(() async {
    NetworkType.setNetworkType(NetworkType.testnet);
    await LocaleSettings.instance.loadAllLocales();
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
    for (final role in _Role.values) {
      final highlightedRole = highlightedRoles[locale]?[role.index];
      final behavior = highlightedRole == null ? 'follows system text scaling' : 'keeps its existing emphasis and size';
      testWidgets('${locale.languageCode}: Taproot ${role.name} $behavior', (tester) async {
        await LocaleSettings.setLocale(locale);
        final detail = t.taproot_vault_detail_screen;
        final description = switch (role) {
          _Role.signer => detail.signer,
          _Role.cosigner => detail.cosigner,
          _Role.heir => detail.heir,
        };
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: TaprootVaultItemCard(vaultItem: vaults[role]!, showTaprootWalletInfo: true)),
          ),
        );

        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final descriptionText = find.byWidgetPredicate(
          (widget) => widget is RichText && widget.text.toPlainText() == description,
        );
        for (final scale in [1.0, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pumpAndSettle();

          final paragraph = tester.renderObject<RenderParagraph>(descriptionText);
          final span = paragraph.text as TextSpan;
          final emphasized = (span.children ?? const [])
              .whereType<TextSpan>()
              .where((span) => span.style?.fontWeight == CoconutTypography.body3_12_Bold.fontWeight)
              .map((span) => span.text);
          expect(span.style?.fontWeight, isNot(CoconutTypography.body3_12_Bold.fontWeight));
          expect(emphasized, [if (highlightedRole != null) highlightedRole]);

          final fontSize = paragraph.textScaler.scale(span.style!.fontSize!);
          final paintScale = paragraph.getTransformTo(null).entry(0, 0);
          final expectedScale = highlightedRole == null ? scale : 1.0;
          expect(
            fontSize * paintScale,
            closeTo(CoconutTypography.body3_12.fontSize! * expectedScale, 0.001),
            reason: 'The role description must match develop at system text scale $scale.',
          );
        }
      });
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
