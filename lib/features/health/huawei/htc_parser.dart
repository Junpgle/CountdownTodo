import 'dart:convert';

import '../../../utils/json_value_parser.dart';

/// 华为训练营（HTC）API 响应解析器。
///
/// 直接输出与 CDT-server `POST /api/wearbar/sync` 兼容的 JSON `Map` 结构，
/// 避免多余的中间模型转换。逻辑严格对齐 WearBar `HTCParser.swift`。
abstract final class HtcParser {
  static const String vo2MaxDataType = 'com.huawei.vo2max';
  static const String bodyWeightDataType =
      'com.huawei.instantaneous.body_weight';

  static final RegExp _eightDigits = RegExp(r'^\d{8}$');

  // ── 睡眠记录 ──────────────────────────────────────────────────────────────

  static List<Map<String, dynamic>> parseSleepRecords(dynamic raw) {
    final List<dynamic> items;
    if (raw is Map && raw['healthRecords'] is List) {
      items = raw['healthRecords'] as List;
    } else if (raw is List) {
      items = raw;
    } else {
      return const [];
    }

    final records = <Map<String, dynamic>>[];
    for (final entry in items) {
      final item = JsonValueParser.toMap(entry);
      if (item == null) continue;
      final values = _valueMap(item['value']);
      final fragments = _parseSleepFragments(item['subData']);
      final recordId = _optStr(item['id']);
      final startTime = _nsToIso(item['startTime']);
      final endTime = _nsToIso(item['endTime']);
      if (recordId == null && startTime == null && endTime == null) continue;

      final isNap =
          fragments.isNotEmpty && fragments.every((f) => f['state'] == 5);

      records.add({
        'record_id': ?recordId,
        'start_time': startTime,
        'end_time': endTime,
        'go_bed_time': _msToIso(values['go_bed_time']),
        'fall_asleep_time': _msToIso(values['fall_asleep_time']),
        'wakeup_time': _msToIso(values['wakeup_time']),
        'light_sleep_minutes': _asInt(values['light_sleep_time']),
        'deep_sleep_minutes': _asInt(values['deep_sleep_time']),
        'dream_sleep_minutes': _asInt(values['dream_time']),
        'awake_minutes': _asInt(values['awake_time']),
        'total_sleep_minutes': _asInt(values['all_sleep_time']),
        'sleep_score': _asInt(values['sleep_score']),
        'sleep_efficiency_percent': _asInt(values['sleep_efficiency']),
        'sleep_latency_minutes': _asInt(values['sleep_latency']),
        'wakeup_count': _asInt(values['wakeup_count']),
        'is_nap': isNap,
        if (fragments.isNotEmpty) 'fragments': fragments,
      });
    }

    records.sort(
      (a, b) => ((a['start_time'] ?? '') as String).compareTo(
        (b['start_time'] ?? '') as String,
      ),
    );
    return records;
  }

  static List<Map<String, dynamic>> _parseSleepFragments(dynamic rawSubData) {
    final subData = JsonValueParser.toMap(rawSubData);
    final fragContainer = JsonValueParser.toMap(
      subData?['com.huawei.continuous.sleep.fragment'],
    );
    final points = fragContainer?['samplePoints'];
    if (points is! List) return const [];

    final fragments = <Map<String, dynamic>>[];
    for (final entry in points) {
      final pt = JsonValueParser.toMap(entry);
      if (pt == null) continue;
      final startNs = _asInt(pt['startTime']);
      final endNs = _asInt(pt['endTime']);
      if (startNs == null || endNs == null || endNs <= startNs) continue;
      final startIso = _nsToIso(startNs);
      final endIso = _nsToIso(endNs);
      if (startIso == null || endIso == null) continue;
      final values = _valueMap(pt['value']);
      final state = _asInt(values['sleep_state']);
      if (state == null) continue;
      fragments.add({
        'start_time': startIso,
        'end_time': endIso,
        'state': state,
      });
    }

    fragments.sort(
      (a, b) => ((a['start_time'] ?? '') as String).compareTo(
        (b['start_time'] ?? '') as String,
      ),
    );
    return fragments;
  }

  // ── 每日统计指标（静息心率、负荷、跑力、训练指数等）────────────────────────

  static List<Map<String, dynamic>> parseDailyMetricRows(
    dynamic raw, {
    required String metricType,
    String? defaultFieldName,
  }) {
    final dict = JsonValueParser.toMap(raw);
    if (dict == null) return const [];

    var resolvedField = defaultFieldName;
    if (dict['results'] is List) {
      final results = dict['results'] as List;
      Map<String, dynamic>? match;
      for (final r in results) {
        final m = JsonValueParser.toMap(r);
        if (m == null) continue;
        if (defaultFieldName == null ||
            _optStr(m['fieldName']) == defaultFieldName) {
          match = m;
          break;
        }
      }
      match ??= results.isNotEmpty ? JsonValueParser.toMap(results.first) : null;
      final sf = _optStr(match?['fieldName']);
      if (sf != null) resolvedField = sf;
    }

    final pending = <Map<String, dynamic>>[];
    if (dict['groupResults'] is List) {
      for (final g in dict['groupResults'] as List) {
        final group = JsonValueParser.toMap(g);
        if (group == null || group['groupStatistics'] is! List) continue;
        for (final e in group['groupStatistics'] as List) {
          final entry = JsonValueParser.toMap(e);
          if (entry == null) continue;
          final entryField = _optStr(entry['fieldName']);
          if (resolvedField != null &&
              entryField != null &&
              entryField != resolvedField) {
            continue;
          }
          final day = formatDay(entry['startDay']);
          if (day == null) continue;
          final stats = JsonValueParser.toMap(entry['statistics']);
          pending.add({
            'metric_type': metricType,
            'day': day,
            'field_name': entryField ?? resolvedField ?? metricType,
            'avg': _asDouble(stats?['avg']),
            'max': _asDouble(stats?['max']),
            'min': _asDouble(stats?['min']),
            'count': _asInt(stats?['count']),
          });
        }
      }
    }

    pending.sort(
      (a, b) => (a['day'] as String).compareTo(b['day'] as String),
    );
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final row in pending) {
      final day = row['day'] as String;
      if (seen.add(day)) out.add(row);
    }
    return out;
  }

  /// 解析 HRV 日均值，并合并 `minHrvBaseline` / `maxHrvBaseline`。
  static List<Map<String, dynamic>> parseHrvRowsWithBaseline(dynamic raw) {
    final base = parseDailyMetricRows(
      raw,
      metricType: 'hrv',
      defaultFieldName: 'avgHrv',
    );
    final dict = JsonValueParser.toMap(raw);
    if (dict == null || dict['groupResults'] is! List) return base;

    final minMap = <String, double>{};
    final maxMap = <String, double>{};
    for (final g in dict['groupResults'] as List) {
      final group = JsonValueParser.toMap(g);
      if (group == null || group['groupStatistics'] is! List) continue;
      for (final e in group['groupStatistics'] as List) {
        final entry = JsonValueParser.toMap(e);
        if (entry == null) continue;
        final fieldName = _optStr(entry['fieldName']);
        final day = formatDay(entry['startDay']);
        final stats = JsonValueParser.toMap(entry['statistics']);
        if (fieldName == null || day == null || stats == null) continue;
        if (fieldName == 'minHrvBaseline') {
          final v = _asDouble(stats['min'] ?? stats['avg']);
          if (v != null) minMap[day] = v;
        } else if (fieldName == 'maxHrvBaseline') {
          final v = _asDouble(stats['max'] ?? stats['avg']);
          if (v != null) maxMap[day] = v;
        }
      }
    }

    return base.map((row) {
      final day = row['day'] as String;
      return {
        ...row,
        if (minMap.containsKey(day)) 'baseline_min': minMap[day],
        if (maxMap.containsKey(day)) 'baseline_max': maxMap[day],
      };
    }).toList();
  }

  // ── VO2Max / 体重 / 心率区间 ─────────────────────────────────────────────

  static ({int? vo2Max, String? time}) parseLatestVO2Max(dynamic raw) {
    final dict = JsonValueParser.toMap(raw);
    final samplePoints = JsonValueParser.toMap(dict?['samplePoints']);
    final point = JsonValueParser.toMap(samplePoints?[vo2MaxDataType]);
    if (point == null) return (vo2Max: null, time: null);
    final values = _valueMap(point['value']);
    return (
      vo2Max: _asInt(values['vo2max']),
      time: _nsToIso(point['startTime'] ?? point['endTime']),
    );
  }

  static ({double? weightKg, double? bmi, String? time}) parseLatestBodyWeight(
    dynamic raw,
  ) {
    final dict = JsonValueParser.toMap(raw);
    final samplePoints = JsonValueParser.toMap(dict?['samplePoints']);
    final point = JsonValueParser.toMap(samplePoints?[bodyWeightDataType]);
    if (point == null) return (weightKg: null, bmi: null, time: null);
    final values = _valueMap(point['value']);
    return (
      weightKg: _asDouble(values['body_weight']),
      bmi: _asDouble(values['bmi']),
      time: _nsToIso(point['startTime'] ?? point['endTime']),
    );
  }

  static Map<String, dynamic>? parseHeartRateZones(dynamic raw) {
    final dict = JsonValueParser.toMap(raw);
    final configs = dict?['sampleConfigs'];
    if (configs is! List || configs.isEmpty) return null;
    final first = JsonValueParser.toMap(configs.first);
    final configStr = _optStr(first?['configData']);
    if (configStr == null) return null;

    Map<String, dynamic>? parsed;
    try {
      final decoded = jsonDecode(configStr);
      parsed = JsonValueParser.toMap(decoded);
    } catch (_) {
      return null;
    }
    if (parsed == null) return null;

    final section =
        JsonValueParser.toMap(parsed['mOtherHeartRateData']) ??
        JsonValueParser.toMap(parsed['mStandingPostureHeartRateData']) ??
        parsed;

    final warmUp = _asInt(section['mWarmUpThreshold']);
    final fatBurn = _asInt(section['mFatBurnThreshold']);
    final aerobic = _asInt(
      section['mAerobicBaseThreshold'] ?? section['mAerobicThreshold'],
    );
    final anaerobic = _asInt(
      section['mAnaerobicBaseThreshold'] ?? section['mAnaerobicThreshold'],
    );
    final maxHr = _asInt(section['mMaxThreshold']);

    final extremeCandidates = <int>[
      ?_asInt(section['mAnaerobicAdvanceThreshold']),
      ?_asInt(section['mLacticAcidThreshold']),
      ?_asInt(section['mAnaerobicThreshold']),
    ].where((v) => anaerobic == null || v > anaerobic).toList();
    extremeCandidates.sort();
    final extreme = extremeCandidates.isNotEmpty
        ? extremeCandidates.first
        : null;

    return {
      'warm_up': warmUp,
      'fat_burn': fatBurn,
      'aerobic': aerobic,
      'anaerobic': anaerobic,
      'extreme': extreme,
      'max_hr': maxHr,
      'rest_hr': _asInt(section['mRestHeartRate']),
    };
  }

  // ── 运动表现 & 个人最佳 ───────────────────────────────────────────────────

  static Map<String, dynamic>? parseAthleticPerformance(
    dynamic raw, {
    DateTime? recordedAt,
  }) {
    final dict = JsonValueParser.toMap(raw);
    if (dict == null) return null;

    final predicted = <String, double>{};
    final rawPred = JsonValueParser.toMap(dict['predictedTimes']);
    if (rawPred != null) {
      for (final entry in rawPred.entries) {
        final d = _asDouble(entry.value);
        if (d != null) predicted[entry.key] = d;
      }
    }

    return {
      'running_ability': _asDouble(dict['runningAbility']),
      'condition': _asDouble(dict['condition']),
      'fitness': _asDouble(dict['fitness']),
      'fatigue': _asDouble(dict['fatigue']),
      'ranking': _asDouble(dict['ranking']),
      'predicted_times': predicted,
      'recorded_at': (recordedAt ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  static List<Map<String, dynamic>> parsePersonalBests(
    dynamic raw, {
    String activityType = 'running',
  }) {
    final dict = JsonValueParser.toMap(raw);
    final reports = dict?['sportReports'];
    if (reports is! List) return const [];

    Map<String, dynamic>? report;
    for (final r in reports) {
      final m = JsonValueParser.toMap(r);
      if (m != null && _optStr(m['activityType']) == activityType) {
        report = m;
        break;
      }
    }
    final entries = report?['personalBest'];
    if (entries is! List) return const [];

    final out = <Map<String, dynamic>>[];
    for (final e in entries) {
      final entry = JsonValueParser.toMap(e);
      if (entry == null) continue;
      final name = _optStr(entry['name']);
      if (name == null) continue;
      out.add({
        'activity_type': activityType,
        'name': name,
        'value': _asDouble(entry['value']),
        'start_time': _msToIso(entry['startTime']),
        'end_time': _msToIso(entry['endTime']),
      });
    }
    return out;
  }

  // ── 运动记录 ──────────────────────────────────────────────────────────────

  static List<Map<String, dynamic>> parseActivityRecords(dynamic raw) {
    final List<dynamic> items;
    if (raw is Map) {
      if (raw['activityRecord'] is List) {
        items = raw['activityRecord'] as List;
      } else if (raw['activityRecords'] is List) {
        items = raw['activityRecords'] as List;
      } else if (raw['records'] is List) {
        items = raw['records'] as List;
      } else {
        return const [];
      }
    } else if (raw is List) {
      items = raw;
    } else {
      return const [];
    }

    final out = <Map<String, dynamic>>[];
    for (final entry in items) {
      final map = JsonValueParser.toMap(entry);
      if (map == null) continue;
      final parsed = _parseSingleActivity(map);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  static Map<String, dynamic>? _parseSingleActivity(Map<String, dynamic> raw) {
    final activityId = _optStr(raw['activityId']) ?? _optStr(raw['id']);
    if (activityId == null) return null;

    final activitySummary =
        JsonValueParser.toMap(raw['activitySummary']) ?? const {};
    final summaryMap = _parseDataSummary(
      activitySummary['dataSummary'] ?? raw['dataSummary'],
    );
    final perf =
        JsonValueParser.toMap(activitySummary['performanceSummary']) ??
        JsonValueParser.toMap(raw['performanceSummary']) ??
        const {};
    final paceSummary =
        JsonValueParser.toMap(activitySummary['paceSummary']) ?? const {};

    final hr =
        summaryMap['com.huawei.continuous.heart_rate.statistics'] ?? const {};
    final avgHr = _findDouble(hr, [
      'averageHeartRate',
      'avgHeartRate',
      'average',
      'avg',
      'mean',
    ]);
    final maxHr = _findDouble(hr, ['maxHeartRate', 'max']);
    final minHr = _findDouble(hr, ['minHeartRate', 'min']);

    final dist = summaryMap['com.huawei.continuous.distance.total'] ?? const {};
    final distance = _findDouble(dist, [
      'distance',
      'totalDistance',
      'value',
      'sum',
    ]);

    final speed =
        summaryMap['com.huawei.continuous.speed.statistics'] ?? const {};
    final avgSpeed = _findDouble(speed, [
      'averageSpeed',
      'avgSpeed',
      'average',
      'avg',
    ]);
    final maxSpeed = _findDouble(speed, ['maxSpeed', 'max']);

    final cal =
        summaryMap['com.huawei.continuous.calories.burnt.total'] ?? const {};
    final calories = _findDouble(cal, [
      'calories_total',
      'caloriesTotal',
      'totalCalories',
    ]);

    final alt =
        summaryMap['com.huawei.continuous.altitude.statistics'] ?? const {};
    final ascent = _findDouble(alt, ['ascent_total', 'ascentTotal']);
    final descent = _findDouble(alt, ['descent_total', 'descentTotal']);

    final stepsStat =
        summaryMap['com.huawei.continuous.steps.total'] ?? const {};
    final steps = _findInt(stepsStat, ['steps', 'stepCount', 'totalSteps']);

    final authAvgPace = _asDouble(paceSummary['avgPace']);
    final authBestPace = _asDouble(paceSummary['bestPace']);
    final avgPace = (authAvgPace != null && authAvgPace > 0)
        ? authAvgPace
        : (avgSpeed != null && avgSpeed > 0 ? 1000.0 / avgSpeed : null);
    final bestPace = (authBestPace != null && authBestPace > 0)
        ? authBestPace
        : (maxSpeed != null && maxSpeed > 0 ? 1000.0 / maxSpeed : null);

    final paceMap = <String, double>{};
    final rawPaceMap = JsonValueParser.toMap(paceSummary['paceMap']);
    if (rawPaceMap != null) {
      for (final entry in rawPaceMap.entries) {
        final d = _asDouble(entry.value);
        if (d != null && d > 0) paceMap[entry.key] = d;
      }
    }

    final paceZones = <String, double>{};
    final rawZones = JsonValueParser.toMap(perf['paceZoneStatistics']);
    if (rawZones != null) {
      for (final entry in rawZones.entries) {
        final d = _asDouble(entry.value);
        if (d != null && d >= 0) paceZones[entry.key] = d;
      }
    }

    return {
      'activity_id': activityId,
      'start_time': _msToIso(raw['startTime']),
      'end_time': _msToIso(raw['endTime']),
      'activity_type': _asInt(raw['activityType'] ?? raw['type']),
      'active_time_ms': _asInt(raw['activeTime']),
      'distance': distance,
      'calories': calories,
      'ascent': ascent,
      'descent': descent,
      'steps': steps,
      'avg_heart_rate': avgHr,
      'max_heart_rate': maxHr,
      'min_heart_rate': minHr,
      'avg_pace': avgPace,
      'best_pace': bestPace,
      'vo2_max': _findDouble(perf, ['vo2Max', 'vo2max', 'VO2Max']),
      'recovery_time': _findInt(perf, ['recoveryTime', 'recovery_time']),
      'training_load': _findDouble(perf, [
        'aerobicTrainingStress',
        'trainingLoad',
        'training_load',
      ]),
      'load_peak': _asDouble(perf['loadPeak']),
      'pace_map': paceMap,
      'pace_zones': paceZones,
    };
  }

  // ── 底层工具 ──────────────────────────────────────────────────────────────

  static Map<String, dynamic> _valueMap(dynamic raw) {
    if (raw is! List) return const {};
    const keys = [
      'longValue',
      'integerValue',
      'floatValue',
      'doubleValue',
      'stringValue',
    ];
    final out = <String, dynamic>{};
    for (final e in raw) {
      final entry = JsonValueParser.toMap(e);
      if (entry == null) continue;
      final name = _optStr(entry['fieldName']);
      if (name == null) continue;
      for (final key in keys) {
        final val = entry[key];
        if (val != null) {
          out[name] = val;
          break;
        }
      }
    }
    return out;
  }

  static Map<String, Map<String, dynamic>> _parseDataSummary(dynamic raw) {
    final result = <String, Map<String, dynamic>>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key?.toString() ?? '';
        final item = JsonValueParser.toMap(entry.value);
        if (key.isNotEmpty && item != null) {
          result[key] = _valueMap(item['value']);
        }
      }
    } else if (raw is List) {
      for (final e in raw) {
        final item = JsonValueParser.toMap(e);
        final name = _optStr(item?['dataTypeName']);
        if (name != null && item != null) {
          result[name] = _valueMap(item['value']);
        }
      }
    }
    return result;
  }

  static double? _findDouble(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = _asDouble(map[k]);
      if (v != null) return v;
    }
    return null;
  }

  static int? _findInt(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = _asInt(map[k]);
      if (v != null) return v;
    }
    return null;
  }

  static int? _asInt(dynamic value) {
    if (value == null || value is bool) return null;
    if (value is int) return value;
    if (value is num) {
      if (!value.isFinite || value.roundToDouble() != value.toDouble()) {
        return null;
      }
      return value.toInt();
    }
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static double? _asDouble(dynamic value) {
    if (value == null || value is bool) return null;
    if (value is num) return value.isFinite ? value.toDouble() : null;
    if (value is String) {
      final d = double.tryParse(value.trim());
      return (d != null && d.isFinite) ? d : null;
    }
    return null;
  }

  static String? _msToIso(dynamic value) {
    final ms = _asInt(value);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        .toIso8601String();
  }

  static String? _nsToIso(dynamic value) {
    final ns = _asInt(value);
    if (ns == null || ns <= 0) return null;
    final ms = ns ~/ 1000000;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        .toIso8601String();
  }

  static String? formatDay(dynamic value) {
    if (value == null || value is bool) return null;
    final String text;
    if (value is int) {
      text = value.toString();
    } else if (value is String) {
      text = value.trim();
    } else {
      return null;
    }
    if (!_eightDigits.hasMatch(text)) return null;
    return '${text.substring(0, 4)}-${text.substring(4, 6)}-${text.substring(6, 8)}';
  }

  static String? _optStr(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }
}
