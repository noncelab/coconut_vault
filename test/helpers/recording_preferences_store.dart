import 'package:coconut_vault/constants/shared_preferences_keys.dart';
import 'package:coconut_vault/repository/shared_preferences_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Test-only access to the platform store installed with shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class RecordingPreferencesStore extends InMemorySharedPreferencesStore {
  RecordingPreferencesStore() : super.empty();

  final writes = <String>[];
  Future<bool> Function()? onWriteLanguage;

  static Future<RecordingPreferencesStore> install() async {
    final original = SharedPreferencesStorePlatform.instance;
    final store = RecordingPreferencesStore();
    addTearDown(() {
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = original;
    });
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = store;
    await SharedPrefsRepository().init();
    return store;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes.add('$key=$value');
    final onWrite = onWriteLanguage;
    if (key == 'flutter.${SharedPrefsKeys.kLanguage}' && onWrite != null && !await onWrite()) return false;
    return super.setValue(valueType, key, value);
  }
}
