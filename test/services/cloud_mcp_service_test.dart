import 'package:countdown_todo/services/mcp/cloud_mcp_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CloudMcpActivityLog.fromJson', () {
    test('parses complete payload accurately', () {
      final log = CloudMcpActivityLog.fromJson({
        'id': 42,
        'tokenUuid': 'tok-uuid-1',
        'tokenName': 'Claude Web',
        'tokenPrefix': 'cdt_mcp_123456',
        'actionType': 'read',
        'toolName': 'query_app_data',
        'targetDomain': 'todos',
        'summary': '读取待办（列表） · 未完成',
        'params': {'domain': 'todos', 'view': 'list', 'status': 'pending'},
        'resultSummary': '返回 3 条（共 5 条）',
        'status': 'success',
        'durationMs': 18,
        'createdAt': 1765330248000,
      });

      expect(log.id, 42);
      expect(log.tokenUuid, 'tok-uuid-1');
      expect(log.tokenName, 'Claude Web');
      expect(log.tokenPrefix, 'cdt_mcp_123456');
      expect(log.actionType, 'read');
      expect(log.toolName, 'query_app_data');
      expect(log.targetDomain, 'todos');
      expect(log.summary, '读取待办（列表） · 未完成');
      expect(log.params, {
        'domain': 'todos',
        'view': 'list',
        'status': 'pending',
      });
      expect(log.resultSummary, '返回 3 条（共 5 条）');
      expect(log.status, 'success');
      expect(log.durationMs, 18);
      expect(log.createdAt, 1765330248000);
    });

    test('applies safe defaults for missing or null optional fields', () {
      final log = CloudMcpActivityLog.fromJson({
        'id': 7.0,
        'toolName': 'mcp_status',
        'summary': '检查云端 MCP 连接状态',
        'params': null,
      });

      expect(log.id, 7);
      expect(log.tokenUuid, isNull);
      expect(log.tokenName, 'Cloud MCP Token');
      expect(log.tokenPrefix, isNull);
      expect(log.actionType, 'read');
      expect(log.toolName, 'mcp_status');
      expect(log.targetDomain, isNull);
      expect(log.params, isEmpty);
      expect(log.resultSummary, isNull);
      expect(log.status, 'success');
      expect(log.durationMs, 0);
      expect(log.createdAt, 0);
    });
  });

  group('CloudMcpToken.fromJson', () {
    test('defaults health scope to true when omitted', () {
      final token = CloudMcpToken.fromJson({
        'uuid': 'tok-health-default',
        'name': 'Default Token',
        'tokenPrefix': 'cdt_mcp_abc',
        'readOnly': true,
        'allowDelete': false,
        'scopes': {
          'todosAndSchedules': true,
          'habits': true,
          'focusAndTimeLogs': true,
          'finance': false,
          'screenTime': false,
          'teamData': false,
        },
        'createdAt': 1765330248000,
        'updatedAt': 1765330248000,
      });

      expect(token.scopes['health'], isTrue);
    });

    test('honors explicit health scope values', () {
      final disabled = CloudMcpToken.fromJson({
        'uuid': 'tok-health-off',
        'scopes': {'health': false},
      });
      final enabled = CloudMcpToken.fromJson({
        'uuid': 'tok-health-on',
        'scopes': {'health': true},
      });

      expect(disabled.scopes['health'], isFalse);
      expect(enabled.scopes['health'], isTrue);
    });
  });

  group('CloudMcpOverview', () {
    test('defaults recentLogs to empty list', () {
      const overview = CloudMcpOverview(tokens: <CloudMcpToken>[]);
      expect(overview.tokens, isEmpty);
      expect(overview.quota, isNull);
      expect(overview.recentLogs, isEmpty);
    });
  });
}
