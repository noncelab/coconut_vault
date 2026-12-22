import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _languageCodes = ['ko', 'en', 'ja', 'es', 'de', 'th', 'id'];
const _localNetworkLocales = {'es', 'de', 'th', 'id'};
const _permissionKeys = [
  'NSBluetoothAlwaysUsageDescription',
  'NSBluetoothPeripheralUsageDescription',
  'NSCameraUsageDescription',
  'NSFaceIDUsageDescription',
];

List<String> _permissionKeysFor(String code) => [
  ..._permissionKeys,
  if (_localNetworkLocales.contains(code)) 'NSLocalNetworkUsageDescription',
];

Future<Map<String, dynamic>> _readPlist(String path) async {
  final result = await Process.run('plutil', ['-convert', 'json', '-o', '-', path]);
  expect(result.exitCode, 0, reason: '$path: ${result.stderr}');
  return jsonDecode(result.stdout as String) as Map<String, dynamic>;
}

void main() {
  group('iOS localizations', () {
    late Map<String, dynamic> project;
    late Map<String, dynamic> objects;
    late Map<String, dynamic> runner;
    setUpAll(() async {
      project = await _readPlist('ios/Runner.xcodeproj/project.pbxproj');
      objects = project['objects'] as Map<String, dynamic>;
      runner =
          objects.values.singleWhere((object) => object['isa'] == 'PBXNativeTarget' && object['name'] == 'Runner')
              as Map<String, dynamic>;
    });

    test('Runner has synchronized resources and known regions for all seven languages', () async {
      expect(project['objects'][project['rootObject']]['knownRegions'], unorderedEquals(['Base', ..._languageCodes]));
      final runnerGroup = objects.values.singleWhere(
        (object) => object['isa'] == 'PBXGroup' && object['path'] == 'Runner',
      );
      for (final code in _languageCodes) {
        final group = objects.entries.singleWhere((entry) => entry.value['path'] == '$code.lproj');
        expect(group.value['isa'], 'PBXFileSystemSynchronizedRootGroup', reason: code);
        expect(runnerGroup['children'], contains(group.key), reason: code);
        expect(runner['fileSystemSynchronizedGroups'], contains(group.key), reason: code);
        final source = await _readPlist('ios/Runner/$code.lproj/InfoPlist.strings');
        expect(source.keys, unorderedEquals(['CFBundleDisplayName', ..._permissionKeysFor(code)]), reason: code);
        expect(source.values, everyElement(isNotEmpty), reason: code);
        if (code == 'th') {
          expect(
            source['NSFaceIDUsageDescription'],
            'ใช้ Face ID เพื่อปลดล็อกและเข้าถึงฟีเจอร์ด้านความปลอดภัย',
            reason: 'Face ID is used to unlock and access secure features.',
          );
        }
      }
    });

    const configurations = {
      'Debug-Mainnet': ('Coconut Vault', '코코넛 볼트'),
      'Release-Mainnet': ('Coconut Vault', '코코넛 볼트'),
      'Release-liteMainnet': ('Coconut Vault Lite', '코코넛 볼트 라이트'),
      'Release-Regtest': ('Coconut Vault-Testnet', '코코넛 볼트 학습용'),
      'Release-liteRegtest': ('Coconut Vault-Testnet', '코코넛 볼트 학습용'),
    };
    for (final configuration in configurations.entries) {
      test('the final Run Script writes seven InfoPlist.strings for ${configuration.key}', () async {
        final temp = Directory.systemTemp.createTempSync('vault-ios-localizations-');
        addTearDown(() => temp.deleteSync(recursive: true));
        final phase = (runner['buildPhases'] as List)
            .map((id) => objects[id])
            .singleWhere(
              (phase) =>
                  phase['isa'] == 'PBXShellScriptBuildPhase' &&
                  (phase['shellScript'] as String).contains('EN_NSCameraUsageDescription'),
            );
        final run = await Process.run(
          phase['shellPath'] as String,
          ['-c', phase['shellScript'] as String],
          environment: {'CONFIGURATION': configuration.key, 'BUILT_PRODUCTS_DIR': temp.path, 'PRODUCT_NAME': 'Runner'},
        );
        expect(run.exitCode, 0, reason: run.stderr as String);
        final (englishName, koreanName) = configuration.value;
        for (final code in _languageCodes) {
          final strings = await _readPlist('${temp.path}/Runner.app/$code.lproj/InfoPlist.strings');
          final expectedName = code == 'ko' ? koreanName : englishName;
          final permissions = _permissionKeysFor(code);
          expect(strings['CFBundleDisplayName'], expectedName, reason: code);
          expect(strings.keys, unorderedEquals(['CFBundleDisplayName', ...permissions]), reason: code);
          expect(strings.values, everyElement(isNotEmpty), reason: code);
          if (_localNetworkLocales.contains(code)) {
            final source = await _readPlist('ios/Runner/$code.lproj/InfoPlist.strings');
            for (final key in permissions) {
              expect(strings[key], source[key], reason: '$code: $key');
              if (code == 'th') expect(strings[key], matches(RegExp(r'[\u0E00-\u0E7F]')), reason: key);
            }
          }
        }
      });
    }
  }, skip: Platform.isMacOS ? false : 'Requires macOS plutil to validate the Xcode build script.');
}
