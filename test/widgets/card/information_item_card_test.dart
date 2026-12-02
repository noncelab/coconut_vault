import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/widgets/card/information_item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => LocaleSettings.instance.loadAllLocales());
  tearDown(() => LocaleSettings.setLocale(AppLocale.en));

  const addresses = [('shortened', 'bc1qte...4e9sxk'), ('expanded', 'bc1qtestrcvqa9pd6y65zm3xrusrn8h6pvs4e9sxk')];
  for (final locale in AppLocale.values) {
    for (final stacked in [false, true]) {
      final layout = stacked ? 'stacked' : 'side-by-side';
      for (final (length, address) in addresses) {
        testWidgets('${locale.languageCode}: $layout card puts the count below the $length address', (tester) async {
          await LocaleSettings.setLocale(locale);
          final label = stacked ? List.filled(24, t.recipient).join(' ') : t.recipient;
          final count = t.extra_count(count: 2);

          await tester.pumpWidget(
            MaterialApp(home: Scaffold(body: InformationItemCard(label: label, value: ['$address\n$count']))),
          );

          final addressText = find.text(address);
          final countText = find.text(count);
          expect(addressText, findsOneWidget);
          expect(countText, findsOneWidget);
          final addressRect = tester.getRect(addressText);
          final labelRect = tester.getRect(find.text(label));
          expect(tester.getTopLeft(countText).dy, greaterThanOrEqualTo(addressRect.bottom));
          if (stacked) {
            expect(addressRect.top, greaterThan(labelRect.bottom));
          } else {
            expect(addressRect.top, closeTo(labelRect.top, 0.01));
          }
        });
      }
    }
  }
}
