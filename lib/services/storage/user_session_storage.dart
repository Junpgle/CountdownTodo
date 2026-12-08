import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../api_service.dart';
import '../background_notification_service.dart';
import '../database_helper.dart';
import '../secure_storage_service.dart';
import '../../utils/app_platform.dart';
import 'storage_key_scope.dart';
import '../focus_do_not_disturb_service.dart';

/// Immutable identity captured by an asynchronous operation.
///
/// A username alone is not enough: the same account can be logged out and
/// back in while an older request is still in flight.  The revision and user
/// id let callers reject that stale operation before it reads or writes data.
class UserSessionSnapshot {
  const UserSessionSnapshot({
    required this.username,
    required this.userId,
    required this.revision,
  });

  final String username;
  final int userId;
  final int revision;
}

class UserSessionStorage {
  const UserSessionStorage._();

  static const String _users = "users_data";
  static const String _passwordHashPrefix = 'sha256\$';
  static const String _currentUser = "current_login_user";
  static const String _authToken = "auth_session_token";
  static const String _deviceId = "app_device_uuid";
  static const String _deviceInstallId = "app_device_install_id";
  static const MethodChannel _deviceIdentityChannel = MethodChannel(
    'countdown_todo/device_identity',
  );
  static const String _lastScreenTimeSync = "last_screen_time_sync";
  static const String _screenTimeCache = "screen_time_cache";
  static const String _screenTimeHistory = "screen_time_history";
  static const String _localScreenTime = "local_screen_time_pending_upload";
  static int _sessionRevision = 0;

  @visibleForTesting
  static Future<String?> Function()? installationIdProviderOverride;

  static Future<SharedPreferences> get _prefs =>
      SharedPreferences.getInstance();

  static Future<String?> getCurrentUsername() async {
    final prefs = await _prefs;
    return prefs.getString(_currentUser);
  }

  static String _generateSaltHex() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _hashPasswordWithSalt(String password, String saltHex) {
    return sha256.convert(utf8.encode('$saltHex:$password')).toString();
  }

  static String _createSaltedPasswordHash(String password) {
    final saltHex = _generateSaltHex();
    final digestHex = _hashPasswordWithSalt(password, saltHex);
    return '$_passwordHashPrefix$saltHex\$$digestHex';
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static ({bool verified, bool needsRehash}) _verifyPassword(
    String password,
    String storedValue,
  ) {
    if (storedValue.startsWith(_passwordHashPrefix)) {
      final parts = storedValue.split('\$');
      if (parts.length != 3 || parts[1].isEmpty || parts[2].isEmpty) {
        return (verified: false, needsRehash: false);
      }
      final digestHex = _hashPasswordWithSalt(password, parts[1]);
      return (
        verified: _constantTimeEquals(digestHex, parts[2]),
        needsRehash: false,
      );
    }
    final matched = storedValue == password;
    return (verified: matched, needsRehash: matched);
  }

  static Future<bool> register(String username, String password) async {
    final prefs = await _prefs;
    Map<String, dynamic> users = {};
    final usersJson = prefs.getString(_users);
    if (usersJson != null) users = jsonDecode(usersJson);
    if (users.containsKey(username)) return false;
    users[username] = _createSaltedPasswordHash(password);
    await prefs.setString(_users, jsonEncode(users));
    return true;
  }

  static Future<bool> login(String username, String password) async {
    final prefs = await _prefs;
    final usersJson = prefs.getString(_users);
    if (usersJson == null) return false;
    final Map<String, dynamic> users = jsonDecode(usersJson);
    final storedValue = users[username];
    if (storedValue is! String) return false;
    final verification = _verifyPassword(password, storedValue);
    if (!verification.verified) return false;
    if (verification.needsRehash) {
      users[username] = _createSaltedPasswordHash(password);
      await prefs.setString(_users, jsonEncode(users));
    }
    return true;
  }

  static Future<void> saveLoginSession(String username, {String? token}) async {
    _sessionRevision++;
    final prefs = await _prefs;
    await prefs.setString(_currentUser, username);
    if (token != null && token.isNotEmpty) {
      final persisted = await SecureStorageService.write(_authToken, token);
      if (persisted) {
        await prefs.remove(_authToken);
      }
      ApiService.setToken(token);
      final deviceId = await getDeviceIdForUser(username);
      ApiService.setDeviceId(deviceId);
    } else {
      await SecureStorageService.delete(_authToken);
      await prefs.remove(_authToken);
      ApiService.setToken('');
      ApiService.setDeviceId(null);
    }
    await DatabaseHelper.instance.closeDatabase();
  }

  static Future<String?> getLoginSession() async {
    final prefs = await _prefs;
    await restoreAuthToken(prefs: prefs);
    return prefs.getString(_currentUser);
  }

  static Future<String?> restoreAuthToken({SharedPreferences? prefs}) async {
    final storage = prefs ?? await _prefs;
    var token = await SecureStorageService.read(_authToken);
    if (token == null || token.isEmpty) {
      final legacyToken = storage.getString(_authToken);
      if (legacyToken != null && legacyToken.isNotEmpty) {
        token = legacyToken;
        final persisted = await SecureStorageService.write(
          _authToken,
          legacyToken,
        );
        if (persisted) {
          await storage.remove(_authToken);
        }
      }
    }
    ApiService.setToken(token ?? '');
    final username = storage.getString(_currentUser)?.trim();
    final storedUserId = storage.getInt('current_user_id');
    ApiService.currentUserId =
        token != null &&
            token.isNotEmpty &&
            username != null &&
            username.isNotEmpty &&
            storedUserId != null &&
            storedUserId > 0
        ? storedUserId
        : 0;
    if (token != null &&
        token.isNotEmpty &&
        username != null &&
        username.isNotEmpty) {
      final deviceId = await getDeviceIdForUser(username);
      ApiService.setDeviceId(deviceId);
    } else {
      ApiService.setDeviceId(null);
    }
    return token;
  }

  static Future<void> clearLoginSession() async {
    _sessionRevision++;
    await FocusDoNotDisturbService.setActive(false, force: true);
    final prefs = await _prefs;
    final username = prefs.getString(_currentUser);
    await prefs.remove(_currentUser);
    await prefs.remove('current_user_id');
    await prefs.remove(_scopedKey(_lastScreenTimeSync, username));
    await prefs.remove(_scopedKey(_screenTimeCache, username));
    await prefs.remove(_scopedKey(_screenTimeHistory, username));
    await prefs.remove(_scopedKey(_localScreenTime, username));
    await SecureStorageService.delete(_authToken);
    await prefs.remove(_authToken);
    ApiService.setToken('');
    ApiService.setDeviceId(null);
    ApiService.currentUserId = 0;
    unawaited(
      BackgroundNotificationService.stopNotificationPoll().catchError((_) {}),
    );
    await DatabaseHelper.instance.closeDatabase();
  }

  /// Captures the currently authenticated account for a long-running task.
  /// Returns null when the requested account is no longer the active account.
  static Future<UserSessionSnapshot?> captureSession(String username) async {
    final normalizedUsername = username.trim();
    if (normalizedUsername.isEmpty) return null;

    final prefs = await _prefs;
    final currentUsername = prefs.getString(_currentUser)?.trim();
    final userId = prefs.getInt('current_user_id');
    if (currentUsername != normalizedUsername ||
        userId == null ||
        userId <= 0) {
      return null;
    }
    return UserSessionSnapshot(
      username: normalizedUsername,
      userId: userId,
      revision: _sessionRevision,
    );
  }

  static Future<bool> isCurrentSession(UserSessionSnapshot snapshot) async {
    if (_sessionRevision != snapshot.revision) return false;
    final prefs = await _prefs;
    return prefs.getString(_currentUser)?.trim() == snapshot.username &&
        prefs.getInt('current_user_id') == snapshot.userId;
  }

  static Future<void> ensureCurrentSession(UserSessionSnapshot snapshot) async {
    if (!await isCurrentSession(snapshot)) {
      throw StateError('账户已切换，已取消旧账户异步操作');
    }
  }

  static Future<void> ensureCurrentUsername(String username) async {
    final normalizedUsername = username.trim();
    final prefs = await _prefs;
    if (normalizedUsername.isEmpty ||
        prefs.getString(_currentUser)?.trim() != normalizedUsername) {
      throw StateError('账户已切换，已取消旧账户数据操作');
    }
  }

  static Future<String> getDeviceId() async {
    final prefs = await _prefs;
    final username = prefs.getString(_currentUser) ?? 'default';
    return _getUniqueDeviceId(username);
  }

  static Future<String> getDeviceIdForUser(String username) =>
      _getUniqueDeviceId(username);

  static Future<String> getDeviceFriendlyName() => _getDetailedDeviceName();

  static Future<void> syncCurrentDeviceRegistration() async {
    try {
      final username = await getCurrentUsername();
      if (username == null || username.trim().isEmpty) return;
      final token = ApiService.getToken();
      if (token == null || token.isEmpty) return;
      final deviceId = await getDeviceIdForUser(username);
      ApiService.setDeviceId(deviceId);
      final deviceName = await getDeviceFriendlyName();
      final packageInfo = await PackageInfo.fromPlatform();
      await ApiService.registerCurrentDevice(
        deviceId: deviceId,
        deviceName: deviceName,
        platform: AppPlatform.operatingSystem,
        appVersion: packageInfo.version,
      );
    } catch (_) {}
  }

  static Future<String> _getUniqueDeviceId(String username) =>
      _resolveUniqueDeviceId(username);

  static Future<String> _resolveUniqueDeviceId(String username) async {
    final prefs = await _prefs;
    final accountDeviceKey = StorageKeyScope.scoped(_deviceId, username);
    final accountInstallKey = StorageKeyScope.scoped(
      _deviceInstallId,
      username,
    );
    final installId = await _getInstallationId();
    final storedInstallId = prefs.getString(accountInstallKey);
    var deviceId = prefs.getString(accountDeviceKey);
    final wasRestoredToAnotherInstall =
        installId != null &&
        storedInstallId != null &&
        storedInstallId != installId;
    if (deviceId == null || wasRestoredToAnotherInstall) {
      deviceId = installId == null
          ? const Uuid().v4()
          : const Uuid().v5(
              Namespace.url.value,
              'countdown-todo/device-id/v1/$username/$installId',
            );
      await prefs.setString(accountDeviceKey, deviceId);
    }
    if (installId != null && storedInstallId != installId) {
      await prefs.setString(accountInstallKey, installId);
    }
    return deviceId;
  }

  static Future<String?> _getInstallationId() async {
    final providerOverride = installationIdProviderOverride;
    if (providerOverride != null) return providerOverride();
    if (!AppPlatform.isAndroid) return null;

    try {
      final installId = await _deviceIdentityChannel.invokeMethod<String>(
        'getInstallationId',
      );
      final normalized = installId?.trim();
      if (normalized == null || normalized.isEmpty) return null;
      return const Uuid().v5(
        Namespace.url.value,
        'countdown-todo/android-install-owner/v1/$normalized',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String> _getDetailedDeviceName() async {
    final deviceInfo = DeviceInfoPlugin();
    var model = "Unknown Device";
    var type = "Device";

    try {
      if (kIsWeb) {
        model = "Web Browser";
        type = "PC";
      } else if (AppPlatform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        model = "${androidInfo.manufacturer} ${androidInfo.model}";
        final shortestSide =
            WidgetsBinding
                .instance
                .platformDispatcher
                .views
                .first
                .physicalSize
                .shortestSide /
            WidgetsBinding
                .instance
                .platformDispatcher
                .views
                .first
                .devicePixelRatio;
        type = shortestSide > 600 ? "Tablet" : "Phone";
      } else if (AppPlatform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        model = iosInfo.utsname.machine;
        type = iosInfo.model.toLowerCase().contains("ipad")
            ? "Tablet"
            : "Phone";
      } else if (AppPlatform.isDesktop) {
        model = AppPlatform.operatingSystem;
        type = "PC";
      }
    } catch (e) {
      debugPrint("获取设备型号失败: $e");
    }

    return "$model ($type)";
  }

  static String _scopedKey(String baseKey, String? username) {
    return StorageKeyScope.scoped(baseKey, username);
  }
}
