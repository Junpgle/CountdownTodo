import 'dart:math' as math;

import 'package:permission_handler/permission_handler.dart';

import '../features/habits/models/habit_goal.dart';
import '../features/habits/models/habit_goal_rule.dart';
import '../features/habits/repositories/habit_repository.dart';
import '../features/habits/services/habit_progress_calculator.dart';
import '../models.dart';
import '../storage_service.dart';
import 'ai_device_context_service.dart';
import 'ai_query_tool_service.dart';
import 'course_service.dart';
import 'database_helper.dart';
import 'pomodoro_service.dart';
import 'pomodoro_sync_service.dart';

/// Headless data loader backing [AiQueryToolService] for both the in-app AI
/// assistant and the desktop MCP server.
class AiQueryDataSource {
  AiQueryDataSource({
    Future<String> Function()? resolveUsername,
    this.coursesProvider,
    this.teamsProvider,
    this.conflictsProvider,
    this.requestLocationPermission,
    this.allowTeamData = true,
    this.loadTodosOverride,
    this.loadTodoGroupsOverride,
    this.loadFixedSchedulesOverride,
    this.loadPlanBlocksOverride,
    this.loadTimeLogsOverride,
    this.loadCountdownsOverride,
    this.loadPomodoroRecordsOverride,
    this.loadPomodoroTagsOverride,
    this.loadCoursesOverride,
    this.loadTeamsOverride,
    this.loadScreenTimeHistoryOverride,
    this.loadHabitGoalsOverride,
    this.loadHabitRulesOverride,
    this.loadSemestersOverride,
    this.loadActiveSemesterIdOverride,
    this.loadActiveFocusOverride,
  }) : resolveUsername = resolveUsername ?? defaultResolveUsername;

  static Future<String> defaultResolveUsername() async {
    final session = (await StorageService.getLoginSession())?.trim();
    return (session != null && session.isNotEmpty) ? session : 'default';
  }

  final Future<String> Function() resolveUsername;
  final List<CourseItem> Function()? coursesProvider;
  final List<Team> Function()? teamsProvider;
  final List<ConflictInfo> Function()? conflictsProvider;
  final Future<PermissionStatus> Function()? requestLocationPermission;
  final bool allowTeamData;

  final Future<List<TodoItem>> Function(String username)? loadTodosOverride;
  final Future<List<TodoGroup>> Function(String username)?
  loadTodoGroupsOverride;
  final Future<List<FixedScheduleItem>> Function(String username)?
  loadFixedSchedulesOverride;
  final Future<List<TodoPlanBlock>> Function(String username)?
  loadPlanBlocksOverride;
  final Future<List<TimeLogItem>> Function(String username)?
  loadTimeLogsOverride;
  final Future<List<CountdownItem>> Function(String username)?
  loadCountdownsOverride;
  final Future<List<PomodoroRecord>> Function()? loadPomodoroRecordsOverride;
  final Future<List<PomodoroTag>> Function()? loadPomodoroTagsOverride;
  final Future<List<CourseItem>> Function(String username)? loadCoursesOverride;
  final Future<List<Team>> Function(String username)? loadTeamsOverride;
  final Future<Map<String, List<dynamic>>> Function({
    required String username,
    required String fromDate,
    required String toDate,
  })?
  loadScreenTimeHistoryOverride;
  final Future<List<HabitGoal>> Function()? loadHabitGoalsOverride;
  final Future<List<HabitGoalRuleRevision>> Function()? loadHabitRulesOverride;
  final Future<List<SemesterInfo>> Function()? loadSemestersOverride;
  final Future<String> Function()? loadActiveSemesterIdOverride;
  final Future<Map<String, dynamic>> Function()? loadActiveFocusOverride;

  Future<Map<String, dynamic>> loadActiveFocus() {
    if (loadActiveFocusOverride != null) return loadActiveFocusOverride!();
    return readActiveFocusSnapshot();
  }

  static Future<Map<String, dynamic>> readActiveFocusSnapshot({
    PomodoroRunState? localState,
    CrossDevicePomodoroState? remoteState,
    bool readSystemState = true,
    DateTime? now,
  }) async {
    final nowDate = now ?? DateTime.now();
    final nowMs = nowDate.millisecondsSinceEpoch;
    var resolvedLocal = localState;
    if (resolvedLocal == null && readSystemState) {
      try {
        resolvedLocal = await PomodoroService.loadRunState();
      } catch (_) {
        resolvedLocal = null;
      }
    }
    if (resolvedLocal != null && resolvedLocal.phase != PomodoroPhase.idle) {
      final isPaused = resolvedLocal.isPaused;
      final refMs = isPaused
          ? (resolvedLocal.pauseStartMs > 0
                ? resolvedLocal.pauseStartMs
                : (resolvedLocal.pausedAtMs > 0
                      ? resolvedLocal.pausedAtMs
                      : nowMs))
          : nowMs;
      final elapsedSeconds = resolvedLocal.sessionStartMs > 0
          ? PomodoroRunState.computeActualSeconds(
              resolvedLocal.sessionStartMs,
              resolvedLocal.accumulatedMs,
              endMs: refMs,
            )
          : 0;
      final isCountUp = resolvedLocal.mode == TimerMode.countUp;
      final isBreaking = resolvedLocal.phase == PomodoroPhase.breaking;
      final plannedSeconds = isBreaking
          ? resolvedLocal.breakSeconds
          : (isCountUp ? 0 : resolvedLocal.plannedFocusSeconds);
      final remainingSeconds = !isCountUp && resolvedLocal.targetEndMs > 0
          ? math.max(0, ((resolvedLocal.targetEndMs - refMs) / 1000).ceil())
          : null;
      final todoTitle = resolvedLocal.todoTitle?.trim();
      final fallbackTitle = isBreaking ? '番茄休息' : '自由专注';
      final title = (todoTitle != null && todoTitle.isNotEmpty)
          ? todoTitle
          : fallbackTitle;
      final note = resolvedLocal.note?.trim();
      return {
        'active': true,
        'source': 'local',
        'phase': resolvedLocal.phase.name,
        'status': isPaused ? 'paused' : 'running',
        'is_paused': isPaused,
        'mode': resolvedLocal.mode.name,
        'session_uuid': resolvedLocal.sessionUuid,
        if (resolvedLocal.todoUuid?.trim().isNotEmpty == true)
          'todo_uuid': resolvedLocal.todoUuid,
        if (todoTitle?.isNotEmpty == true) 'todo_title': todoTitle,
        'title': title,
        if (resolvedLocal.planBlockId?.trim().isNotEmpty == true)
          'plan_block_id': resolvedLocal.planBlockId,
        if (resolvedLocal.habitUuid?.trim().isNotEmpty == true)
          'habit_uuid': resolvedLocal.habitUuid,
        'tags': List<String>.from(resolvedLocal.tagNames),
        if (note != null && note.isNotEmpty) 'note': note,
        if (resolvedLocal.sessionStartMs > 0)
          'started_at': DateTime.fromMillisecondsSinceEpoch(
            resolvedLocal.sessionStartMs,
          ).toIso8601String(),
        if (!isCountUp && resolvedLocal.targetEndMs > 0)
          'target_end_at': DateTime.fromMillisecondsSinceEpoch(
            resolvedLocal.targetEndMs,
          ).toIso8601String(),
        'elapsed_seconds': elapsedSeconds,
        'elapsed_minutes': elapsedSeconds ~/ 60,
        'elapsed_display': PomodoroService.formatDuration(elapsedSeconds),
        'planned_seconds': plannedSeconds,
        'remaining_seconds': ?remainingSeconds,
        'current_cycle': resolvedLocal.currentCycle,
        'total_cycles': resolvedLocal.totalCycles,
      };
    }

    var resolvedRemote = remoteState;
    if (resolvedRemote == null && readSystemState) {
      try {
        resolvedRemote = PomodoroSyncService.instance.activeRemoteFocus;
      } catch (_) {
        resolvedRemote = null;
      }
    }
    if (resolvedRemote != null) {
      final isPaused = resolvedRemote.isPaused == true;
      final refMs = isPaused
          ? ((resolvedRemote.pauseStartMs ?? 0) > 0
                ? resolvedRemote.pauseStartMs!
                : ((resolvedRemote.pausedAtMs ?? 0) > 0
                      ? resolvedRemote.pausedAtMs!
                      : nowMs))
          : nowMs;
      final startedMs = resolvedRemote.timestamp ?? 0;
      final accumulatedMs = math.max(0, resolvedRemote.accumulatedMs ?? 0);
      final elapsedSeconds = startedMs > 0
          ? PomodoroRunState.computeActualSeconds(
              startedMs,
              accumulatedMs,
              endMs: refMs,
            )
          : 0;
      final isCountUp = resolvedRemote.mode == 1;
      final plannedSeconds = math.max(
        0,
        resolvedRemote.plannedFocusSeconds ?? resolvedRemote.duration ?? 0,
      );
      final targetEndMs = resolvedRemote.targetEndMs ?? 0;
      final remainingSeconds = !isCountUp && targetEndMs > 0
          ? math.max(0, ((targetEndMs - refMs) / 1000).ceil())
          : null;
      final todoTitle = resolvedRemote.todoTitle?.trim();
      final note = resolvedRemote.note?.trim();
      final deviceName = resolvedRemote.sourceDeviceName?.trim();
      return {
        'active': true,
        'source': 'remote',
        'phase': 'focusing',
        'status': isPaused ? 'paused' : 'running',
        'is_paused': isPaused,
        'mode': isCountUp ? 'countUp' : 'countdown',
        if (resolvedRemote.sessionUuid?.trim().isNotEmpty == true)
          'session_uuid': resolvedRemote.sessionUuid,
        if (resolvedRemote.todoUuid?.trim().isNotEmpty == true)
          'todo_uuid': resolvedRemote.todoUuid,
        if (todoTitle?.isNotEmpty == true) 'todo_title': todoTitle,
        'title': (todoTitle != null && todoTitle.isNotEmpty)
            ? todoTitle
            : '自由专注',
        if (resolvedRemote.planBlockId?.trim().isNotEmpty == true)
          'plan_block_id': resolvedRemote.planBlockId,
        'tags': List<String>.from(resolvedRemote.tags),
        if (note != null && note.isNotEmpty) 'note': note,
        if (startedMs > 0)
          'started_at': DateTime.fromMillisecondsSinceEpoch(startedMs)
              .toIso8601String(),
        if (!isCountUp && targetEndMs > 0)
          'target_end_at': DateTime.fromMillisecondsSinceEpoch(targetEndMs)
              .toIso8601String(),
        'elapsed_seconds': elapsedSeconds,
        'elapsed_minutes': elapsedSeconds ~/ 60,
        'elapsed_display': PomodoroService.formatDuration(elapsedSeconds),
        'planned_seconds': plannedSeconds,
        'remaining_seconds': ?remainingSeconds,
        if (resolvedRemote.currentCycle != null)
          'current_cycle': resolvedRemote.currentCycle,
        if (resolvedRemote.totalCycles != null)
          'total_cycles': resolvedRemote.totalCycles,
        if (deviceName != null && deviceName.isNotEmpty)
          'source_device_name': deviceName,
      };
    }

    return const {'active': false, 'status': 'idle'};
  }

  static String formatActiveFocusPromptBlock(Map<String, dynamic> snapshot) {
    if (snapshot['active'] != true) return '';
    final phase = snapshot['phase']?.toString() ?? 'focusing';
    final title = snapshot['title']?.toString().trim();
    final isPaused = snapshot['is_paused'] == true;
    final mode = snapshot['mode']?.toString() == 'countUp' ? '正计时' : '倒计时';
    final elapsedSeconds = (snapshot['elapsed_seconds'] as num?)?.toInt() ?? 0;
    final elapsedText =
        snapshot['elapsed_display']?.toString().trim().isNotEmpty == true
        ? snapshot['elapsed_display'].toString().trim()
        : PomodoroService.formatDuration(elapsedSeconds);
    final plannedSeconds = (snapshot['planned_seconds'] as num?)?.toInt() ?? 0;
    final remainingSeconds = (snapshot['remaining_seconds'] as num?)?.toInt();
    final tags = (snapshot['tags'] as List?)
        ?.map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final note = snapshot['note']?.toString().trim();
    final deviceName = snapshot['source_device_name']?.toString().trim();
    final startedAtRaw = snapshot['started_at']?.toString();
    final startedAt = startedAtRaw == null
        ? null
        : DateTime.tryParse(startedAtRaw)?.toLocal();

    final subject = phase == 'breaking'
        ? (title != null && title.isNotEmpty && title != '番茄休息'
              ? '当前处于番茄休息（关联：$title）'
              : '当前处于番茄休息')
        : '正在专注「${(title != null && title.isNotEmpty) ? title : '自由专注'}」';
    final parts = <String>[
      subject,
      '状态：${isPaused ? '已暂停' : '进行中'}（$mode）',
      '已进行：$elapsedText（${elapsedSeconds ~/ 60}分钟）',
      if (plannedSeconds > 0)
        '计划：${PomodoroService.formatDuration(plannedSeconds)}',
      if (remainingSeconds != null)
        '剩余：${PomodoroService.formatDuration(remainingSeconds)}',
      if (startedAt != null) '开始于：${AppTimeFormats.fullDateTime(startedAt)}',
      if (tags != null && tags.isNotEmpty) '标签：${tags.join('、')}',
      if (note != null && note.isNotEmpty) '备注：$note',
      if (deviceName != null && deviceName.isNotEmpty) '设备：$deviceName',
    ];
    return '【当前正在进行的专注】${parts.join('，')}。';
  }

  Future<({List<SemesterInfo> semesters, String activeSemesterId})>
  loadCourseSemesters() async {
    var semesters = const <SemesterInfo>[];
    var activeSemesterId = 'default';
    try {
      semesters =
          await (loadSemestersOverride?.call() ??
              StorageService.getSemesters());
    } catch (_) {
      semesters = const <SemesterInfo>[];
    }
    try {
      activeSemesterId =
          await (loadActiveSemesterIdOverride?.call() ??
              StorageService.getActiveSemesterId());
    } catch (_) {
      activeSemesterId = 'default';
    }
    return (semesters: semesters, activeSemesterId: activeSemesterId);
  }

  AiQueryToolService createQueryToolService({
    bool allowLocationPrompt = false,
  }) {
    return AiQueryToolService(
      loadAppData: loadAppData,
      loadScreenTimeData: loadScreenTimeData,
      loadHabitData: loadHabitData,
      loadCourseSemesters: loadCourseSemesters,
      loadActiveFocus: loadActiveFocus,
      loadDeviceContext: ({required includeLocation}) =>
          AiDeviceContextService.readDeviceContext(
            includeLocation: includeLocation,
            requestPermission: allowLocationPrompt
                ? requestLocationPermission
                : null,
          ),
    );
  }

  Future<List<Map<String, dynamic>>> loadAppData(String domain) async {
    final username = await resolveUsername();
    final List<Map<String, dynamic>> rows;
    switch (domain) {
      case 'todos':
        final todos =
            await (loadTodosOverride?.call(username) ??
                StorageService.getTodos(username));
        rows = [
          for (final todo in todos)
            if (allowTeamData || (todo.teamUuid?.trim().isNotEmpty != true))
              {
                'id': todo.id,
                'title': todo.title,
                'is_completed': todo.isDone,
                'due_date': todo.dueDate?.toIso8601String(),
                'created_date': todo.createdDate,
                'is_all_day': todo.isAllDay,
                'recurrence': todo.recurrence.name,
                'recurrence_series_id': todo.recurrenceSeriesId,
                'custom_interval_days': todo.customIntervalDays,
                'recurrence_end_date': todo.recurrenceEndDate
                    ?.toIso8601String(),
                'group_id': todo.groupId,
                if (todo.teamUuid?.trim().isNotEmpty == true)
                  'team_uuid': todo.teamUuid,
                'remark': todo.remark,
                'is_deleted': todo.isDeleted,
              },
        ];
      case 'todo_groups':
        final groups =
            await (loadTodoGroupsOverride?.call(username) ??
                StorageService.getTodoGroups(username));
        rows = [
          for (final item in groups)
            if (allowTeamData || (item.teamUuid?.trim().isNotEmpty != true))
              item.toJson(),
        ];
      case 'courses':
        final courses =
            coursesProvider?.call() ??
            await (loadCoursesOverride?.call(username) ??
                CourseService.getAllCourses(username));
        rows = [
          for (final item in courses)
            {
              ...item.toJson(),
              'start_time': '${item.date}T${item.formattedStartTime}:00',
              'end_time': '${item.date}T${item.formattedEndTime}:00',
            },
        ];
      case 'fixed_schedules':
        final schedules =
            await (loadFixedSchedulesOverride?.call(username) ??
                StorageService.getFixedSchedules(username));
        rows = [
          for (final item in schedules)
            if (allowTeamData || (item.teamUuid?.trim().isNotEmpty != true))
              {
                ...item.toJson(),
                'status': item.status.name,
                'recurrence': item.recurrence.name,
              },
        ];
      case 'plan_blocks':
        final blocks =
            await (loadPlanBlocksOverride?.call(username) ??
                StorageService.getPlanBlocks(username));
        rows = [
          for (final item in blocks)
            {
              ...item.toJson(),
              'title': item.titleSnapshot,
              'status': item.status.name,
            },
        ];
      case 'time_logs':
        final logs =
            await (loadTimeLogsOverride?.call(username) ??
                StorageService.getTimeLogs(username));
        rows = [
          for (final item in logs)
            if (allowTeamData || (item.teamUuid?.trim().isNotEmpty != true))
              {
                ...item.toJson(),
                'duration_seconds': math.max(
                  0,
                  (item.endTime - item.startTime) ~/ 1000,
                ),
              },
        ];
      case 'pomodoro_records':
        final records =
            await (loadPomodoroRecordsOverride?.call() ??
                PomodoroService.getRecords());
        rows = [
          for (final item in records)
            {
              ...item.toJson(),
              'duration_seconds': AiQueryToolService.durationSecondsForPomodoro(
                item,
              ),
            },
        ];
      case 'pomodoro_tags':
        final tags =
            await (loadPomodoroTagsOverride?.call() ??
                PomodoroService.getTags());
        rows = [for (final item in tags) item.toJson()];
      case 'countdowns':
        final countdowns =
            await (loadCountdownsOverride?.call(username) ??
                StorageService.getCountdowns(username));
        rows = [
          for (final item in countdowns)
            if (allowTeamData || (item.teamUuid?.trim().isNotEmpty != true))
              {...item.toJson(), 'due_date': item.targetDate.toIso8601String()},
        ];
      case 'teams':
        if (!allowTeamData) {
          rows = const [];
        } else {
          final teams =
              teamsProvider?.call() ??
              await (loadTeamsOverride?.call(username) ??
                  _loadLocalTeams(username));
          rows = [
            for (final item in teams)
              {
                'id': item.uuid,
                'name': item.name,
                'member_count': item.memberCount,
                'role': item.userRole.name,
              },
          ];
        }
      case 'conflicts':
        final conflicts = conflictsProvider?.call() ?? const <ConflictInfo>[];
        rows = [
          for (var index = 0; index < conflicts.length; index++)
            {
              'id': index.toString(),
              'type': conflicts[index].type,
              'item': conflicts[index].item,
              'conflict_with': conflicts[index].conflictWith,
            },
        ];
      default:
        throw const FormatException('不支持的数据域');
    }

    // Do not expose device identifiers, local attachment paths, or sync payloads.
    const internalFields = {
      'device_id',
      'image_path',
      'original_text',
      'conflict_data',
      'pending_sync',
      'created_at',
      'updated_at',
      'version',
    };
    return [
      for (final row in rows)
        {
          for (final entry in row.entries)
            if (!internalFields.contains(entry.key) &&
                !(domain == 'courses' &&
                    {'startTime', 'endTime'}.contains(entry.key)))
              entry.key:
                  {
                        'start_time',
                        'end_time',
                        'target_time',
                        'created_date',
                      }.contains(entry.key) &&
                      entry.value is int
                  ? DateTime.fromMillisecondsSinceEpoch(entry.value as int)
                        .toIso8601String()
                  : entry.value,
        },
    ];
  }

  Future<List<Map<String, dynamic>>> loadScreenTimeData(
    DateTime from,
    DateTime toExclusive,
  ) async {
    final username = await resolveUsername();
    final history = await (loadScreenTimeHistoryOverride != null
        ? loadScreenTimeHistoryOverride!(
            username: username,
            fromDate: AppTimeFormats.date(from),
            toDate: AppTimeFormats.date(toExclusive),
          )
        : StorageService.getScreenTimeHistory(
            username: username,
            fromDate: AppTimeFormats.date(from),
            toDate: AppTimeFormats.date(toExclusive),
          ));
    final grouped = <(String, String, String, String, String), int>{};
    for (final entry in history.entries) {
      for (final raw in entry.value) {
        if (raw is! Map) {
          throw const FormatException('屏幕时间历史记录格式无效');
        }
        final rawDuration = raw['duration'];
        if (rawDuration is! num || rawDuration < 0) {
          throw const FormatException('屏幕时间历史时长无效，无法可靠汇总');
        }
        final appName = raw['app_name']?.toString().trim();
        final packageName = raw['package_name']?.toString().trim() ?? '';
        final deviceName = raw['device_name']?.toString().trim();
        final category = raw['category']?.toString().trim();
        final key = (
          entry.key,
          packageName,
          appName?.isNotEmpty == true ? appName! : '未知应用',
          deviceName?.isNotEmpty == true ? deviceName! : '未知设备',
          category?.isNotEmpty == true ? category! : '未分类',
        );
        grouped.update(
          key,
          (value) => value + rawDuration.toInt(),
          ifAbsent: () => rawDuration.toInt(),
        );
      }
    }
    return [
      for (final entry in grouped.entries)
        {
          'id':
              '${entry.key.$1}::${entry.key.$2}::${entry.key.$3}::'
              '${entry.key.$4}::${entry.key.$5}',
          'date': entry.key.$1,
          'package_name': entry.key.$2,
          'app_name': entry.key.$3,
          'device_name': entry.key.$4,
          'category': entry.key.$5,
          'duration_seconds': entry.value,
        },
    ];
  }

  Future<List<Map<String, dynamic>>> loadHabitData(
    DateTime from,
    DateTime toExclusive,
    String? habitId,
  ) async {
    final goals =
        (await (loadHabitGoalsOverride?.call() ??
                HabitRepository.getActiveGoals()))
            .where(
              (goal) =>
                  !goal.isDeleted &&
                  !goal.isArchived &&
                  (habitId == null || goal.uuid == habitId),
            );
    final rules =
        await (loadHabitRulesOverride?.call() ?? HabitRepository.getRules());
    final rows = <Map<String, dynamic>>[];
    for (final goal in goals) {
      final goalRules = rules
          .where((rule) => rule.habitUuid == goal.uuid)
          .toList();
      final progress = await HabitProgressCalculator.computeRange(
        habit: goal,
        rules: goalRules,
        from: from,
        to: AppTimeFormats.localDayStartOffset(toExclusive, -1),
        periodLevel: true,
      );
      final planned = progress
          .where((item) => item.progress.isPlanned && !item.progress.isSkipped)
          .toList();
      final finished = planned
          .where((item) => item.progress.isFinished)
          .toList();
      final met = planned.where((item) => item.progress.goalMet).length;
      rows.add({
        'id': goal.uuid,
        'name': goal.name,
        'unit': goalRules.lastOrNull?.unit,
        'source_type': goal.sourceType.name,
        'rules': [for (final rule in goalRules) rule.toJson()],
        'progress': {
          'planned_periods': planned.length,
          'met_periods': met,
          'finished_periods': finished.length,
          'finished_met_periods': finished
              .where((item) => item.progress.goalMet)
              .length,
          'in_progress_periods': planned
              .where(
                (item) => !item.progress.isFinished && !item.progress.goalMet,
              )
              .length,
          'skipped_periods': progress
              .where((item) => item.progress.isSkipped)
              .length,
          'record_count': progress.fold<int>(
            0,
            (sum, item) => sum + item.progress.recordCount,
          ),
        },
      });
    }
    return rows;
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
}
