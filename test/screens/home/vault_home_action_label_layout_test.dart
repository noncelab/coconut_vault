import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/widgets/button/shrink_animation_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/vault_test_fonts.dart';

/// 홈 동작 타일(`vault_home_screen.dart`의 `_buildWalletActionItems`·`_buildActionItemButton`)과 같은 배치:
/// 좌우 여백 16dp, 타일 사이 8dp, 높이 90dp `Stack`의 왼쪽 14dp·위 13dp에서 시작하는 이름, 글자 배율 1.0.
/// 이름은 저절로 줄을 바꾸지 않아 번역의 줄바꿈으로만 나뉘므로, 줄마다 버튼 테두리 안쪽(타일 `Stack`)에서 끝나야
/// 잘리지 않는다.
Widget _tile(String line, Key key) => ShrinkAnimationButton(
  isActive: true,
  onPressed: () {},
  defaultColor: CoconutColors.white,
  pressedColor: CoconutColors.gray100,
  borderRadius: 12,
  child: SizedBox(
    height: 90,
    child: Stack(
      children: [
        Positioned(
          left: 14,
          top: 13,
          child: Text(line, key: key, style: CoconutTypography.body2_14_Bold.setColor(CoconutColors.gray700)),
        ),
      ],
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultLayoutTestFonts();
  });

  for (final locale in [AppLocale.es, AppLocale.de, AppLocale.id]) {
    for (final screenWidth in [320.0, 360.0]) {
      testWidgets('${locale.languageCode} home action labels stay inside their tile at ${screenWidth.toInt()}dp', (
        tester,
      ) async {
        final t = locale.buildSync();
        final labels = [
          t.vault_home_screen.action_items.sign,
          t.vault_home_screen.action_items.view_address,
          t.vault_home_screen.action_items.export_wallet,
          t.vault_home_screen.action_items.import_multisig_wallet,
          t.vault_home_screen.action_items.mnemonic_wordlist,
          t.delete_vault,
        ];
        final lines = [for (final label in labels) ...label.split('\n')];
        tester.view.physicalSize = Size(screenWidth, 2000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: vaultLayoutTestTheme(),
            home: MediaQuery(
              data: MediaQueryData(size: Size(screenWidth, 2000), textScaler: const TextScaler.linear(1.0)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (final (index, line) in lines.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(child: _tile(line, ValueKey(index))),
                              CoconutLayout.spacing_200w,
                              const Expanded(child: SizedBox(height: 90)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        for (final (index, line) in lines.indexed) {
          final text = find.byKey(ValueKey(index));
          final textRight = tester.getRect(text).right;
          final tileRight = tester.getRect(find.ancestor(of: text, matching: find.byType(Stack)).first).right;
          expect(
            textRight,
            lessThanOrEqualTo(tileRight),
            reason: '"$line" ends ${(textRight - tileRight).toStringAsFixed(1)}dp past the tile',
          );
        }
      });
    }
  }
}
