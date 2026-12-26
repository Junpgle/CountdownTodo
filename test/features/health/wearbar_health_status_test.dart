import 'package:countdown_todo/features/health/models/wearbar_health_dataset.dart';
import 'package:countdown_todo/features/health/models/wearbar_health_status.dart';
import 'package:countdown_todo/features/health/screens/health_dashboard_screen.dart';
import 'package:countdown_todo/features/health/services/wearbar_health_service.dart';
import 'package:countdown_todo/features/health/widgets/health_today_section.dart';
import 'package:countdown_todo/widgets/floating_bottom_bar.dart';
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

    testWidgets(
      'HealthTodaySection renders empty state with connect and hide buttons',
      (tester) async {
        var connectTapped = false;
        var hideTapped = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: HealthTodaySection(
                  status: null,
                  onConnectHuawei: () => connectTapped = true,
                  onHideSection: () => hideTapped = true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('身体健康'), findsOneWidget);
        expect(find.text('连接华为运动健康'), findsOneWidget);
        expect(find.text('连接华为'), findsOneWidget);
        expect(find.text('隐藏此板块'), findsOneWidget);

        await tester.tap(find.text('连接华为'));
        await tester.tap(find.text('隐藏此板块'));
        expect(connectTapped, isTrue);
        expect(hideTapped, isTrue);
      },
    );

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
        expect(find.byType(FloatingBottomNavigationBar), findsOneWidget);

        await tester.tap(
          find
              .descendant(
                of: find.byType(FloatingBottomNavigationBar),
                matching: find.text('运动记录'),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('周期统计'), findsOneWidget);
      },
    );

    test('mergeHistoryRange preserves older data, baselines, and fetchedMonths', () {
      const base = WearBarHealthDataset(
        dailyMetrics: [
          WearBarDailyMetricRow(
            metricType: 'hrv',
            day: '2026-10-01',
            avg: 88,
            baselineMin: 70,
            baselineMax: 110,
          ),
        ],
        sleepRecords: [
          WearBarSleepSummary(
            recordId: 'sleep-oct-1',
            startTime: '2026-09-30T16:00:00.000Z',
            endTime: '2026-10-01T00:00:00.000Z',
            wakeUpTime: '2026-10-01T00:00:00.000Z',
            sleepScore: 81,
          ),
        ],
        activities: [
          WearBarActivityRecord(
            activityId: 'act-oct-1',
            startTime: '2026-10-01T02:00:00.000Z',
            distance: 4000,
          ),
        ],
      );

      final merged = base
          .mergeHistoryRange({
            'sleep_records': [
              {
                'record_id': 'sleep-oct-2',
                'start_time': '2026-10-01T16:00:00.000Z',
                'end_time': '2026-10-02T00:00:00.000Z',
                'wakeup_time': '2026-10-02T00:00:00.000Z',
                'sleep_score': 90,
              },
            ],
            'daily_metrics': [
              {
                'metric_type': 'hrv',
                'day': '2026-10-01',
                'avg': 89,
              },
              {
                'metric_type': 'vo2_max',
                'day': '2026-10-02',
                'avg': 36,
              },
              {
                'metric_type': 'bmi',
                'day': '2026-10-02',
                'avg': 23.5,
              },
            ],
            'activities': [
              {
                'activity_id': 'act-oct-2',
                'start_time': '2026-10-02T02:00:00.000Z',
                'distance': 8000,
              },
            ],
          })
          .copyWithFetchedMonth('2026-10');

      expect(merged.sleepRecords.length, 2);
      expect(merged.activities.length, 2);
      expect(merged.metricForDay('hrv', '2026-10-01')?.avg, 89);
      expect(merged.metricForDay('hrv', '2026-10-01')?.baselineMin, 70);
      expect(merged.metricForDay('hrv', '2026-10-01')?.baselineMax, 110);
      expect(merged.metricForDay('vo2_max', '2026-10-02')?.avg, 36);
      expect(merged.metricForDay('bmi', '2026-10-02')?.avg, 23.5);
      expect(merged.latestMetricOnOrBefore('vo2_max', '2026-10-05')?.avg, 36);
      expect(merged.trailingMetrics('hrv', '2026-10-02', days: 7).length, 1);
      expect(merged.sleepForDay('2026-10-01')?.recordId, 'sleep-oct-1');
      expect(merged.activitiesOnOrBefore('2026-10-01').map((a) => a.activityId), ['act-oct-1']);

      final roundTripped = WearBarHealthDataset.fromJson(merged.toJson());
      expect(roundTripped.fetchedMonths, contains('2026-10'));
      expect(roundTripped.metricForDay('bmi', '2026-10-02')?.avg, 23.5);
    });

    testWidgets(
      'Dashboard date navigator steps to history and Calendar jumps back',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final y = now.subtract(const Duration(days: 1));
        final yKey =
            '${y.year.toString().padLeft(4, '0')}-${y.month.toString().padLeft(2, '0')}-${y.day.toString().padLeft(2, '0')}';

        final dataset = const WearBarHealthDataset()
            .mergeSyncDelta(_sampleDeltaResponse())
            .mergeHistoryRange({
              'daily_metrics': [
                {'metric_type': 'resting_hr', 'day': yKey, 'avg': 53},
                {'metric_type': 'vo2_max', 'day': yKey, 'avg': 37},
              ],
            })
            .copyWithFetchedMonth(
              '${now.year}-${now.month.toString().padLeft(2, '0')}',
            )
            .copyWithFetchedMonth(
              '${y.year}-${y.month.toString().padLeft(2, '0')}',
            );

        await tester.pumpWidget(
          MaterialApp(
            home: HealthDashboardScreen(
              username: 'test_user',
              initialDataset: dataset,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('昨晚睡眠'), findsOneWidget);
        await tester.tap(find.byTooltip('前一天'));
        await tester.pumpAndSettle();

        expect(find.textContaining('历史回看'), findsOneWidget);
        expect(find.text('当日睡眠'), findsOneWidget);
        expect(find.text('53'), findsOneWidget);
        expect(find.text('今天'), findsOneWidget);

        await tester.tap(find.text('今天'));
        await tester.pumpAndSettle();
        expect(find.text('昨晚睡眠'), findsOneWidget);

        // Open Calendar tab and verify "在仪表盘查看" switches back to Dashboard
        await tester.tap(find.text('日历'));
        await tester.pumpAndSettle();
        expect(find.text('在仪表盘查看'), findsOneWidget);
        await tester.tap(find.text('在仪表盘查看'));
        await tester.pumpAndSettle();
        expect(find.text('跑力指数'), findsOneWidget);
      },
    );

    test('separates naps from overnight sleep in dataset and daily sleep', () {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day, 0, 30);
      final todayWake = DateTime(now.year, now.month, now.day, 7, 30);
      final nap1Start = DateTime(now.year, now.month, now.day, 13, 0);
      final nap1End = DateTime(now.year, now.month, now.day, 13, 25);
      final nap2Start = DateTime(now.year, now.month, now.day, 16, 0);
      final nap2End = DateTime(now.year, now.month, now.day, 16, 15);
      final dayKey =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final dataset = const WearBarHealthDataset().mergeSyncDelta({
        'new_sync_time': 3000,
        'server_sleep_records': [
          {
            'record_id': 'night-1',
            'start_time': todayStart.toUtc().toIso8601String(),
            'end_time': todayWake.toUtc().toIso8601String(),
            'wakeup_time': todayWake.toUtc().toIso8601String(),
            'total_sleep_minutes': 420,
            'deep_sleep_minutes': 120,
            'light_sleep_minutes': 210,
            'dream_sleep_minutes': 90,
            'sleep_score': 89,
            'is_nap': 0,
            'is_deleted': 0,
          },
          {
            'record_id': 'nap-1',
            'start_time': nap1Start.toUtc().toIso8601String(),
            'end_time': nap1End.toUtc().toIso8601String(),
            'wakeup_time': nap1End.toUtc().toIso8601String(),
            'total_sleep_minutes': 25,
            'fragments': [
              {
                'start_time': nap1Start.toUtc().toIso8601String(),
                'end_time': nap1End.toUtc().toIso8601String(),
                'state': 5,
              },
            ],
            'is_deleted': 0,
          },
          {
            'record_id': 'nap-2',
            'start_time': nap2Start.toUtc().toIso8601String(),
            'end_time': nap2End.toUtc().toIso8601String(),
            'wakeup_time': nap2End.toUtc().toIso8601String(),
            'total_sleep_minutes': 15,
            'is_nap': 1,
            'is_deleted': 0,
          },
        ],
      });

      expect(dataset.latestSleep?.recordId, 'night-1');
      expect(dataset.sleepForDay(dayKey)?.recordId, 'night-1');
      expect(dataset.mainSleepRecords.length, 1);

      final daily = dataset.dailySleepForDay(dayKey);
      expect(daily.night?.recordId, 'night-1');
      expect(daily.naps.map((n) => n.recordId).toList(), ['nap-1', 'nap-2']);
      expect(daily.napMinutes, 40);
    });

    testWidgets(
      'HealthDashboardScreen shows overnight sleep score and sporadic nap badge together',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day, 0, 30);
        final todayWake = DateTime(now.year, now.month, now.day, 7, 30);
        final napStart = DateTime(now.year, now.month, now.day, 13, 0);
        final napEnd = DateTime(now.year, now.month, now.day, 13, 25);

        final dataset = const WearBarHealthDataset().mergeSyncDelta({
          'new_sync_time': 4000,
          'server_sleep_records': [
            {
              'record_id': 'night-ui',
              'start_time': todayStart.toUtc().toIso8601String(),
              'end_time': todayWake.toUtc().toIso8601String(),
              'fall_asleep_time': todayStart.toUtc().toIso8601String(),
              'wakeup_time': todayWake.toUtc().toIso8601String(),
              'total_sleep_minutes': 420,
              'deep_sleep_minutes': 120,
              'light_sleep_minutes': 210,
              'dream_sleep_minutes': 90,
              'sleep_score': 92,
              'is_nap': 0,
              'is_deleted': 0,
            },
            {
              'record_id': 'nap-ui',
              'start_time': napStart.toUtc().toIso8601String(),
              'end_time': napEnd.toUtc().toIso8601String(),
              'wakeup_time': napEnd.toUtc().toIso8601String(),
              'total_sleep_minutes': 25,
              'is_nap': 1,
              'is_deleted': 0,
            },
          ],
        });

        await tester.pumpWidget(
          MaterialApp(
            home: HealthDashboardScreen(
              username: 'test_user',
              initialDataset: dataset,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('昨晚睡眠'), findsOneWidget);
        expect(find.text('92'), findsOneWidget);
        expect(find.text('零星小睡'), findsOneWidget);
        expect(find.text('25 分钟'), findsOneWidget);
      },
    );

    testWidgets(
      'HealthDashboardScreen refreshes automatically when WearBarHealthService.saveDataset runs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final initial = const WearBarHealthDataset().mergeSyncDelta(
          _sampleDeltaResponse(),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: HealthDashboardScreen(
              username: 'test_user',
              initialDataset: initial,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('84'), findsOneWidget);

        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day, 0, 0);
        final todayWake = DateTime(now.year, now.month, now.day, 7, 30);
        final updated = initial.mergeSyncDelta({
          'new_sync_time': 5000,
          'server_sleep_records': [
            {
              'record_id': 'sleep-updated',
              'start_time': todayStart.toUtc().toIso8601String(),
              'end_time': todayWake.toUtc().toIso8601String(),
              'fall_asleep_time': todayStart.toUtc().toIso8601String(),
              'wakeup_time': todayWake.toUtc().toIso8601String(),
              'total_sleep_minutes': 450,
              'deep_sleep_minutes': 130,
              'light_sleep_minutes': 220,
              'dream_sleep_minutes': 100,
              'sleep_score': 95,
              'is_nap': 0,
              'is_deleted': 0,
            },
          ],
        });

        final revBefore = WearBarHealthService.datasetRevision.value;
        await WearBarHealthService.saveDataset('test_user', updated);
        expect(WearBarHealthService.datasetRevision.value, revBefore + 1);

        await tester.pumpAndSettle();
        expect(find.text('95'), findsOneWidget);
      },
    );
  });
}
