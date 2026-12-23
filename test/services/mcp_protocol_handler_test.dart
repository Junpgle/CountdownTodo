import 'dart:convert';

import 'package:countdown_todo/features/finance/models/finance_ai_action.dart';
import 'package:countdown_todo/features/finance/models/finance_models.dart';
import 'package:countdown_todo/models/ai_todo_action.dart';
import 'package:countdown_todo/services/ai_action_application_service.dart';
import 'package:countdown_todo/services/ai_chat_service.dart';
import 'package:countdown_todo/services/ai_query_data_source.dart';
import 'package:countdown_todo/services/mcp/cloud_mcp_service.dart';
import 'package:countdown_todo/services/mcp/mcp_config.dart';
import 'package:countdown_todo/services/mcp/mcp_protocol_handler.dart';
import 'package:countdown_todo/services/mcp/mcp_tool_registry.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeActionApplicationService extends AiActionApplicationService {
  _FakeActionApplicationService() : super(resolveUsername: () async => 'alice');

  final List<List<AiTodoAction>> appliedTodoBatches = [];
  String? lastCompletionTodoId;
  bool? lastCompletionValue;

  @override
  Future<AiActionApplyResult> applyTodoActions(
    List<AiTodoAction> actions, {
    bool allowDelete = false,
    bool allowTeamData = false,
  }) async {
    appliedTodoBatches.add(actions);
    return AiActionApplyResult(
      summary: 'fake-applied-${actions.length}',
      counts: {'actions': actions.length},
    );
  }

  @override
  Future<AiActionApplyResult> setTodoCompletion({
    required String todoId,
    required bool completed,
    bool allowTeamData = false,
  }) async {
    lastCompletionTodoId = todoId;
    lastCompletionValue = completed;
    return AiActionApplyResult(
      summary: completed ? 'completed-$todoId' : 'reopened-$todoId',
      counts: const {'updatedTodos': 1},
    );
  }

  @override
  Future<AiActionApplyResult> createFinanceTransaction({
    required FinanceTransactionType type,
    required int amountMinor,
    required String transactionDate,
    String? categoryUuid,
    String? categoryName,
    String? paymentMethodUuid,
    String? paymentMethodName,
    String? merchant,
    String? note,
  }) async {
    return AiActionApplyResult(
      summary: 'created-finance-$amountMinor',
      counts: const {'newTransactions': 1},
    );
  }

  @override
  Future<AiActionApplyResult> applyFinanceAction(
    FinanceAiAction action, {
    bool allowDelete = false,
  }) async {
    return AiActionApplyResult(
      summary: 'finance-${action.actionName}',
      counts: const {'updatedTransactions': 1},
    );
  }

  @override
  Future<Map<String, dynamic>> applyMemoryAction(
    Map<String, dynamic> arguments, {
    bool allowDelete = false,
  }) async {
    return {'ok': true, 'action': arguments['action'], 'message': 'memory-ok'};
  }
}

void main() {
  late McpSettings currentSettings;
  late _FakeActionApplicationService fakeActions;
  late List<AiChatFunctionCall> recordedQueries;
  late McpProtocolHandler handler;

  setUp(() {
    currentSettings = const McpSettings(enabled: true, token: 'tok');
    fakeActions = _FakeActionApplicationService();
    recordedQueries = [];
    final registry = McpToolRegistry(
      resolveUsername: () async => 'alice',
      actionService: fakeActions,
      queryExecutor: (call, settings) async {
        recordedQueries.add(call);
        return {
          'ok': true,
          'tool': call.name,
          'args': jsonDecode(call.arguments),
        };
      },
      appVersion: '7.22.6',
    );
    handler = McpProtocolHandler(
      registry: registry,
      settingsProvider: () => currentSettings,
      serverVersion: '7.22.6',
    );
  });

  test('MCP 协议处理 initialize、ping、notification 与错误码', () async {
    final init = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-03-26'},
      }),
    ) as Map<String, dynamic>;
    expect(init['result']['protocolVersion'], '2025-03-26');
    expect(init['result']['serverInfo']['name'], 'countdown-todo');

    final notification = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    expect(notification, isNull);

    final ping = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'ping'}),
    ) as Map<String, dynamic>;
    expect(ping['result'], isEmpty);

    final badJson =
        await handler.handleRawJson('{broken') as Map<String, dynamic>;
    expect(badJson['error']['code'], -32700);

    final unknown = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'nope'}),
    ) as Map<String, dynamic>;
    expect(unknown['error']['code'], -32601);
  });

  test('tools/list 根据只读、删除与业务域开关动态裁剪工具', () async {
    final readOnlyRes = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}),
    ) as Map<String, dynamic>;
    final readOnlyTools = (readOnlyRes['result']['tools'] as List)
        .cast<Map<String, dynamic>>();
    final readOnlyNames = readOnlyTools.map((t) => t['name']).toSet();
    expect(readOnlyNames, {
      'mcp_status',
      'query_app_data',
      'query_habits',
      'query_device_context',
    });
    final appDataTool = readOnlyTools.firstWhere(
      (t) => t['name'] == 'query_app_data',
    );
    final allowedDomains =
        appDataTool['inputSchema']['properties']['domain']['enum'] as List;
    expect(allowedDomains, containsAll(['todos', 'plan_blocks', 'time_logs']));
    expect(allowedDomains, isNot(contains('screen_time')));
    expect(allowedDomains, isNot(contains('teams')));

    // Enable writes without delete.
    currentSettings = currentSettings.copyWith(
      readOnly: false,
      allowDelete: false,
      allowFinance: true,
      allowMemory: true,
    );
    final writeRes = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
    ) as Map<String, dynamic>;
    final writeTools = (writeRes['result']['tools'] as List)
        .cast<Map<String, dynamic>>();
    final writeNames = writeTools.map((t) => t['name']).toSet();
    expect(
      writeNames,
      containsAll([
        'query_finance',
        'create_todo',
        'update_todo',
        'set_todo_completion',
        'manage_fixed_schedule',
        'manage_plan_block',
        'manage_habit',
        'control_pomodoro',
        'create_finance_transaction',
        'update_finance_transaction',
        'manage_user_memory',
      ]),
    );
    expect(writeNames, isNot(contains('delete_todo')));
    expect(writeNames, isNot(contains('delete_finance_transaction')));
    expect(
      writeTools.firstWhere(
        (t) => t['name'] == 'manage_fixed_schedule',
      )['annotations']['destructiveHint'],
      isFalse,
    );
    expect(
      writeTools.firstWhere(
        (t) => t['name'] == 'manage_habit',
      )['annotations']['destructiveHint'],
      isFalse,
    );

    // Enable delete as well.
    currentSettings = currentSettings.copyWith(allowDelete: true);
    final deleteRes = await handler.handleRawJson(
      jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'tools/list'}),
    ) as Map<String, dynamic>;
    final deleteTools = (deleteRes['result']['tools'] as List)
        .cast<Map<String, dynamic>>();
    final deleteNames = deleteTools.map((t) => t['name']).toSet();
    expect(
      deleteNames,
      containsAll(['delete_todo', 'delete_finance_transaction']),
    );
    expect(
      deleteTools.firstWhere(
        (t) => t['name'] == 'manage_fixed_schedule',
      )['annotations']['destructiveHint'],
      isTrue,
    );
    expect(
      deleteTools.firstWhere(
        (t) => t['name'] == 'manage_habit',
      )['annotations']['destructiveHint'],
      isTrue,
    );
  });

  test('tools/call 强制校验域权限并转发读写到对应服务', () async {
    // 1. Blocked domain rejected.
    final blockedDomain = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {
          'name': 'query_app_data',
          'arguments': {'domain': 'screen_time'},
        },
      }),
    ) as Map<String, dynamic>;
    expect(blockedDomain['result']['isError'], isTrue);

    // 2. query_device_context forces include_location=false.
    final ctxRes = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'tools/call',
        'params': {
          'name': 'query_device_context',
          'arguments': {'include_location': true},
        },
      }),
    ) as Map<String, dynamic>;
    expect(ctxRes['result']['isError'], isFalse);
    expect(
      jsonDecode(recordedQueries.last.arguments)['include_location'],
      isFalse,
    );

    // 3. Write rejected in readOnly mode.
    final deniedWrite = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'tools/call',
        'params': {
          'name': 'create_todo',
          'arguments': {'title': '测试'},
        },
      }),
    ) as Map<String, dynamic>;
    expect(deniedWrite['result']['isError'], isTrue);

    // 4. Write succeeds when enabled.
    currentSettings = currentSettings.copyWith(readOnly: false);
    final createRes = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'tools/call',
        'params': {
          'name': 'create_todo',
          'arguments': {
            'title': 'MCP 复用待办',
            'timeMode': 'dateOnly',
            'dueDate': '2026-12-06',
          },
        },
      }),
    ) as Map<String, dynamic>;
    expect(createRes['result']['isError'], isFalse);
    expect(fakeActions.appliedTodoBatches, hasLength(1));
    expect(
      fakeActions.appliedTodoBatches.single.single.type,
      AiTodoActionType.createTodo,
    );
    expect(fakeActions.appliedTodoBatches.single.single.title, 'MCP 复用待办');

    // 5. set_todo_completion forwards completed=false.
    final reopenRes = await handler.handleRawJson(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'tools/call',
        'params': {
          'name': 'set_todo_completion',
          'arguments': {'todoId': 'todo-1', 'completed': false},
        },
      }),
    ) as Map<String, dynamic>;
    expect(reopenRes['result']['isError'], isFalse);
    expect(fakeActions.lastCompletionTodoId, 'todo-1');
    expect(fakeActions.lastCompletionValue, isFalse);
  });

  test('McpClientConfigBuilder 生成可直接发给 AI 的自动接入提示词', () {
    const settings = McpSettings(
      enabled: true,
      port: 24567,
      token: 'secret-token-xyz',
      readOnly: false,
      allowDelete: false,
      allowFinance: true,
    );
    final configs = McpClientConfigBuilder.buildAll(
      settings,
      mcpServerScriptPath: '/Users/demo/CountdownTodo/mcp-server/src/index.js',
    );

    final prompt = configs['prompt']!;
    expect(prompt, contains('http://127.0.0.1:24567/mcp'));
    expect(prompt, contains('http://127.0.0.1:24567/health'));
    expect(prompt, contains('secret-token-xyz'));
    expect(prompt, contains('可读写（禁止删除）'));
    expect(prompt, contains('记账财务'));
    expect(prompt, contains('mcp_status'));
    expect(
      prompt,
      contains('/Users/demo/CountdownTodo/mcp-server/src/index.js'),
    );
    expect(prompt, contains('切勿把 Bearer Token 写入任何 Git 仓库'));
    expect(configs['http'], contains('"type": "http"'));
    expect(configs['stdioBridge'], contains('COUNTDOWN_TODO_MCP_TOKEN'));
  });

  test('CloudMcpToken 与云端 AI 接入提示词构建正确', () {
    final parsed = CloudMcpToken.fromJson({
      'uuid': 'tok-1',
      'name': 'Claude Web',
      'tokenPrefix': 'cdt_mcp_123456',
      'readOnly': false,
      'allowDelete': true,
      'scopes': {
        'todosAndSchedules': true,
        'habits': true,
        'focusAndTimeLogs': false,
        'finance': true,
        'screenTime': false,
        'teamData': false,
      },
      'createdAt': 1700000000000,
      'updatedAt': 1700000000000,
      'lastUsedAt': 1700000001000,
    });
    expect(parsed.effectiveAllowDelete, isTrue);
    expect(parsed.scopes['finance'], isTrue);
    expect(parsed.scopes['focusAndTimeLogs'], isFalse);
    expect(parsed.scopes['health'], isTrue);

    final prompt = McpClientConfigBuilder.buildCloudAiSetupPrompt(
      endpointUrl: 'https://api-cdt.junpgle.dev/mcp',
      token: 'cdt_mcp_secret_cloud_token',
      readOnly: parsed.readOnly,
      allowDelete: parsed.effectiveAllowDelete,
      scopes: parsed.scopes,
    );
    expect(prompt, contains('https://api-cdt.junpgle.dev/mcp'));
    expect(prompt, contains('https://api-cdt.junpgle.dev/mcp/health'));
    expect(prompt, contains('cdt_mcp_secret_cloud_token'));
    expect(prompt, contains('可读写 + 允许删除'));
    expect(prompt, contains('记账财务'));
    expect(prompt, contains('运动健康（WearBar）'));
    expect(prompt, contains('mcp_status'));

    final quota = CloudMcpQuota.fromJson({
      'tier': 'Pro',
      'used': 125,
      'limit': 500,
      'remaining': 375,
      'date': '2026-12-05',
      'isBanned': false,
    });
    expect(quota.tier, 'Pro');
    expect(quota.used, 125);
    expect(quota.limit, 500);
    expect(quota.remaining, 375);
    expect(quota.progress, closeTo(0.25, 0.0001));
    expect(quota.isExhausted, isFalse);

    final exhausted = CloudMcpQuota.fromJson({
      'tier': 'free',
      'used': 100,
      'limit': 100,
      'remaining': 0,
      'date': '2026-12-05',
    });
    expect(exhausted.isExhausted, isTrue);
    expect(exhausted.progress, 1.0);
  });

  test(
    'mcp_status 与 allowedDomains 仅在 allowFocusAndTimeLogs 开启时暴露 active_focus',
    () async {
      final dataSource = AiQueryDataSource(
        resolveUsername: () async => 'alice',
        loadActiveFocusOverride: () async => {
          'active': true,
          'title': '深度阅读',
          'status': 'running',
          'elapsed_seconds': 420,
        },
      );
      var settings = const McpSettings(
        enabled: true,
        token: 'tok',
        allowFocusAndTimeLogs: true,
      );
      final scopedHandler = McpProtocolHandler(
        registry: McpToolRegistry(
          resolveUsername: () async => 'alice',
          queryDataSource: dataSource,
          actionService: fakeActions,
        ),
        settingsProvider: () => settings,
      );

      final withScope = await scopedHandler.handleRawJson(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {'name': 'mcp_status', 'arguments': {}},
        }),
      ) as Map<String, dynamic>;
      final withScopeData =
          withScope['result']['structuredContent'] as Map<String, dynamic>;
      expect(withScopeData['allowedDomains'], contains('active_focus'));
      expect((withScopeData['active_focus'] as Map)['title'], '深度阅读');

      settings = settings.copyWith(allowFocusAndTimeLogs: false);
      final withoutScope = await scopedHandler.handleRawJson(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/call',
          'params': {'name': 'mcp_status', 'arguments': {}},
        }),
      ) as Map<String, dynamic>;
      final withoutScopeData =
          withoutScope['result']['structuredContent'] as Map<String, dynamic>;
      expect(
        withoutScopeData['allowedDomains'],
        isNot(contains('active_focus')),
      );
      expect(withoutScopeData.containsKey('active_focus'), isFalse);
    },
  );
}
