import 'dart:convert';

import '../../features/finance/models/finance_ai_action.dart';
import '../../features/finance/models/finance_models.dart';
import '../../features/health/models/wearbar_health_dataset.dart';
import '../../features/health/services/wearbar_health_service.dart';
import '../../models/ai_todo_action.dart';
import '../ai_action_application_service.dart';
import '../ai_chat_service.dart';
import '../ai_query_data_source.dart';
import '../ai_query_tool_service.dart';
import 'mcp_config.dart';

typedef McpQueryToolExecutor = Future<Map<String, dynamic>> Function(
  AiChatFunctionCall call,
  McpSettings settings,
);

/// Bridges CountdownTodo's in-app AI query and action services to static,
/// permission-scoped MCP tools.
class McpToolRegistry {
  McpToolRegistry({
    this.queryDataSource,
    AiActionApplicationService? actionService,
    this.queryExecutor,
    this.healthDatasetLoader,
    Future<String> Function()? resolveUsername,
    this.appVersion = '1.0.0',
  }) : resolveUsername =
           resolveUsername ?? AiQueryDataSource.defaultResolveUsername,
       _actionService =
           actionService ??
           AiActionApplicationService(
             resolveUsername:
                 resolveUsername ?? AiQueryDataSource.defaultResolveUsername,
             operatorName: 'AI (MCP)',
           );

  final Future<String> Function() resolveUsername;
  final AiQueryDataSource? queryDataSource;
  final AiActionApplicationService _actionService;
  final McpQueryToolExecutor? queryExecutor;
  final Future<WearBarHealthDataset?> Function(String username)?
  healthDatasetLoader;
  final String appVersion;

  static const Map<String, bool> _readAnnotations = {
    'readOnlyHint': true,
    'destructiveHint': false,
    'idempotentHint': true,
    'openWorldHint': false,
  };

  static const Map<String, bool> _writeAnnotations = {
    'readOnlyHint': false,
    'destructiveHint': false,
    'idempotentHint': false,
    'openWorldHint': false,
  };

  static const Map<String, bool> _idempotentWriteAnnotations = {
    'readOnlyHint': false,
    'destructiveHint': false,
    'idempotentHint': true,
    'openWorldHint': false,
  };

  static const Map<String, bool> _destructiveAnnotations = {
    'readOnlyHint': false,
    'destructiveHint': true,
    'idempotentHint': true,
    'openWorldHint': false,
  };

  /// Returns the list of MCP tools exposed under [settings].
  List<Map<String, dynamic>> listTools(McpSettings settings) {
    final tools = <Map<String, dynamic>>[
      _tool(
        name: 'mcp_status',
        title: 'CountdownTodo MCP 状态',
        description: '检查桌面端本地 MCP 服务运行状态、当前登录用户、只读/删除策略以及已开放的业务域权限。',
        inputSchema: {
          'type': 'object',
          'properties': <String, dynamic>{},
          'additionalProperties': false,
        },
        annotations: _readAnnotations,
      ),
    ];

    final aiQueryDefs = {
      for (final def in AiQueryToolService.buildDefinitions())
        (def['function'] as Map)['name'].toString(): Map<String, dynamic>.from(
          def['function'] as Map,
        ),
    };

    final allowedDomains = settings.allowedAppDataDomains();
    if (allowedDomains.isNotEmpty &&
        aiQueryDefs.containsKey('query_app_data')) {
      final def = Map<String, dynamic>.from(aiQueryDefs['query_app_data']!);
      final params = _deepCopyMap(def['parameters'] as Map);
      final props = params['properties'] as Map<String, dynamic>;
      final domainSpec = Map<String, dynamic>.from(props['domain'] as Map);
      domainSpec['enum'] = allowedDomains;
      props['domain'] = domainSpec;
      tools.add(
        _tool(
          name: 'query_app_data',
          title: '查询应用业务数据',
          description: def['description']?.toString() ?? '',
          inputSchema: params,
          annotations: _readAnnotations,
        ),
      );
    }

    if (settings.allowFinance && aiQueryDefs.containsKey('query_finance')) {
      final def = aiQueryDefs['query_finance']!;
      tools.add(
        _tool(
          name: 'query_finance',
          title: '查询记账财务',
          description: def['description']?.toString() ?? '',
          inputSchema: _deepCopyMap(def['parameters'] as Map),
          annotations: _readAnnotations,
        ),
      );
    }

    if (settings.allowHabits && aiQueryDefs.containsKey('query_habits')) {
      final def = aiQueryDefs['query_habits']!;
      tools.add(
        _tool(
          name: 'query_habits',
          title: '查询习惯进度',
          description: def['description']?.toString() ?? '',
          inputSchema: _deepCopyMap(def['parameters'] as Map),
          annotations: _readAnnotations,
        ),
      );
    }

    if (settings.allowHealth) {
      tools.add(
        _tool(
          name: 'query_health',
          title: '查询运动健康数据',
          description: '只读查询已同步的华为运动健康数据（今日概览、睡眠、静息心率、HRV、训练负荷、体能身体指标、跑力表现与运动记录）。',
          inputSchema: {
            'type': 'object',
            'properties': {
              'view': {
                'type': 'string',
                'enum': [
                  'today',
                  'sleep',
                  'resting_hr',
                  'hrv',
                  'training_load',
                  'body',
                  'performance',
                  'activities',
                ],
                'description': '查询视图，默认 today',
              },
              'days': {
                'type': 'integer',
                'minimum': 1,
                'maximum': 365,
                'description': '回溯天数（用于 sleep/resting_hr/hrv/training_load/activities）',
              },
              'limit': {
                'type': 'integer',
                'minimum': 1,
                'maximum': 50,
                'description': '返回条数上限（用于 activities）',
              },
            },
            'additionalProperties': false,
          },
          annotations: _readAnnotations,
        ),
      );
    }

    if (aiQueryDefs.containsKey('query_device_context')) {
      tools.add(
        _tool(
          name: 'query_device_context',
          title: '查询当前时间与环境',
          description: '查询用户当前的本地时间、星期、时区、语言地区和桌面平台信息（MCP 模式下不请求定位权限）。',
          inputSchema: {
            'type': 'object',
            'properties': <String, dynamic>{},
            'additionalProperties': false,
          },
          annotations: _readAnnotations,
        ),
      );
    }

    if (settings.readOnly) {
      return tools;
    }

    final canDelete = settings.effectiveAllowDelete;

    if (settings.allowTodosAndSchedules) {
      tools.addAll(_buildTodoAndScheduleWriteTools(canDelete: canDelete));
    }
    if (settings.allowFocusAndTimeLogs) {
      tools.addAll(_buildFocusAndTimeLogWriteTools(canDelete: canDelete));
    }
    if (settings.allowHabits) {
      tools.addAll(_buildHabitWriteTools(canDelete: canDelete));
    }
    if (settings.allowFinance) {
      tools.addAll(_buildFinanceWriteTools(canDelete: canDelete));
    }
    if (settings.allowMemory) {
      tools.add(_buildMemoryTool(canDelete: canDelete));
    }

    return tools;
  }

  /// Validates [settings] permissions and executes [name] with [arguments].
  Future<Map<String, dynamic>> callTool(
    String name,
    Map<String, dynamic> arguments,
    McpSettings settings,
  ) async {
    try {
      final allowedNames = {
        for (final tool in listTools(settings)) tool['name'].toString(),
      };
      if (!allowedNames.contains(name)) {
        return _asError('工具「$name」未开放或当前处于只读/受限模式');
      }

      if (name == 'mcp_status') {
        final username = await resolveUsername();
        Map<String, dynamic>? activeFocus;
        if (settings.allowFocusAndTimeLogs) {
          final source =
              queryDataSource ??
              AiQueryDataSource(resolveUsername: resolveUsername);
          activeFocus = await source.loadActiveFocus();
        }
        final payload = {
          'ok': true,
          'mode': 'app-embedded',
          'appVersion': appVersion,
          'username': username,
          'readOnly': settings.readOnly,
          'allowDelete': settings.effectiveAllowDelete,
          'port': settings.port,
          'allowedDomains': settings.allowedAppDataDomains(),
          'scopes': {
            'todosAndSchedules': settings.allowTodosAndSchedules,
            'habits': settings.allowHabits,
            'focusAndTimeLogs': settings.allowFocusAndTimeLogs,
            'finance': settings.allowFinance,
            'screenTime': settings.allowScreenTime,
            'health': settings.allowHealth,
            'teamData': settings.allowTeamData,
            'memory': settings.allowMemory,
          },
          'active_focus': ?activeFocus,
          'toolCount': allowedNames.length,
        };
        return _asResult(payload, 'CountdownTodo MCP 服务运行中（账号: $username）');
      }

      if (name == 'query_health') {
        return await _handleQueryHealth(arguments);
      }

      if (AiQueryToolService.toolNames.contains(name)) {
        return await _handleReadQueryTool(name, arguments, settings);
      }

      if (settings.readOnly) {
        return _asError('当前处于只读模式，拒绝执行写入工具: $name');
      }

      switch (name) {
        case 'create_todo':
          return await _applyAction(
            _buildCreateTodoAction(arguments),
            settings: settings,
            label: '已创建待办',
          );
        case 'update_todo':
          return await _applyAction(
            _buildUpdateTodoAction(arguments, settings),
            settings: settings,
            label: '已更新待办',
          );
        case 'set_todo_completion':
          final todoId = _requireString(arguments, 'todoId');
          final completed = arguments['completed'] as bool? ?? true;
          final result = await _actionService.setTodoCompletion(
            todoId: todoId,
            completed: completed,
            allowTeamData: settings.allowTeamData,
          );
          return _asResult(result.toJson(), result.summary);
        case 'delete_todo':
          final todoId = _requireString(arguments, 'todoId');
          final scope =
              arguments['recurrenceScope']?.toString() ?? 'occurrence';
          return await _applyAction(
            AiTodoAction.fromJson({
              'action': 'delete_todo',
              'todoId': todoId,
              'recurrenceScope': scope,
            }),
            settings: settings,
            label: '待办已移入回收站',
          );
        case 'manage_todo_group':
          return await _handleManageTodoGroup(arguments, settings);
        case 'manage_fixed_schedule':
          return await _handleManageFixedSchedule(arguments, settings);
        case 'manage_plan_block':
          return await _handleManagePlanBlock(arguments, settings);
        case 'manage_countdown':
          return await _handleManageCountdown(arguments, settings);
        case 'manage_time_log':
          return await _handleManageTimeLog(arguments, settings);
        case 'control_pomodoro':
          return await _handleControlPomodoro(arguments, settings);
        case 'manage_habit':
          return await _handleManageHabit(arguments, settings);
        case 'create_finance_transaction':
          return await _handleCreateFinance(arguments);
        case 'update_finance_transaction':
          return await _handleUpdateFinance(arguments);
        case 'delete_finance_transaction':
          return await _handleDeleteFinance(arguments, settings);
        case 'manage_user_memory':
          final result = await _actionService.applyMemoryAction(
            arguments,
            allowDelete: settings.effectiveAllowDelete,
          );
          final ok = result['ok'] == true;
          return ok
              ? _asResult(result, result['message']?.toString() ?? '已处理 AI 记忆')
              : _asError(result['message']?.toString() ?? 'AI 记忆操作失败');
        default:
          return _asError('未知工具: $name');
      }
    } catch (error) {
      return _asError(_formatError(error));
    }
  }

  Future<Map<String, dynamic>> _handleReadQueryTool(
    String name,
    Map<String, dynamic> arguments,
    McpSettings settings,
  ) async {
    final effectiveArgs = Map<String, dynamic>.from(arguments);
    if (name == 'query_app_data') {
      final domain = effectiveArgs['domain']?.toString();
      if (domain == null ||
          !settings.allowedAppDataDomains().contains(domain)) {
        return _asError('当前 MCP 权限未开放业务域: $domain');
      }
    }
    if (name == 'query_device_context') {
      effectiveArgs['include_location'] = false;
    }

    final call = AiChatFunctionCall(
      id: 'mcp-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      arguments: jsonEncode(effectiveArgs),
    );
    final result = queryExecutor != null
        ? await queryExecutor!(call, settings)
        : await _defaultQueryService(settings).execute(call);

    if (result['ok'] != true) {
      return _asError(result['error']?.toString() ?? '查询失败');
    }
    return _asResult(result, '查询成功');
  }

  AiQueryToolService _defaultQueryService(McpSettings settings) {
    final source =
        queryDataSource ??
        AiQueryDataSource(
          resolveUsername: resolveUsername,
          allowTeamData: settings.allowTeamData,
        );
    return source.createQueryToolService(allowLocationPrompt: false);
  }

  Future<Map<String, dynamic>> _applyAction(
    AiTodoAction action, {
    required McpSettings settings,
    required String label,
  }) async {
    final result = await _actionService.applyTodoActions(
      [action],
      allowDelete: settings.effectiveAllowDelete,
      allowTeamData: settings.allowTeamData,
    );
    return _asResult(result.toJson(), '$label（${result.summary}）');
  }

  AiTodoAction _buildCreateTodoAction(Map<String, dynamic> args) {
    final title = _requireString(args, 'title');
    final timeMode = args['timeMode']?.toString() ?? 'unscheduled';
    final dueDate = args['dueDate']?.toString();
    return AiTodoAction.fromJson({
      'action': 'create_todo',
      'title': title,
      if (args.containsKey('remark')) 'remark': args['remark'],
      'timeMode': timeMode,
      'dueDate': ?dueDate,
      if (timeMode == 'dateOnly' && dueDate != null) 'isAllDay': true,
      if (args.containsKey('groupId')) 'groupId': args['groupId'],
      if (args.containsKey('reminderMinutes'))
        'reminderMinutes': args['reminderMinutes'],
      if (args.containsKey('recurrence')) 'recurrence': args['recurrence'],
      if (args.containsKey('customIntervalDays'))
        'customIntervalDays': args['customIntervalDays'],
      if (args.containsKey('recurrenceEndDate'))
        'recurrenceEndDate': args['recurrenceEndDate'],
    });
  }

  AiTodoAction _buildUpdateTodoAction(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final todoId = _requireString(args, 'todoId');
    final scope = args['recurrenceScope']?.toString() ?? 'occurrence';
    if (!settings.effectiveAllowDelete && scope != 'occurrence') {
      throw StateError('当前 MCP 配置不允许整系列或未来期次批量修改');
    }
    return AiTodoAction.fromJson({
      'action': 'update_todo',
      'todoId': todoId,
      'recurrenceScope': scope,
      if (args.containsKey('title')) 'title': args['title'],
      if (args.containsKey('remark')) 'remark': args['remark'],
      if (args.containsKey('groupId')) 'groupId': args['groupId'],
      if (args.containsKey('reminderMinutes'))
        'reminderMinutes': args['reminderMinutes'],
      if (args.containsKey('timeMode')) 'timeMode': args['timeMode'],
      if (args.containsKey('dueDate')) 'dueDate': args['dueDate'],
      if (args['timeMode'] == 'dateOnly') 'isAllDay': true,
    });
  }

  Future<Map<String, dynamic>> _handleManageTodoGroup(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_todo_group',
      'update' => 'update_todo_group',
      'delete' => 'delete_todo_group',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({
        'action': actionName,
        if (args['groupId'] != null) 'todoId': args['groupId'],
        if (args['name'] != null) 'title': args['name'],
      }),
      settings: settings,
      label: '分类操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleManageFixedSchedule(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_schedule',
      'update' => 'update_schedule',
      'cancel' => 'cancel_schedule',
      'delete' => 'delete_schedule',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({...args, 'action': actionName}),
      settings: settings,
      label: '固定日程操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleManagePlanBlock(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_plan_block',
      'update' => 'update_plan_block',
      'skip' => 'skip_plan_block',
      'delete' => 'delete_plan_block',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({...args, 'action': actionName}),
      settings: settings,
      label: '规划块操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleManageCountdown(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_countdown',
      'update' => 'update_countdown',
      'complete' => 'complete_countdown',
      'delete' => 'delete_countdown',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({
        ...args,
        'action': actionName,
        if (args['countdownId'] != null) 'todoId': args['countdownId'],
      }),
      settings: settings,
      label: '倒计时操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleManageTimeLog(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_time_log',
      'update' => 'update_time_log',
      'delete' => 'delete_time_log',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({
        ...args,
        'action': actionName,
        if (args['logId'] != null) 'todoId': args['logId'],
      }),
      settings: settings,
      label: '时间日志操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleControlPomodoro(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'start' => 'start_pomodoro',
      'stop' => 'stop_pomodoro',
      'start_plan_block' => 'start_plan_block_pomodoro',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    return _applyAction(
      AiTodoAction.fromJson({...args, 'action': actionName}),
      settings: settings,
      label: '番茄钟控制已完成',
    );
  }

  Future<Map<String, dynamic>> _handleManageHabit(
    Map<String, dynamic> args,
    McpSettings settings,
  ) {
    final op = _requireString(args, 'operation');
    final actionName = switch (op) {
      'create' => 'create_habit',
      'update' => 'update_habit',
      'delete' => 'delete_habit',
      _ => throw FormatException('不支持的 operation: $op'),
    };
    const updateKeys = [
      'name',
      'icon',
      'displayMode',
      'defaultFocusMinutes',
      'targetValue',
      'unit',
      'durationMinutes',
      'targetTimeMinute',
      'timeComparison',
      'timeToleranceMinutes',
      'periodType',
      'weekdaysMask',
      'customIntervalDays',
      'dayBoundaryMinute',
      'quickValues',
      'reminderPolicy',
      'effectiveFromOption',
    ];
    final updateFields = <String, dynamic>{
      for (final key in updateKeys)
        if (args.containsKey(key)) key: args[key],
    };
    return _applyAction(
      AiTodoAction.fromJson({
        ...args,
        'action': actionName,
        if (args['name'] != null) 'title': args['name'],
        if (actionName == 'update_habit' && updateFields.isNotEmpty)
          'metadata': {'habitUpdateFields': updateFields},
      }),
      settings: settings,
      label: '习惯操作已完成',
    );
  }

  Future<Map<String, dynamic>> _handleCreateFinance(
    Map<String, dynamic> args,
  ) async {
    final type = _parseFinanceType(_requireString(args, 'type'));
    final amountMinor = _resolveAmountMinor(args);
    final date = _requireString(args, 'date');
    final result = await _actionService.createFinanceTransaction(
      type: type,
      amountMinor: amountMinor,
      transactionDate: date,
      categoryUuid: args['categoryUuid']?.toString(),
      categoryName: args['category']?.toString(),
      paymentMethodUuid: args['paymentMethodUuid']?.toString(),
      paymentMethodName: args['paymentMethod']?.toString(),
      merchant: args['merchant']?.toString(),
      note: args['note']?.toString(),
    );
    return _asResult(result.toJson(), result.summary);
  }

  Future<Map<String, dynamic>> _handleUpdateFinance(
    Map<String, dynamic> args,
  ) async {
    final action = FinanceAiAction.fromJson({
      ...args,
      'action': 'update_finance',
    });
    final result = await _actionService.applyFinanceAction(
      action,
      allowDelete: false,
    );
    return _asResult(result.toJson(), result.summary);
  }

  Future<Map<String, dynamic>> _handleDeleteFinance(
    Map<String, dynamic> args,
    McpSettings settings,
  ) async {
    final action = FinanceAiAction.fromJson({
      ...args,
      'action': 'delete_finance',
    });
    final result = await _actionService.applyFinanceAction(
      action,
      allowDelete: settings.effectiveAllowDelete,
    );
    return _asResult(result.toJson(), result.summary);
  }

  List<Map<String, dynamic>> _buildTodoAndScheduleWriteTools({
    required bool canDelete,
  }) => [
    _tool(
      name: 'create_todo',
      title: '创建个人待办',
      description: '创建个人待办并加入同步队列。timeMode 区分 unscheduled、dateOnly 和 deadline。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'minLength': 1},
          'remark': {
            'type': ['string', 'null'],
          },
          'timeMode': {
            'type': 'string',
            'enum': ['unscheduled', 'dateOnly', 'deadline'],
            'default': 'unscheduled',
          },
          'dueDate': {
            'type': ['string', 'null'],
            'description':
                'dateOnly 用 YYYY-MM-DD；deadline 用 ISO 8601 或 YYYY-MM-DD HH:mm',
          },
          'groupId': {
            'type': ['string', 'null'],
          },
          'reminderMinutes': {
            'type': ['integer', 'null'],
          },
          'recurrence': {
            'type': 'string',
            'enum': [
              'none',
              'daily',
              'weekly',
              'monthly',
              'yearly',
              'weekdays',
              'customDays',
            ],
            'default': 'none',
          },
          'customIntervalDays': {
            'type': ['integer', 'null'],
          },
          'recurrenceEndDate': {
            'type': ['string', 'null'],
            'description': 'YYYY-MM-DD',
          },
        },
        'required': ['title'],
        'additionalProperties': false,
      },
      annotations: _writeAnnotations,
    ),
    _tool(
      name: 'update_todo',
      title: '修改待办',
      description: '修改已有待办的标题、备注、分类、提醒或时间；修改时间时应同时传入 timeMode。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'todoId': {'type': 'string'},
          'title': {'type': 'string'},
          'remark': {
            'type': ['string', 'null'],
          },
          'groupId': {
            'type': ['string', 'null'],
          },
          'reminderMinutes': {
            'type': ['integer', 'null'],
          },
          'timeMode': {
            'type': 'string',
            'enum': ['unscheduled', 'dateOnly', 'deadline'],
          },
          'dueDate': {
            'type': ['string', 'null'],
          },
          'recurrenceScope': {
            'type': 'string',
            'enum': canDelete
                ? ['occurrence', 'future', 'series']
                : ['occurrence'],
            'default': 'occurrence',
          },
        },
        'required': ['todoId'],
        'additionalProperties': false,
      },
      annotations: _writeAnnotations,
    ),
    _tool(
      name: 'set_todo_completion',
      title: '设置待办完成状态',
      description: '完成或恢复一条待办（仅作用于传入 todoId 对应期次）。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'todoId': {'type': 'string'},
          'completed': {'type': 'boolean', 'default': true},
        },
        'required': ['todoId'],
        'additionalProperties': false,
      },
      annotations: _idempotentWriteAnnotations,
    ),
    if (canDelete)
      _tool(
        name: 'delete_todo',
        title: '删除待办',
        description: '将待办软删除到回收站并加入同步队列。',
        inputSchema: {
          'type': 'object',
          'properties': {
            'todoId': {'type': 'string'},
            'recurrenceScope': {
              'type': 'string',
              'enum': ['occurrence', 'future'],
              'default': 'occurrence',
            },
          },
          'required': ['todoId'],
          'additionalProperties': false,
        },
        annotations: _destructiveAnnotations,
      ),
    _tool(
      name: 'manage_todo_group',
      title: '管理待办分类',
      description: '创建、重命名${canDelete ? '或删除' : ''}个人待办分类。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': canDelete
                ? ['create', 'update', 'delete']
                : ['create', 'update'],
          },
          'groupId': {'type': 'string'},
          'name': {'type': 'string'},
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
    ),
    _tool(
      name: 'manage_fixed_schedule',
      title: '管理固定日程',
      description: '创建、更新、取消${canDelete ? '或删除' : ''}固定日程。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': canDelete
                ? ['create', 'update', 'cancel', 'delete']
                : ['create', 'update', 'cancel'],
          },
          'scheduleId': {'type': 'string'},
          'title': {'type': 'string'},
          'date': {'type': 'string', 'description': 'YYYY-MM-DD'},
          'startTime': {
            'type': 'string',
            'description': 'YYYY-MM-DD HH:mm 或 ISO',
          },
          'dueDate': {
            'type': 'string',
            'description': '结束时间 YYYY-MM-DD HH:mm 或 ISO（也可用 endTime）',
          },
          'endTime': {
            'type': 'string',
            'description': '结束时间 YYYY-MM-DD HH:mm 或 ISO',
          },
          'durationMinutes': {'type': 'integer'},
          'location': {
            'type': ['string', 'null'],
          },
          'remark': {
            'type': ['string', 'null'],
          },
          'reminderMinutes': {
            'type': ['integer', 'null'],
          },
          'recurrence': {
            'type': 'string',
            'enum': [
              'none',
              'daily',
              'weekly',
              'monthly',
              'yearly',
              'weekdays',
              'customDays',
            ],
          },
          'customIntervalDays': {'type': 'integer'},
          'recurrenceEndDate': {'type': 'string'},
          'recurrenceScope': {
            'type': 'string',
            'enum': canDelete ? ['occurrence', 'future'] : ['occurrence'],
          },
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
    ),
    _tool(
      name: 'manage_plan_block',
      title: '管理时间规划块',
      description: '为已有待办创建、调整、跳过${canDelete ? '或删除' : ''}时间规划块。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': canDelete
                ? ['create', 'update', 'skip', 'delete']
                : ['create', 'update', 'skip'],
          },
          'planBlockId': {'type': 'string'},
          'todoId': {'type': 'string'},
          'title': {'type': 'string'},
          'startTime': {'type': 'string'},
          'dueDate': {'type': 'string', 'description': '结束时间（也可用 endTime）'},
          'endTime': {
            'type': 'string',
            'description': '结束时间 YYYY-MM-DD HH:mm 或 ISO',
          },
          'durationMinutes': {'type': 'integer'},
          'remark': {
            'type': ['string', 'null'],
          },
          'reminderMinutes': {'type': 'integer'},
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
    ),
    _tool(
      name: 'manage_countdown',
      title: '管理倒计时',
      description: '创建、更新、完成${canDelete ? '或删除' : ''}倒计时。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': canDelete
                ? ['create', 'update', 'complete', 'delete']
                : ['create', 'update', 'complete'],
          },
          'countdownId': {'type': 'string'},
          'title': {'type': 'string'},
          'dueDate': {
            'type': 'string',
            'description': '目标日期时间 ISO 或 YYYY-MM-DD HH:mm',
          },
          'teamName': {
            'type': ['string', 'null'],
          },
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
    ),
  ];

  List<Map<String, dynamic>> _buildFocusAndTimeLogWriteTools({
    required bool canDelete,
  }) => [
    _tool(
      name: 'manage_time_log',
      title: '管理手动时间日志',
      description: '补记、修改${canDelete ? '或删除' : ''}手动专注时间日志。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': canDelete
                ? ['create', 'update', 'delete']
                : ['create', 'update'],
          },
          'logId': {'type': 'string'},
          'title': {'type': 'string'},
          'startTime': {'type': 'string'},
          'dueDate': {'type': 'string', 'description': '结束时间（也可用 endTime）'},
          'endTime': {
            'type': 'string',
            'description': '结束时间 YYYY-MM-DD HH:mm 或 ISO',
          },
          'durationMinutes': {'type': 'integer'},
          'tagUuids': {
            'type': 'array',
            'items': {'type': 'string'},
          },
          'remark': {
            'type': ['string', 'null'],
          },
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
    ),
    _tool(
      name: 'control_pomodoro',
      title: '控制番茄钟',
      description: '开始普通专注、按规划块开始专注，或结束当前运行中的番茄钟。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'operation': {
            'type': 'string',
            'enum': ['start', 'stop', 'start_plan_block'],
          },
          'todoId': {'type': 'string'},
          'title': {'type': 'string'},
          'planBlockId': {'type': 'string'},
          'durationMinutes': {'type': 'integer'},
          'tagUuids': {
            'type': 'array',
            'items': {'type': 'string'},
          },
          'status': {
            'type': 'string',
            'enum': ['completed', 'interrupted'],
            'description': '仅 stop 时使用',
          },
        },
        'required': ['operation'],
        'additionalProperties': false,
      },
      annotations: _writeAnnotations,
    ),
  ];

  List<Map<String, dynamic>> _buildHabitWriteTools({required bool canDelete}) =>
      [
        _tool(
          name: 'manage_habit',
          title: '管理习惯目标',
          description: '创建、修改${canDelete ? '或删除' : ''}习惯目标及其周期规则。',
          inputSchema: {
            'type': 'object',
            'properties': {
              'operation': {
                'type': 'string',
                'enum': canDelete
                    ? ['create', 'update', 'delete']
                    : ['create', 'update'],
              },
              'habitUuid': {'type': 'string'},
              'name': {'type': 'string'},
              'icon': {'type': 'string'},
              'sourceType': {
                'type': 'string',
                'enum': [
                  'quantityCheckIn',
                  'timeCheckIn',
                  'durationCheckIn',
                  'pomodoroTag',
                  'recurringTodo',
                ],
              },
              'periodType': {
                'type': 'string',
                'enum': ['daily', 'weekly', 'weekdays', 'monthly', 'custom'],
              },
              'targetValue': {'type': 'number'},
              'unit': {'type': 'string'},
              'durationMinutes': {'type': 'integer'},
              'targetTimeMinute': {'type': 'integer'},
              'timeComparison': {
                'type': 'string',
                'enum': ['before', 'after'],
              },
              'timeToleranceMinutes': {'type': 'integer'},
              'weekdaysMask': {'type': 'integer'},
              'customIntervalDays': {'type': 'integer'},
              'dayBoundaryMinute': {'type': 'integer'},
              'quickValues': {
                'type': 'array',
                'items': {'type': 'integer'},
              },
              'displayMode': {
                'type': 'string',
                'enum': ['habitOnly', 'todoOnly', 'both'],
              },
              'defaultFocusMinutes': {'type': 'integer'},
              'effectiveFromOption': {
                'type': 'string',
                'enum': ['today', 'nextPeriod', 'all'],
              },
              'sourceIds': {
                'type': 'array',
                'items': {'type': 'string'},
              },
            },
            'required': ['operation'],
            'additionalProperties': false,
          },
          annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
        ),
      ];

  List<Map<String, dynamic>> _buildFinanceWriteTools({
    required bool canDelete,
  }) => [
    _tool(
      name: 'create_finance_transaction',
      title: '记录账单',
      description: '新建一笔支出、收入或退款账单；金额支持 amount（元）或精确 amountMinor（分，优先）。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['expense', 'income', 'refund'],
          },
          'amount': {'type': 'number', 'description': '元，支持两位小数'},
          'amountMinor': {'type': 'integer', 'description': '人民币分，优先于 amount'},
          'date': {'type': 'string', 'description': 'YYYY-MM-DD'},
          'categoryUuid': {'type': 'string'},
          'category': {'type': 'string'},
          'paymentMethodUuid': {'type': 'string'},
          'paymentMethod': {'type': 'string'},
          'merchant': {'type': 'string'},
          'note': {'type': 'string'},
        },
        'required': ['type', 'date'],
        'additionalProperties': false,
      },
      annotations: _writeAnnotations,
    ),
    _tool(
      name: 'update_finance_transaction',
      title: '修改账单',
      description: '修改已有账单的金额、日期、分类、付款方式、商户或备注。',
      inputSchema: {
        'type': 'object',
        'properties': {
          'transactionId': {'type': 'string'},
          'type': {
            'type': 'string',
            'enum': ['expense', 'income', 'refund'],
          },
          'amount': {'type': 'number'},
          'amountMinor': {'type': 'integer', 'description': '人民币分，优先于 amount'},
          'date': {'type': 'string', 'description': 'YYYY-MM-DD'},
          'categoryUuid': {
            'type': ['string', 'null'],
          },
          'category': {
            'type': ['string', 'null'],
          },
          'paymentMethodUuid': {
            'type': ['string', 'null'],
          },
          'paymentMethod': {
            'type': ['string', 'null'],
          },
          'merchant': {
            'type': ['string', 'null'],
          },
          'note': {
            'type': ['string', 'null'],
          },
        },
        'required': ['transactionId'],
        'additionalProperties': false,
      },
      annotations: _writeAnnotations,
    ),
    if (canDelete)
      _tool(
        name: 'delete_finance_transaction',
        title: '删除账单',
        description: '将已有账单软删除到记账回收站。',
        inputSchema: {
          'type': 'object',
          'properties': {
            'transactionId': {'type': 'string'},
            'reason': {'type': 'string'},
          },
          'required': ['transactionId'],
          'additionalProperties': false,
        },
        annotations: _destructiveAnnotations,
      ),
  ];

  Map<String, dynamic> _buildMemoryTool({required bool canDelete}) => _tool(
    name: 'manage_user_memory',
    title: '管理 AI 长期偏好记忆',
    description: '读取、保存${canDelete ? '或删除' : ''}用户的长期偏好记忆（不超过120字）。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'action': {
          'type': 'string',
          'enum': canDelete ? ['list', 'save', 'delete'] : ['list', 'save'],
        },
        'content': {'type': 'string'},
      },
      'required': ['action'],
      'additionalProperties': false,
    },
    annotations: canDelete ? _destructiveAnnotations : _writeAnnotations,
  );

  static Map<String, dynamic> _tool({
    required String name,
    required String title,
    required String description,
    required Map<String, dynamic> inputSchema,
    required Map<String, bool> annotations,
  }) => {
    'name': name,
    'title': title,
    'description': description,
    'inputSchema': inputSchema,
    'annotations': annotations,
  };

  static Map<String, dynamic> _asResult(
    Map<String, dynamic> structuredContent,
    String text,
  ) {
    final serialized = const JsonEncoder.withIndent('  ')
        .convert(structuredContent);
    return {
      'content': [
        {'type': 'text', 'text': '$text\n$serialized'},
      ],
      'structuredContent': structuredContent,
      'isError': false,
    };
  }

  Future<Map<String, dynamic>> _handleQueryHealth(
    Map<String, dynamic> args,
  ) async {
    final username = await resolveUsername();
    WearBarHealthDataset? dataset;
    if (healthDatasetLoader != null) {
      dataset = await healthDatasetLoader!(username);
    } else {
      dataset = await WearBarHealthService.loadCachedDataset(username);
      if (dataset == null || !dataset.hasData) {
        dataset = await WearBarHealthService.syncDataset(username);
      }
    }
    if (dataset == null || !dataset.hasData) {
      return _asResult(
        {
          'ok': true,
          'has_data': false,
          'message': '暂无已同步的华为运动健康数据',
        },
        '暂无已同步的华为运动健康数据',
      );
    }

    final view = (args['view']?.toString().trim().isNotEmpty ?? false)
        ? args['view'].toString().trim()
        : 'today';
    final rawDays = args['days'];
    final days = (rawDays is num ? rawDays.toInt() : 28).clamp(1, 365);
    final rawLimit = args['limit'];
    final limit = (rawLimit is num ? rawLimit.toInt() : 10).clamp(1, 50);

    Map<String, dynamic> payload;
    switch (view) {
      case 'today':
        payload = {
          'ok': true,
          'has_data': true,
          'view': 'today',
          ...dataset.toStatus().toJson(),
        };
      case 'sleep':
        final sleeps = dataset.sleepRecords;
        final sliced = sleeps.length > days
            ? sleeps.sublist(sleeps.length - days)
            : sleeps;
        payload = {
          'ok': true,
          'has_data': true,
          'view': 'sleep',
          'days': days,
          'records': sliced.map((s) => s.toJson()).toList(),
        };
      case 'resting_hr':
      case 'hrv':
      case 'training_load':
        final rows = dataset.metricsFor(view, days: days);
        payload = {
          'ok': true,
          'has_data': true,
          'view': view,
          'days': days,
          'daily': rows.map((r) => r.toJson()).toList(),
        };
      case 'body':
        payload = {
          'ok': true,
          'has_data': true,
          'view': 'body',
          'body_snapshot': dataset.bodySnapshot?.toJson(),
        };
      case 'performance':
        payload = {
          'ok': true,
          'has_data': true,
          'view': 'performance',
          'athletic_performance': dataset.athleticPerformance?.toJson(),
          'personal_bests': dataset.personalBests
              .map((p) => p.toJson())
              .toList(),
        };
      case 'activities':
        final cutoff = DateTime.now().subtract(Duration(days: days));
        final filtered = dataset.activities.where((a) {
          final dt = a.startDateTime;
          return dt == null || !dt.isBefore(cutoff);
        }).take(limit).toList();
        payload = {
          'ok': true,
          'has_data': true,
          'view': 'activities',
          'days': days,
          'limit': limit,
          'activities': filtered.map((a) => a.toJson()).toList(),
        };
      default:
        return _asError('不支持的 view 参数: $view');
    }

    return _asResult(payload, '已查询运动健康数据（$view）');
  }

  static Map<String, dynamic> _asError(String message) => {
    'content': [
      {'type': 'text', 'text': message},
    ],
    'isError': true,
  };

  static String _requireString(Map<String, dynamic> args, String key) {
    final value = args[key]?.toString().trim();
    if (value == null || value.isEmpty) {
      throw FormatException('缺少必填参数: $key');
    }
    return value;
  }

  static FinanceTransactionType _parseFinanceType(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'expense' => FinanceTransactionType.expense,
      'income' => FinanceTransactionType.income,
      'refund' => FinanceTransactionType.refund,
      _ => throw FormatException('不支持的账单类型: $raw'),
    };
  }

  static int _resolveAmountMinor(Map<String, dynamic> args) {
    final minor = args['amountMinor'] ?? args['amount_minor'];
    if (minor is int) return minor;
    if (minor is String && int.tryParse(minor.trim()) != null) {
      return int.parse(minor.trim());
    }
    final yuan = args['amount'];
    if (yuan is num && yuan.isFinite) {
      return (yuan * 100).round();
    }
    throw const FormatException('必须提供有效的 amount 或 amountMinor');
  }

  static String _formatError(Object error) {
    if (error is FormatException) return error.message;
    if (error is StateError) return error.message;
    return error.toString().replaceFirst('Bad state: ', '');
  }

  static Map<String, dynamic> _deepCopyMap(Map source) {
    return jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
  }
}
