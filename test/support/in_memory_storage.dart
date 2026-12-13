import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/secure_storage_access.dart';

/// [PreferencesAccess] backed by a plain map instead of SharedPreferences.
class InMemoryPreferencesAccess extends PreferencesAccess {
  final Map<String, Object?> values;

  InMemoryPreferencesAccess([Map<String, Object?>? initialValues])
    : values = initialValues ?? <String, Object?>{};

  @override
  Future<void> set<T>(String key, T value) async {
    values[key] = value;
  }

  @override
  Future<T?> get<T>(String key) async => values[key] as T?;
}

/// [SecureStorageAccess] backed by a plain map instead of the keystore.
class InMemorySecureStorageAccess extends SecureStorageAccess {
  final Map<String, String> values = <String, String>{};

  @override
  Future<void> set(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<String?> get(String key) async => values[key];
}
