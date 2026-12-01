import 'package:coconut_vault/screens/common/qrcode_bottom_sheet.dart';
import 'package:coconut_vault/widgets/button/copy_text_container.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vault_followup_render.dart';

Future<void> expectQrSheetScrollable(
  WidgetTester tester,
  String name, {
  required bool compact,
  required String copyValue,
  Finder? caption,
}) async {
  final sheet = find.byType(QrcodeBottomSheet);
  final scrollable = find.descendant(of: sheet, matching: find.byType(Scrollable));
  final copy = find.descendant(of: sheet, matching: find.byType(CopyTextContainer));
  expect(tester.widget<CopyTextContainer>(copy).text, copyValue);
  expect(caption ?? sheet, findsOneWidget);
  final openingException = tester.takeException();
  await captureVaultFollowup(tester, '${name}_initial');
  expect(scrollable, findsOneWidget, reason: 'The QR and its details must share a single scroll position.');
  if (!compact) {
    expect(openingException, isNull);
    return;
  }

  final viewport = tester.getRect(scrollable).inflate(0.01);
  final position = tester.state<ScrollableState>(scrollable).position;
  final copyText = find.descendant(of: copy, matching: find.text(copyValue));
  await Scrollable.ensureVisible(tester.element(copyText), alignment: 0.25);
  await tester.pumpAndSettle();
  final copyRect = tester.getRect(copyText);
  await captureVaultFollowup(tester, '${name}_copy');

  final remaining = position.maxScrollExtent - position.pixels;
  await tester.drag(scrollable, Offset(0, -remaining - 60));
  await tester.pumpAndSettle();
  final scrollingException = tester.takeException();
  await captureVaultFollowup(tester, '${name}_end');

  expect(openingException, isNull, reason: 'The QR body must lay out without overflow.');
  expect(scrollingException, isNull);
  expect(copyRect.intersect(viewport), copyRect, reason: 'The full address is reachable.');
  expect(position.maxScrollExtent, greaterThan(0));
  expect(position.pixels, closeTo(position.maxScrollExtent, 0.01));
  final bottom = tester.getBottomLeft(caption ?? copy).dy;
  expect(bottom, inInclusiveRange(viewport.top, viewport.bottom), reason: 'The end of the content is visible.');
}
