import 'package:countdown_todo/features/health/models/wearbar_health_dataset.dart';
import 'package:countdown_todo/features/health/models/wearbar_health_status.dart';
import 'package:countdown_todo/features/health/screens/health_dashboard_screen.dart';
import 'package:countdown_todo/features/health/widgets/health_today_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _sampleStatusJson() => {
  'date': '2026-12-23',
  'timezone': 'Asia/Shanghai',
  'last_sync': {
    'synced_at': '2026-12-23T11:30:00.000Z',
    'source_device': 'WearBar-macOS',
    'timezone': 'Asia/Shanghai',
  },
  'latest_sleep': {
    'record_id': 'sleep-1',
    'start_time': '2026-12-22T16:42:00.000Z',
    'end_time': '2026-12-23T00:38:00.000Z',
    'fall_asleep_time': '2026-12-22T16:42:00.000Z',
    'wakeup_time': '2026-12-23T00:38:00.000Z',
    'total_sleep_minutes': 476,
    'deep_sleep_minutes': 137,
    'light_sleep_minutes': 265,
    'dream_sleep_minutes': 74,
    'awake_minutes': 0,
    'sleep_score': 84,
    'sleep_efficiency_percent': 93,
    'wakeup_count': 0,
  },
  'resting_heart_rate': {
    'latest': {
      'day': '2026-12-23',
      'stats': {'avg': 48, 'min': 46, 'max': 55, 'count': 1},
    },
    'seven_day_avg': 50.7,
  },
  'hrv': {
    'latest': {
      'day': '2026-12-23',
      'stats': {'avg': 100, 'min': 92, 'max': 115, 'count': 1},
      'baseline': {'min': 83, 'max': 141},
    },
    'seven_day_avg': 115.7,
  },
  'training_load_latest': {
    'day': '2026-12-23',
    'stats': {'avg': 107, 'min': 107, 'max': 107, 'count': 1},
  },
  'athletic_performance': {
    'running_ability': 35.1,
    'condition': 3.4,
    'fitness': 8.8,
    'fatigue': 5.5,
    'ranking': 58.8,
    'predicted_times': {
      '5k': 1742,
      '10k': 3584,
      'half_marathon': 7906,
      'marathon': 16457,
    },
    'recorded_at': '2026-12-23T09:00:00.000Z',
  },
  'body_snapshot': {
    'vo2_max': 35,
    'body_weight_kg': 78.6,
    'bmi': 36.4,
    'heart_rate_zones': {
      'warm_up': 110,
      'fat_burn': 129,
      'aerobic': 147,
      'anaerobic': 166,
      'extreme': 178,
      'max_hr': 184,
    },
  },
  'recent_7d_training': {
    'lookback_days': 7,
    'activity_count': 2,
    'total_distance_meters': 5000,
    'total_active_minutes': 34.8,
    'total_training_load': 92,
    'avg_pace_sec_per_km': 418,
    'total_calories': 320,
    'average_heart_rate': 160,
    'max_heart_rate': 187,
  },
};

Map<String, dynamic> _sampleDeltaResponse() => {
  'new_sync_time': 1000,
  'synced_at': '2026-12-23T12:21:00.000Z',
  'server_sleep_records': [
    {
      'record_id': 'sleep-1',
      'start_time': '2026-12-22T16:42:00.000Z',
      'end_time': '2026-12-23T00:38:00.000Z',
      'fall_asleep_time': '2026-12-22T16:42:00.000Z',
      'wakeup_time': '2026-12-23T00:38:00.000Z',
      'total_sleep_minutes': 476,
      'deep_sleep_minutes': 137,
      'light_sleep_minutes': 265,
      'dream_sleep_minutes': 74,
      'sleep_score': 84,
      'sleep_efficiency_percent': 93,
      'is_deleted': 0,
    },
  ],
  'server_daily_metrics': [
    {'metric_type': 'resting_hr', 'day': '2026-12-21', 'avg': 52, 'is_deleted': 0},
    {'metric_type': 'resting_hr', 'day': '2026-12-22', 'avg': 49, 'is_deleted': 0},
    {'metric_type': 'resting_hr', 'day': '2026-12-23', 'avg': 48, 'is_deleted': 0},
    {
      'metric_type': 'hrv',
      'day': '2026-12-22',
      'avg': 95,
      'baseline_min': 83,
      'baseline_max': 141,
      'is_deleted': 0,
    },
    {
      'metric_type': 'hrv',
      'day': '2026-12-23',
      'avg': 100,
      'baseline_min': 83,
      'baseline_max': 141,
      'is_deleted': 0,
    },
    {'metric_type': 'training_load', 'day': '2026-12-22', 'avg': 48, 'is_deleted': 0},
    {'metric_type': 'training_load', 'day': '2026-12-23', 'avg': 107, 'is_deleted': 0},
    {'metric_type': 'running_ability', 'day': '2026-12-23', 'avg': 35.1, 'is_deleted': 0},
    {'metric_type': 'training_index', 'day': '2026-12-23', 'avg': 3.4, 'is_deleted': 0},
    {'metric_type': 'fitness_index', 'day': '2026-12-23', 'avg': 8.8, 'is_deleted': 0},
    {'metric_type': 'fatigue_index', 'day': '2026-12-23', 'avg': 5.5, 'is_deleted': 0},
  ],
  'server_athletic_performance': _sampleStatusJson()['athletic_performance'],
  'server_body_snapshot': _sampleStatusJson()['body_snapshot'],
  'server_personal_bests': [
    {
      'activity_type': 'running',
      'name': 'bestRunDistance',
      'value': 3000,
      'start_time': '2026-12-21T08:41:00.000Z',
      'is_deleted': 0,
    },
  ],
  'server_activities': [
    {
      'activity_id': 'act-1',
      'start_time': '2026-12-23T08:52:00.000Z',
      'activity_type': 56,
      'active_time_ms': 703000,
      'distance': 2000,
      'calories': 131,
      'ascent': 2.7,
      'avg_heart_rate': 170,
      'max_heart_rate': 187,
      'avg_pace': 352,
      'vo2_max': 35,
      'training_load': 44,
      'pace_map': {'1000': 345, '2000': 356},
      'pace_zones': {'threshold': 300, 'anaerobic': 403},
      'is_deleted': 0,
    },
    {
      'activity_id': 'act-2',
      'start_time': '2026-12-21T08:41:00.000Z',
      'activity_type': 56,
      'active_time_ms': 1386000,
      'distance': 3000,
      'avg_heart_rate': 149,
      'training_load': 48,
      'is_deleted': 0,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WearBarHealthStatus model', () {
    test('empty payload has hasData == false', () {
      final status = WearBarHealthStatus.fromJson({
        'date': '2026-12-23',
        'timezone': 'Asia/Shanghai',
        'recent_7d_training': {'lookback_days': 7, 'activity_count': 0},
      });
      expect(status.hasData, isFalse);
    });

    test('full payload parses and round-trips via toJson', () {
      final original = WearBarHealthStatus.fromJson(_sampleStatusJson());
      expect(original.hasData, isTrue);
      expect(original.latestSleep?.sleepScore, 84);
      final roundTrip = WearBarHealthStatus.fromJson(original.toJson());
      expect(roundTrip.restingHrLatest?.avg, 48);
      expect(roundTrip.hrvLatest?.avg, 100);
      expect(roundTrip.bodySnapshot?.vo2Max, 35);
    });
  });

  group('WearBarHealthDataset delta merge', () {
    test('merges initial pull, updates, and soft deletes', () {
      const empty = WearBarHealthDataset();
      final first = empty.mergeSyncDelta(_sampleDeltaResponse());
      expect(first.syncTime, 1000);
      expect(first.sleepRecords.length, 1);
      expect(first.activities.length, 2);
      expect(first.metricsFor('resting_hr').length, 3);
      expect(first.personalBests.first.displayName, '跑步距离最长');

      final updated = first.mergeSyncDelta({
        'new_sync_time': 2000,
        'server_daily_metrics': [
          {'metric_type': 'resting_hr', 'day': '2026-12-23', 'avg': 47, 'is_deleted': 0},
          {'metric_type': 'resting_hr', 'day': '2026-12-21', 'avg': 52, 'is_deleted': 1},
        ],
        'server_activities': [
          {'activity_id': 'act-2', 'is_deleted': 1},
        ],
      });
      expect(updated.syncTime, 2000);
      expect(updated.metricsFor('resting_hr').length, 2);
      expect(updated.metricsFor('resting_hr').last.avg, 47);
      expect(updated.activities.length, 1);
      expect(updated.activities.first.activityId, 'act-1');
    });
  });

  group('Health UI widgets', () {
    testWidgets('HealthTodaySection renders key metrics', (tester) async {
      final status = WearBarHealthStatus.fromJson(_sampleStatusJson());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: HealthTodaySection(status: status),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('身体健康'), findsOneWidget);
      expect(find.text('84'), findsOneWidget);
      expect(find.text('48'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
      expect(find.text('35.1'), findsOneWidget);
    });

    testWidgets('HealthDashboardScreen renders 4 tabs on wide layout', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dataset = const WearBarHealthDataset().mergeSyncDelta(
        _sampleDeltaResponse(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: HealthDashboardScreen(
            username: 'test_user',
            initialDataset: dataset,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dashboard tab
      expect(find.text('跑力指数'), findsOneWidget);
      expect(find.text('35.1'), findsOneWidget);
      expect(find.text('昨晚睡眠'), findsOneWidget);
      expect(find.text('静息心率'), findsOneWidget);
      expect(find.text('睡眠 HRV'), findsOneWidget);
      expect(find.text('负荷趋势'), findsOneWidget);
      expect(find.text('成绩预测'), findsOneWidget);
      expect(find.text('心率区间'), findsOneWidget);

      // Analytics tab
      await tester.tap(find.text('数据分析'));
      await tester.pumpAndSettle();
      expect(find.text('跑步能力 (跑力指数)'), findsOneWidget);
      expect(find.text('训练指数 / 体能 / 疲劳'), findsOneWidget);

      // Activities tab
      await tester.tap(find.text('运动记录'));
      await tester.pumpAndSettle();
      expect(find.text('周期统计'), findsOneWidget);
      expect(find.text('户外跑步').first, findsOneWidget);

      // Calendar tab
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();
      expect(find.text('睡眠'), findsOneWidget);
      expect(find.text('运动'), findsOneWidget);
    });

    testWidgets(
      'HealthDashboardScreen(isEmbedded: true) omits duplicate sidebar/back button',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dataset = const WearBarHealthDataset().mergeSyncDelta(
          _sampleDeltaResponse(),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: HealthDashboardScreen(
              username: 'test_user',
              initialDataset: dataset,
              isEmbedded: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
        expect(find.text('健康'), findsNothing);
        expect(find.text('仪表盘').first, findsOneWidget);
        expect(find.byType(ChoiceChip), findsNWidgets(4));

        await tester.tap(find.widgetWithText(ChoiceChip, '运动记录'));
        await tester.pumpAndSettle();
        expect(find.text('周期统计'), findsOneWidget);
      },
    );
  });
}
