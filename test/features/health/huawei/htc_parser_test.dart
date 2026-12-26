import 'dart:convert';

import 'package:countdown_todo/features/health/huawei/htc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HtcParser CDT sync-schema output', () {
    test('parses sleep records into CDT sync keys', () {
      final raw = {
        'healthRecords': [
          {
            'id': 'sleep-2026-12-23',
            'startTime': 1766419200000000000,
            'endTime': 1766448000000000000,
            'value': [
              {'fieldName': 'go_bed_time', 'longValue': 1766419200000},
              {'fieldName': 'fall_asleep_time', 'longValue': 1766419800000},
              {'fieldName': 'wakeup_time', 'longValue': 1766448000000},
              {'fieldName': 'light_sleep_time', 'integerValue': 199},
              {'fieldName': 'deep_sleep_time', 'integerValue': 165},
              {'fieldName': 'dream_time', 'integerValue': 106},
              {'fieldName': 'all_sleep_time', 'integerValue': 470},
              {'fieldName': 'awake_time', 'integerValue': 12},
              {'fieldName': 'sleep_score', 'integerValue': 91},
              {'fieldName': 'sleep_efficiency', 'integerValue': 98},
              {'fieldName': 'sleep_latency', 'integerValue': 10},
              {'fieldName': 'wakeup_count', 'integerValue': 1},
            ],
          },
        ],
      };

      final rows = HtcParser.parseSleepRecords(raw);
      expect(rows.length, 1);
      final r = rows.first;
      expect(r['record_id'], 'sleep-2026-12-23');
      expect(r['total_sleep_minutes'], 470);
      expect(r['sleep_score'], 91);
      expect(r['sleep_efficiency_percent'], 98);
      expect(r['deep_sleep_minutes'], 165);
      expect(r['light_sleep_minutes'], 199);
      expect(r['dream_sleep_minutes'], 106);
      expect(r['wakeup_count'], 1);
      expect(r['start_time'], isA<String>());
      expect(r['is_nap'], isFalse);
      expect(r.containsKey('fragments'), isFalse);
    });

    test('parses sleep fragments and distinguishes naps from overnight sleep', () {
      final raw = {
        'healthRecords': [
          {
            'id': 'sleep-night-frag',
            'startTime': 1766419200000000000,
            'endTime': 1766448000000000000,
            'value': [
              {'fieldName': 'all_sleep_time', 'integerValue': 470},
              {'fieldName': 'sleep_score', 'integerValue': 88},
            ],
            'subData': {
              'com.huawei.continuous.sleep.fragment': {
                'samplePoints': [
                  {
                    'startTime': 1766422800000000000,
                    'endTime': 1766426400000000000,
                    'value': [
                      {'fieldName': 'sleep_state', 'integerValue': 3},
                    ],
                  },
                  {
                    'startTime': 1766419200000000000,
                    'endTime': 1766422800000000000,
                    'value': [
                      {'fieldName': 'sleep_state', 'integerValue': 1},
                    ],
                  },
                ],
              },
            },
          },
          {
            'id': 'sleep-nap-frag',
            'startTime': 1766466000000000000,
            'endTime': 1766467500000000000,
            'value': [
              {'fieldName': 'all_sleep_time', 'integerValue': 25},
            ],
            'subData': {
              'com.huawei.continuous.sleep.fragment': {
                'samplePoints': [
                  {
                    'startTime': 1766466000000000000,
                    'endTime': 1766467500000000000,
                    'value': [
                      {'fieldName': 'sleep_state', 'integerValue': 5},
                    ],
                  },
                  // Invalid interval (end <= start) must be skipped
                  {
                    'startTime': 1766467500000000000,
                    'endTime': 1766467500000000000,
                    'value': [
                      {'fieldName': 'sleep_state', 'integerValue': 1},
                    ],
                  },
                ],
              },
            },
          },
        ],
      };

      final rows = HtcParser.parseSleepRecords(raw);
      expect(rows.length, 2);

      final night = rows.first;
      expect(night['record_id'], 'sleep-night-frag');
      expect(night['is_nap'], isFalse);
      final nightFrags = night['fragments'] as List<Map<String, dynamic>>;
      expect(nightFrags.length, 2);
      // Sorted ascending by start_time
      expect(nightFrags.first['state'], 1);
      expect(nightFrags.last['state'], 3);

      final nap = rows.last;
      expect(nap['record_id'], 'sleep-nap-frag');
      expect(nap['is_nap'], isTrue);
      final napFrags = nap['fragments'] as List<Map<String, dynamic>>;
      expect(napFrags.length, 1);
      expect(napFrags.first['state'], 5);
    });

    test('parses resting HR and HRV with baseline', () {
      final rhrRaw = {
        'results': [
          {
            'fieldName': 'restBpm',
            'statistics': {'avg': 53.5, 'min': 51, 'max': 56, 'count': 2},
          },
        ],
        'groupResults': [
          {
            'groupStatistics': [
              {
                'fieldName': 'restBpm',
                'startDay': 20261223,
                'statistics': {'avg': 52, 'min': 52, 'max': 52, 'count': 1},
              },
              {
                'fieldName': 'restBpm',
                'startDay': 20261222,
                'statistics': {'avg': 55, 'min': 55, 'max': 55, 'count': 1},
              },
            ],
          },
        ],
      };
      final rhr = HtcParser.parseDailyMetricRows(
        rhrRaw,
        metricType: 'resting_hr',
        defaultFieldName: 'restBpm',
      );
      expect(rhr.length, 2);
      expect(rhr.first['day'], '2026-12-22');
      expect(rhr.last['day'], '2026-12-23');
      expect(rhr.last['avg'], 52.0);
      expect(rhr.last['metric_type'], 'resting_hr');

      final hrvRaw = {
        'results': [
          {
            'fieldName': 'avgHrv',
            'statistics': {'avg': 100.0, 'min': 80.0, 'max': 120.0, 'count': 1},
          },
        ],
        'groupResults': [
          {
            'groupStatistics': [
              {
                'fieldName': 'avgHrv',
                'startDay': '20261223',
                'statistics': {
                  'avg': 100.0,
                  'min': 80.0,
                  'max': 120.0,
                  'count': 1,
                },
              },
              {
                'fieldName': 'minHrvBaseline',
                'startDay': '20261223',
                'statistics': {'min': 85.0, 'avg': 85.0},
              },
              {
                'fieldName': 'maxHrvBaseline',
                'startDay': '20261223',
                'statistics': {'max': 125.0, 'avg': 125.0},
              },
            ],
          },
        ],
      };
      final hrv = HtcParser.parseHrvRowsWithBaseline(hrvRaw);
      expect(hrv.length, 1);
      expect(hrv.first['avg'], 100.0);
      expect(hrv.first['baseline_min'], 85.0);
      expect(hrv.first['baseline_max'], 125.0);
    });

    test('parses VO2max, weight, and monotonic heart rate zones', () {
      final vo2 = HtcParser.parseLatestVO2Max({
        'samplePoints': {
          'com.huawei.vo2max': {
            'startTime': 1766419200000000000,
            'value': [
              {'fieldName': 'vo2max', 'integerValue': 35},
            ],
          },
        },
      });
      expect(vo2.vo2Max, 35);
      expect(vo2.time, isNotNull);

      final weight = HtcParser.parseLatestBodyWeight({
        'samplePoints': {
          'com.huawei.instantaneous.body_weight': {
            'startTime': 1766419200000000000,
            'value': [
              {'fieldName': 'body_weight', 'floatValue': 78.6},
              {'fieldName': 'bmi', 'floatValue': 36.4},
            ],
          },
        },
      });
      expect(weight.weightKg, 78.6);
      expect(weight.bmi, 36.4);

      final zones = HtcParser.parseHeartRateZones({
        'sampleConfigs': [
          {
            'type': '9002',
            'id': '900200028',
            'configData': jsonEncode({
              'mOtherHeartRateData': {
                'mWarmUpThreshold': 100,
                'mFatBurnThreshold': 120,
                'mAerobicThreshold': 140,
                'mAnaerobicThreshold': 160,
                'mLacticAcidThreshold': 155, // deliberately lower than anaerobic
                'mAnaerobicAdvanceThreshold': 178,
                'mMaxThreshold': 200,
                'mRestHeartRate': 48,
              },
            }),
          },
        ],
      });
      expect(zones, isNotNull);
      expect(zones!['warm_up'], 100);
      expect(zones['anaerobic'], 160);
      // Must pick 178 (> 160), not 155
      expect(zones['extreme'], 178);
      expect(zones['max_hr'], 200);
      expect(zones['rest_hr'], 48);
    });

    test('parses athletic performance, personal bests, and activities', () {
      final perf = HtcParser.parseAthleticPerformance({
        'runningAbility': 35.1,
        'condition': 3.4,
        'fitness': 8.8,
        'fatigue': 5.5,
        'ranking': 58.8,
        'predictedTimes': {'5km': 1742, '10km': 3584},
      });
      expect(perf!['running_ability'], 35.1);
      expect((perf['predicted_times'] as Map)['5km'], 1742.0);

      final pbs = HtcParser.parsePersonalBests({
        'sportReports': [
          {
            'activityType': 'running',
            'personalBest': [
              {
                'name': 'bestRunDistance',
                'value': 3000.0,
                'startTime': 1766400000000,
                'endTime': 1766402100000,
              },
            ],
          },
        ],
      });
      expect(pbs.length, 1);
      expect(pbs.first['name'], 'bestRunDistance');
      expect(pbs.first['value'], 3000.0);

      final acts = HtcParser.parseActivityRecords({
        'activityRecord': [
          {
            'activityId': 'run-1',
            'startTime': 1766400000000,
            'endTime': 1766402100000,
            'activityType': 56,
            'activeTime': 2100000,
            'activitySummary': {
              'dataSummary': [
                {
                  'dataTypeName': 'com.huawei.continuous.distance.total',
                  'value': [
                    {'fieldName': 'distance', 'floatValue': 2000.0},
                  ],
                },
                {
                  'dataTypeName': 'com.huawei.continuous.heart_rate.statistics',
                  'value': [
                    {'fieldName': 'averageHeartRate', 'floatValue': 170.0},
                  ],
                },
              ],
              'paceSummary': {
                'avgPace': 352.0,
                'bestPace': 310.0,
                'paceMap': {'1': 360.0, '2': 344.0},
              },
              'performanceSummary': {
                'vo2Max': 35.0,
                'loadPeak': 44.0,
                'paceZoneStatistics': {'anaerobic': 240.0, 'lacticAcid': 300.0},
              },
            },
          },
        ],
      });
      expect(acts.length, 1);
      expect(acts.first['activity_id'], 'run-1');
      expect(acts.first['distance'], 2000.0);
      expect(acts.first['avg_heart_rate'], 170.0);
      expect(acts.first['load_peak'], 44.0);
      expect((acts.first['pace_map'] as Map)['1'], 360.0);
      expect((acts.first['pace_zones'] as Map)['anaerobic'], 240.0);
    });
  });
}
