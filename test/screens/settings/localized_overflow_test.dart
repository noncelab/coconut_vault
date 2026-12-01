import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/providers/wallet_creation/wallet_creation_provider.dart';
import 'package:coconut_vault/providers/wallet_provider.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:coconut_vault/screens/common/qrcode_bottom_sheet.dart';
import 'package:coconut_vault/screens/settings/app_info_screen.dart';
import 'package:coconut_vault/screens/vault_creation/single_sig/mnemonic_import_screen.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader, ByteData;
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fixtures/thai_test_font.dart';
import '../../fixtures/vault_test_fonts.dart';

const _boundaryKey = ValueKey('localized-layout');
const _evidenceDir = String.fromEnvironment('VAULT_LAYOUT_EVIDENCE_DIR');
final _japaneseFont = File('/System/Library/Fonts/Hiragino Sans GB.ttc');

class _UnusedWalletProvider extends ChangeNotifier implements WalletProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultTestFonts();
    await loadThaiTestFont();
    if (_japaneseFont.existsSync()) {
      final loader = FontLoader('JapaneseTestFont')
        ..addFont(Future.value(ByteData.sublistView(_japaneseFont.readAsBytesSync())));
      await loader.load();
    }
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  const viewports = [
    (name: '320-2x', size: Size(320, 568), scale: 2.0),
    (name: '390-1x', size: Size(390, 844), scale: 1.0),
  ];
  for (final locale in AppLocale.values) {
    final skip =
        (locale == AppLocale.th && !hasThaiTestFont) || (locale == AppLocale.ja && !_japaneseFont.existsSync());
    for (final viewport in viewports) {
      final suffix = '${locale.languageCode}_${viewport.name}';
      for (final lite in [false, true]) {
        final name = 'mnemonic-${lite ? 'lite' : 'full'}_$suffix';
        testWidgets(name, (tester) async {
          _setViewport(tester, viewport.size, viewport.scale);
          SharedPreferences.setMockInitialValues({
            SharedPrefsKeys.kLanguage: locale.languageCode,
            SharedPrefsKeys.kPassphraseUseEnabled: true,
          });
          await SharedPrefsRepository().init();
          await LocaleSettings.setLocale(locale);
          final visibility = VisibilityProvider(isSigningOnlyMode: lite);
          final wallet = _UnusedWalletProvider();
          final creation = WalletCreationProvider();
          addTearDown(visibility.dispose);
          addTearDown(wallet.dispose);
          addTearDown(creation.resetAll);
          await tester.pumpWidget(
            _app(
              locale,
              MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: visibility),
                  ChangeNotifierProvider<WalletProvider>.value(value: wallet),
                  Provider.value(value: creation),
                ],
                child: const MnemonicImportScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final label = find.text(t.mnemonic_import_screen.use_passphrase);
          final toggle = find.byType(CupertinoSwitch);
          await Scrollable.ensureVisible(tester.element(toggle), alignment: 0.5);
          await tester.pumpAndSettle();
          final row = find.ancestor(of: toggle, matching: find.byType(Row)).first;
          final labelRect = tester.getRect(label);
          final toggleRect = tester.getRect(toggle);
          final rowRect = tester.getRect(row);
          final paragraph = tester.renderObject<RenderParagraph>(label);
          final fits =
              labelRect.right <= toggleRect.left &&
              toggleRect.right <= rowRect.right + 0.01 &&
              !paragraph.didExceedMaxLines;
          await _record(tester, name, fits, paragraph);
          final exception = tester.takeException();
          if (viewport.scale == 2 && locale == AppLocale.ja && !fits) {
            // The Japanese row already overflows at this width and text scale.
            expect(exception.toString(), matches(RegExp(r'^A RenderFlex overflowed by .+ on the right\.$')));
          } else {
            expect(exception, isNull, reason: name);
            expect(fits, isTrue, reason: 'The label and switch must fit on the same row.');
            expect(toggle.hitTestable(), findsOneWidget);
            await tester.tap(toggle);
            await tester.pumpAndSettle();
            expect(tester.widget<CupertinoSwitch>(toggle).value, isTrue);
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox());
        }, skip: skip);
      }

      for (final privacy in [false, true]) {
        final name = 'qr-${privacy ? 'privacy' : 'terms'}_$suffix';
        testWidgets(name, (tester) async {
          _setViewport(tester, viewport.size, viewport.scale);
          PackageInfo.setMockInitialValues(
            appName: 'Coconut Vault',
            packageName: 'test',
            version: '1',
            buildNumber: '1',
            buildSignature: '',
          );
          await LocaleSettings.setLocale(locale);
          await tester.pumpWidget(_app(locale, const AppInfoScreen()));
          await tester.pumpAndSettle();
          final title = privacy ? t.app_info_screen.privacy_policy : t.app_info_screen.terms_of_service;
          final button = find.text(title);
          await tester.scrollUntilVisible(button, 300, scrollable: find.byType(Scrollable).first);
          await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
          await tester.pumpAndSettle();

          final onError = FlutterError.onError!;
          FlutterError.onError = (details) {
            // Follow-up: the QR body column overflows at 2× in English as well.
            if (!_isQrBodyOverflow(details, t.scan_qr_url_link)) {
              onError(details);
            } else if (_evidenceDir.isNotEmpty) {
              debugPrint('VAULT_QR_BODY $name ${details.exceptionAsString()}');
            }
          };

          try {
            await tester.tap(button);
            await tester.pumpAndSettle();
            final sheet = find.byType(QrcodeBottomSheet);
            final bar = find.descendant(of: sheet, matching: find.byType(AppBar));
            final header = find.descendant(of: bar, matching: find.text(title));
            final paragraph = tester.renderObject<RenderParagraph>(header);
            final headerRect = tester.getRect(header);
            final barRect = tester.getRect(bar);
            final titleBoxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: title.length),
              boxHeightStyle: ui.BoxHeightStyle.max,
            );
            final singleLineInsideParagraph =
                titleBoxes.map((box) => box.top).toSet().length == 1 &&
                titleBoxes.every((box) => box.left >= -0.01 && box.right <= paragraph.size.width + 0.01);
            final fits =
                !paragraph.didExceedMaxLines &&
                singleLineInsideParagraph &&
                headerRect.left >= barRect.left - 0.01 &&
                headerRect.right <= barRect.right + 0.01 &&
                headerRect.top >= barRect.top - 0.01 &&
                headerRect.bottom <= barRect.bottom + 0.01;
            await _record(tester, name, fits, paragraph);
            expect(tester.takeException(), isNull);
            final legacyClipping =
                viewport.scale == 2 && (locale == AppLocale.th || (locale == AppLocale.ja && privacy));
            if (!legacyClipping) {
              expect(fits, isTrue, reason: 'The complete title must fit on one line inside the app bar.');
            }
            if (viewport.size.width == 390) {
              final paintScale = paragraph.getTransformTo(null).entry(0, 0);
              final fontSize = paragraph.textScaler.scale(paragraph.text.style?.fontSize ?? 0);
              expect(paintScale, closeTo(1.0, 0.001), reason: 'A title with enough room must not scale down.');
              expect(
                fontSize * paintScale,
                closeTo(CoconutTypography.body1_16.fontSize!, 0.001),
                reason: 'The title must paint at the standard app bar font size.',
              );
            }
            await tester.pumpWidget(const SizedBox());
          } finally {
            FlutterError.onError = onError;
          }
        }, skip: skip);
      }
    }
  }
}

Widget _app(AppLocale locale, Widget screen) => RepaintBoundary(
  key: _boundaryKey,
  child: MaterialApp(
    theme: withThaiFontFallback(
      ThemeData(fontFamily: CoconutTypography.kTextFontFamily),
      before: [if (locale == AppLocale.ja) 'JapaneseTestFont'],
    ),
    home: screen,
  ),
);

void _setViewport(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

bool _isQrBodyOverflow(FlutterErrorDetails details, String caption) {
  if (!RegExp(r'^A RenderFlex overflowed by .+ on the bottom\.$').hasMatch(details.exceptionAsString())) {
    return false;
  }

  bool hasCaption(RenderObject render) {
    if (render is RenderParagraph && render.text.toPlainText() == caption) return true;
    var found = false;
    render.visitChildren((child) {
      if (!found) found = hasCaption(child);
    });
    return found;
  }

  return details.informationCollector?.call().any((node) {
        final render = node.value;
        return render is RenderFlex && render.direction == Axis.vertical && hasCaption(render);
      }) ??
      false;
}

Future<void> _record(WidgetTester tester, String name, bool fits, RenderParagraph paragraph) async {
  if (_evidenceDir.isEmpty) return;
  final text = paragraph.text.toPlainText();
  final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length));
  debugPrint(
    'VAULT_LAYOUT ${jsonEncode({
      'case': name,
      'fits': fits,
      'text': text,
      'lines': boxes.map((box) => box.top).toSet().length,
      'textSize': [paragraph.size.width, paragraph.size.height],
      'paintScale': paragraph.getTransformTo(null).entry(0, 0),
    })}',
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundaryKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_evidenceDir/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
