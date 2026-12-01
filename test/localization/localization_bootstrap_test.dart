import 'package:coconut_vault/app_bootstrap.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bootstrap awaits deferred translations and registers each cardinal rule', () async {
    await setupPluralResolvers();

    const counts = [0, 1, 2, 5, 1.5];
    const expectedByLanguage = {
      'ko': ['zero', 'one', 'other', 'other', 'other'],
      'en': ['zero', 'one', 'other', 'other', 'other'],
      'es': ['other', 'one', 'other', 'other', 'other'],
      'de': ['other', 'one', 'other', 'other', 'other'],
      'th': ['other', 'other', 'other', 'other', 'other'],
      'id': ['other', 'other', 'other', 'other', 'other'],
    };
    for (final entry in expectedByLanguage.entries) {
      final locale = AppLocale.values.singleWhere((locale) => locale.languageCode == entry.key);
      final translations = locale.translations;
      expect(translations.$meta.locale, locale);
      final resolver = translations.$meta.cardinalResolver;
      expect(resolver, isNotNull, reason: entry.key);
      expect(
        counts.map((n) => resolver!(n, zero: 'zero', one: 'one', two: 'two', few: 'few', many: 'many', other: 'other')),
        entry.value,
        reason: entry.key,
      );
      expect(resolver!(1, other: 'other'), 'other', reason: entry.key);
      expect(resolver(1), '', reason: entry.key);
    }

    await LocaleSettings.setLocale(AppLocale.th);
    expect(t.confirm, matches(RegExp(r'[\u0E00-\u0E7F]')));
  });
}
