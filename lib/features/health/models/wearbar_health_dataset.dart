import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';
import 'wearbar_health_status.dart';

/// 对应 `wearbar_daily_metrics` 表的一行数据。
class WearBarDailyMetricRow {
  final String metricType;
  final String day; // YYYY-MM-DD
  final double? avg;
  final double? max;
  final double? min;
  final int? count;
  final double? baselineMin;
  final double? baselineMax;
  final bool isDeleted;

  const WearBarDailyMetricRow({
    required this.metricType,
    required this.day,
    this.avg,
    this.max,
    this.min,
    this.count,
    this.baselineMin,
    this.baselineMax,
    this.isDeleted = false,
  });

  double? get primaryValue => avg ?? max ?? min;
  bool get hasBaseline => baselineMin != null && baselineMax != null;

  factory WearBarDailyMetricRow.fromJson(Map<String, dynamic> json) {
    final stats = JsonValueParser.toMap(json['stats']);
    final baseline = JsonValueParser.toMap(json['baseline']);
    return WearBarDailyMetricRow(
      metricType: (json['metric_type'] ?? '').toString().trim(),
      day: (json['day'] ?? '').toString().trim(),
      avg: JsonValueParser.toNullableDouble(stats?['avg'] ?? json['avg']),
      max: JsonValueParser.toNullableDouble(stats?['max'] ?? json['max']),
      min: JsonValueParser.toNullableDouble(stats?['min'] ?? json['min']),
      count: JsonValueParser.toNullableInt(stats?['count'] ?? json['count']),
      baselineMin: JsonValueParser.toNullableDouble(
        baseline?['min'] ?? json['baseline_min'],
      ),
      baselineMax: JsonValueParser.toNullableDouble(
        baseline?['max'] ?? json['baseline_max'],
      ),
      isDeleted: JsonValueParser.toBool(json['is_deleted']),
    );
  }

  Map<String, dynamic> toJson() => {
    'metric_type': metricType,
    'day': day,
    'avg': avg,
    'max': max,
    'min': min,
    'count': count,
    'baseline_min': baselineMin,
    'baseline_max': baselineMax,
    'is_deleted': isDeleted ? 1 : 0,
  };

  WearBarDailyMetricPoint toPoint() => WearBarDailyMetricPoint(
    day: day,
    avg: avg,
    max: max,
    min: min,
    count: count,
    baselineMin: baselineMin,
    baselineMax: baselineMax,
  );
}

/// 对应 `wearbar_personal_bests` 表的一行数据。
class WearBarPersonalBest {
  final String activityType;
  final String name;
  final double? value;
  final String? startTime;
  final String? endTime;
  final bool isDeleted;

  const WearBarPersonalBest({
    required this.activityType,
    required this.name,
    this.value,
    this.startTime,
    this.endTime,
    this.isDeleted = false,
  });

  String get key => '${activityType}_$name';

  String get displayName {
    switch (name) {
      case 'bestRunDistance':
      case 'longestDistance':
        return '跑步距离最长';
      case 'bestRunPace':
      case 'fastestPace':
        return '跑步最佳配速';
      case 'bestRunPartTime1KM':
      case '1km':
        return '1公里用时最短';
      case 'bestRunPartTime3KM':
      case 'fastest3km':
      case '3km':
        return '3公里用时最短';
      case 'bestRunPartTime5KM':
      case 'fastest5km':
      case '5km':
        return '5公里用时最短';
      case 'bestRunPartTime10KM':
      case 'fastest10km':
      case '10km':
        return '10公里用时最短';
      case 'bestRunPartTimeHalfMarathon':
      case 'fastestHalfMarathon':
      case 'halfMarathon':
        return '半马用时最短';
      case 'bestRunPartTimeMarathon':
      case 'fastestMarathon':
      case 'marathon':
        return '全马用时最短';
      default:
        return name;
    }
  }

  String get formattedValue {
    final v = value;
    if (v == null) return '--';
    final lower = name.toLowerCase();
    if (lower.contains('distance')) {
      final km = v > 100 ? v / 1000.0 : v;
      return '${km.toStringAsFixed(2)} km';
    }
    if (lower.contains('pace')) {
      final totalSec = v.round();
      final m = totalSec ~/ 60;
      final s = (totalSec % 60).toString().padLeft(2, '0');
      return "$m'$s\"";
    }
    if (lower.contains('fastest') ||
        lower.contains('km') ||
        lower.contains('marathon')) {
      final totalSec = v > 86400 ? (v / 1000.0).round() : v.round();
      final h = totalSec ~/ 3600;
      final m = (totalSec % 3600) ~/ 60;
      final s = totalSec % 60;
      if (h > 0) {
        return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      }
      return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return (v - v.roundToDouble()).abs() < 0.05
        ? v.round().toString()
        : v.toStringAsFixed(2);
  }

  DateTime? get dateTime =>
      JsonValueParser.localDateTime(startTime ?? endTime);

  factory WearBarPersonalBest.fromJson(Map<String, dynamic> json) =>
      WearBarPersonalBest(
        activityType: (json['activity_type'] ?? 'running').toString().trim(),
        name: (json['name'] ?? '').toString().trim(),
        value: JsonValueParser.toNullableDouble(json['value']),
        startTime: _optStr(json['start_time']),
        endTime: _optStr(json['end_time']),
        isDeleted: JsonValueParser.toBool(json['is_deleted']),
      );

  Map<String, dynamic> toJson() => {
    'activity_type': activityType,
    'name': name,
    'value': value,
    'start_time': startTime,
    'end_time': endTime,
    'is_deleted': isDeleted ? 1 : 0,
  };
}

/// 对应 `wearbar_activities` 表的一行数据。
class WearBarActivityRecord {
  final String activityId;
  final String? startTime;
  final String? endTime;
  final int? activityType;
  final int? activeTimeMs;
  final double? distance; // meters
  final double? calories; // kcal
  final double? ascent; // meters
  final double? descent; // meters
  final int? steps;
  final double? avgHeartRate;
  final double? maxHeartRate;
  final double? minHeartRate;
  final double? avgPace; // sec/km
  final double? bestPace; // sec/km
  final double? vo2Max;
  final int? recoveryTime; // hours or minutes
  final double? trainingLoad;
  final double? loadPeak;
  final Map<String, dynamic> paceMap;
  final Map<String, dynamic> paceZones;
  final bool isDeleted;

  const WearBarActivityRecord({
    required this.activityId,
    this.startTime,
    this.endTime,
    this.activityType,
    this.activeTimeMs,
    this.distance,
    this.calories,
    this.ascent,
    this.descent,
    this.steps,
    this.avgHeartRate,
    this.maxHeartRate,
    this.minHeartRate,
    this.avgPace,
    this.bestPace,
    this.vo2Max,
    this.recoveryTime,
    this.trainingLoad,
    this.loadPeak,
    this.paceMap = const {},
    this.paceZones = const {},
    this.isDeleted = false,
  });

  DateTime? get startDateTime =>
      JsonValueParser.localDateTime(startTime ?? endTime);

  double get distanceKm => (distance ?? 0) / 1000.0;

  Duration get duration => Duration(milliseconds: activeTimeMs ?? 0);

  double? get effectiveLoad => loadPeak ?? trainingLoad;

  bool get isRunning =>
      activityType == null || const {56, 57, 130, 161}.contains(activityType);

  String get activityTypeLabel {
    switch (activityType) {
      case 56:
        return '户外跑步';
      case 57:
        return '室内跑步';
      case 130:
        return '越野跑';
      case 161:
        return '操场跑步';
      case 257:
        return '户外步行';
      case 258:
        return '室内骑行';
      case 259:
        return '户外骑行';
      case 262:
        return '泳池游泳';
      default:
        return activityType != null ? '运动 #$activityType' : '运动';
    }
  }

  /// 每公里配速分段：`[(标签, 秒/km)]`。
  List<(String, double)> get paceSplitsList {
    final entries = <(double, String, double)>[];
    for (final entry in paceMap.entries) {
      final secs = JsonValueParser.toNullableDouble(entry.value);
      if (secs == null || secs <= 0) continue;
      final numKey = double.tryParse(entry.key) ?? 0;
      final label = numKey > 100
          ? '第 ${(numKey / 1000.0).toStringAsFixed(1)} km'
          : '第 ${entry.key} km';
      entries.add((numKey, label, secs));
    }
    entries.sort((a, b) => a.$1.compareTo(b.$1));
    return entries.map((e) => (e.$2, e.$3)).toList(growable: false);
  }

  /// 配速区间占比：`[(区间名, 秒数)]`。
  List<(String, double)> get paceZoneEntries {
    final out = <(String, double)>[];
    for (final entry in paceZones.entries) {
      final secs = JsonValueParser.toNullableDouble(entry.value);
      if (secs == null || secs < 0) continue;
      out.add((_paceZoneLabel(entry.key), secs));
    }
    return out;
  }

  factory WearBarActivityRecord.fromJson(Map<String, dynamic> json) =>
      WearBarActivityRecord(
        activityId: (json['activity_id'] ?? '').toString().trim(),
        startTime: _optStr(json['start_time']),
        endTime: _optStr(json['end_time']),
        activityType: JsonValueParser.toNullableInt(json['activity_type']),
        activeTimeMs: JsonValueParser.toNullableInt(json['active_time_ms']),
        distance: JsonValueParser.toNullableDouble(json['distance']),
        calories: JsonValueParser.toNullableDouble(json['calories']),
        ascent: JsonValueParser.toNullableDouble(json['ascent']),
        descent: JsonValueParser.toNullableDouble(json['descent']),
        steps: JsonValueParser.toNullableInt(json['steps']),
        avgHeartRate: JsonValueParser.toNullableDouble(json['avg_heart_rate']),
        maxHeartRate: JsonValueParser.toNullableDouble(json['max_heart_rate']),
        minHeartRate: JsonValueParser.toNullableDouble(json['min_heart_rate']),
        avgPace: JsonValueParser.toNullableDouble(json['avg_pace']),
        bestPace: JsonValueParser.toNullableDouble(json['best_pace']),
        vo2Max: JsonValueParser.toNullableDouble(json['vo2_max']),
        recoveryTime: JsonValueParser.toNullableInt(json['recovery_time']),
        trainingLoad: JsonValueParser.toNullableDouble(json['training_load']),
        loadPeak: JsonValueParser.toNullableDouble(json['load_peak']),
        paceMap:
            JsonValueParser.toMap(json['pace_map'] ?? json['pace_map_json']) ??
            const {},
        paceZones:
            JsonValueParser.toMap(
              json['pace_zones'] ?? json['pace_zones_json'],
            ) ??
            const {},
        isDeleted: JsonValueParser.toBool(json['is_deleted']),
      );

  Map<String, dynamic> toJson() => {
    'activity_id': activityId,
    'start_time': startTime,
    'end_time': endTime,
    'activity_type': activityType,
    'active_time_ms': activeTimeMs,
    'distance': distance,
    'calories': calories,
    'ascent': ascent,
    'descent': descent,
    'steps': steps,
    'avg_heart_rate': avgHeartRate,
    'max_heart_rate': maxHeartRate,
    'min_heart_rate': minHeartRate,
    'avg_pace': avgPace,
    'best_pace': bestPace,
    'vo2_max': vo2Max,
    'recovery_time': recoveryTime,
    'training_load': trainingLoad,
    'load_peak': loadPeak,
    'pace_map': paceMap,
    'pace_zones': paceZones,
    'is_deleted': isDeleted ? 1 : 0,
  };
}

/// 单日睡眠汇总：将夜间主睡眠与零星小睡分离。
class WearBarDailySleep {
  final WearBarSleepSummary? night;
  final List<WearBarSleepSummary> naps;

  const WearBarDailySleep({this.night, this.naps = const []});

  factory WearBarDailySleep.fromRecords(Iterable<WearBarSleepSummary> records) {
    final naps = records.where((r) => r.isNap).toList()
      ..sort(
        (a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''),
      );
    WearBarSleepSummary? night;
    for (final r in records) {
      if (!r.isMainSleep) continue;
      if (night == null ||
          (r.totalSleepMinutes ?? -1) > (night.totalSleepMinutes ?? -1)) {
        night = r;
      }
    }
    return WearBarDailySleep(night: night, naps: naps);
  }

  int? get napMinutes {
    if (naps.isEmpty) return null;
    var sum = 0;
    for (final nap in naps) {
      final mins = nap.totalSleepMinutes;
      if (mins == null || mins < 0) return null;
      sum += mins;
    }
    return sum;
  }

  bool get isEmpty => night == null && naps.isEmpty;
}

/// 完整的本地缓存健康数据集（由 `POST /api/wearbar/sync` 增量拉取并合并）。
class WearBarHealthDataset {
  final int syncTime;
  final List<WearBarSleepSummary> sleepRecords;
  final List<WearBarDailyMetricRow> dailyMetrics;
  final WearBarAthleticPerformance? athleticPerformance;
  final WearBarBodySnapshot? bodySnapshot;
  final List<WearBarPersonalBest> personalBests;
  final List<WearBarActivityRecord> activities;
  final String? lastSyncedAt;
  final Set<String> fetchedMonths;

  const WearBarHealthDataset({
    this.syncTime = 0,
    this.sleepRecords = const [],
    this.dailyMetrics = const [],
    this.athleticPerformance,
    this.bodySnapshot,
    this.personalBests = const [],
    this.activities = const [],
    this.lastSyncedAt,
    this.fetchedMonths = const {},
  });

  bool get hasData =>
      sleepRecords.isNotEmpty ||
      dailyMetrics.isNotEmpty ||
      athleticPerformance != null ||
      bodySnapshot != null ||
      personalBests.isNotEmpty ||
      activities.isNotEmpty;

  WearBarSleepSummary? get latestSleep {
    for (var i = sleepRecords.length - 1; i >= 0; i--) {
      final s = sleepRecords[i];
      if (s.isMainSleep) return s;
    }
    return null;
  }

  List<WearBarSleepSummary> get mainSleepRecords =>
      sleepRecords.where((s) => s.isMainSleep).toList();

  DateTime? get lastSyncedDateTime =>
      lastSyncedAt != null ? JsonValueParser.localDateTime(lastSyncedAt) : null;

  WearBarHealthDataset copyWithFetchedMonth(String monthKey) =>
      WearBarHealthDataset(
        syncTime: syncTime,
        sleepRecords: sleepRecords,
        dailyMetrics: dailyMetrics,
        athleticPerformance: athleticPerformance,
        bodySnapshot: bodySnapshot,
        personalBests: personalBests,
        activities: activities,
        lastSyncedAt: lastSyncedAt,
        fetchedMonths: {...fetchedMonths, monthKey},
      );

  List<WearBarDailyMetricRow> metricsFor(String type, {int? days}) {
    final list = dailyMetrics
        .where((m) => m.metricType == type && !m.isDeleted)
        .toList();
    list.sort((a, b) => a.day.compareTo(b.day));
    if (days != null && list.length > days) {
      return list.sublist(list.length - days);
    }
    return list;
  }

  WearBarDailyMetricRow? metricForDay(String type, String dayKey) {
    for (final m in dailyMetrics) {
      if (m.metricType == type && !m.isDeleted && m.day == dayKey) {
        return m;
      }
    }
    return null;
  }

  WearBarDailyMetricRow? latestMetricOnOrBefore(String type, String dayKey) {
    final list = dailyMetrics
        .where(
          (m) =>
              m.metricType == type &&
              !m.isDeleted &&
              m.day.compareTo(dayKey) <= 0 &&
              m.primaryValue != null,
        )
        .toList();
    if (list.isEmpty) return null;
    list.sort((a, b) => a.day.compareTo(b.day));
    return list.last;
  }

  List<WearBarDailyMetricRow> trailingMetrics(
    String type,
    String endDayKey, {
    int days = 7,
  }) {
    final list = dailyMetrics
        .where(
          (m) =>
              m.metricType == type &&
              !m.isDeleted &&
              m.day.compareTo(endDayKey) <= 0,
        )
        .toList();
    list.sort((a, b) => a.day.compareTo(b.day));
    if (list.length > days) {
      return list.sublist(list.length - days);
    }
    return list;
  }

  WearBarDailySleep dailySleepForDay(String dayKey) {
    final matching = sleepRecords.where((s) => s.localDayKey == dayKey);
    return WearBarDailySleep.fromRecords(matching);
  }

  WearBarSleepSummary? sleepForDay(String dayKey) =>
      dailySleepForDay(dayKey).night;

  List<WearBarActivityRecord> activitiesOnOrBefore(
    String dayKey, {
    int limit = 4,
  }) {
    final list = activities.where((a) {
      final dt = a.startDateTime;
      if (dt == null) return false;
      return AppTimeFormats.date(dt).compareTo(dayKey) <= 0;
    }).toList();
    list.sort(
      (a, b) => (b.startTime ?? b.endTime ?? '').compareTo(
        a.startTime ?? a.endTime ?? '',
      ),
    );
    if (list.length > limit) {
      return list.sublist(0, limit);
    }
    return list;
  }

  /// 非破坏性合并历史区间数据（来自 `/api/wearbar/history` 或华为按月抓取）。
  WearBarHealthDataset mergeHistoryRange(Map<String, dynamic> history) {
    final sleepMap = <String, WearBarSleepSummary>{
      for (final s in sleepRecords) _sleepKey(s): s,
    };
    final rawSleeps = history['sleep_records'];
    if (rawSleeps is List) {
      for (final item in rawSleeps) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        if (JsonValueParser.toBool(m['is_deleted'])) continue;
        final s = WearBarSleepSummary.fromJson(m);
        final key = _sleepKey(s);
        if (key.isEmpty) continue;
        sleepMap[key] = s;
      }
    }
    final mergedSleeps = sleepMap.values.toList()
      ..sort(
        (a, b) => (a.startTime ?? a.endTime ?? '').compareTo(
          b.startTime ?? b.endTime ?? '',
        ),
      );

    final metricMap = <String, WearBarDailyMetricRow>{
      for (final m in dailyMetrics) '${m.metricType}|${m.day}': m,
    };
    final rawMetrics = history['daily_metrics'];
    if (rawMetrics is List) {
      for (final item in rawMetrics) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        final row = WearBarDailyMetricRow.fromJson(m);
        if (row.isDeleted || row.metricType.isEmpty || row.day.isEmpty) {
          continue;
        }
        final key = '${row.metricType}|${row.day}';
        final existing = metricMap[key];
        if (existing != null) {
          metricMap[key] = WearBarDailyMetricRow(
            metricType: row.metricType,
            day: row.day,
            avg: row.avg ?? existing.avg,
            max: row.max ?? existing.max,
            min: row.min ?? existing.min,
            count: row.count ?? existing.count,
            baselineMin: row.baselineMin ?? existing.baselineMin,
            baselineMax: row.baselineMax ?? existing.baselineMax,
          );
        } else {
          metricMap[key] = row;
        }
      }
    }
    final mergedMetrics = metricMap.values.toList()
      ..sort((a, b) {
        final cmp = a.metricType.compareTo(b.metricType);
        return cmp != 0 ? cmp : a.day.compareTo(b.day);
      });

    final actMap = <String, WearBarActivityRecord>{
      for (final a in activities) a.activityId: a,
    };
    final rawActs = history['activities'];
    if (rawActs is List) {
      for (final item in rawActs) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        if (JsonValueParser.toBool(m['is_deleted'])) continue;
        final act = WearBarActivityRecord.fromJson(m);
        if (act.activityId.isEmpty) continue;
        actMap[act.activityId] = act;
      }
    }
    final mergedActs = actMap.values.toList()
      ..sort(
        (a, b) => (b.startTime ?? b.endTime ?? '').compareTo(
          a.startTime ?? a.endTime ?? '',
        ),
      );

    return WearBarHealthDataset(
      syncTime: syncTime,
      sleepRecords: mergedSleeps,
      dailyMetrics: mergedMetrics,
      athleticPerformance: athleticPerformance,
      bodySnapshot: bodySnapshot,
      personalBests: personalBests,
      activities: mergedActs,
      lastSyncedAt: lastSyncedAt,
      fetchedMonths: fetchedMonths,
    );
  }

  /// 合并来自 `CDT-server` `POST /api/wearbar/sync` 的增量响应。
  WearBarHealthDataset mergeSyncDelta(Map<String, dynamic> response) {
    final nextSyncTime =
        JsonValueParser.toNullableInt(response['new_sync_time']) ?? syncTime;
    final nextSyncedAt = _optStr(response['synced_at']) ?? lastSyncedAt;

    // 1. Sleep records keyed by record_id or start_time
    final sleepMap = <String, WearBarSleepSummary>{
      for (final s in sleepRecords) _sleepKey(s): s,
    };
    final rawSleeps = response['server_sleep_records'];
    if (rawSleeps is List) {
      for (final item in rawSleeps) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        final isDeleted = JsonValueParser.toBool(m['is_deleted']);
        final s = WearBarSleepSummary.fromJson(m);
        final key = _sleepKey(s);
        if (isDeleted) {
          sleepMap.remove(key);
        } else {
          sleepMap[key] = s;
        }
      }
    }
    final mergedSleeps = sleepMap.values.toList()
      ..sort(
        (a, b) =>
            (a.startTime ?? a.endTime ?? '').compareTo(
              b.startTime ?? b.endTime ?? '',
            ),
      );

    // 2. Daily metrics keyed by metric_type + day
    final metricMap = <String, WearBarDailyMetricRow>{
      for (final m in dailyMetrics) '${m.metricType}|${m.day}': m,
    };
    final rawMetrics = response['server_daily_metrics'];
    if (rawMetrics is List) {
      for (final item in rawMetrics) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        final row = WearBarDailyMetricRow.fromJson(m);
        if (row.metricType.isEmpty || row.day.isEmpty) continue;
        final key = '${row.metricType}|${row.day}';
        if (row.isDeleted) {
          metricMap.remove(key);
        } else {
          metricMap[key] = row;
        }
      }
    }
    final mergedMetrics = metricMap.values.toList()
      ..sort((a, b) {
        final cmp = a.metricType.compareTo(b.metricType);
        return cmp != 0 ? cmp : a.day.compareTo(b.day);
      });

    // 3. Athletic performance singleton
    WearBarAthleticPerformance? nextPerf = athleticPerformance;
    final rawPerf = JsonValueParser.toMap(
      response['server_athletic_performance'],
    );
    if (rawPerf != null) {
      if (JsonValueParser.toBool(rawPerf['is_deleted'])) {
        nextPerf = null;
      } else {
        nextPerf = WearBarAthleticPerformance.fromJson(rawPerf);
      }
    }

    // 4. Body snapshot singleton
    WearBarBodySnapshot? nextBody = bodySnapshot;
    final rawBody = JsonValueParser.toMap(response['server_body_snapshot']);
    if (rawBody != null) {
      if (JsonValueParser.toBool(rawBody['is_deleted'])) {
        nextBody = null;
      } else {
        nextBody = WearBarBodySnapshot.fromJson(rawBody);
      }
    }

    // 5. Personal bests keyed by activity_type + name
    final pbMap = <String, WearBarPersonalBest>{
      for (final p in personalBests) p.key: p,
    };
    final rawPbs = response['server_personal_bests'];
    if (rawPbs is List) {
      for (final item in rawPbs) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        final pb = WearBarPersonalBest.fromJson(m);
        if (pb.name.isEmpty) continue;
        if (pb.isDeleted) {
          pbMap.remove(pb.key);
        } else {
          pbMap[pb.key] = pb;
        }
      }
    }
    final mergedPbs = pbMap.values.toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));

    // 6. Activities keyed by activity_id
    final actMap = <String, WearBarActivityRecord>{
      for (final a in activities) a.activityId: a,
    };
    final rawActs = response['server_activities'];
    if (rawActs is List) {
      for (final item in rawActs) {
        final m = JsonValueParser.toMap(item);
        if (m == null) continue;
        final act = WearBarActivityRecord.fromJson(m);
        if (act.activityId.isEmpty) continue;
        if (act.isDeleted) {
          actMap.remove(act.activityId);
        } else {
          actMap[act.activityId] = act;
        }
      }
    }
    final mergedActs = actMap.values.toList()
      ..sort(
        (a, b) => (b.startTime ?? b.endTime ?? '').compareTo(
          a.startTime ?? a.endTime ?? '',
        ),
      );

    return WearBarHealthDataset(
      syncTime: nextSyncTime,
      sleepRecords: mergedSleeps,
      dailyMetrics: mergedMetrics,
      athleticPerformance: nextPerf,
      bodySnapshot: nextBody,
      personalBests: mergedPbs,
      activities: mergedActs,
      lastSyncedAt: nextSyncedAt,
      fetchedMonths: fetchedMonths,
    );
  }

  /// 生成与 `GET /api/wearbar/status` 兼容的摘要对象，供专注 Tab 卡片同步展示。
  WearBarHealthStatus toStatus() {
    final rhr7 = metricsFor('resting_hr', days: 7);
    final hrv7 = metricsFor('hrv', days: 7);
    final load7 = metricsFor('training_load', days: 7);

    double? avgOf(List<WearBarDailyMetricRow> list) {
      final vals = list.map((e) => e.avg).whereType<double>().toList();
      if (vals.isEmpty) return null;
      return vals.reduce((a, b) => a + b) / vals.length;
    }

    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final recentActs = activities.where((a) {
      final dt = a.startDateTime;
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    final totalDist = recentActs.fold<double>(
      0,
      (sum, a) => sum + (a.distance ?? 0),
    );
    final totalActiveMs = recentActs.fold<int>(
      0,
      (sum, a) => sum + (a.activeTimeMs ?? 0),
    );
    final totalLoad = recentActs.fold<double>(
      0,
      (sum, a) => sum + (a.effectiveLoad ?? 0),
    );
    final totalCal = recentActs.fold<double>(
      0,
      (sum, a) => sum + (a.calories ?? 0),
    );

    return WearBarHealthStatus(
      lastSync: lastSyncedAt != null
          ? WearBarSyncInfo(syncedAt: lastSyncedAt)
          : null,
      latestSleep: latestSleep,
      restingHrLatest: rhr7.isNotEmpty ? rhr7.last.toPoint() : null,
      restingHr7dAvg: avgOf(rhr7),
      hrvLatest: hrv7.isNotEmpty ? hrv7.last.toPoint() : null,
      hrv7dAvg: avgOf(hrv7),
      trainingLoadLatest: load7.isNotEmpty ? load7.last.toPoint() : null,
      athleticPerformance: athleticPerformance,
      bodySnapshot: bodySnapshot,
      recent7dTraining: WearBarTrainingSummary(
        lookbackDays: 7,
        activityCount: recentActs.length,
        totalDistanceMeters: totalDist,
        totalActiveMinutes: totalActiveMs / 60000.0,
        totalTrainingLoad: totalLoad,
        totalCalories: totalCal,
      ),
    );
  }

  factory WearBarHealthDataset.fromJson(Map<String, dynamic> json) {
    final sleeps = <WearBarSleepSummary>[];
    if (json['sleep_records'] is List) {
      for (final e in json['sleep_records'] as List) {
        final m = JsonValueParser.toMap(e);
        if (m != null) sleeps.add(WearBarSleepSummary.fromJson(m));
      }
    }
    final metrics = <WearBarDailyMetricRow>[];
    if (json['daily_metrics'] is List) {
      for (final e in json['daily_metrics'] as List) {
        final m = JsonValueParser.toMap(e);
        if (m != null) metrics.add(WearBarDailyMetricRow.fromJson(m));
      }
    }
    final pbs = <WearBarPersonalBest>[];
    if (json['personal_bests'] is List) {
      for (final e in json['personal_bests'] as List) {
        final m = JsonValueParser.toMap(e);
        if (m != null) pbs.add(WearBarPersonalBest.fromJson(m));
      }
    }
    final acts = <WearBarActivityRecord>[];
    if (json['activities'] is List) {
      for (final e in json['activities'] as List) {
        final m = JsonValueParser.toMap(e);
        if (m != null) acts.add(WearBarActivityRecord.fromJson(m));
      }
    }
    final fetchedMonths = <String>{};
    if (json['fetched_months'] is List) {
      for (final e in json['fetched_months'] as List) {
        final s = e?.toString().trim();
        if (s != null && s.isNotEmpty) fetchedMonths.add(s);
      }
    }
    final perfMap = JsonValueParser.toMap(json['athletic_performance']);
    final bodyMap = JsonValueParser.toMap(json['body_snapshot']);
    return WearBarHealthDataset(
      syncTime: JsonValueParser.toInt(json['sync_time']),
      sleepRecords: sleeps,
      dailyMetrics: metrics,
      athleticPerformance: perfMap != null
          ? WearBarAthleticPerformance.fromJson(perfMap)
          : null,
      bodySnapshot: bodyMap != null
          ? WearBarBodySnapshot.fromJson(bodyMap)
          : null,
      personalBests: pbs,
      activities: acts,
      lastSyncedAt: _optStr(json['last_synced_at']),
      fetchedMonths: fetchedMonths,
    );
  }

  Map<String, dynamic> toJson() => {
    'sync_time': syncTime,
    'sleep_records': sleepRecords.map((e) => e.toJson()).toList(),
    'daily_metrics': dailyMetrics.map((e) => e.toJson()).toList(),
    'athletic_performance': athleticPerformance?.toJson(),
    'body_snapshot': bodySnapshot?.toJson(),
    'personal_bests': personalBests.map((e) => e.toJson()).toList(),
    'activities': activities.map((e) => e.toJson()).toList(),
    'last_synced_at': lastSyncedAt,
    'fetched_months': fetchedMonths.toList()..sort(),
  };

  static String _sleepKey(WearBarSleepSummary s) =>
      s.recordId ?? s.startTime ?? s.endTime ?? '';
}

String? _optStr(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

String _paceZoneLabel(String key) {
  switch (key.toLowerCase()) {
    case 'easy':
    case 'romp':
    case 'zone1':
    case '1':
      return '轻松跑';
    case 'marathon':
    case 'zone2':
    case '2':
      return '马拉松配速';
    case 'threshold':
    case 'lactate':
    case 'lacticacid':
    case 'zone3':
    case '3':
      return '乳酸阈值配速';
    case 'anaerobic':
    case 'interval':
    case 'zone4':
    case '4':
      return '无氧配速';
    case 'sprint':
    case 'maxoxygen':
    case 'zone5':
    case '5':
      return '高强度间歇';
    default:
      return key;
  }
}
