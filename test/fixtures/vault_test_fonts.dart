import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:flutter/services.dart';

Future<void> loadVaultTestFonts() async {
  for (final (family, weights) in [
    (CoconutTypography.kTextFontFamily, ['Regular', 'Bold']),
    (CoconutTypography.kNumberFontFamily, ['Light', 'Regular', 'Medium', 'Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final weight in weights) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
    }
    await loader.load();
  }
}
