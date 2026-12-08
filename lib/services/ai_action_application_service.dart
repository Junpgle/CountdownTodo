import '../features/finance/models/finance_ai_action.dart';
import '../features/finance/models/finance_models.dart';
import '../features/finance/services/finance_repository.dart';
import '../models.dart';
import '../models/ai_todo_action.dart';
import '../storage_service.dart';
import 'ai_memory_service.dart';
import 'ai_plan_draft_repository.dart';
import 'ai_query_data_source.dart';
import 'ai_team_binding_resolver.dart';
import 'ai_todo_action_executor.dart';
import 'api_service.dart';
import 'database_helper.dart';
import 'pomodoro_control_service.dart';
import 'pomodoro_service.dart';
import 'reminder_schedule_service.dart';
import 'todo_recurrence_series_edit_service.dart';

final RegExp _financeOptionLeadingPunctuationPattern = RegExp(
  r'^[^\u4e00-\u9fffA-Za-z0-9]+',
);

/// Structured outcome produced by [AiActionApplicationService].
class AiActionApplyResult {
  const AiActionApplyResult({
    required this.summary,
    this.counts = const {},
    this.items = const {},
  });

  final String summary;
  final Map<String, int> counts;
  final Map<String, dynamic> items;

  Map<String, dynamic> toJson() => {
    'ok': true,
    'summary': summary,
    'counts': counts,
    ...items,
  };
}

/// Headless application service that validates and persists [AiTodoAction],
/// finance mutations/drafts, and [AiMemoryService] changes on behalf of
/// non-UI callers such as the desktop MCP server.
class AiActionApplicationService {
  AiActionApplicationService({
    Future<String> Function()? resolveUsername,
    this.operatorName = 'AI (MCP)',
  }) : resolveUsername =
           resolveUsername ?? AiQueryDataSource.defaultResolveUsername;

  final Future<String> Function() resolveUsername;
  final String operatorName;

  static const Set<AiTodoActionType> _deleteActionTypes = {
    AiTodoActionType.deleteTodo,
    AiTodoActionType.deleteFixedSchedule,
    AiTodoActionType.deletePlanBlock,
    AiTodoActionType.deleteTimeLog,
    AiTodoActionType.deleteCountdown,
    AiTodoActionType.deleteTodoGroup,
    AiTodoActionType.deletePomodoroTag,
    AiTodoActionType.deleteHabit,
  };

  /// Validates and persists a list of [AiTodoAction] items directly to local
  /// storage, preserving Uni-Sync op_logs, local_audit_logs, reminders, and
  /// live UI refresh notifications.
  Future<AiActionApplyResult> applyTodoActions(
    List<AiTodoAction> actions, {
    bool allowDelete = false,
    bool allowTeamData = false,
  }) async {
    final pendingActions = actions
        .where(
          (action) => action.isSelected && !action.isAdded && !action.isIgnored,
        )
        .toList(growable: false);
    if (pendingActions.isEmpty) {
      throw const FormatException('没有可执行的待办/日程操作');
    }

    for (final action in pendingActions) {
      if (!allowDelete && _deleteActionTypes.contains(action.type)) {
        throw StateError('当前 MCP 配置不允许删除操作');
      }
      if (!allowDelete &&
          (action.recurrenceScope == 'series' ||
              action.recurrenceScope == 'future')) {
        throw StateError('当前 MCP 配置不允许批量修改/重设整个系列或未来期次');
      }
      if ((action.type == AiTodoActionType.createTodo ||
              action.type == AiTodoActionType.splitTodo ||
              action.type == AiTodoActionType.mergeTodos) &&
          action.title?.trim().isNotEmpty != true) {
        throw const FormatException('待办标题不能为空');
      }
    }

    final username = await resolveUsername();
    final teams = await _loadLocalTeams(username);
    for (final action in pendingActions) {
      if (action.type != AiTodoActionType.createCountdown) continue;
      final name = action.teamName?.trim() ?? '';
      final uuid = action.teamUuid?.trim() ?? '';
      if (name.isEmpty && uuid.isEmpty) continue;
      if (!allowTeamData) {
        throw StateError('当前 MCP 配置不允许关联团队数据');
      }
      final team = AiTeamBindingResolver.resolveReference(
        name: name,
        uuid: uuid,
        teams: teams,
      );
      if (team == null) {
        throw StateError('目标团队未匹配，请提供准确的团队名称或 UUID');
      }
      action
        ..teamName = team.name
        ..teamUuid = team.uuid
        ..hasTeamUuid = true;
    }

    final existingGroups = await StorageService.getTodoGroups(
      username,
      includeDeleted: true,
    );
    for (final action in pendingActions) {
      if (action.type == AiTodoActionType.categorizeTodo &&
          !action.hasGroupId) {
        throw const FormatException('分类操作必须提供 groupId（移入默认分类请传 null）');
      }
      final groupId = action.groupId?.trim();
      if (action.isTodoAction &&
          action.hasGroupId &&
          groupId != null &&
          groupId.isNotEmpty) {
        final targetGroup = existingGroups
            .where((group) => group.id == groupId && !group.isDeleted)
            .firstOrNull;
        if (targetGroup == null) {
          throw StateError('目标分类不存在: $groupId');
        }
        if (!allowTeamData && targetGroup.teamUuid?.trim().isNotEmpty == true) {
          throw StateError('当前 MCP 配置不允许访问团队分类');
        }
      }
    }

    final allTodos = await StorageService.getTodos(username);
    final existingTodos = [
      for (final todo in allTodos) {...todo.toJson(), 'title': todo.title},
    ];

    if (!allowTeamData) {
      _assertNoTeamTargetMutation(
        pendingActions,
        allTodos: allTodos,
        existingGroups: existingGroups,
      );
    }

    final wholeSeriesActions = pendingActions
        .where(
          (action) =>
              action.type == AiTodoActionType.updateTodo &&
              action.recurrenceScope == 'series',
        )
        .toList(growable: false);
    final expectedTodoBaselines = <String, TodoItem>{};
    final expectedSeriesMembership = <String, Set<String>>{};
    for (final action in wholeSeriesActions) {
      final target = allTodos
          .where((todo) => todo.id == action.todoId)
          .firstOrNull;
      final seriesId = target == null
          ? null
          : TodoRecurrenceSeriesEditService.seriesIdFor(target);
      if (target == null ||
          seriesId == null ||
          (action.recurrenceSeriesId?.trim().isNotEmpty == true &&
              action.recurrenceSeriesId!.trim() != seriesId)) {
        throw StateError('待办系列不存在或范围不匹配');
      }
      final members = TodoRecurrenceSeriesEditService.activeMembers(
        allTodos,
        seriesId,
      );
      expectedSeriesMembership[seriesId] = members
          .map((todo) => todo.id)
          .toSet();
      expectedTodoBaselines.addEntries(
        members.map(
          (todo) => MapEntry(todo.id, TodoItem.fromJson(todo.toJson())),
        ),
      );
    }

    final existingTimeLogs = await StorageService.getTimeLogs(username);
    final existingCountdowns = await StorageService.getCountdowns(username);
    final existingTags = await PomodoroService.getTags();
    final existingPlanBlocks = await StorageService.getPlanBlocks(username);
    final existingFixedSchedules = await StorageService.getFixedSchedules(
      username,
    );
    final categoryReminderDefaults =
        await StorageService.getCategoryReminderMinutes(username);

    if (!allowTeamData) {
      for (final action in pendingActions) {
        if (action.isTimeLogAction && action.mutatesExistingItem) {
          final target = existingTimeLogs
              .where((item) => item.id == action.todoId)
              .firstOrNull;
          if (target?.teamUuid?.trim().isNotEmpty == true) {
            throw StateError('当前 MCP 配置不允许修改团队时间日志');
          }
        }
        if (action.isCountdownAction && action.mutatesExistingItem) {
          final target = existingCountdowns
              .where((item) => item.id == action.todoId)
              .firstOrNull;
          if (target?.teamUuid?.trim().isNotEmpty == true) {
            throw StateError('当前 MCP 配置不允许修改团队倒计时');
          }
        }
        if (action.isFixedScheduleAction && action.mutatesExistingItem) {
          final target = existingFixedSchedules
              .where((item) => item.id == action.scheduleId)
              .firstOrNull;
          if (target?.teamUuid?.trim().isNotEmpty == true) {
            throw StateError('当前 MCP 配置不允许修改团队固定日程');
          }
        }
      }
    }

    await _validateTodoSkipActions(username, pendingActions);

    final result = AiTodoActionExecutor.execute(
      actions: pendingActions,
      existingTodos: existingTodos,
      existingTimeLogs: existingTimeLogs,
      existingCountdowns: existingCountdowns,
      existingTodoGroups: existingGroups,
      existingPomodoroTags: existingTags,
      existingPlanBlocks: existingPlanBlocks,
      existingFixedSchedules: existingFixedSchedules,
      categoryReminderDefaults: categoryReminderDefaults,
    );

    if (!result.hasChanges) {
      throw StateError('未能生成有效变更，请检查 ID、时间格式或必填字段');
    }

    final plannedNewTodos = result.newTodos
        .where(
          (todo) =>
              result.newPlanBlocks.any((block) => block.todoId == todo.id),
        )
        .toList();
    if (plannedNewTodos.isNotEmpty) {
      await AiPlanDraftRepository.save(
        username: username,
        newTodos: plannedNewTodos,
        blocks: result.newPlanBlocks,
        operatorName: operatorName,
      );
      result.markWriteGroupAdded(AiTodoActionWriteGroup.newPlanBlocks);
    }

    final changedHabits = await AiTodoActionExecutor.saveHabitActions(
      username: username,
      actions: result.newHabitActions,
    );
    for (final habit in changedHabits) {
      final isDelete = pendingActions.any(
        (action) =>
            action.type == AiTodoActionType.deleteHabit &&
            action.habitUuid == habit.uuid,
      );
      final isCreate = pendingActions.any(
        (action) =>
            action.type == AiTodoActionType.createHabit &&
            action.title == habit.name,
      );
      await _recordAuditLog(
        username: username,
        targetTable: 'habit_goals',
        targetUuid: habit.uuid,
        opType: isDelete ? 'DELETE' : (isCreate ? 'INSERT' : 'UPDATE'),
        afterData: habit.toJson(),
      );
    }

    final standaloneNewTodos = result.newTodos
        .where(
          (todo) => !plannedNewTodos.any((planned) => planned.id == todo.id),
        )
        .toList();
    if (standaloneNewTodos.isNotEmpty || result.updatedTodos.isNotEmpty) {
      final mergedTodos = AiTodoActionExecutor.mergeTodoUpdates(
        allTodos,
        standaloneNewTodos,
        result.updatedTodos,
      );
      await StorageService.saveTodos(
        username,
        mergedTodos,
        sync: true,
        expectedTodoBaselines: expectedTodoBaselines.isEmpty
            ? null
            : expectedTodoBaselines,
        expectedSeriesMembership: expectedSeriesMembership.isEmpty
            ? null
            : expectedSeriesMembership,
        auditOperatorName: operatorName,
      );
      result.markWriteGroupAdded(AiTodoActionWriteGroup.newTodos);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.updatedTodos);
    }

    if (result.newTimeLogs.isNotEmpty || result.updatedTimeLogs.isNotEmpty) {
      final merged = AiTodoActionExecutor.mergeTimeLogUpdates(
        existingTimeLogs,
        result.newTimeLogs,
        result.updatedTimeLogs,
      );
      await StorageService.saveTimeLogs(username, merged, sync: true);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.timeLogs);
      for (final log in result.newTimeLogs) {
        await _recordAuditLog(
          username: username,
          targetTable: 'time_logs',
          targetUuid: log.id,
          opType: 'INSERT',
          afterData: log.toJson(),
        );
      }
      for (final log in result.updatedTimeLogs) {
        final before = existingTimeLogs
            .where((item) => item.id == log.id)
            .firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'time_logs',
          targetUuid: log.id,
          opType: log.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: log.toJson(),
          teamUuid: log.teamUuid,
        );
      }
    }

    if (result.newCountdowns.isNotEmpty ||
        result.updatedCountdowns.isNotEmpty) {
      final merged = AiTodoActionExecutor.mergeCountdownUpdates(
        existingCountdowns,
        result.newCountdowns,
        result.updatedCountdowns,
      );
      await StorageService.saveCountdowns(username, merged, sync: true);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.countdowns);
      for (final item in result.newCountdowns) {
        await _recordAuditLog(
          username: username,
          targetTable: 'countdowns',
          targetUuid: item.id,
          opType: 'INSERT',
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
      for (final item in result.updatedCountdowns) {
        final before = existingCountdowns
            .where((c) => c.id == item.id)
            .firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'countdowns',
          targetUuid: item.id,
          opType: item.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
    }

    if (result.newTodoGroups.isNotEmpty ||
        result.updatedTodoGroups.isNotEmpty) {
      final merged = AiTodoActionExecutor.mergeTodoGroupUpdates(
        existingGroups,
        result.newTodoGroups,
        result.updatedTodoGroups,
      );
      await StorageService.saveTodoGroups(username, merged, sync: true);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.todoGroups);
      for (final item in result.newTodoGroups) {
        await _recordAuditLog(
          username: username,
          targetTable: 'todo_groups',
          targetUuid: item.id,
          opType: 'INSERT',
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
      for (final item in result.updatedTodoGroups) {
        final before = existingGroups.where((g) => g.id == item.id).firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'todo_groups',
          targetUuid: item.id,
          opType: item.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
    }

    if (result.newPomodoroTags.isNotEmpty ||
        result.updatedPomodoroTags.isNotEmpty) {
      final merged = AiTodoActionExecutor.mergePomodoroTagUpdates(
        existingTags,
        result.newPomodoroTags,
        result.updatedPomodoroTags,
      );
      await PomodoroService.saveTags(merged);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.pomodoroTags);
      for (final item in result.newPomodoroTags) {
        await _recordAuditLog(
          username: username,
          targetTable: 'pomodoro_tags',
          targetUuid: item.uuid,
          opType: 'INSERT',
          afterData: item.toJson(),
        );
      }
      for (final item in result.updatedPomodoroTags) {
        final before = existingTags
            .where((t) => t.uuid == item.uuid)
            .firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'pomodoro_tags',
          targetUuid: item.uuid,
          opType: item.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: item.toJson(),
        );
      }
    }

    if (result.newPlanBlocks.isNotEmpty ||
        result.updatedPlanBlocks.isNotEmpty) {
      final toSave = [
        if (plannedNewTodos.isEmpty) ...result.newPlanBlocks,
        ...result.updatedPlanBlocks,
      ];
      if (toSave.isNotEmpty) {
        await StorageService.savePlanBlocks(username, toSave, sync: true);
      }
      if (plannedNewTodos.isEmpty) {
        result.markWriteGroupAdded(AiTodoActionWriteGroup.newPlanBlocks);
        for (final item in result.newPlanBlocks) {
          await _recordAuditLog(
            username: username,
            targetTable: 'todo_plan_blocks',
            targetUuid: item.uuid,
            opType: 'INSERT',
            afterData: item.toJson(),
          );
        }
      }
      result.markWriteGroupAdded(AiTodoActionWriteGroup.updatedPlanBlocks);
      for (final item in result.updatedPlanBlocks) {
        final before = existingPlanBlocks
            .where((b) => b.uuid == item.uuid)
            .firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'todo_plan_blocks',
          targetUuid: item.uuid,
          opType: item.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: item.toJson(),
        );
      }
    }

    if (result.newFixedSchedules.isNotEmpty ||
        result.updatedFixedSchedules.isNotEmpty) {
      await StorageService.saveFixedSchedules(username, [
        ...result.newFixedSchedules,
        ...result.updatedFixedSchedules,
      ], sync: true);
      result.markWriteGroupAdded(AiTodoActionWriteGroup.fixedSchedules);
      try {
        await ReminderScheduleService.scheduleFromStorage(
          username,
          force: true,
        );
      } catch (_) {
        // Notification scheduling errors must not fail an already committed write.
      }
      for (final item in result.newFixedSchedules) {
        await _recordAuditLog(
          username: username,
          targetTable: 'fixed_schedules',
          targetUuid: item.id,
          opType: 'INSERT',
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
      for (final item in result.updatedFixedSchedules) {
        final before = existingFixedSchedules
            .where((s) => s.id == item.id)
            .firstOrNull;
        await _recordAuditLog(
          username: username,
          targetTable: 'fixed_schedules',
          targetUuid: item.id,
          opType: item.isDeleted ? 'DELETE' : 'UPDATE',
          beforeData: before?.toJson(),
          afterData: item.toJson(),
          teamUuid: item.teamUuid,
        );
      }
    }

    var executedPomodoroActions = 0;
    final pomodoroDetails = <Map<String, dynamic>>[];
    for (final action in result.pomodoroActions) {
      final outcome = await _executePomodoroAction(
        username: username,
        action: action,
        allTodos: allTodos,
      );
      action.isAdded = outcome['executed'] == true;
      if (action.isAdded) {
        executedPomodoroActions++;
      }
      pomodoroDetails.add(outcome);
    }
    if (result.pomodoroActions.isNotEmpty &&
        executedPomodoroActions == 0 &&
        !result.hasNonPomodoroChanges) {
      final reason =
          pomodoroDetails.firstOrNull?['message']?.toString() ??
          '番茄钟操作未执行（状态冲突或目标不可用）';
      throw StateError(reason);
    }

    final counts = <String, int>{
      if (result.newTodos.isNotEmpty) 'newTodos': result.newTodos.length,
      if (result.updatedTodos.isNotEmpty)
        'updatedTodos': result.updatedTodos.length,
      if (result.newFixedSchedules.isNotEmpty)
        'newFixedSchedules': result.newFixedSchedules.length,
      if (result.updatedFixedSchedules.isNotEmpty)
        'updatedFixedSchedules': result.updatedFixedSchedules.length,
      if (result.newPlanBlocks.isNotEmpty)
        'newPlanBlocks': result.newPlanBlocks.length,
      if (result.updatedPlanBlocks.isNotEmpty)
        'updatedPlanBlocks': result.updatedPlanBlocks.length,
      if (result.newTimeLogs.isNotEmpty)
        'newTimeLogs': result.newTimeLogs.length,
      if (result.updatedTimeLogs.isNotEmpty)
        'updatedTimeLogs': result.updatedTimeLogs.length,
      if (result.newCountdowns.isNotEmpty)
        'newCountdowns': result.newCountdowns.length,
      if (result.updatedCountdowns.isNotEmpty)
        'updatedCountdowns': result.updatedCountdowns.length,
      if (result.newTodoGroups.isNotEmpty)
        'newTodoGroups': result.newTodoGroups.length,
      if (result.updatedTodoGroups.isNotEmpty)
        'updatedTodoGroups': result.updatedTodoGroups.length,
      if (result.newPomodoroTags.isNotEmpty)
        'newPomodoroTags': result.newPomodoroTags.length,
      if (result.updatedPomodoroTags.isNotEmpty)
        'updatedPomodoroTags': result.updatedPomodoroTags.length,
      if (changedHabits.isNotEmpty) 'habits': changedHabits.length,
      if (executedPomodoroActions > 0)
        'pomodoroActions': executedPomodoroActions,
    };

    return AiActionApplyResult(
      summary: '操作已保存并加入同步队列',
      counts: counts,
      items: {
        if (result.newTodos.isNotEmpty)
          'newTodoIds': [for (final item in result.newTodos) item.id],
        if (result.updatedTodos.isNotEmpty)
          'updatedTodoIds': [for (final item in result.updatedTodos) item.id],
        if (result.newFixedSchedules.isNotEmpty)
          'newScheduleIds': [
            for (final item in result.newFixedSchedules) item.id,
          ],
        if (result.updatedFixedSchedules.isNotEmpty)
          'updatedScheduleIds': [
            for (final item in result.updatedFixedSchedules) item.id,
          ],
        if (result.newPlanBlocks.isNotEmpty)
          'newPlanBlockIds': [
            for (final item in result.newPlanBlocks) item.uuid,
          ],
        if (result.updatedPlanBlocks.isNotEmpty)
          'updatedPlanBlockIds': [
            for (final item in result.updatedPlanBlocks) item.uuid,
          ],
        if (result.newTimeLogs.isNotEmpty)
          'newTimeLogIds': [for (final item in result.newTimeLogs) item.id],
        if (result.updatedTimeLogs.isNotEmpty)
          'updatedTimeLogIds': [
            for (final item in result.updatedTimeLogs) item.id,
          ],
        if (result.newCountdowns.isNotEmpty)
          'newCountdownIds': [for (final item in result.newCountdowns) item.id],
        if (result.updatedCountdowns.isNotEmpty)
          'updatedCountdownIds': [
            for (final item in result.updatedCountdowns) item.id,
          ],
        if (result.newTodoGroups.isNotEmpty)
          'newTodoGroupIds': [for (final item in result.newTodoGroups) item.id],
        if (result.updatedTodoGroups.isNotEmpty)
          'updatedTodoGroupIds': [
            for (final item in result.updatedTodoGroups) item.id,
          ],
        if (result.newPomodoroTags.isNotEmpty)
          'newPomodoroTagIds': [
            for (final item in result.newPomodoroTags) item.uuid,
          ],
        if (result.updatedPomodoroTags.isNotEmpty)
          'updatedPomodoroTagIds': [
            for (final item in result.updatedPomodoroTags) item.uuid,
          ],
        if (changedHabits.isNotEmpty)
          'habitIds': [for (final item in changedHabits) item.uuid],
        if (pomodoroDetails.isNotEmpty) 'pomodoro': pomodoroDetails,
      },
    );
  }

  /// Marks a single todo completed or restores it to pending.
  Future<AiActionApplyResult> setTodoCompletion({
    required String todoId,
    required bool completed,
    bool allowTeamData = false,
  }) async {
    final trimmedId = todoId.trim();
    if (trimmedId.isEmpty) {
      throw const FormatException('缺少 todoId');
    }
    if (completed) {
      return applyTodoActions([
        AiTodoAction(type: AiTodoActionType.completeTodo, todoId: trimmedId),
      ], allowTeamData: allowTeamData);
    }

    final username = await resolveUsername();
    final target = await StorageService.getTodoByUuid(username, trimmedId);
    if (target == null || target.isDeleted) {
      throw StateError('找不到待办: $trimmedId');
    }
    if (!allowTeamData && target.teamUuid?.trim().isNotEmpty == true) {
      throw StateError('当前 MCP 配置不允许修改团队待办');
    }
    if (!target.isDone && !target.isSkipped) {
      return AiActionApplyResult(
        summary: '待办已是未完成状态',
        counts: const {'updatedTodos': 0},
        items: {
          'updatedTodoIds': [target.id],
        },
      );
    }
    final allTodos = await StorageService.getTodos(username);
    final updated = TodoItem.fromJson(target.toJson())
      ..isDone = false
      ..isSkipped = false
      ..isSkippedSyncPending = target.isSkipped
      ..completedAt = null
      ..markAsChanged();
    final merged = AiTodoActionExecutor.mergeTodoUpdates(allTodos, const [], [
      updated,
    ]);
    await StorageService.saveTodos(
      username,
      merged,
      sync: true,
      auditOperatorName: operatorName,
    );
    return AiActionApplyResult(
      summary: '已恢复待办「${updated.title}」',
      counts: const {'updatedTodos': 1},
      items: {
        'updatedTodoIds': [updated.id],
      },
    );
  }

  /// Creates and persists a finance transaction from validated MCP arguments.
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
    if (amountMinor <= 0 || amountMinor > maxFinanceAmountMinor) {
      throw const FormatException('金额无效，必须大于 0');
    }
    if (!isFinanceDateKey(transactionDate)) {
      throw const FormatException('transactionDate 必须为 yyyy-MM-dd');
    }
    if (type == FinanceTransactionType.transfer) {
      throw const FormatException('MCP 暂不支持直接创建互转交易');
    }

    final username = await resolveUsername();
    final values = await Future.wait<dynamic>([
      FinanceRepository.getCategories(includeArchived: true),
      FinanceRepository.getPaymentMethods(includeArchived: true),
    ]);
    final categories = values[0] as List<FinanceCategory>;
    final paymentMethods = values[1] as List<FinancePaymentMethod>;

    final resolvedCategoryUuid = _resolveCategoryUuid(
      categories: categories,
      type: type,
      requestedUuid: categoryUuid,
      requestedName: categoryName,
    );
    final resolvedPaymentUuid = _resolvePaymentMethodUuid(
      paymentMethods: paymentMethods,
      requestedUuid: paymentMethodUuid,
      requestedName: paymentMethodName,
    );

    final transaction = FinanceTransaction(
      type: type,
      amountMinor: amountMinor,
      categoryUuid: resolvedCategoryUuid,
      paymentMethodUuid: resolvedPaymentUuid,
      transactionDate: transactionDate,
      merchant: merchant?.trim().isNotEmpty == true ? merchant!.trim() : null,
      note: note?.trim().isNotEmpty == true ? note!.trim() : null,
      source: FinanceEntrySource.ai,
    );
    await FinanceRepository.saveTransaction(transaction);
    await _recordAuditLog(
      username: username,
      targetTable: 'finance_transactions',
      targetUuid: transaction.uuid,
      opType: 'INSERT',
      afterData: transaction.toMap(),
    );

    return AiActionApplyResult(
      summary:
          '已记录${type.label} ${formatFinanceAmount(transaction.amountMinor)}',
      counts: const {'newTransactions': 1},
      items: {
        'transaction': {
          'id': transaction.uuid,
          'type': transaction.type.name,
          'amount_minor': transaction.amountMinor,
          'date': transaction.transactionDate,
          'category_id': transaction.categoryUuid,
          'payment_method_id': transaction.paymentMethodUuid,
          'merchant': transaction.merchant,
          'note': transaction.note,
        },
      },
    );
  }

  /// Applies an update or soft-delete [FinanceAiAction] directly to storage.
  Future<AiActionApplyResult> applyFinanceAction(
    FinanceAiAction action, {
    bool allowDelete = false,
  }) async {
    if (!action.isMutation) {
      throw const FormatException('仅支持 update_finance 或 delete_finance');
    }
    final id = action.transactionId?.trim();
    if (id == null || id.isEmpty) {
      throw const FormatException('缺少 transactionId');
    }

    final existing = await FinanceRepository.getTransaction(id);
    if (existing == null || existing.isDeleted) {
      throw StateError('账单不存在或已删除: $id');
    }

    final username = await resolveUsername();
    if (action.type == FinanceAiActionType.delete) {
      if (!allowDelete) {
        throw StateError('当前 MCP 配置不允许删除账单');
      }
      await FinanceRepository.deleteTransaction(id);
      await _recordAuditLog(
        username: username,
        targetTable: 'finance_transactions',
        targetUuid: id,
        opType: 'DELETE',
        beforeData: existing.toMap(),
      );
      return AiActionApplyResult(
        summary: '账单已移入回收站',
        counts: const {'deletedTransactions': 1},
        items: {'deletedTransactionId': id},
      );
    }

    final type = action.hasType && action.transactionType != null
        ? action.transactionType!
        : existing.type;
    final values = await Future.wait<dynamic>([
      FinanceRepository.getCategories(includeArchived: true),
      FinanceRepository.getPaymentMethods(includeArchived: true),
    ]);
    final categories = values[0] as List<FinanceCategory>;
    final paymentMethods = values[1] as List<FinancePaymentMethod>;

    var categoryUuid = existing.categoryUuid;
    if (action.hasCategory) {
      if (action.categoryUuid == null &&
          (action.categoryName == null ||
              action.categoryName!.trim().isEmpty)) {
        categoryUuid = null;
      } else {
        categoryUuid = _resolveCategoryUuid(
          categories: categories,
          type: type,
          requestedUuid: action.categoryUuid,
          requestedName: action.categoryName,
          fallback: existing.categoryUuid,
        );
      }
    }

    var paymentMethodUuid = existing.paymentMethodUuid;
    if (action.hasPaymentMethod) {
      if (action.paymentMethodUuid == null &&
          (action.paymentMethodName == null ||
              action.paymentMethodName!.trim().isEmpty)) {
        paymentMethodUuid = null;
      } else {
        paymentMethodUuid = _resolvePaymentMethodUuid(
          paymentMethods: paymentMethods,
          requestedUuid: action.paymentMethodUuid,
          requestedName: action.paymentMethodName,
          fallback: existing.paymentMethodUuid,
        );
      }
    }

    final requestedDate = action.transactionDate?.trim();
    final transactionDate =
        action.hasDate &&
            requestedDate != null &&
            isFinanceDateKey(requestedDate)
        ? requestedDate
        : existing.transactionDate;
    final occurredAt = transactionDate == existing.transactionDate
        ? existing.occurredAt
        : financeOccurrenceTimestampForDate(existing, transactionDate);

    final updated = FinanceTransaction(
      uuid: existing.uuid,
      type: type,
      amountMinor: action.hasAmount && action.amountMinor != null
          ? action.amountMinor!
          : existing.amountMinor,
      currencyCode: existing.currencyCode,
      categoryUuid: categoryUuid,
      paymentMethodUuid: paymentMethodUuid,
      transactionDate: transactionDate,
      occurredAt: occurredAt,
      timezoneOffsetMinutes: existing.timezoneOffsetMinutes,
      merchant: action.hasMerchant ? action.merchant : existing.merchant,
      note: action.hasNote ? action.note : existing.note,
      source: existing.source,
      relatedTodoUuid: existing.relatedTodoUuid,
      relatedPlanBlockUuid: existing.relatedPlanBlockUuid,
      relatedTransactionUuid: existing.relatedTransactionUuid,
      isDeleted: false,
      version: existing.version,
      createdAt: existing.createdAt,
      updatedAt: existing.updatedAt,
      deviceId: existing.deviceId,
    );
    if (occurredAt == null) updated.occurredAt = null;

    await FinanceRepository.saveTransaction(updated, original: existing);
    await _recordAuditLog(
      username: username,
      targetTable: 'finance_transactions',
      targetUuid: updated.uuid,
      opType: 'UPDATE',
      beforeData: existing.toMap(),
      afterData: updated.toMap(),
    );

    return AiActionApplyResult(
      summary: '账单已更新',
      counts: const {'updatedTransactions': 1},
      items: {
        'transaction': {
          'id': updated.uuid,
          'type': updated.type.name,
          'amount_minor': updated.amountMinor,
          'date': updated.transactionDate,
          'category_id': updated.categoryUuid,
          'payment_method_id': updated.paymentMethodUuid,
          'merchant': updated.merchant,
          'note': updated.note,
        },
      },
    );
  }

  /// Reads or mutates AI long-term user memories via [AiMemoryService].
  Future<Map<String, dynamic>> applyMemoryAction(
    Map<String, dynamic> arguments, {
    bool allowDelete = false,
  }) async {
    final username = await resolveUsername();
    final action = arguments['action']?.toString().trim().toLowerCase() ?? '';
    if (action == 'list') {
      final enabled = await AiMemoryService.isEnabled(username);
      final items = await AiMemoryService.loadMemories(username);
      return {
        'ok': true,
        'enabled': enabled,
        'memories': [for (final item in items) item.toJson()],
        'count': items.length,
      };
    }
    if (action == 'delete' && !allowDelete) {
      throw StateError('当前 MCP 配置不允许删除 AI 记忆');
    }
    return AiMemoryService.executeToolCall(username, arguments);
  }

  void _assertNoTeamTargetMutation(
    List<AiTodoAction> actions, {
    required List<TodoItem> allTodos,
    required List<TodoGroup> existingGroups,
  }) {
    for (final action in actions) {
      if (action.teamUuid?.trim().isNotEmpty == true ||
          action.teamName?.trim().isNotEmpty == true) {
        throw StateError('当前 MCP 配置不允许操作团队数据');
      }
      if (action.isTodoAction && action.mutatesExistingItem) {
        final target = allTodos
            .where((item) => item.id == action.todoId)
            .firstOrNull;
        if (target?.teamUuid?.trim().isNotEmpty == true) {
          throw StateError('当前 MCP 配置不允许修改团队待办');
        }
      }
      if (action.isTodoGroupAction && action.mutatesExistingItem) {
        final target = existingGroups
            .where((item) => item.id == action.todoId)
            .firstOrNull;
        if (target?.teamUuid?.trim().isNotEmpty == true) {
          throw StateError('当前 MCP 配置不允许修改团队待办分类');
        }
      }
    }
  }

  Future<void> _validateTodoSkipActions(
    String username,
    Iterable<AiTodoAction> actions,
  ) async {
    for (final action in actions.where(
      (action) => action.type == AiTodoActionType.skipTodo,
    )) {
      if (action.recurrenceScope != 'occurrence') {
        throw StateError('跳过操作只能针对一个具体期次');
      }
      final todoId = action.todoId?.trim();
      if (todoId == null || todoId.isEmpty) {
        throw StateError('跳过操作缺少具体待办 ID');
      }
      final latest = await StorageService.getTodoByUuid(username, todoId);
      if (latest == null ||
          latest.isDeleted ||
          latest.isDone ||
          latest.isSkipped ||
          (latest.recurrenceSeriesId?.isNotEmpty != true &&
              latest.recurrence == RecurrenceType.none)) {
        throw StateError('这期待办状态已变化或已不存在，请重新查询后再操作');
      }
      final linkedPlans = await StorageService.getPlanBlocksByTodo(
        username,
        todoId,
      );
      final run = await PomodoroService.loadRunState();
      final runFocusesTodo =
          run != null &&
          {
            PomodoroPhase.focusing,
            PomodoroPhase.breaking,
            PomodoroPhase.remoteWatching,
          }.contains(run.phase) &&
          (run.todoUuid == todoId ||
              (run.planBlockId?.isNotEmpty == true &&
                  linkedPlans.any((block) => block.id == run.planBlockId)));
      if (runFocusesTodo) {
        throw StateError('这期待办正在专注，请先结束当前专注再跳过');
      }
    }
  }

  Future<Map<String, dynamic>> _executePomodoroAction({
    required String username,
    required AiTodoAction action,
    required List<TodoItem> allTodos,
  }) async {
    switch (action.type) {
      case AiTodoActionType.startPlanBlockPomodoro:
        final blockId = action.planBlockId?.trim();
        if (blockId == null || blockId.isEmpty) {
          return {'executed': false, 'message': '缺少 planBlockId'};
        }
        final blocks = await StorageService.getPlanBlocks(username);
        final block = blocks
            .where((item) => item.uuid == blockId && !item.isDeleted)
            .firstOrNull;
        if (block == null) {
          return {'executed': false, 'message': '找不到规划块: $blockId'};
        }
        final existing = await PomodoroService.loadRunState();
        if (existing != null &&
            existing.phase != PomodoroPhase.idle &&
            existing.phase != PomodoroPhase.finished) {
          return {'executed': false, 'message': '当前已有运行中的番茄钟，请先结束'};
        }
        final boundTodo = allTodos
            .where(
              (todo) =>
                  todo.id == block.todoId && !todo.isDeleted && !todo.isDone,
            )
            .firstOrNull;
        if (boundTodo == null) {
          return {'executed': false, 'message': '规划块关联待办不存在或已完成'};
        }
        final settings = await PomodoroService.getSettings();
        final startResult = await PomodoroControlService.startFocus(
          settings: settings,
          boundTodo: boundTodo,
          tagUuids: action.tagUuids,
          durationMinutes: action.durationMinutes ?? block.plannedMinutes,
          planBlockId: block.uuid,
          ensureSyncConnection: true,
        );
        return {
          'executed': true,
          'action': 'start_plan_block_pomodoro',
          'sessionUuid': startResult.state.sessionUuid,
          'planBlockId': block.uuid,
          'todoId': boundTodo.id,
        };

      case AiTodoActionType.startPomodoro:
        final existing = await PomodoroService.loadRunState();
        if (existing != null &&
            existing.phase != PomodoroPhase.idle &&
            existing.phase != PomodoroPhase.finished) {
          return {'executed': false, 'message': '当前已有运行中的番茄钟，请先结束'};
        }
        final settings = await PomodoroService.getSettings();
        TodoItem? boundTodo;
        if (action.todoId?.trim().isNotEmpty == true) {
          boundTodo = allTodos
              .where((item) => item.id == action.todoId!.trim())
              .firstOrNull;
        }
        boundTodo ??= action.title?.trim().isNotEmpty == true
            ? TodoItem(id: '', title: action.title!.trim())
            : null;
        final startResult = await PomodoroControlService.startFocus(
          settings: settings,
          boundTodo: boundTodo,
          tagUuids: action.tagUuids,
          durationMinutes: action.durationMinutes,
          ensureSyncConnection: true,
        );
        return {
          'executed': true,
          'action': 'start_pomodoro',
          'sessionUuid': startResult.state.sessionUuid,
          'todoTitle': boundTodo?.title,
        };

      case AiTodoActionType.stopPomodoro:
        final stopped = await PomodoroControlService.stopCurrentFocus(
          username: username,
          status: action.status == 'completed'
              ? PomodoroRecordStatus.completed
              : PomodoroRecordStatus.interrupted,
          markTodoComplete: action.status == 'completed',
          ensureSyncConnection: true,
        );
        return {
          'executed': stopped,
          'action': 'stop_pomodoro',
          if (!stopped) 'message': '当前没有运行中的番茄钟',
        };

      default:
        return {'executed': false, 'message': '不支持的番茄钟动作'};
    }
  }

  Future<void> _recordAuditLog({
    required String username,
    required String targetTable,
    required String targetUuid,
    required String opType,
    Map<String, dynamic>? beforeData,
    Map<String, dynamic>? afterData,
    String? teamUuid,
  }) async {
    try {
      final db = await DatabaseHelper.instance.databaseForUser(username);
      await DatabaseHelper.instance.insertLocalAuditLog(
        databaseOverride: db,
        teamUuid: teamUuid,
        userId: ApiService.currentUserId,
        targetTable: targetTable,
        targetUuid: targetUuid,
        opType: opType,
        beforeData: beforeData,
        afterData: afterData,
        operatorName: operatorName,
      );
    } catch (_) {
      // Audit logging must not roll back a successful write.
    }
  }

  static Future<List<Team>> _loadLocalTeams(String username) async {
    try {
      final db = await DatabaseHelper.instance.databaseForUser(username);
      final rows = await db.query('teams');
      return [for (final row in rows) Team.fromJson(row)];
    } catch (_) {
      return const [];
    }
  }

  static String? _resolveCategoryUuid({
    required List<FinanceCategory> categories,
    required FinanceTransactionType type,
    String? requestedUuid,
    String? requestedName,
    String? fallback,
  }) {
    final categoryType = type == FinanceTransactionType.income
        ? FinanceCategoryType.income
        : FinanceCategoryType.expense;
    final trimmedUuid = requestedUuid?.trim();
    if (trimmedUuid != null && trimmedUuid.isNotEmpty) {
      final byId = categories
          .where(
            (item) =>
                item.uuid == trimmedUuid &&
                item.type == categoryType &&
                !item.isDeleted,
          )
          .firstOrNull;
      if (byId != null) return byId.uuid;
    }
    final wanted = _normalizeFinanceOption(requestedName);
    if (wanted.isNotEmpty) {
      final matches = categories
          .where((item) => item.type == categoryType && !item.isDeleted)
          .where(
            (item) =>
                _normalizeFinanceOption(item.name) == wanted ||
                _normalizeFinanceOption(
                      financeCategoryDisplayName(item, categories),
                    ) ==
                    wanted,
          )
          .map((item) => item.uuid)
          .toSet();
      if (matches.length == 1) return matches.single;
    }
    return fallback;
  }

  static String? _resolvePaymentMethodUuid({
    required List<FinancePaymentMethod> paymentMethods,
    String? requestedUuid,
    String? requestedName,
    String? fallback,
  }) {
    final trimmedUuid = requestedUuid?.trim();
    if (trimmedUuid != null && trimmedUuid.isNotEmpty) {
      final byId = paymentMethods
          .where((item) => item.uuid == trimmedUuid && !item.isDeleted)
          .firstOrNull;
      if (byId != null) return byId.uuid;
    }
    final wanted = _normalizeFinanceOption(requestedName);
    if (wanted.isNotEmpty) {
      final matches = paymentMethods
          .where((item) => !item.isDeleted)
          .where((item) => _normalizeFinanceOption(item.name) == wanted)
          .map((item) => item.uuid)
          .toSet();
      if (matches.length == 1) return matches.single;
    }
    return fallback;
  }

  static String _normalizeFinanceOption(String? value) {
    return (value ?? '')
        .replaceAll(_financeOptionLeadingPunctuationPattern, '')
        .trim()
        .toLowerCase();
  }
}
