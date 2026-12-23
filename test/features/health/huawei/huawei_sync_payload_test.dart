import 'package:countdown_todo/features/health/huawei/huawei_health_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('buildSyncPayload includes required CDT-server top-level keys', () {
    final payload = HuaweiHealthSyncService.buildSyncPayload(
      deviceId: 'abc-123',
      lastSyncTime: 42000,
      timezone: '+0800',
      sleepRecords: const [
        {'record_id': 's1', 'sleep_score': 88},
      ],
      dailyMetrics: const [
        {'metric_type': 'resting_hr', 'day': '2026-12-23', 'avg': 48},
      ],
      athleticPerformance: const {'running_ability': 35.1},
      bodySnapshot: const {'vo2_max': 35},
      personalBests: const [
        {'activity_type': 'running', 'name': 'bestRunDistance', 'value': 3000},
      ],
      activities: const [
        {'activity_id': 'a1', 'distance': 2000},
      ],
    );

    expect(payload['device_id'], 'cdt-flutter-abc-123');
    expect(payload['last_sync_time'], 42000);
    expect(payload['full_sync'], isFalse);
    expect(payload['timezone'], '+0800');
    expect(payload['synced_at'], isA<String>());
    expect(payload['sleep_records'], hasLength(1));
    expect(payload['daily_metrics'], hasLength(1));
    expect(payload['athletic_performance'], isA<Map>());
    expect(payload['body_snapshot'], isA<Map>());
    expect(payload['personal_bests'], hasLength(1));
    expect(payload['activities'], hasLength(1));
  });
}
