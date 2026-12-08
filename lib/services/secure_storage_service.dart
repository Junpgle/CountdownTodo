import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/app_platform.dart';

/// Stores credentials in the platform credential vault (Keychain/KeyStore).
///
/// The in-memory fallback is deliberately non-persistent. It keeps the app
/// usable in test environments or on a platform where a credential vault is
/// unavailable, without falling back to plaintext preferences.
class SecureStorageService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const FlutterSecureStorage _macOsLegacyStorage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  static final Map<String, String> _volatileValues = <String, String>{};

  static Future<String?> read(String key) async {
    try {
      final value = await _storage.read(key: key);
      if (value != null) return value;
    } on MissingPluginException {
      return _volatileValues[key];
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SecureStorageService] read failed: $e');
      }
    }
    if (AppPlatform.isMacOS) {
      try {
        final legacyValue = await _macOsLegacyStorage.read(key: key);
        if (legacyValue != null) return legacyValue;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[SecureStorageService] macOS legacy read failed: $e');
        }
      }
    }
    return _volatileValues[key];
  }

  /// Returns whether the value reached persistent secure storage.
  static Future<bool> write(String key, String value) async {
    _volatileValues[key] = value;
    try {
      await _storage.write(key: key, value: value);
      return true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SecureStorageService] write failed: $e');
      }
    }
    if (AppPlatform.isMacOS) {
      try {
        await _macOsLegacyStorage.write(key: key, value: value);
        return true;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[SecureStorageService] macOS legacy write failed: $e');
        }
      }
    }
    return false;
  }

  static Future<bool> delete(String key) async {
    _volatileValues.remove(key);
    var deleted = false;
    try {
      await _storage.delete(key: key);
      deleted = true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SecureStorageService] delete failed: $e');
      }
    }
    if (AppPlatform.isMacOS) {
      try {
        await _macOsLegacyStorage.delete(key: key);
        deleted = true;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[SecureStorageService] macOS legacy delete failed: $e');
        }
      }
    }
    return deleted;
  }
}
