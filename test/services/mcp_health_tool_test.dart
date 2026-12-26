import 'package:countdown_todo/features/health/models/wearbar_health_dataset.dart';
import 'package:countdown_todo/services/mcp/mcp_config.dart';
import 'package:countdown_todo/services/mcp/mcp_tool_registry.dart';
import 'package:flutter_test/flutter_test.dart';

WearBarHealthDataset _sampleDataset() =>
    const WearBarHealthDataset().mergeSyncDelta({
      'new_sync_time': 1000,
      'synced_at': '2026-12-23T12:00:00.000Z',
      'server_sleep_records': [
        {
          'record_id': 'sleep-1',
          'start_time': '2026-12-22T16:42:00.000Z',
          'end_time': '2026-12-23T00:38:00.000Z',
          'total_sleep_minutes': 476,
          'sleep_score': 84,
          'is_deleted': 0,
        },
      ],
      'server_daily_metrics': [
        {
          'metric_type': 'resting_hr',
          'day': '2026-12-23',
          'avg': 48,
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
      ],
      'server_athletic_performance': {
        'running_ability': 35.1,
        'condition': 3.4,
      },
      'server_body_snapshot': {'vo2_max': 35, 'body_weight_kg': 78.6},
      'server_activities': [
        {
          'activity_id': 'act-1',
          'start_time': DateTime.now().toUtc().toIso8601String(),
          'activity_type': 56,
          'distance': 2000,
          'active_time_ms': 703000,
          'is_deleted': 0,
        },
      ],
    });

void main() {
  group('McpSettings allowHealth', () {
    test('defaults to false and round-trips via prefs JSON', () {
      const defaults = McpSettings();
      expect(defaults.allowHealth, isFalse);

      final enabled = defaults.copyWith(allowHealth: true);
      expect(enabled.allowHealth, isTrue);
      expect(enabled, isNot(equals(defaults)));

      final restored = McpSettings.fromPrefsJson(
        enabled.toPrefsJson(),
        token: 'tok',
      );
      expect(restored.allowHealth, isTrue);
      expect(
        McpClientConfigBuilder.buildAiSetupPrompt(enabled),
        contains('运动健康'),
      );
    });
  });

  group('McpToolRegistry query_health', () {
    test('hidden and rejected when allowHealth is false', () async {
      final registry = McpToolRegistry(
        resolveUsername: () async => 'u1',
        healthDatasetLoader: (_) async => _sampleDataset(),
      );
      const settings = McpSettings(allowHealth: false);

      final names = registry.listTools(settings).map((t) => t['name']).toList();
      expect(names, isNot(contains('query_health')));

      final res = await registry.callTool('query_health', {}, settings);
      expect(res['isError'], isTrue);
    });

    test('listed and returns views when allowHealth is true', () async {
      final registry = McpToolRegistry(
        resolveUsername: () async => 'u1',
        healthDatasetLoader: (_) async => _sampleDataset(),
      );
      const settings = McpSettings(allowHealth: true);

      final names = registry.listTools(settings).map((t) => t['name']).toList();
      expect(names, contains('query_health'));

      final statusRes = await registry.callTool('mcp_status', {}, settings);
      final statusJson = statusRes['structuredContent'] as Map<String, dynamic>;
      expect((statusJson['scopes'] as Map)['health'], isTrue);

      for (final view in ['today', 'sleep', 'resting_hr', 'hrv', 'activities']) {
        final res = await registry.callTool(
          'query_health',
          {'view': view},
          settings,
        );
        expect(res['isError'], isNot(true));
        final data = res['structuredContent'] as Map<String, dynamic>;
        expect(data['ok'], isTrue);
        expect(data['has_data'], isTrue);
        expect(data['view'], view);
      }

      final sleepRes = await registry.callTool(
        'query_health',
        {'view': 'sleep'},
        settings,
      );
      final sleepData = sleepRes['structuredContent'] as Map<String, dynamic>;
      expect(
        ((sleepData['records'] as List).first as Map)['sleep_score'],
        84,
      );
    });
  });
}
