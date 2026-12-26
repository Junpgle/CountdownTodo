import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/api_service.dart';
import '../models/wearbar_health_dataset.dart';
import '../models/wearbar_health_status.dart';

/// 拉取并缓存当前登录账号的云端华为健康（WearBar）摘要。
class WearBarHealthService {
  const WearBarHealthService._();

  static final ValueNotifier<int> datasetRevision = ValueNotifier<int>(0);

  static String _cacheKey(String username) =>
      'wearbar_health_status_cache_$username';

  static String _datasetCacheKey(String username) =>
      'wearbar_health_dataset_cache_$username';

  /// 读取本地缓存的最近一次有效健康摘要；无缓存或无数据时返回 null。
  static Future<WearBarHealthStatus?> loadCached(String username) async {
    if (username.trim().isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(username));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final status = WearBarHealthStatus.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      return status.hasData ? status : null;
    } catch (_) {
      return null;
    }
  }

  /// 从云端拉取最新状态：
  /// - 网络异常或未登录时返回 null（不破坏已有登录态缓存）；
  /// - 云端明确返回无数据时清除本地缓存并返回 null；
  /// - 云端返回有效数据时更新本地缓存并返回。
  static Future<WearBarHealthStatus?> fetchRemote(String username) async {
    if (username.trim().isEmpty) return null;
    final token = ApiService.getToken();
    if (token == null || token.isEmpty) {
      await clearCache(username);
      return null;
    }

    final raw = await ApiService.fetchWearBarStatus();
    if (raw == null) return null;

    final status = WearBarHealthStatus.fromJson(raw);
    if (!status.hasData) {
      await clearCache(username);
      return null;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey(username), jsonEncode(status.toJson()));
    } catch (_) {
      // 缓存写入失败不影响本次 UI 展示。
    }
    return status;
  }

  static Future<void> clearCache(String username) async {
    if (username.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey(username));
      await prefs.remove(_datasetCacheKey(username));
      datasetRevision.value++;
    } catch (_) {
      // 忽略缓存清理异常。
    }
  }

  /// 读取本地缓存的完整健康数据集（供 4-Tab 健康面板秒开）。
  static Future<WearBarHealthDataset?> loadCachedDataset(
    String username,
  ) async {
    if (username.trim().isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_datasetCacheKey(username));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final dataset = WearBarHealthDataset.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      return dataset.hasData ? dataset : null;
    } catch (_) {
      return null;
    }
  }

  /// 通过 `POST /api/wearbar/sync` 增量拉取并合并云端完整健康数据集。
  static Future<WearBarHealthDataset?> syncDataset(
    String username, {
    bool fullSync = false,
  }) async {
    if (username.trim().isEmpty) return null;
    final token = ApiService.getToken();
    if (token == null || token.isEmpty) return null;

    final existing = fullSync ? null : await loadCachedDataset(username);
    final cursor = fullSync ? 0 : (existing?.syncTime ?? 0);
    final response = await ApiService.pullWearBarSync(lastSyncTime: cursor);
    if (response == null) return existing;

    final base = existing ?? const WearBarHealthDataset();
    final merged = base.mergeSyncDelta(response);
    if (!merged.hasData) return null;

    await saveDataset(username, merged);
    return merged;
  }

  /// 从云端拉取指定日期范围的历史数据并合并到本地缓存。
  static Future<WearBarHealthDataset?> fetchHistoryRange(
    String username, {
    required String startDay,
    required String endDay,
    String? markMonthKey,
  }) async {
    if (username.trim().isEmpty) return null;
    final token = ApiService.getToken();
    final existing = await loadCachedDataset(username);
    if (token == null || token.isEmpty) return existing;

    final raw = await ApiService.fetchWearBarHistory(
      startDay: startDay,
      endDay: endDay,
    );
    if (raw == null) return existing;

    var merged = (existing ?? const WearBarHealthDataset()).mergeHistoryRange(
      raw,
    );
    if (markMonthKey != null && markMonthKey.isNotEmpty) {
      merged = merged.copyWithFetchedMonth(markMonthKey);
    }
    await saveDataset(username, merged);
    return merged;
  }

  /// 持久化完整健康数据集缓存。
  static Future<void> saveDataset(
    String username,
    WearBarHealthDataset dataset,
  ) async {
    if (username.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _datasetCacheKey(username),
        jsonEncode(dataset.toJson()),
      );
      datasetRevision.value++;
    } catch (_) {
      // 缓存写入失败不影响本次渲染。
    }
  }
}
