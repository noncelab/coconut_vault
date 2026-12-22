import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/app_shell.dart' show cupertinoThemeData;
import 'package:coconut_vault/constants/build_config.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/connectivity_provider.dart';
import 'package:coconut_vault/screens/start_guide/welcome_screen.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../fixtures/thai_test_font.dart';
import '../../fixtures/vault_test_fonts.dart';

const _screenCaptureKey = ValueKey('welcome-screen-capture');
const _evidenceDirectory = String.fromEnvironment('VAULT_CHECKLIST_EVIDENCE_DIR');
const _japaneseFallback = 'JapaneseChecklistFont';
final _japaneseFont = File('/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc');

class _UnavailableBluetooth extends ConnectivityProvider {
  _UnavailableBluetooth() : super(hasSeenGuide: false);

  @override
  bool get isNetworkOn => false;

  @override
  bool get isBluetoothUnauthorized => true;

  @override
  Future<void> setConnectActivity({
    required bool network,
    required bool bluetooth,
    required bool developerMode,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocaleSettings.instance.loadAllLocales();
    await loadVaultTestFonts();
    await loadThaiTestFont();
    if (_japaneseFont.existsSync()) {
      final loader = FontLoader(_japaneseFallback)
        ..addFont(Future.value(ByteData.sublistView(_japaneseFont.readAsBytesSync())));
      await loader.load();
    }
  });
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  const viewports = [(size: Size(320, 568), top: 20.0, bottom: 0.0), (size: Size(390, 844), top: 47.0, bottom: 34.0)];
  for (final locale in AppLocale.values) {
    final skip =
        (locale == AppLocale.th && !hasThaiTestFont) || (locale == AppLocale.ja && !_japaneseFont.existsSync());
    for (final viewport in viewports) {
      final name = 'checklist_${locale.languageCode}_${viewport.size.width.toInt()}';
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          tester.view.devicePixelRatio = 2.0;
          tester.view.physicalSize = viewport.size * 2.0;
          final padding = FakeViewPadding(top: viewport.top * 2.0, bottom: viewport.bottom * 2.0);
          tester.view.viewPadding = padding;
          tester.view.padding = padding;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetViewPadding);
          addTearDown(tester.view.resetPadding);

          await LocaleSettings.setLocale(locale);
          CoconutTheme.setTheme(Brightness.light);

          final connectivity = _UnavailableBluetooth();
          addTearDown(connectivity.dispose);
          await tester.pumpWidget(
            RepaintBoundary(
              key: _screenCaptureKey,
              child: CupertinoApp(
                theme: cupertinoThemeData,
                debugShowCheckedModeBanner: false,
                localizationsDelegates: const [
                  DefaultMaterialLocalizations.delegate,
                  DefaultWidgetsLocalizations.delegate,
                  DefaultCupertinoLocalizations.delegate,
                ],
                home: Builder(
                  builder:
                      (context) => Theme(
                        data: withThaiFontFallback(
                          Theme.of(context),
                          before: [if (locale == AppLocale.ja) _japaneseFallback],
                        ),
                        child: ChangeNotifierProvider<ConnectivityProvider>.value(
                          value: connectivity,
                          child: WelcomeScreen(onComplete: () {}),
                        ),
                      ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          if (!kIsLiteBuild) {
            await tester.tap(find.text(t.welcome_screen.screen_1_button));
            await tester.pumpAndSettle();
          }
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpAndSettle();

          final badgeLabel = find.text(t.connectivity_state.unknown);
          expect(badgeLabel, findsOneWidget);
          if (locale == AppLocale.id && viewport.size.width == 320) {
            final badge = tester.renderObject<RenderParagraph>(badgeLabel);
            final glyphs = badge.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: t.connectivity_state.unknown.length),
              boxHeightStyle: ui.BoxHeightStyle.max,
            );
            expect(
              glyphs.map((box) => box.top).toSet(),
              hasLength(1),
              reason: 'The Bluetooth badge must fit on one line.',
            );
            expect(badge.didExceedMaxLines, isFalse);
          }
          if (locale == AppLocale.th) expectThaiGlyphs(tester, find.byType(WelcomeScreen));
          final checkbox = tester.getRect(find.text(t.welcome_screen.bluetooth_manual_check));
          final guide = find.text(t.welcome_screen.setting_guide);
          final guideRect = tester.getRect(guide);
          final next = find.byKey(const ValueKey('fixed-bottom-button-action'));
          final nextRect = tester.getRect(next);
          final safeArea = Rect.fromLTRB(0, viewport.top, viewport.size.width, viewport.size.height - viewport.bottom);
          await _capture(tester, name, checkbox, guideRect, nextRect);

          expect(checkbox.overlaps(guideRect), isFalse, reason: 'Checkbox $checkbox intersects guide $guideRect');
          expect(checkbox.bottom, lessThanOrEqualTo(guideRect.top));
          expect(nextRect.intersect(safeArea), nextRect, reason: 'The Next button must be fully visible.');
          expect(guide.hitTestable(), findsOneWidget);
          expect(next.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, skip: skip);
    }
  }
}

Future<void> _capture(WidgetTester tester, String name, Rect checkbox, Rect guide, Rect next) async {
  if (_evidenceDirectory.isEmpty) return;
  final entry = {
    'name': name,
    'overlap': checkbox.overlaps(guide),
    'checkboxBottom': checkbox.bottom,
    'guideTop': guide.top,
    'nextTop': next.top,
    'gap': guide.top - checkbox.bottom,
  };
  debugPrint('VAULT_CHECKLIST ${jsonEncode(entry)}');

  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_screenCaptureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('$_evidenceDirectory/$name.png');
      file.writeAsBytesSync(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
    } finally {
      image.dispose();
    }
  });
}
