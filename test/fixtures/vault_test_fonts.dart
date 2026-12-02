import 'dart:io';

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'thai_test_font.dart';

const _japaneseTestFontFamily = 'JapaneseTestFont';
const _japaneseTestFontPath = '/System/Library/Fonts/Hiragino Sans GB.ttc';

bool get hasJapaneseTestFont => File(_japaneseTestFontPath).existsSync();

Future<void> loadVaultLayoutTestFonts() async {
  await loadVaultTestFonts();
  await loadThaiTestFont();
  if (hasJapaneseTestFont) {
    final loader = FontLoader(_japaneseTestFontFamily)
      ..addFont(Future.value(ByteData.sublistView(File(_japaneseTestFontPath).readAsBytesSync())));
    await loader.load();
  }
}

ThemeData vaultLayoutTestTheme({bool japanese = false, TargetPlatform? platform}) => withThaiFontFallback(
  ThemeData(platform: platform, fontFamily: CoconutTypography.kTextFontFamily),
  before: [if (japanese) _japaneseTestFontFamily],
);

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
