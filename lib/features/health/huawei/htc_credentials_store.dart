import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/secure_storage_service.dart';
import 'htc_credentials.dart';

/// 华为运动健康凭证与同步节流状态存储。
/// 敏感凭证写入 [SecureStorageService]（Keychain / Keystore），
/// 仅将非敏感的时间戳和过期标记保存在 SharedPreferences。
class HtcCredentialsStore {
  const HtcCredentialsStore._();

  static const Duration autoSyncThrottle = Duration(minutes: 30);

  static String _credKey(String username) =>
      'huawei_htc_credentials_v1_${username.trim()}';
  static String _lastFetchKey(String username) =>
      'huawei_last_fetch_ms_${username.trim()}';
  static String _needsLoginKey(String username) =>
      'huawei_needs_login_${username.trim()}';

  static Future<HtcCredentials?> load(String username) async {
    if (username.trim().isEmpty) return null;
    try {
      final raw = await SecureStorageService.read(_credKey(username));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final creds = HtcCredentials.fromJson(Map<String, dynamic>.from(decoded));
      return creds.isValid ? creds : null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> save(String username, HtcCredentials creds) async {
    if (username.trim().isEmpty || !creds.isValid) return false;
    final persisted = await SecureStorageService.write(
      _credKey(username),
      jsonEncode(creds.toJson()),
    );
    await setNeedsLogin(username, false);
    return persisted;
  }

  static Future<void> clear(String username) async {
    if (username.trim().isEmpty) return;
    await SecureStorageService.delete(_credKey(username));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastFetchKey(username));
      await prefs.remove(_needsLoginKey(username));
    } catch (_) {
      // 忽略清理异常
    }
  }

  static Future<int> getLastFetchMs(String username) async {
    if (username.trim().isEmpty) return 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_lastFetchKey(username)) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setLastFetchMs(String username, int ms) async {
    if (username.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastFetchKey(username), ms);
    } catch (_) {
      // 忽略
    }
  }

  static Future<bool> shouldAutoFetch(
    String username, {
    Duration throttle = autoSyncThrottle,
    DateTime? now,
  }) async {
    final lastMs = await getLastFetchMs(username);
    if (lastMs <= 0) return true;
    final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return (currentMs - lastMs) >= throttle.inMilliseconds;
  }

  static Future<bool> needsLogin(String username) async {
    if (username.trim().isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_needsLoginKey(username)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setNeedsLogin(String username, bool value) async {
    if (username.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_needsLoginKey(username), value);
    } catch (_) {
      // 忽略
    }
  }

  // ── 可选：仅本地钥匙串保存的华为账号密码（用于登录页自动填充，绝不上传或打印）──

  static String _autofillKey(String username) =>
      'huawei_htc_autofill_v1_${username.trim()}';

  static Future<HtcSavedAccount?> loadSavedAccount(String username) async {
    if (username.trim().isEmpty) return null;
    try {
      final raw = await SecureStorageService.read(_autofillKey(username));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final acc = HtcSavedAccount.fromJson(Map<String, dynamic>.from(decoded));
      return acc.isValid ? acc : null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> saveSavedAccount(
    String username,
    HtcSavedAccount account,
  ) async {
    if (username.trim().isEmpty || !account.isValid) return false;
    return SecureStorageService.write(
      _autofillKey(username),
      jsonEncode(account.toJson()),
    );
  }

  static Future<void> clearSavedAccount(String username) async {
    if (username.trim().isEmpty) return;
    await SecureStorageService.delete(_autofillKey(username));
  }
}

/// 仅保存在本机 Keychain/Keystore 的华为账号与密码（用于登录页一键/自动填充）。
class HtcSavedAccount {
  final String account;
  final String password;

  const HtcSavedAccount({required this.account, required this.password});

  bool get isValid => account.trim().isNotEmpty && password.isNotEmpty;

  factory HtcSavedAccount.fromJson(Map<String, dynamic> json) =>
      HtcSavedAccount(
        account: (json['account'] ?? '').toString(),
        password: (json['password'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
    'account': account.trim(),
    'password': password,
  };
}
