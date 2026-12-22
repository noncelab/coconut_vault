import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// Use the YAML parser that Slang already depends on.
// ignore: depend_on_referenced_packages
import 'package:yaml/yaml.dart';

// Slang uses Dart interpolation. Compare names for both $name and ${name}.
final _placeholder = RegExp(r'(?<!\\)\$(?:\{([A-Za-z_]\w*)(?::[^}]*)?\}|([A-Za-z_]\w*))');

void main() {
  late Map<String, Set<String>> base;

  setUpAll(() {
    base = _readPlaceholders('ko');
    expect(base.keys, contains('language.indonesian'));
    expect(base['sign_required_amount.other'], unorderedEquals({'n'}));
  });

  for (final code in ['en', 'ja', 'es', 'de', 'th', 'id']) {
    test('$code translation has the same keys and placeholders as ko', () {
      final translation = _readPlaceholders(code);
      expect(translation.keys, unorderedEquals(base.keys));
      for (final entry in base.entries) {
        expect(translation[entry.key], unorderedEquals(entry.value), reason: '$code:${entry.key}');
      }
    });
  }
}

Map<String, Set<String>> _readPlaceholders(String code) =>
    _leafPlaceholders(loadYaml(File('assets/i18n/$code.i18n.yaml').readAsStringSync()), '');

Map<String, Set<String>> _leafPlaceholders(Object? value, String path) {
  if (value is Map) {
    return {for (final entry in value.entries) ..._leafPlaceholders(entry.value, '$path${entry.key}.')};
  }
  if (value is List) {
    return {for (var i = 0; i < value.length; i++) ..._leafPlaceholders(value[i], '$path$i.')};
  }
  return {
    path.substring(0, path.length - 1): {
      if (value is String)
        for (final match in _placeholder.allMatches(value)) (match[1] ?? match[2])!,
    },
  };
}
