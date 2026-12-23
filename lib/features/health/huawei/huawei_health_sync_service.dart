import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../services/api_service.dart';
import '../../../storage_service.dart';
import '../../../utils/app_platform.dart';
import '../models/wearbar_health_dataset.dart';
import '../services/wearbar_health_service.dart';
import 'htc_client.dart';
import 'htc_credentials.dart';
import 'htc_credentials_store.dart';
import 'huawei_silent_refresher.dart';

enum HuaweiSyncStatus { success, skipped, notConnected, needsLogin, failed }

class HuaweiSyncResult {
  final HuaweiSyncStatus status;
  final WearBarHealthDataset? dataset;
  final String? message;

  const HuaweiSyncResult({
    required this.status,
    this.dataset,
    this.message,
  });
}

class _FetchedHuaweiData {
  final List<Map<String, dynamic>> sleepRecords;
  final List<Map<String, dynamic>> dailyMetrics;
  final Map<String, dynamic>? athleticPerformance;
  final Map<String, dynamic>? bodySnapshot;
  final List<Map<String, dynamic>> personalBests;
  final List<Map<String, dynamic>> activities;

  const _FetchedHuaweiData({
    required this.sleepRecords,
    required this.dailyMetrics,
    required this.athleticPerformance,
    required this.bodySnapshot,
    required this.personalBests,
    required this.activities,
  });

  bool get hasAnyData =>
      sleepRecords.isNotEmpty ||
      dailyMetrics.isNotEmpty ||
      athleticPerformance != null ||
      bodySnapshot != null ||
      personalBests.isNotEmpty ||
      activities.isNotEmpty;
}

/// 编排「读取凭证 → 直连华为抓取（含 401 静默续期）→ 推送 CDT-server → 合并本地缓存」。
class HuaweiHealthSyncService {
  const HuaweiHealthSyncService._();

  static Future<HuaweiSyncResult>? _inFlight;

  static bool get isPlatformSupported =>
      !kIsWeb &&
      (AppPlatform.isAndroid ||
          AppPlatform.isIOS ||
          AppPlatform.isMacOS ||
          AppPlatform.isWindows);

  static Future<HuaweiSyncResult> sync(
    BuildContext context,
    String username, {
    bool force = false,
  }) {
    final active = _inFlight;
    if (active != null) return active;

    final future = _runSync(context, username, force: force);
    _inFlight = future;
    future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    return future;
  }

  static Future<HuaweiSyncResult> _runSync(
    BuildContext context,
    String username, {
    required bool force,
  }) async {
    if (!isPlatformSupported || username.trim().isEmpty) {
      return const HuaweiSyncResult(status: HuaweiSyncStatus.skipped);
    }

    final creds = await HtcCredentialsStore.load(username);
    if (creds == null || !creds.isValid) {
      return const HuaweiSyncResult(status: HuaweiSyncStatus.notConnected);
    }

    if (!force && !await HtcCredentialsStore.shouldAutoFetch(username)) {
      return const HuaweiSyncResult(status: HuaweiSyncStatus.skipped);
    }

    _FetchedHuaweiData fetched;
    try {
      fetched = await _fetchAll(creds);
    } on HtcUnauthorizedException {
      if (!context.mounted) {
        await HtcCredentialsStore.setNeedsLogin(username, true);
        return const HuaweiSyncResult(
          status: HuaweiSyncStatus.needsLogin,
          message: '华为登录已过期，请重新登录',
        );
      }
      final refreshed = await silentlyRecaptureHuaweiCredentials(
        context,
        pageUrl: creds.pageUrl,
      );
      if (refreshed == null || !refreshed.isValid) {
        await HtcCredentialsStore.setNeedsLogin(username, true);
        return const HuaweiSyncResult(
          status: HuaweiSyncStatus.needsLogin,
          message: '华为登录已过期，请重新登录',
        );
      }
      await HtcCredentialsStore.save(username, refreshed);
      try {
        fetched = await _fetchAll(refreshed);
      } on HtcUnauthorizedException {
        await HtcCredentialsStore.setNeedsLogin(username, true);
        return const HuaweiSyncResult(
          status: HuaweiSyncStatus.needsLogin,
          message: '华为登录已过期，请重新登录',
        );
      } catch (e) {
        return HuaweiSyncResult(
          status: HuaweiSyncStatus.failed,
          message: '刷新华为数据失败: $e',
        );
      }
    } catch (e) {
      return HuaweiSyncResult(
        status: HuaweiSyncStatus.failed,
        message: '抓取华为数据失败: $e',
      );
    }

    if (!fetched.hasAnyData) {
      return const HuaweiSyncResult(
        status: HuaweiSyncStatus.failed,
        message: '未获取到华为健康数据',
      );
    }

    final cached = await WearBarHealthService.loadCachedDataset(username);
    String deviceId;
    try {
      deviceId = await StorageService.getDeviceId();
    } catch (_) {
      deviceId = 'unknown';
    }

    final payload = buildSyncPayload(
      deviceId: deviceId,
      lastSyncTime: cached?.syncTime ?? 0,
      timezone: HtcClient.localTimezoneOffset(),
      sleepRecords: fetched.sleepRecords,
      dailyMetrics: fetched.dailyMetrics,
      athleticPerformance: fetched.athleticPerformance,
      bodySnapshot: fetched.bodySnapshot,
      personalBests: fetched.personalBests,
      activities: fetched.activities,
    );

    final response = await ApiService.pushWearBarSync(payload);
    if (response == null) {
      return const HuaweiSyncResult(
        status: HuaweiSyncStatus.failed,
        message: '同步到云端失败，请检查网络或登录状态',
      );
    }

    final merged = (cached ?? const WearBarHealthDataset()).mergeSyncDelta(
      response,
    );
    if (merged.hasData) {
      await WearBarHealthService.saveDataset(username, merged);
    }
    await HtcCredentialsStore.setLastFetchMs(
      username,
      DateTime.now().millisecondsSinceEpoch,
    );
    await HtcCredentialsStore.setNeedsLogin(username, false);

    return HuaweiSyncResult(
      status: HuaweiSyncStatus.success,
      dataset: merged.hasData ? merged : cached,
    );
  }

  /// 组装符合 CDT-server `POST /api/wearbar/sync` 协议的请求体。
  static Map<String, dynamic> buildSyncPayload({
    required String deviceId,
    required int lastSyncTime,
    required String timezone,
    required List<Map<String, dynamic>> sleepRecords,
    required List<Map<String, dynamic>> dailyMetrics,
    Map<String, dynamic>? athleticPerformance,
    Map<String, dynamic>? bodySnapshot,
    required List<Map<String, dynamic>> personalBests,
    required List<Map<String, dynamic>> activities,
    bool fullSync = false,
  }) {
    final normalizedDevice = deviceId.trim().isEmpty
        ? 'cdt-flutter'
        : (deviceId.startsWith('cdt-flutter-')
              ? deviceId
              : 'cdt-flutter-$deviceId');
    return {
      'device_id': normalizedDevice,
      'last_sync_time': lastSyncTime,
      'full_sync': fullSync,
      'timezone': timezone,
      'synced_at': DateTime.now().toUtc().toIso8601String(),
      'sleep_records': sleepRecords,
      'daily_metrics': dailyMetrics,
      'athletic_performance': ?athleticPerformance,
      'body_snapshot': ?bodySnapshot,
      'personal_bests': personalBests,
      'activities': activities,
    };
  }

  static Future<_FetchedHuaweiData> _fetchAll(HtcCredentials creds) async {
    final client = HtcClient(credentials: creds);
    try {
      final now = DateTime.now();
      final tzOffset = HtcClient.localTimezoneOffset(now);
      final (start28, end28) = HtcClient.dateRange(28, now: now);

      Future<T> optional<T>(Future<T> future, T fallback) async {
        try {
          return await future;
        } on HtcUnauthorizedException {
          rethrow;
        } catch (_) {
          return fallback;
        }
      }

      final sleepF = optional(
        client.querySleepRecords(days: 30, now: now),
        const <Map<String, dynamic>>[],
      );
      final rhrF = optional(
        client.queryRestingHeartRate(
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final hrvF = optional(
        client.queryHrvStats(
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final loadF = optional(
        client.querySampleSetStats(
          dataType: HtcClient.trainingLoadDataType,
          metricType: 'training_load',
          defaultFieldName: 'trainingLoads',
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final raF = optional(
        client.querySampleSetStats(
          dataType: HtcClient.runningAbilityDataType,
          metricType: 'running_ability',
          defaultFieldName: 'runningAbility',
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final tiF = optional(
        client.querySampleSetStats(
          dataType: HtcClient.trainingIndexDataType,
          metricType: 'training_index',
          defaultFieldName: 'trainingIndex',
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final fiF = optional(
        client.querySampleSetStats(
          dataType: HtcClient.fitnessIndexDataType,
          metricType: 'fitness_index',
          defaultFieldName: 'fitnessIndex',
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final faF = optional(
        client.querySampleSetStats(
          dataType: HtcClient.fatigueIndexDataType,
          metricType: 'fatigue_index',
          defaultFieldName: 'fatigueIndex',
          startDate: start28,
          endDate: end28,
          timezoneOffset: tzOffset,
        ),
        const <Map<String, dynamic>>[],
      );
      final perfF = optional<Map<String, dynamic>?>(
        client.queryAthleticPerformance(timezoneOffset: tzOffset),
        null,
      );
      final vo2F = optional<({int? vo2Max, String? time})>(
        client.queryLatestVO2Max(),
        (vo2Max: null, time: null),
      );
      final weightF = optional<({double? weightKg, double? bmi, String? time})>(
        client.queryLatestBodyWeight(),
        (weightKg: null, bmi: null, time: null),
      );
      final zonesF = optional<Map<String, dynamic>?>(
        client.queryHeartRateZones(),
        null,
      );
      final pbF = optional(
        client.queryPersonalBests(activityType: 'running'),
        const <Map<String, dynamic>>[],
      );
      final actsF = optional(
        client.queryActivityRecords(lookbackDays: 90, limit: 80, now: now),
        const <Map<String, dynamic>>[],
      );

      final results = await Future.wait<Object?>([
        sleepF,
        rhrF,
        hrvF,
        loadF,
        raF,
        tiF,
        fiF,
        faF,
        perfF,
        vo2F,
        weightF,
        zonesF,
        pbF,
        actsF,
      ]);

      final sleepRecords = results[0] as List<Map<String, dynamic>>;
      final dailyMetrics = <Map<String, dynamic>>[
        ...results[1] as List<Map<String, dynamic>>,
        ...results[2] as List<Map<String, dynamic>>,
        ...results[3] as List<Map<String, dynamic>>,
        ...results[4] as List<Map<String, dynamic>>,
        ...results[5] as List<Map<String, dynamic>>,
        ...results[6] as List<Map<String, dynamic>>,
        ...results[7] as List<Map<String, dynamic>>,
      ];
      final perf = results[8] as Map<String, dynamic>?;
      final vo2 = results[9] as ({int? vo2Max, String? time});
      final weight = results[10] as ({double? weightKg, double? bmi, String? time});
      final zones = results[11] as Map<String, dynamic>?;
      final pbs = results[12] as List<Map<String, dynamic>>;
      final acts = results[13] as List<Map<String, dynamic>>;

      Map<String, dynamic>? bodySnapshot;
      if (vo2.vo2Max != null ||
          weight.weightKg != null ||
          weight.bmi != null ||
          zones != null) {
        bodySnapshot = {
          if (vo2.vo2Max != null) 'vo2_max': vo2.vo2Max,
          if (vo2.time != null) 'vo2_max_time': vo2.time,
          if (weight.weightKg != null) 'body_weight_kg': weight.weightKg,
          if (weight.bmi != null) 'bmi': weight.bmi,
          if (weight.time != null) 'weight_time': weight.time,
          'heart_rate_zones': ?zones,
        };
      }

      return _FetchedHuaweiData(
        sleepRecords: sleepRecords,
        dailyMetrics: dailyMetrics,
        athleticPerformance: perf,
        bodySnapshot: bodySnapshot,
        personalBests: pbs,
        activities: acts,
      );
    } finally {
      client.close();
    }
  }
}
