import 'dart:ui' as ui;

import 'package:coconut_lib/coconut_lib.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/model/common/vault_list_item_base.dart';
import 'package:coconut_vault/model/taproot/stored_taproot_seed_info.dart';
import 'package:coconut_vault/model/taproot/taproot_vault_list_item.dart';
import 'package:coconut_vault/providers/wallet_provider.dart';
import 'package:coconut_vault/screens/wallet_info/taproot_wallet_info_screen.dart';
import 'package:coconut_vault/utils/migration/taproot_legacy_inheritance_migration.dart';
import 'package:coconut_vault/widgets/card/taproot/taproot_participant_card.dart';
import 'package:coconut_vault/widgets/card/taproot/taproot_setup_summary_card.dart';
import 'package:coconut_vault/widgets/card/taproot/taproot_vault_item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../fixtures/thai_test_font.dart';
import '../../fixtures/vault_test_fonts.dart';
import '../../helpers/legacy_inheritance_fixtures.dart';

const _path = "m/86'/0'/0'";
final _locktime = DateTime(2036, 11, 15, 19, 30).millisecondsSinceEpoch ~/ 1000;

void main() {
  late TaprootVaultListItem vault;
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
    NetworkType.setNetworkType(NetworkType.testnet);
    final fixture = legacyInheritanceFixtures.firstWhere((item) => item.parentMnemonics.length == 2);
    final descriptor = TaprootLegacyInheritanceMigration.migrateDescriptor(fixture.storedDescriptor).descriptor;
    final owner = TaprootVault.fromDescriptor(descriptor).keyStoreList.first;
    vault = TaprootVaultListItem(
      id: 1,
      name: 'Inheritance wallet',
      colorIndex: 0,
      iconIndex: 0,
      createdAt: DateTime(2026),
      descriptor: descriptor,
      keyPathSeedInfos: [
        StoredTaprootSeedInfo(extendedPublicKey: owner.extendedPublicKey.serialize(), isPassphraseSet: false),
      ],
      scriptPathSeedInfos: const [],
    );
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  for (final locale in AppLocale.values) {
    final skip = (locale == AppLocale.th && !hasThaiTestFont) || (locale == AppLocale.ja && !hasJapaneseTestFont);
    for (final width in [320.0, 360.0, 390.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final type in [TaprootSetupSummaryCardType.card, TaprootSetupSummaryCardType.tree]) {
          testWidgets('${locale.name} ${type.name} keeps participant tokens whole at ${width.toInt()}px ${scale}x', (
            tester,
          ) async {
            await _setViewport(tester, locale, width, scale);
            await tester.pumpWidget(
              MaterialApp(
                theme: vaultLayoutTestTheme(japanese: locale == AppLocale.ja),
                home: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: TaprootSetupSummaryCard(
                      taprootSetupSummaryCardType: type,
                      itemList: [
                        const TaprootParticipantCard(
                          role: TaprootParticipantRole.parent,
                          walletName: 'Parent wallet A',
                          mfp: 'ED34384F',
                          derivationPath: _path,
                        ),
                        const TaprootParticipantCard(
                          role: TaprootParticipantRole.parent,
                          walletName: 'Parent wallet B',
                          mfp: 'E622241A',
                          derivationPath: _path,
                          hasSingleParent: true,
                        ),
                        TaprootParticipantCard(
                          role: TaprootParticipantRole.child,
                          mfp: 'F933716D',
                          derivationPath: _path,
                          locktime: _locktime,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final cards = find.byType(TaprootParticipantCard);
            final labels = t.taproot.participant_card;
            for (final (index, label) in [labels.co_signer, labels.signer, labels.beneficiary].indexed) {
              final card = cards.at(index);
              final badge = find.descendant(of: card, matching: find.text(label));
              _expectWholeTokens(tester, card, badge, label.split(' '), fontSize: 10 * scale);
              final path = find.descendant(of: card, matching: find.text(' · $_path'));
              _expectWholeTokens(tester, card, path, [_path], fontSize: 10 * scale);
            }

            final dateLabels = [
              labels.locktime_after(dateTime: '2036.11.15 19:30'),
              labels.locktime_after(dateTime: '2036.11.15\n19:30'),
            ];
            final heir = cards.at(2);
            final date = find.descendant(
              of: heir,
              matching: find.byWidgetPredicate((widget) => widget is Text && dateLabels.contains(widget.data)),
            );
            _expectWholeTokens(tester, heir, date, ['2036.11.15', '19:30'], fontSize: 12 * scale);
            if (locale == AppLocale.en && width == 320 && scale == 2 && type == TaprootSetupSummaryCardType.tree) {
              expect(tester.widget<Text>(date).data, dateLabels.last);
              final badge = find.descendant(of: heir, matching: find.text(labels.beneficiary));
              expect(tester.getTopLeft(badge).dy, greaterThanOrEqualTo(tester.getBottomLeft(date).dy));
            }
            expect(tester.takeException(), isNull);
          }, skip: skip);
        }
      }
    }

    testWidgets('${locale.name} Taproot detail fits the description and participant cards at 320px 2x', (tester) async {
      await _setViewport(tester, locale, 320, 2);
      final wallet = _DetailWalletProvider(vault);
      addTearDown(wallet.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<WalletProvider>.value(
          value: wallet,
          child: MaterialApp(
            theme: vaultLayoutTestTheme(japanese: locale == AppLocale.ja),
            home: TaprootWalletInfoScreen(id: vault.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final description = find.text(t.taproot_vault_detail_screen.cosigner, findRichText: true);
      final rect = tester.getRect(description);
      expect(rect.intersect(tester.getRect(find.byType(TaprootVaultItemCard))), rect);
      expect(rect.intersect(const Offset(0, 0) & const Size(320, 568)), rect);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }, skip: skip);
  }
}

Future<void> _setViewport(WidgetTester tester, AppLocale locale, double width, double scale) async {
  tester.view.physicalSize = Size(width, width == 320 ? 568 : 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await LocaleSettings.setLocale(locale);
}

void _expectWholeTokens(
  WidgetTester tester,
  Finder card,
  Finder finder,
  List<String> tokens, {
  required double fontSize,
}) {
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final label = paragraph.text.toPlainText();
  for (final token in tokens) {
    final start = label.indexOf(token);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + token.length),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    expect(boxes.map((box) => box.top).toSet(), hasLength(1), reason: '"$token" must stay together.');
  }
  final effectiveFontSize = paragraph.textScaler.scale(paragraph.text.style!.fontSize!);
  expect(effectiveFontSize * paragraph.getTransformTo(null).entry(0, 0), closeTo(fontSize, 0.01), reason: label);
  expect(paragraph.didExceedMaxLines, isFalse);
  final bounds = tester.getRect(finder);
  expect(bounds.intersect(tester.getRect(card).inflate(0.01)), bounds);
}

class _DetailWalletProvider extends ChangeNotifier implements WalletProvider {
  _DetailWalletProvider(this.vault);

  final TaprootVaultListItem vault;

  @override
  List<VaultListItemBase> get vaultList => [vault];

  @override
  bool get isVaultsLoaded => true;

  @override
  Set<int> get walletIdsWithUnacknowledgedOlderToAfterBackupUpdate => {};

  @override
  VaultListItemBase getVaultById(int id) => vault;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
