import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';

/// 对应 CDT-server `GET /api/wearbar/status` 返回的云端华为健康摘要。
class WearBarHealthStatus {
  final String? date;
  final String? timezone;
  final WearBarSyncInfo? lastSync;
  final WearBarSleepSummary? latestSleep;
  final WearBarDailyMetricPoint? restingHrLatest;
  final double? restingHr7dAvg;
  final WearBarDailyMetricPoint? hrvLatest;
  final double? hrv7dAvg;
  final WearBarDailyMetricPoint? trainingLoadLatest;
  final WearBarAthleticPerformance? athleticPerformance;
  final WearBarBodySnapshot? bodySnapshot;
  final WearBarTrainingSummary? recent7dTraining;

  const WearBarHealthStatus({
    this.date,
    this.timezone,
    this.lastSync,
    this.latestSleep,
    this.restingHrLatest,
    this.restingHr7dAvg,
    this.hrvLatest,
    this.hrv7dAvg,
    this.trainingLoadLatest,
    this.athleticPerformance,
    this.bodySnapshot,
    this.recent7dTraining,
  });

  /// 仅当云端确实存在华为健康数据或同步记录时才为 true。
  bool get hasData =>
      lastSync != null ||
      latestSleep != null ||
      restingHrLatest != null ||
      hrvLatest != null ||
      trainingLoadLatest != null ||
      athleticPerformance != null ||
      bodySnapshot != null ||
      (recent7dTraining?.activityCount ?? 0) > 0;

  factory WearBarHealthStatus.fromJson(Map<String, dynamic> json) {
    final lastSyncMap = JsonValueParser.toMap(json['last_sync']);
    final sleepMap = JsonValueParser.toMap(json['latest_sleep']);
    final rhrMap = JsonValueParser.toMap(json['resting_heart_rate']);
    final hrvMap = JsonValueParser.toMap(json['hrv']);
    final loadMap = JsonValueParser.toMap(json['training_load_latest']);
    final perfMap = JsonValueParser.toMap(json['athletic_performance']);
    final bodyMap = JsonValueParser.toMap(json['body_snapshot']);
    final recent7dMap = JsonValueParser.toMap(json['recent_7d_training']);

    return WearBarHealthStatus(
      date: _nullableString(json['date']),
      timezone: _nullableString(json['timezone']),
      lastSync: lastSyncMap != null
          ? WearBarSyncInfo.fromJson(lastSyncMap)
          : null,
      latestSleep: sleepMap != null
          ? WearBarSleepSummary.fromJson(sleepMap)
          : null,
      restingHrLatest: rhrMap != null
          ? _parseMetricPoint(rhrMap['latest'])
          : null,
      restingHr7dAvg: rhrMap != null
          ? JsonValueParser.toNullableDouble(rhrMap['seven_day_avg'])
          : null,
      hrvLatest: hrvMap != null ? _parseMetricPoint(hrvMap['latest']) : null,
      hrv7dAvg: hrvMap != null
          ? JsonValueParser.toNullableDouble(hrvMap['seven_day_avg'])
          : null,
      trainingLoadLatest: loadMap != null
          ? WearBarDailyMetricPoint.fromJson(loadMap)
          : null,
      athleticPerformance: perfMap != null
          ? WearBarAthleticPerformance.fromJson(perfMap)
          : null,
      bodySnapshot: bodyMap != null
          ? WearBarBodySnapshot.fromJson(bodyMap)
          : null,
      recent7dTraining: recent7dMap != null
          ? WearBarTrainingSummary.fromJson(recent7dMap)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'date': date,
    'timezone': timezone,
    'last_sync': lastSync?.toJson(),
    'latest_sleep': latestSleep?.toJson(),
    'resting_heart_rate': {
      'latest': restingHrLatest?.toJson(),
      'seven_day_avg': restingHr7dAvg,
    },
    'hrv': {
      'latest': hrvLatest?.toJson(),
      'seven_day_avg': hrv7dAvg,
    },
    'training_load_latest': trainingLoadLatest?.toJson(),
    'athletic_performance': athleticPerformance?.toJson(),
    'body_snapshot': bodySnapshot?.toJson(),
    'recent_7d_training': recent7dTraining?.toJson(),
  };

  static WearBarDailyMetricPoint? _parseMetricPoint(dynamic raw) {
    final map = JsonValueParser.toMap(raw);
    return map != null ? WearBarDailyMetricPoint.fromJson(map) : null;
  }
}

class WearBarSyncInfo {
  final String? syncedAt;
  final String? sourceDevice;
  final String? timezone;

  const WearBarSyncInfo({this.syncedAt, this.sourceDevice, this.timezone});

  DateTime? get syncedAtDateTime =>
      syncedAt != null ? JsonValueParser.localDateTime(syncedAt) : null;

  factory WearBarSyncInfo.fromJson(Map<String, dynamic> json) =>
      WearBarSyncInfo(
        syncedAt: _nullableString(json['synced_at']),
        sourceDevice:
            _nullableString(json['source_device']) ??
            _nullableString(json['device_id']),
        timezone: _nullableString(json['timezone']),
      );

  Map<String, dynamic> toJson() => {
    'synced_at': syncedAt,
    'source_device': sourceDevice,
    'timezone': timezone,
  };
}

class WearBarSleepSummary {
  final String? recordId;
  final String? startTime;
  final String? endTime;
  final String? fallAsleepTime;
  final String? wakeUpTime;
  final int? totalSleepMinutes;
  final int? deepSleepMinutes;
  final int? lightSleepMinutes;
  final int? dreamSleepMinutes;
  final int? awakeMinutes;
  final int? sleepScore;
  final int? sleepEfficiencyPercent;
  final int? sleepLatencyMinutes;
  final int? wakeupCount;
  final bool isNap;
  final bool hasMainStages;

  const WearBarSleepSummary({
    this.recordId,
    this.startTime,
    this.endTime,
    this.fallAsleepTime,
    this.wakeUpTime,
    this.totalSleepMinutes,
    this.deepSleepMinutes,
    this.lightSleepMinutes,
    this.dreamSleepMinutes,
    this.awakeMinutes,
    this.sleepScore,
    this.sleepEfficiencyPercent,
    this.sleepLatencyMinutes,
    this.wakeupCount,
    this.isNap = false,
    this.hasMainStages = false,
  });

  int get stageSumMinutes =>
      (deepSleepMinutes ?? 0) +
      (lightSleepMinutes ?? 0) +
      (dreamSleepMinutes ?? 0);

  bool get isMainSleep =>
      !isNap &&
      (sleepScore != null ||
          deepSleepMinutes != null ||
          lightSleepMinutes != null ||
          dreamSleepMinutes != null ||
          hasMainStages);

  String? get localDayKey {
    final dt = JsonValueParser.localDateTime(wakeUpTime ?? endTime ?? startTime);
    return dt != null ? AppTimeFormats.date(dt) : null;
  }

  factory WearBarSleepSummary.fromJson(Map<String, dynamic> json) {
    final rawFragments = json['fragments'];
    var allNapFragments = false;
    var hasMainStageFragments = false;
    if (rawFragments is List && rawFragments.isNotEmpty) {
      final states = <int>[];
      for (final entry in rawFragments) {
        final map = JsonValueParser.toMap(entry);
        final state = JsonValueParser.toNullableInt(map?['state']);
        if (state != null) states.add(state);
      }
      if (states.isNotEmpty) {
        allNapFragments = states.every((s) => s == 5);
        hasMainStageFragments = states.any((s) => s >= 1 && s <= 3);
      }
    }

    return WearBarSleepSummary(
      recordId: _nullableString(json['record_id']),
      startTime: _nullableString(json['start_time']),
      endTime: _nullableString(json['end_time']),
      fallAsleepTime: _nullableString(json['fall_asleep_time']),
      wakeUpTime: _nullableString(json['wakeup_time']),
      totalSleepMinutes: JsonValueParser.toNullableInt(
        json['total_sleep_minutes'],
      ),
      deepSleepMinutes: JsonValueParser.toNullableInt(
        json['deep_sleep_minutes'],
      ),
      lightSleepMinutes: JsonValueParser.toNullableInt(
        json['light_sleep_minutes'],
      ),
      dreamSleepMinutes: JsonValueParser.toNullableInt(
        json['dream_sleep_minutes'],
      ),
      awakeMinutes: JsonValueParser.toNullableInt(json['awake_minutes']),
      sleepScore: JsonValueParser.toNullableInt(json['sleep_score']),
      sleepEfficiencyPercent: JsonValueParser.toNullableInt(
        json['sleep_efficiency_percent'],
      ),
      sleepLatencyMinutes: JsonValueParser.toNullableInt(
        json['sleep_latency_minutes'],
      ),
      wakeupCount: JsonValueParser.toNullableInt(json['wakeup_count']),
      isNap: JsonValueParser.toBool(json['is_nap']) || allNapFragments,
      hasMainStages:
          JsonValueParser.toBool(json['has_main_stages']) ||
          hasMainStageFragments,
    );
  }

  Map<String, dynamic> toJson() => {
    'record_id': recordId,
    'start_time': startTime,
    'end_time': endTime,
    'fall_asleep_time': fallAsleepTime,
    'wakeup_time': wakeUpTime,
    'total_sleep_minutes': totalSleepMinutes,
    'deep_sleep_minutes': deepSleepMinutes,
    'light_sleep_minutes': lightSleepMinutes,
    'dream_sleep_minutes': dreamSleepMinutes,
    'awake_minutes': awakeMinutes,
    'sleep_score': sleepScore,
    'sleep_efficiency_percent': sleepEfficiencyPercent,
    'sleep_latency_minutes': sleepLatencyMinutes,
    'wakeup_count': wakeupCount,
    'is_nap': isNap ? 1 : 0,
    if (hasMainStages) 'has_main_stages': 1,
  };
}

class WearBarDailyMetricPoint {
  final String? day;
  final double? avg;
  final double? max;
  final double? min;
  final int? count;
  final double? baselineMin;
  final double? baselineMax;

  const WearBarDailyMetricPoint({
    this.day,
    this.avg,
    this.max,
    this.min,
    this.count,
    this.baselineMin,
    this.baselineMax,
  });

  bool get hasBaseline => baselineMin != null && baselineMax != null;

  factory WearBarDailyMetricPoint.fromJson(Map<String, dynamic> json) {
    final stats = JsonValueParser.toMap(json['stats']) ?? json;
    final baseline = JsonValueParser.toMap(json['baseline']);
    return WearBarDailyMetricPoint(
      day: _nullableString(json['day']),
      avg: JsonValueParser.toNullableDouble(stats['avg']),
      max: JsonValueParser.toNullableDouble(stats['max']),
      min: JsonValueParser.toNullableDouble(stats['min']),
      count: JsonValueParser.toNullableInt(stats['count']),
      baselineMin: baseline != null
          ? JsonValueParser.toNullableDouble(baseline['min'])
          : JsonValueParser.toNullableDouble(json['baseline_min']),
      baselineMax: baseline != null
          ? JsonValueParser.toNullableDouble(baseline['max'])
          : JsonValueParser.toNullableDouble(json['baseline_max']),
    );
  }

  Map<String, dynamic> toJson() => {
    'day': day,
    'stats': {'avg': avg, 'max': max, 'min': min, 'count': count},
    if (baselineMin != null || baselineMax != null)
      'baseline': {'min': baselineMin, 'max': baselineMax},
  };
}

class WearBarAthleticPerformance {
  final double? runningAbility;
  final double? condition;
  final double? fitness;
  final double? fatigue;
  final double? ranking;
  final Map<String, dynamic> predictedTimes;
  final String? recordedAt;

  const WearBarAthleticPerformance({
    this.runningAbility,
    this.condition,
    this.fitness,
    this.fatigue,
    this.ranking,
    this.predictedTimes = const {},
    this.recordedAt,
  });

  factory WearBarAthleticPerformance.fromJson(Map<String, dynamic> json) {
    final predicted = JsonValueParser.toMap(json['predicted_times']);
    return WearBarAthleticPerformance(
      runningAbility: JsonValueParser.toNullableDouble(json['running_ability']),
      condition: JsonValueParser.toNullableDouble(json['condition']),
      fitness: JsonValueParser.toNullableDouble(json['fitness']),
      fatigue: JsonValueParser.toNullableDouble(json['fatigue']),
      ranking: JsonValueParser.toNullableDouble(json['ranking']),
      predictedTimes: predicted ?? const {},
      recordedAt: _nullableString(json['recorded_at']),
    );
  }

  Map<String, dynamic> toJson() => {
    'running_ability': runningAbility,
    'condition': condition,
    'fitness': fitness,
    'fatigue': fatigue,
    'ranking': ranking,
    'predicted_times': predictedTimes,
    'recorded_at': recordedAt,
  };
}

class WearBarBodySnapshot {
  final int? vo2Max;
  final String? vo2MaxTime;
  final double? bodyWeightKg;
  final double? bmi;
  final String? weightTime;
  final Map<String, dynamic>? heartRateZones;

  const WearBarBodySnapshot({
    this.vo2Max,
    this.vo2MaxTime,
    this.bodyWeightKg,
    this.bmi,
    this.weightTime,
    this.heartRateZones,
  });

  factory WearBarBodySnapshot.fromJson(Map<String, dynamic> json) =>
      WearBarBodySnapshot(
        vo2Max: JsonValueParser.toNullableInt(json['vo2_max']),
        vo2MaxTime: _nullableString(json['vo2_max_time']),
        bodyWeightKg: JsonValueParser.toNullableDouble(json['body_weight_kg']),
        bmi: JsonValueParser.toNullableDouble(json['bmi']),
        weightTime: _nullableString(json['weight_time']),
        heartRateZones: JsonValueParser.toMap(json['heart_rate_zones']),
      );

  Map<String, dynamic> toJson() => {
    'vo2_max': vo2Max,
    'vo2_max_time': vo2MaxTime,
    'body_weight_kg': bodyWeightKg,
    'bmi': bmi,
    'weight_time': weightTime,
    'heart_rate_zones': heartRateZones,
  };
}

class WearBarTrainingSummary {
  final int lookbackDays;
  final int activityCount;
  final double totalDistanceMeters;
  final double totalActiveMinutes;
  final double totalTrainingLoad;
  final double? avgPaceSecPerKm;
  final double totalCalories;
  final int totalSteps;
  final double totalAscentMeters;
  final double? averageHeartRate;
  final double? maxHeartRate;

  const WearBarTrainingSummary({
    this.lookbackDays = 7,
    this.activityCount = 0,
    this.totalDistanceMeters = 0,
    this.totalActiveMinutes = 0,
    this.totalTrainingLoad = 0,
    this.avgPaceSecPerKm,
    this.totalCalories = 0,
    this.totalSteps = 0,
    this.totalAscentMeters = 0,
    this.averageHeartRate,
    this.maxHeartRate,
  });

  double get totalDistanceKm => totalDistanceMeters / 1000.0;

  factory WearBarTrainingSummary.fromJson(Map<String, dynamic> json) =>
      WearBarTrainingSummary(
        lookbackDays: JsonValueParser.toInt(json['lookback_days'], fallback: 7),
        activityCount: JsonValueParser.toInt(json['activity_count']),
        totalDistanceMeters: JsonValueParser.toDouble(
          json['total_distance_meters'],
        ),
        totalActiveMinutes: JsonValueParser.toDouble(
          json['total_active_minutes'],
        ),
        totalTrainingLoad: JsonValueParser.toDouble(
          json['total_training_load'],
        ),
        avgPaceSecPerKm: JsonValueParser.toNullableDouble(
          json['avg_pace_sec_per_km'],
        ),
        totalCalories: JsonValueParser.toDouble(json['total_calories']),
        totalSteps: JsonValueParser.toInt(json['total_steps']),
        totalAscentMeters: JsonValueParser.toDouble(
          json['total_ascent_meters'],
        ),
        averageHeartRate: JsonValueParser.toNullableDouble(
          json['average_heart_rate'],
        ),
        maxHeartRate: JsonValueParser.toNullableDouble(json['max_heart_rate']),
      );

  Map<String, dynamic> toJson() => {
    'lookback_days': lookbackDays,
    'activity_count': activityCount,
    'total_distance_meters': totalDistanceMeters,
    'total_active_minutes': totalActiveMinutes,
    'total_training_load': totalTrainingLoad,
    'avg_pace_sec_per_km': avgPaceSecPerKm,
    'total_calories': totalCalories,
    'total_steps': totalSteps,
    'total_ascent_meters': totalAscentMeters,
    'average_heart_rate': averageHeartRate,
    'max_heart_rate': maxHeartRate,
  };
}

String? _nullableString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
