import 'package:flutter/foundation.dart';

import 'database_helper.dart';
import 'course_service.dart';
import '../models.dart';
import '../features/habits/models/habit_checkin.dart';
import '../features/habits/models/habit_goal.dart';
import '../features/habits/models/habit_goal_rule.dart';
import '../features/habits/models/habit_progress.dart';
import '../features/habits/repositories/habit_repository.dart';
import '../features/habits/services/habit_progress_calculator.dart';
import '../features/habits/services/habit_rule_resolver.dart';
import '../features/habits/services/habit_source_resolver.dart';
import '../features/finance/models/finance_models.dart';
import '../features/finance/services/finance_repository.dart';
import '../features/finance/services/finance_storage.dart';
import '../utils/time_utils.dart';
import 'storage/habit_storage.dart';

class TimelineService {
  static final TimelineService instance = TimelineService._();
  static final RegExp _homeworkTitlePattern = RegExp(
    r'作业|练习|刷题|homework|lab|实验|课后',
  );
  static final RegExp _examTitlePattern = RegExp(
    r'考试|测验|考证|期中|期末|exam|test|背诵|复习',
  );
  static final RegExp _titleWordDelimiterPattern = RegExp(
    r'[\s、，,。（）()\[\]\-—_]',
  );
  static final RegExp _titleWordStopPattern = RegExp(
    r'的|了|和|是|就|都|而|及|与|着|或|个|项|次',
  );

  static const String _todoLegacyEffectiveCompletedAtSql =
      'CASE WHEN recurrence_series_id IS NOT NULL AND TRIM(recurrence_series_id) != \'\' THEN COALESCE(created_date, due_date, created_at, updated_at) ELSE updated_at END';

  /// 构造可直接命中 `idx_todos_completed_at` 复合索引的完成待办范围查询（B-Tree seek + NULL 回退分支）。
  @visibleForTesting
  static String completedTodosRangeUnionSql({
    required String selectCompletedExpr,
    required String selectLegacyExpr,
    String extraWhere = '',
  }) {
    final suffix = extraWhere.isEmpty ? '' : ' AND $extraWhere';
    return 'SELECT $selectCompletedExpr FROM todos '
        'WHERE is_deleted = 0 AND is_completed = 1 '
        'AND completed_at >= ? AND completed_at < ?$suffix '
        'UNION ALL '
        'SELECT $selectLegacyExpr FROM todos '
        'WHERE is_deleted = 0 AND is_completed = 1 AND completed_at IS NULL '
        'AND $_todoLegacyEffectiveCompletedAtSql >= ? '
        'AND $_todoLegacyEffectiveCompletedAtSql < ?$suffix';
  }

  TimelineService._();

  Future<List<TimelineEvent>> getEventsForDay(
    String username,
    DateTime date,
  ) async {
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final dayBounds = dayBoundsForDate(date);
    final startOfDay = dayBounds.start;
    final endOfDay = dayBounds.end;
    final startOfDayMs = startOfDay.millisecondsSinceEpoch;
    final endOfDayMs = endOfDay.millisecondsSinceEpoch;
    final dayStr = AppTimeFormats.date(date);

    List<TimelineEvent> events = [];

    try {
      // 1-8. 并行发起互不依赖的查询，缩短单日时间轴加载延迟
      final (
        (searches, createdTodos, completedTodos, courses, poms),
        (
          timeLogs,
          planBlocks,
          habitGoals,
          financeTransactions,
          financeCategories,
        ),
      ) = await (
        (
          db.query(
            'search_history',
            where: 'timestamp >= ? AND timestamp < ?',
            whereArgs: [startOfDayMs, endOfDayMs],
          ),
          db.query(
            'todos',
            where: 'is_deleted = 0 AND created_at >= ? AND created_at < ?',
            whereArgs: [startOfDayMs, endOfDayMs],
          ),
          db.rawQuery(
            completedTodosRangeUnionSql(
              selectCompletedExpr: 'uuid, content, updated_at, recurrence_series_id, completed_at AS effective_completed_at',
              selectLegacyExpr:
                  'uuid, content, updated_at, recurrence_series_id, $_todoLegacyEffectiveCompletedAtSql AS effective_completed_at',
            ),
            [startOfDayMs, endOfDayMs, startOfDayMs, endOfDayMs],
          ),
          CourseService.getCoursesForDateRange(
            username,
            from: startOfDay,
            to: endOfDay,
          ),
          db.query(
            'pomodoro_records',
            where: 'is_deleted = 0 AND start_time >= ? AND start_time < ?',
            whereArgs: [startOfDayMs, endOfDayMs],
          ),
        ).wait,
        (
          db.query(
            'time_logs',
            where: 'is_deleted = 0 AND start_time >= ? AND start_time < ?',
            whereArgs: [startOfDayMs, endOfDayMs],
          ),
          db.rawQuery(
            'SELECT p.*, t.content AS todo_title FROM todo_plan_blocks p '
            'LEFT JOIN todos t ON t.uuid = p.todo_uuid '
            'WHERE p.is_deleted = 0 AND p.start_time >= ? AND p.start_time < ?',
            [startOfDayMs, endOfDayMs],
          ),
          HabitStorage.getHabitGoals(includeArchived: true),
          FinanceStorage.getTransactions(from: startOfDay, to: endOfDay),
          FinanceStorage.getCategories(includeArchived: true),
        ).wait,
      ).wait;

      final logicalDate = AppTimeFormats.date(startOfDay);
      final independentHabitGoals = habitGoals
          .where(
            (goal) =>
                goal.sourceType == HabitSourceType.quantityCheckIn ||
                goal.sourceType == HabitSourceType.timeCheckIn ||
                goal.sourceType == HabitSourceType.durationCheckIn,
          )
          .toList(growable: false);
      final checkIns = independentHabitGoals.isEmpty
          ? const <HabitCheckIn>[]
          : await HabitRepository.getCheckInsForHabits(
              independentHabitGoals.map((goal) => goal.uuid),
              fromDate: logicalDate,
              toDate: logicalDate,
            );

      // 1. 搜索历史
      for (var row in searches) {
        events.add(
          TimelineEvent(
            id: 'search_${row['id']}',
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              row['timestamp'] as int,
            ),
            type: TimelineEventType.searchQuery,
            title: '知识检索',
            subtitle: row['query'] as String? ?? '',
          ),
        );
      }

      // 2. 待办事项
      for (var row in createdTodos) {
        final uuid = row['uuid']?.toString() ?? '';
        final recurrenceSeriesId = row['recurrence_series_id']
            ?.toString()
            .trim();
        // A recurrence series is created once. Its generated occurrences are
        // schedule materialization, rather than user-created new todos.
        if (recurrenceSeriesId != null &&
            recurrenceSeriesId.isNotEmpty &&
            recurrenceSeriesId != uuid) {
          continue;
        }
        final title = row['content'] as String? ?? '';
        events.add(
          TimelineEvent(
            id: 'todo_create_$uuid',
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              row['created_at'] as int,
            ),
            type: TimelineEventType.todoCreated,
            title: '新增待办',
            subtitle: title,
          ),
        );
      }

      for (var row in completedTodos) {
        final title = row['content'] as String? ?? '';
        final effectiveCompletedAt = (row['effective_completed_at'] as num)
            .toInt();
        final recurrenceSeriesId = row['recurrence_series_id']
            ?.toString()
            .trim();
        events.add(
          TimelineEvent(
            id: 'todo_complete_${row['uuid']}',
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              effectiveCompletedAt,
            ),
            type: TimelineEventType.todoCompleted,
            title: '完成待办',
            subtitle: title,
            extraData: {
              'is_recurrence': recurrenceSeriesId?.isNotEmpty == true,
            },
          ),
        );
      }

      // 3. 课程（按天索引范围查询，避免全量反序列化整学期课表）
      for (var course in courses) {
        if (course.date == dayStr) {
          // startTime is int (HHMM)
          final hour = course.startTime ~/ 100;
          final minute = course.startTime % 100;
          final courseStart = DateTime(
            date.year,
            date.month,
            date.day,
            hour,
            minute,
          );

          if (courseStart.millisecondsSinceEpoch >= startOfDayMs &&
              courseStart.millisecondsSinceEpoch < endOfDayMs) {
            events.add(
              TimelineEvent(
                id: 'course_${course.uuid}_${course.startTime}',
                timestamp: courseStart,
                type: TimelineEventType.courseStart,
                title: '步入课堂',
                subtitle: course.courseName,
              ),
            );
          }
        }
      }

      // 4. 番茄钟
      for (var row in poms) {
        final startTime = row['start_time'] as int;
        final actualDur =
            (row['actual_duration'] as num?)?.toInt() ??
            (row['planned_duration'] as num?)?.toInt() ??
            0;
        final status = row['status'] as String?;
        final title = row['todo_title'] as String? ?? '无题专注';

        events.add(
          TimelineEvent(
            id: 'pomo_start_${row['uuid']}',
            timestamp: DateTime.fromMillisecondsSinceEpoch(startTime),
            type: TimelineEventType.pomodoroStart,
            title: '开始专注',
            subtitle: title,
          ),
        );

        if (status == 'completed' ||
            (status == 'interrupted' && actualDur > 0)) {
          events.add(
            TimelineEvent(
              id: 'pomo_end_${row['uuid']}',
              timestamp: DateTime.fromMillisecondsSinceEpoch(
                (row['end_time'] as num?)?.toInt() ??
                    startTime + actualDur * 1000,
              ),
              type: TimelineEventType.pomodoroEnd,
              title: status == 'completed' ? '收获专注果实' : '专注中断',
              subtitle: '$title (${actualDur ~/ 60}分钟)',
            ),
          );
        }
      }

      // 5. 时间日志
      for (final row in timeLogs) {
        final startTime = (row['start_time'] as num?)?.toInt() ?? 0;
        final endTime = (row['end_time'] as num?)?.toInt() ?? startTime;
        final durationMinutes =
            ((endTime - startTime).clamp(0, 1 << 62) ~/ 60000);
        final title = row['title']?.toString().trim();
        events.add(
          TimelineEvent(
            id: 'time_log_${row['uuid']}',
            timestamp: DateTime.fromMillisecondsSinceEpoch(startTime),
            type: TimelineEventType.timeLog,
            title: '记录实际投入',
            subtitle:
                '${title == null || title.isEmpty ? '未命名日志' : title} ($durationMinutes分钟)',
          ),
        );
      }

      // 6. 任务规划块
      for (final row in planBlocks) {
        final startTime = (row['start_time'] as num?)?.toInt() ?? 0;
        final plannedMinutes = (row['planned_minutes'] as num?)?.toInt() ?? 0;
        final statusIndex = (row['status'] as num?)?.toInt() ?? 0;
        final status = TodoPlanStatus
            .values[statusIndex.clamp(0, TodoPlanStatus.values.length - 1)];
        final title = row['title_snapshot']?.toString().trim();
        final todoTitle = row['todo_title']?.toString().trim();
        final displayTitle = title?.isNotEmpty == true
            ? title!
            : (todoTitle?.isNotEmpty == true ? todoTitle! : '未命名规划');
        events.add(
          TimelineEvent(
            id: 'plan_block_${row['uuid']}',
            timestamp: DateTime.fromMillisecondsSinceEpoch(startTime),
            type: TimelineEventType.planBlock,
            title: '进入规划时段',
            subtitle:
                '$displayTitle ($plannedMinutes分钟 · ${_planStatusLabel(status)})',
          ),
        );
      }

      // 7. 独立打卡型习惯：数量 / 时间点习惯没有对应的待办事件，单独纳入时间轴。
      final checkInsByHabit = <String, List<HabitCheckIn>>{};
      for (final checkIn in checkIns) {
        checkInsByHabit.putIfAbsent(checkIn.habitUuid, () => []).add(checkIn);
      }
      for (final habit in independentHabitGoals) {
        final habitCheckIns = checkInsByHabit[habit.uuid] ?? const [];
        for (final checkIn in habitCheckIns) {
          if (checkIn.isDeleted || checkIn.source == HabitCheckInSource.skip) {
            continue;
          }
          final value = checkIn.value == checkIn.value.roundToDouble()
              ? checkIn.value.toInt().toString()
              : checkIn.value.toStringAsFixed(1);
          final detail = switch (habit.sourceType) {
            HabitSourceType.quantityCheckIn => ' · $value',
            HabitSourceType.durationCheckIn =>
              ' · ${(checkIn.value / 3600).toStringAsFixed(1)} 小时',
            _ => '',
          };
          events.add(
            TimelineEvent(
              id: 'habit_checkin_${checkIn.uuid}',
              timestamp: checkIn.localOccurredAt,
              type: TimelineEventType.habitCheckIn,
              title: '习惯打卡',
              subtitle: '${habit.icon} ${habit.name}$detail',
            ),
          );
        }
      }

      // 8. 记账：以账单发生日期归入当天，发生时间只负责排序。
      // 账单的日期和 occurredAt 可能因跨时区/补记而不一致；如果发生时间
      // 不在该日期内，回退到当天中午，确保它不会显示在错误的一天。
      final financeCategoryMap = {
        for (final category in financeCategories) category.uuid: category,
      };
      for (final transaction in financeTransactions) {
        final timestamp = financeTransactionTimestampForDay(transaction, date);
        final category = financeCategoryMap[transaction.categoryUuid];
        final merchant = transaction.merchant?.trim();
        final note = transaction.note?.trim();
        final detail = <String>[
          if (merchant?.isNotEmpty == true) merchant!,
          if (category != null) '${category.icon} ${category.name}',
          formatSignedFinanceAmount(transaction.amountMinor, transaction.type),
          if (note?.isNotEmpty == true) note!,
        ].join(' · ');
        events.add(
          TimelineEvent(
            id: 'finance_${transaction.uuid}',
            timestamp: timestamp,
            type: TimelineEventType.financeTransaction,
            title: financeTransactionTitle(transaction),
            subtitle: detail,
            extraData: {
              'transaction_uuid': transaction.uuid,
              'finance_type': transaction.type.name,
              'amount_minor': transaction.amountMinor,
            },
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ getEventsForDay error: $e');
    }

    events.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return events;
  }

  @visibleForTesting
  static DateTime financeTransactionTimestampForDay(
    FinanceTransaction transaction,
    DateTime date,
  ) {
    final dayBounds = dayBoundsForDate(date);
    final startOfDay = dayBounds.start;
    final endOfDay = dayBounds.end;
    final fallbackTime = startOfDay.add(const Duration(hours: 12));
    final occurred = transaction.occurrenceLocalTime;
    if (occurred == null) return fallbackTime;
    var timestamp = DateTime(
      occurred.year,
      occurred.month,
      occurred.day,
      occurred.hour,
      occurred.minute,
      occurred.second,
      occurred.millisecond,
      occurred.microsecond,
    );
    if (timestamp.isBefore(startOfDay) || !timestamp.isBefore(endOfDay)) {
      timestamp = fallbackTime;
    }
    return timestamp;
  }

  @visibleForTesting
  static ({DateTime start, DateTime end}) dayBoundsForDate(DateTime date) {
    final start = AppTimeFormats.dayStart(date);
    return (start: start, end: AppTimeFormats.localDayStartOffset(start, 1));
  }

  @visibleForTesting
  static bool isSingleCalendarDayRange(DateTime start, DateTime end) {
    final startDay = AppTimeFormats.dayStart(start);
    final lastIncludedDay = AppTimeFormats.localDayStartOffset(end, -1);
    return AppTimeFormats.isSameDay(startDay, lastIncludedDay);
  }

  static String financeTransactionTitle(
    FinanceTransaction transaction, {
    DateTime? now,
  }) {
    final asOfAt = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final prefix = transaction.balanceEventAt() > asOfAt ? '待发生' : '记账';
    return '$prefix · ${transaction.type.label}';
  }

  static List<FinanceTransaction> financeTransactionsThroughNow({
    required Iterable<FinanceTransaction> transactions,
    required DateTime periodStart,
    required DateTime now,
  }) {
    final entries = transactions.toList(growable: false);
    if (periodStart.isAfter(now)) return entries;
    final asOfAt = now.millisecondsSinceEpoch;
    return entries
        .where((transaction) => transaction.balanceEventAt() <= asOfAt)
        .toList(growable: false);
  }

  String _planStatusLabel(TodoPlanStatus status) {
    switch (status) {
      case TodoPlanStatus.finished:
        return '已达成';
      case TodoPlanStatus.delayed:
        return '已顺延';
      case TodoPlanStatus.cancelled:
        return '已取消';
      case TodoPlanStatus.focusing:
        return '专注中';
      case TodoPlanStatus.missed:
        return '漏做';
      case TodoPlanStatus.skipped:
        return '已跳过';
      case TodoPlanStatus.planned:
      case TodoPlanStatus.reminded:
        return '已规划';
    }
  }

  Future<TimelineSummary> getTodaySummary(String username) async {
    return getSummaryForDay(username, DateTime.now());
  }

  Future<TimelineSummary> getSummaryForDay(
    String username,
    DateTime date,
  ) async {
    final dayBounds = dayBoundsForDate(date);
    return getSummaryForRange(username, dayBounds.start, dayBounds.end);
  }

  Future<TimelineSummary> getSummaryForRange(
    String username,
    DateTime start,
    DateTime end,
  ) async {
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final startMs = start.millisecondsSinceEpoch;
    final endMs = end.millisecondsSinceEpoch;

    bool hasPomo = false;
    bool hasTodo = false;
    Map<String, dynamic>? pomoStats;

    try {
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final monthEnd = DateTime(now.year, now.month + 1, 1);
      final tomorrow = AppTimeFormats.localDayStartOffset(now, 1);
      final monthEndSafe = tomorrow.isBefore(monthEnd) ? tomorrow : monthEnd;
      final monthStartMs = monthStart.millisecondsSinceEpoch;
      final monthEndMs = monthEndSafe.millisecondsSinceEpoch;

      final (
        (
          searchStats,
          topSearch,
          todoStats,
          cdStats,
          dailyFocusRows,
          taskQualityStats,
          habitSummary,
          pomoTop,
        ),
        (
          latestTodoStats,
          hourData,
          todoRows,
          pomoRows,
          logRows,
          rangeData,
          consecutiveDays,
          monthRows,
        ),
      ) = await (
        (
          // 1. Search
          db.rawQuery(
            'SELECT COUNT(*) as count, MAX(timestamp) as last_ts FROM search_history '
            'WHERE timestamp >= ? AND timestamp < ?',
            [startMs, endMs],
          ),
          db.rawQuery(
            'SELECT query, COUNT(*) as freq FROM search_history '
            'WHERE timestamp >= ? AND timestamp < ? '
            'GROUP BY query ORDER BY freq DESC LIMIT 5',
            [startMs, endMs],
          ),
          // 2. Todos
          db.rawQuery(
            'SELECT COUNT(*) as created, SUM(CASE WHEN is_completed = 1 THEN 1 ELSE 0 END) as completed FROM todos '
            'WHERE is_deleted = 0 AND created_at >= ? AND created_at < ?',
            [startMs, endMs],
          ),
          // 3. Countdowns
          db.rawQuery(
            'SELECT COUNT(*) as created, SUM(CASE WHEN is_completed = 1 THEN 1 ELSE 0 END) as completed FROM countdowns '
            'WHERE is_deleted = 0 AND created_at >= ? AND created_at < ?',
            [startMs, endMs],
          ),
          // 4. Pomodoro Details (Quality metrics + daily trend + weekend focus)
          db.rawQuery(
            'WITH focus_rows AS ('
            'SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day, '
            'COALESCE(actual_duration, planned_duration, 0) as duration, '
            'COALESCE(actual_duration, planned_duration, 0) as pomodoro_duration, '
            'NULL as time_log_duration_ms, 0 as time_log_count, '
            '1 as pomodoro_record_count, '
            'CASE WHEN status = \'interrupted\' AND planned_duration > 0 '
            'AND actual_duration < planned_duration THEN 1 ELSE 0 END as interrupted_pomodoro_count '
            'FROM pomodoro_records '
            'WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? '
            'UNION ALL '
            'SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day, '
            '(end_time - start_time) / 1000 as duration, NULL as pomodoro_duration, '
            'MAX(0, end_time - start_time) as time_log_duration_ms, 1 as time_log_count, '
            '0 as pomodoro_record_count, 0 as interrupted_pomodoro_count '
            'FROM time_logs '
            'WHERE is_deleted = 0 AND start_time >= ? AND start_time < ?'
            ') SELECT day, SUM(duration) as total_dur, '
            'COALESCE(SUM(pomodoro_duration), 0) as pomodoro_seconds, '
            'COALESCE(SUM(CAST(duration AS INTEGER)), 0) as total_seconds, '
            'COALESCE(SUM(CASE WHEN CAST(duration AS INTEGER) >= 3600 THEN 1 ELSE 0 END), 0) as deep_work_count, '
            'COALESCE(SUM(time_log_duration_ms), 0) as time_log_duration_ms, '
            'COALESCE(SUM(time_log_count), 0) as time_log_count, '
            'COALESCE(SUM(pomodoro_record_count), 0) as pomodoro_record_count, '
            'COALESCE(SUM(interrupted_pomodoro_count), 0) as interrupted_pomodoro_count, '
            'COUNT(*) as entry_count '
            'FROM focus_rows GROUP BY day ORDER BY day ASC',
            [startMs, endMs, startMs, endMs],
          ),
          // 4b. Task Quality (Overdue vs Early)
          db.rawQuery(
            'SELECT COALESCE(SUM(early), 0) as early FROM ('
            '${completedTodosRangeUnionSql(selectCompletedExpr: 'CASE WHEN due_date IS NOT NULL AND due_date > 0 AND ((due_date + 86399999) - completed_at) >= 86400000 THEN 1 ELSE 0 END AS early', selectLegacyExpr: 'CASE WHEN due_date IS NOT NULL AND due_date > 0 AND ((due_date + 86399999) - $_todoLegacyEffectiveCompletedAtSql) >= 86400000 THEN 1 ELSE 0 END AS early')}'
            ')',
            [startMs, endMs, startMs, endMs],
          ),
          _calculateHabitSummary(start: start, end: end, now: now),
          db.rawQuery(
            'SELECT * FROM ('
            'SELECT uuid, COALESCE(todo_title, \'无题专注\') as todo_title, '
            'COALESCE(actual_duration, planned_duration, 0) as actual_duration, '
            'start_time, \'pomodoro\' as source FROM pomodoro_records '
            'WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? AND '
            '(status = \'completed\' OR (status = \'interrupted\' AND actual_duration >= planned_duration * 0.9)) '
            'UNION ALL '
            'SELECT uuid, COALESCE(title, \'未命名日志\') as todo_title, '
            'MAX(0, end_time - start_time) / 1000 as actual_duration, '
            'start_time, \'time_log\' as source FROM time_logs '
            'WHERE is_deleted = 0 AND start_time >= ? AND start_time < ?'
            ') ORDER BY actual_duration DESC LIMIT 5',
            [startMs, endMs, startMs, endMs],
          ),
        ).wait,
        (
          // 5. Highlights - Latest Wall-clock Completion
          db.rawQuery(
            'SELECT content, completed_time, strftime(\'%H:%M\', datetime(completed_time / 1000, \'unixepoch\', \'localtime\')) as wall_time '
            'FROM ('
            '${completedTodosRangeUnionSql(selectCompletedExpr: 'content, completed_at as completed_time', selectLegacyExpr: 'content, $_todoLegacyEffectiveCompletedAtSql as completed_time')}'
            ') ORDER BY completed_time DESC LIMIT 5',
            [startMs, endMs, startMs, endMs],
          ),
          db.rawQuery(
            'SELECT strftime(\'%H\', datetime(ts / 1000, \'unixepoch\', \'localtime\')) as hr, COUNT(*) as c '
            'FROM ('
            '${completedTodosRangeUnionSql(selectCompletedExpr: 'completed_at as ts', selectLegacyExpr: '$_todoLegacyEffectiveCompletedAtSql as ts')} '
            'UNION ALL SELECT start_time as ts FROM pomodoro_records WHERE start_time >= ? AND start_time < ? AND is_deleted = 0 '
            'UNION ALL SELECT start_time as ts FROM time_logs WHERE start_time >= ? AND start_time < ? AND is_deleted = 0'
            ') GROUP BY hr',
            [startMs, endMs, startMs, endMs, startMs, endMs, startMs, endMs],
          ),
          db.rawQuery(
            completedTodosRangeUnionSql(
              selectCompletedExpr: 'content',
              selectLegacyExpr: 'content',
            ),
            [startMs, endMs, startMs, endMs],
          ),
          db.query(
            'pomodoro_records',
            columns: ['todo_title'],
            where: 'is_deleted = 0 AND start_time >= ? AND start_time < ?',
            whereArgs: [startMs, endMs],
          ),
          db.query(
            'time_logs',
            columns: ['title'],
            where: 'is_deleted = 0 AND start_time >= ? AND start_time < ?',
            whereArgs: [startMs, endMs],
          ),
          // 10. Actual Data Coverage Range
          db.rawQuery(
            'SELECT MIN(ts) as first_ts, MAX(ts) as last_ts FROM ('
            'SELECT created_at as ts FROM todos WHERE created_at >= ? AND created_at < ? AND is_deleted = 0 '
            'UNION ALL SELECT start_time as ts FROM pomodoro_records WHERE start_time >= ? AND start_time < ? AND is_deleted = 0 '
            'UNION ALL SELECT start_time as ts FROM time_logs WHERE start_time >= ? AND start_time < ? AND is_deleted = 0 '
            'UNION ALL SELECT start_time as ts FROM todo_plan_blocks WHERE start_time >= ? AND start_time < ? AND is_deleted = 0 '
            'UNION ALL SELECT timestamp as ts FROM search_history WHERE timestamp >= ? AND timestamp < ?'
            ')',
            [
              startMs,
              endMs,
              startMs,
              endMs,
              startMs,
              endMs,
              startMs,
              endMs,
              startMs,
              endMs,
            ],
          ),
          // 11. Consecutive activity
          _calculateConsecutiveActiveDays(db, start, end),
          // 11b. Active days in the current calendar month
          db.rawQuery(
            'SELECT COUNT(DISTINCT day) as cnt FROM ('
            'SELECT strftime(\'%Y-%m-%d\', datetime(created_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND created_at >= ? AND created_at < ? '
            'UNION SELECT strftime(\'%Y-%m-%d\', datetime(completed_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at >= ? AND completed_at < ? '
            'UNION SELECT strftime(\'%Y-%m-%d\', datetime($_todoLegacyEffectiveCompletedAtSql / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at IS NULL AND $_todoLegacyEffectiveCompletedAtSql >= ? AND $_todoLegacyEffectiveCompletedAtSql < ? '
            'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM pomodoro_records WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? '
            'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM time_logs WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? '
            'UNION SELECT strftime(\'%Y-%m-%d\', datetime(timestamp / 1000, \'unixepoch\', \'localtime\')) as day FROM search_history WHERE timestamp >= ? AND timestamp < ?'
            ') WHERE day IS NOT NULL',
            [
              monthStartMs,
              monthEndMs,
              monthStartMs,
              monthEndMs,
              monthStartMs,
              monthEndMs,
              monthStartMs,
              monthEndMs,
              monthStartMs,
              monthEndMs,
              monthStartMs,
              monthEndMs,
            ],
          ),
        ).wait,
      ).wait;

      final searchCount = searchStats.first['count'] as int? ?? 0;
      final lastSearchTs = searchStats.first['last_ts'] as int?;
      final topQuery = topSearch.isNotEmpty
          ? topSearch.first['query'] as String?
          : null;
      final topQueries = topSearch
          .map((r) => {'query': r['query'], 'freq': r['freq']})
          .toList();

      final trendRows = dailyFocusRows;
      final dayParser = AppTimeFormats.dateFormatter('yyyy-MM-dd');
      num pomodoroFocusSecondsTotal = 0;
      var totalSecs = 0;
      var deepWork = 0;
      var totalPomos = 0;
      var interruptedPomos = 0;
      var focusEntryCount = 0;
      var timeLogCount = 0;
      var timeLogDurationMs = 0;
      var weekendDurationSeconds = 0.0;
      for (final row in dailyFocusRows) {
        pomodoroFocusSecondsTotal += (row['pomodoro_seconds'] as num? ?? 0);
        totalSecs += (row['total_seconds'] as num? ?? 0).toInt();
        deepWork += (row['deep_work_count'] as num? ?? 0).toInt();
        totalPomos += (row['pomodoro_record_count'] as num? ?? 0).toInt();
        interruptedPomos += (row['interrupted_pomodoro_count'] as num? ?? 0)
            .toInt();
        focusEntryCount += (row['entry_count'] as num? ?? 0).toInt();
        timeLogCount += (row['time_log_count'] as num? ?? 0).toInt();
        timeLogDurationMs += (row['time_log_duration_ms'] as num? ?? 0).toInt();
        final dayStr = row['day'] as String?;
        if (dayStr != null) {
          final parsedDay = dayParser.parse(dayStr);
          if (parsedDay.weekday == DateTime.saturday ||
              parsedDay.weekday == DateTime.sunday) {
            weekendDurationSeconds += (row['total_dur'] as num? ?? 0)
                .toDouble();
          }
        }
      }
      final pomodoroFocusSeconds = pomodoroFocusSecondsTotal.toInt();
      final timeLogSeconds = timeLogDurationMs ~/ 1000;
      final interruptionRate = totalPomos > 0
          ? interruptedPomos / totalPomos
          : 0.0;
      final avgPomo = focusEntryCount > 0
          ? (totalSecs / focusEntryCount) / 60
          : 0.0;

      final int earlyCount = taskQualityStats.first['early'] as int? ?? 0;

      hasPomo = pomoTop.isNotEmpty;
      pomoStats = hasPomo ? pomoTop.first : null;

      hasTodo = latestTodoStats.isNotEmpty;
      final topCompleted = latestTodoStats
          .map((r) => {'title': r['content'], 'time': r['completed_time']})
          .toList();

      // 6. Highlights - Daily Trend for Sparkline
      List<double> dailyTrend = trendRows
          .map((r) => (r['total_dur'] as num? ?? 0).toDouble() / 60)
          .toList();

      // 6b. Top Productive Days
      DateTime? bestDay;
      int bestDayMinutes = 0;
      int bestDayCompleted = 0;
      List<Map<String, dynamic>> topDays = [];

      if (trendRows.isNotEmpty) {
        var sortedTrend = List.from(trendRows)
          ..sort(
            (a, b) => (b['total_dur'] as num? ?? 0).compareTo(
              a['total_dur'] as num? ?? 0,
            ),
          );

        for (var i = 0; i < sortedTrend.length && i < 5; i++) {
          final row = sortedTrend[i];
          final dayStr = row['day'] as String;
          final d = dayParser.parse(dayStr);
          final mins = (row['total_dur'] as num? ?? 0).toInt() ~/ 60;

          if (i == 0) {
            bestDay = d;
            bestDayMinutes = mins;
          }
          topDays.add({'date': d, 'minutes': mins});
        }

        if (bestDay != null) {
          final productiveDay = bestDay;
          final dayStart = AppTimeFormats.dayStart(productiveDay)
              .millisecondsSinceEpoch;
          final dayEnd = AppTimeFormats.localDayStartOffset(
            productiveDay,
            1,
          ).millisecondsSinceEpoch;
          final dayCompletions = await db.rawQuery(
            'SELECT '
            '(SELECT COUNT(*) FROM todos WHERE is_deleted=0 AND is_completed=1 AND completed_at >= ? AND completed_at < ?) + '
            '(SELECT COUNT(*) FROM todos WHERE is_deleted=0 AND is_completed=1 AND completed_at IS NULL AND $_todoLegacyEffectiveCompletedAtSql >= ? AND $_todoLegacyEffectiveCompletedAtSql < ?) + '
            '(SELECT COUNT(*) FROM countdowns WHERE is_deleted=0 AND is_completed=1 AND updated_at >= ? AND updated_at < ?) as c',
            [dayStart, dayEnd, dayStart, dayEnd, dayStart, dayEnd],
          );
          bestDayCompleted = dayCompletions.first['c'] as int? ?? 0;
        }
      }

      List<int> hourlyDist = List.filled(24, 0);
      int peakHr = 0;
      int maxC = 0;
      for (var row in hourData) {
        final hr = int.parse(row['hr'] as String);
        final count = row['c'] as int;
        hourlyDist[hr] = count;
        if (count > maxC) {
          maxC = count;
          peakHr = hr;
        }
      }

      // 8. Focus Depth & Avg
      // 9. Task & Subject Distribution (Combine Todos & Pomodoros for better signal)
      final List<String> allTitles = [
        ...todoRows.map((r) => (r['content'] as String? ?? '')),
        ...pomoRows.map((r) => (r['todo_title'] as String? ?? '')),
        ...logRows.map((r) => (r['title'] as String? ?? '')),
      ];

      final int totalItems = allTitles.length;
      int homework = 0;
      int exam = 0;
      Map<String, int> subjectCounts = {};
      Map<String, int> examSubjectDist = {};
      Map<String, int> wordFrequency = {};

      const Map<String, List<String>> categories = {
        '系统/硬件': [
          '计组',
          'cpu',
          'vivada',
          'verilog',
          'fpga',
          '汇编',
          '操作系统',
          'os',
          'linux',
          '内核',
          '驱动',
          '硬件',
          '单片机',
          '嵌入式',
          'arm',
          'riscv',
        ],
        '代码/算法': [
          '代码',
          'coding',
          '算法',
          'leetcode',
          'c++',
          'python',
          'java',
          '软件',
          '开发',
          '调试',
          'debug',
          '编程',
          '程序员',
          'git',
          'github',
        ],
        '科研/论文': [
          '科研',
          '论文',
          'paper',
          '实验',
          '项目',
          '调研',
          '开题',
          '结题',
          '报告',
          'ppt',
          '研讨',
          '文献',
          '笔记',
          '组会',
          '学术',
          '发表',
        ],
        '数学/计算': [
          '高数',
          '线代',
          '离散',
          '概率',
          '数学',
          '计算',
          '分析',
          '建模',
          '方程',
          '代数',
          '几何',
          '复变',
          '统计',
          '逻辑',
        ],
        '物理/信号': [
          '物理',
          '大物',
          '信号',
          '系统',
          '电路',
          '电子',
          '电磁',
          '光学',
          '力学',
          '热学',
          '验收',
          '答辩',
        ],
        '外语/考试': [
          '英语',
          '词汇',
          '单词',
          '阅读',
          '听力',
          '写作',
          '雅思',
          '托福',
          'gre',
          '四级',
          '六级',
          '翻译',
          '口语',
          '考研',
          '考证',
        ],
        '人文/社科': [
          '思政',
          '毛泽东',
          '文化',
          '戏剧',
          '哲学',
          '历史',
          '艺术',
          '社会',
          '心理',
          '法律',
          '经济',
          '管理',
        ],
        '体育/健身': [
          '体育',
          '锻炼',
          '跑步',
          '健身',
          '篮球',
          '足球',
          '游泳',
          '散步',
          '拉伸',
          '训练',
          '有氧',
          '力量',
          '减脂',
        ],
        '学习/备考': [
          '学习',
          '复习',
          '备考',
          '刷题',
          '做题',
          '看书',
          '背诵',
          '记忆',
          '练习',
          '听课',
          '网课',
          '上课',
          '自习',
          '预习',
          '巩固',
          '默写',
          '听写',
        ],
        '阅读/写作': ['阅读', '写作', '作文', '文章', '读后感', '读书', '书目', '书单', '摘抄', '笔记'],
        '设计/创作': [
          '设计',
          '创作',
          '画画',
          '绘画',
          '视频',
          '剪辑',
          '制图',
          '摄影',
          'ps',
          'photoshop',
          'pr',
          'ae',
          '剪映',
        ],
        '会议/汇报': [
          '开会',
          '会议',
          '例会',
          '周会',
          '汇报',
          '述职',
          '总结',
          '复盘',
          '讨论',
          '沟通',
          '同步',
          '面试',
          '宣讲',
          '培训',
          '演讲',
          '答辩',
          '展示',
          '演示',
          'demo',
          'presentation',
        ],
        '生活/日常': [
          '取快递',
          '取餐',
          '取外卖',
          '取件',
          '拿快递',
          '拿外卖',
          '买菜',
          '做饭',
          '煮饭',
          '吃饭',
          '早餐',
          '午餐',
          '晚餐',
          '洗碗',
          '打扫',
          '收拾',
          '整理',
          '洗衣服',
          '晾衣服',
          '洗澡',
          '洗漱',
          '睡觉',
          '起床',
          '出门',
          '回家',
          '通勤',
          '坐车',
          '地铁',
          '公交',
          '购物',
          '买',
          '缴费',
          '办证',
          '报到',
          '签到',
          '打卡',
          '值班',
        ],
      };

      for (var title in allTitles) {
        final sub = title.toLowerCase();
        if (sub.trim().isEmpty) continue;

        // Homework/Exam tagging
        if (_homeworkTitlePattern.hasMatch(sub)) homework++;
        final isExam = _examTitlePattern.hasMatch(sub);
        if (isExam) exam++;

        // Word frequency (Split by common delimiters)
        final words = sub.split(_titleWordDelimiterPattern);
        for (var w in words) {
          if (w.length > 1 && !_titleWordStopPattern.hasMatch(w)) {
            wordFrequency[w] = (wordFrequency[w] ?? 0) + 1;
          }
        }

        bool matched = false;
        String? matchedCategory;
        for (var entry in categories.entries) {
          if (entry.value.any((k) => sub.contains(k))) {
            subjectCounts[entry.key] = (subjectCounts[entry.key] ?? 0) + 1;
            matchedCategory = entry.key;
            matched = true;
            break;
          }
        }
        if (!matched) {
          // If not matched, we will try to use the top frequent word later
          subjectCounts['其他'] = (subjectCounts['其他'] ?? 0) + 1;
        }
        if (isExam) {
          final category = matchedCategory ?? '其他';
          examSubjectDist[category] = (examSubjectDist[category] ?? 0) + 1;
        }
      }

      final hwRatio = totalItems > 0 ? (homework / totalItems) : 0.0;
      final exRatio = totalItems > 0 ? (exam / totalItems) : 0.0;

      // Dynamic Category Elevation: If 'Other' has many items, extract common keywords
      Map<String, double> subjectDist = {};
      int othersCount = subjectCounts['其他'] ?? 0;

      // Calculate known categories first
      subjectCounts.forEach((k, v) {
        if (k != '其他' && totalItems > 0) {
          subjectDist[k] = v / totalItems;
        }
      });

      // Distribute 'Other' into dynamic keywords if possible
      if (othersCount > 0 && totalItems > 0) {
        final sortedWords = wordFrequency.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final categoryKeywords = categories.values
            .expand((keywords) => keywords)
            .toSet();
        int distributed = 0;
        for (var wordEntry in sortedWords) {
          // If a word is frequent and NOT part of existing category keywords
          if (!categoryKeywords.contains(wordEntry.key) &&
              wordEntry.value > 1) {
            final dynamicLabel = wordEntry.key;
            subjectDist[dynamicLabel] =
                (subjectDist[dynamicLabel] ?? 0) +
                (wordEntry.value / totalItems);
            distributed += wordEntry.value;
            if (subjectDist.length >= 8) break;
          }
        }

        if (distributed < othersCount) {
          subjectDist['其他'] = (othersCount - distributed) / totalItems;
        }
      }

      DateTime? actualStart;
      DateTime? actualEnd;
      if (rangeData.isNotEmpty && rangeData.first['first_ts'] != null) {
        actualStart = DateTime.fromMillisecondsSinceEpoch(
          rangeData.first['first_ts'] as int,
        );
        actualEnd = DateTime.fromMillisecondsSinceEpoch(
          rangeData.first['last_ts'] as int,
        );
      }

      final monthlyActiveDays = monthRows.isNotEmpty
          ? (monthRows.first['cnt'] as int? ?? 0)
          : 0;

      // 11c. Weekend focus minutes (Saturday + Sunday) derived from dailyFocusRows
      final weekendFocusMinutes = (weekendDurationSeconds / 60).round();

      final todoCreated = todoStats.first['created'] as int? ?? 0;
      final todoCompleted = todoStats.first['completed'] as int? ?? 0;
      final completionRate = todoCreated > 0
          ? (todoCompleted / todoCreated)
          : (todoCompleted > 0 ? 1.0 : 0.0);
      final topPomo = pomoStats;

      return TimelineSummary(
        searchCount: searchCount,
        lastSearchTime: lastSearchTs != null
            ? DateTime.fromMillisecondsSinceEpoch(lastSearchTs)
            : null,
        todoCreatedCount: todoCreated,
        todoEditedCount: 0,
        todoCompletedCount: todoCompleted,
        todoCompletionRate: completionRate,
        consecutiveActiveDays: consecutiveDays,
        monthlyActiveDays: monthlyActiveDays,
        weekendFocusMinutes: weekendFocusMinutes,
        totalFocusMinutes: totalSecs ~/ 60,
        pomodoroRecordCount: totalPomos,
        timeLogCount: timeLogCount,
        pomodoroFocusMinutes: pomodoroFocusSeconds ~/ 60,
        timeLogMinutes: timeLogSeconds ~/ 60,
        countdownCreatedCount: cdStats.first['created'] as int? ?? 0,
        countdownEditedCount: 0,
        countdownCompletedCount: cdStats.first['completed'] as int? ?? 0,
        attendedCourses: [],
        pomodoroCount: focusEntryCount,
        longestPomodoroMinutes: topPomo != null
            ? (topPomo['actual_duration'] as num? ?? 0).toInt() ~/ 60
            : 0,
        longestPomodoroTitle: topPomo != null
            ? (topPomo['todo_title'] as String? ?? '无题')
            : null,
        longestPomodoroDate: topPomo != null && topPomo['start_time'] != null
            ? DateTime.fromMillisecondsSinceEpoch(topPomo['start_time'] as int)
            : null,
        latestTodoCompletionTime:
            hasTodo && latestTodoStats.first['completed_time'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (latestTodoStats.first['completed_time'] as num).toInt(),
              )
            : null,
        latestTodoTitle: hasTodo
            ? (latestTodoStats.first['content'] as String? ?? '未命名任务')
            : null,
        mostProductiveDay: bestDay,
        mostProductiveDayDurationMinutes: bestDayMinutes,
        mostProductiveDayCompletedCount: bestDayCompleted,
        topSearchQuery: topQuery,
        peakHour: peakHr,
        avgPomodoroMinutes: avgPomo,
        deepWorkCount: deepWork,
        homeworkRatio: hwRatio,
        examRatio: exRatio,
        subjectDistribution: subjectDist,
        examPrepCount: exam,
        hourlyDistribution: hourlyDist,
        actualStartTime: actualStart,
        actualEndTime: actualEnd,
        dailyTrend: dailyTrend,
        topFocusSessions: pomoTop,
        topProductiveDays: topDays,
        topSearchQueries: topQueries,
        topCompletedTodos: topCompleted,
        examSubjectDist: examSubjectDist,
        interruptionCount: interruptedPomos,
        interruptionRate: interruptionRate,
        earlyCompletionCount: earlyCount,
        habitSummary: habitSummary,
      );
    } catch (e) {
      debugPrint('❌ getSummaryForRange error: $e');
      return TimelineSummary(
        searchCount: 0,
        todoCreatedCount: 0,
        todoEditedCount: 0,
        todoCompletedCount: 0,
        countdownCreatedCount: 0,
        countdownEditedCount: 0,
        countdownCompletedCount: 0,
        attendedCourses: [],
        pomodoroCount: 0,
      );
    }
  }

  @visibleForTesting
  static TimelineHabitSummary summarizeHabitProgress(
    Map<HabitGoal, List<HabitDayProgress>> progressByHabit,
  ) {
    var habitCount = 0;
    var plannedCount = 0;
    var completedCount = 0;
    var missedCount = 0;
    var recordedCount = 0;

    for (final entry in progressByHabit.entries) {
      final habit = entry.key;
      final progress = entry.value;
      if (progress.isEmpty) continue;

      var habitHasEffectiveProgress = false;
      for (final item in progress) {
        final value = item.progress;
        // 归档代表停止后续执行。归档后的空计划周期不应继续计入计划和未达标，
        // 但归档前产生过记录、已达标或已跳过的历史周期仍保留统计。
        if (habit.isArchived &&
            !value.hasRecord &&
            !value.goalMet &&
            !value.isSkipped) {
          continue;
        }
        if (value.hasRecord) recordedCount++;
        if (value.isPlanned) {
          plannedCount++;
          habitHasEffectiveProgress = true;
          if (value.goalMet) {
            completedCount++;
          } else if (value.isFinished && !value.isSkipped) {
            missedCount++;
          }
        } else if (value.goalMet) {
          completedCount++;
          habitHasEffectiveProgress = true;
        } else if (value.hasRecord) {
          habitHasEffectiveProgress = true;
        }
      }
      if (habitHasEffectiveProgress) {
        habitCount++;
      }
    }

    return TimelineHabitSummary(
      habitCount: habitCount,
      plannedCount: plannedCount,
      completedCount: completedCount,
      missedCount: missedCount,
      recordedCount: recordedCount,
    );
  }

  Future<TimelineHabitSummary> _calculateHabitSummary({
    required DateTime start,
    required DateTime end,
    required DateTime now,
  }) async {
    final history = await loadHabitHistory(start: start, end: end, now: now);
    return summarizeHabitProgress(history.progress);
  }

  /// Shared historical rules and logical periods for the report and year letter.
  /// [end] is exclusive, including for habits with a non-midnight boundary.
  Future<
    ({
      Map<HabitGoal, List<HabitDayProgress>> progress,
      Map<String, List<HabitGoalRuleRevision>> rules,
    })
  >
  loadHabitHistory({
    required DateTime start,
    required DateTime end,
    required DateTime now,
  }) async {
    final goals = await HabitStorage.getHabitGoals(includeArchived: true);
    final startDay = AppTimeFormats.dayStart(start);
    final endDay = AppTimeFormats.localDayStartOffset(end, -1);
    if (goals.isEmpty || endDay.isBefore(startDay)) {
      return (
        progress: const <HabitGoal, List<HabitDayProgress>>{},
        rules: const <String, List<HabitGoalRuleRevision>>{},
      );
    }

    final rules = await HabitRepository.getRulesForHabits(
      goals.map((habit) => habit.uuid),
    );
    final rulesByHabit = <String, List<HabitGoalRuleRevision>>{};
    for (final rule in rules) {
      (rulesByHabit[rule.habitUuid] ??= <HabitGoalRuleRevision>[]).add(rule);
    }
    final calculationGoals = goals
        .where((habit) => rulesByHabit[habit.uuid]?.isNotEmpty == true)
        .toList(growable: false);
    final (checkIns, recordsByHabit, todosByHabit) = await (
      calculationGoals.isEmpty
          ? Future<List<HabitCheckIn>>.value(const <HabitCheckIn>[])
          : HabitStorage.getCheckInsForHabits(
              calculationGoals.map((habit) => habit.uuid),
              fromDate: HabitRuleResolver.dayKey(startDay),
              toDate: HabitRuleResolver.dayKey(endDay),
            ),
      HabitSourceResolver.recordsForRange(
        calculationGoals
            .where((habit) => habit.sourceType == HabitSourceType.pomodoroTag)
            .map((habit) => (habitUuid: habit.uuid, tagUuids: habit.sourceIds)),
        from: startDay,
        to: endDay,
      ),
      HabitSourceResolver.todosForHabitSources(
        calculationGoals
            .where((habit) => habit.sourceType == HabitSourceType.recurringTodo)
            .map(
              (habit) => (habitUuid: habit.uuid, seriesIds: habit.sourceIds),
            ),
      ),
    ).wait;
    final checkInsByHabit = <String, List<HabitCheckIn>>{};
    for (final checkIn in checkIns) {
      (checkInsByHabit[checkIn.habitUuid] ??= <HabitCheckIn>[]).add(checkIn);
    }

    final progressByHabit = <HabitGoal, List<HabitDayProgress>>{};
    for (final habit in calculationGoals) {
      final todos = todosByHabit?[habit.uuid];
      try {
        final habitRules = rulesByHabit[habit.uuid]!;
        final progress = await HabitProgressCalculator.computeRange(
          habit: habit,
          rules: habitRules,
          from: startDay,
          to: endDay,
          now: now,
          todos: habit.sourceType == HabitSourceType.recurringTodo
              ? todos
              : const [],
          records: habit.sourceType == HabitSourceType.pomodoroTag
              ? recordsByHabit[habit.uuid] ?? const []
              : const [],
          checkIns: checkInsByHabit[habit.uuid] ?? const [],
          periodLevel: true,
        );
        if (progress.isNotEmpty) {
          progressByHabit[habit] = progress;
        }
      } catch (_) {
        // 单个习惯数据异常时不影响整份时间轴报告。
      }
    }

    return (progress: progressByHabit, rules: rulesByHabit);
  }

  Future<int> _calculateConsecutiveActiveDays(
    dynamic db,
    DateTime start,
    DateTime end,
  ) async {
    final today = DateTime.now();
    final todayDay = AppTimeFormats.dayStart(today);
    final startDay = AppTimeFormats.dayStart(start);
    final reportLastDay = AppTimeFormats.localDayStartOffset(end, -1);
    final isSingleDay = isSingleCalendarDayRange(start, end);

    if (isSingleDay) {
      final anchor = startDay.isAfter(todayDay) ? todayDay : startDay;
      final cutoff = AppTimeFormats.localDayStartOffset(
        anchor,
        1,
      ).millisecondsSinceEpoch;
      final rows = await db.rawQuery(
        'SELECT DISTINCT day FROM ('
        'SELECT strftime(\'%Y-%m-%d\', datetime(created_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND created_at < ? '
        'UNION SELECT strftime(\'%Y-%m-%d\', datetime(completed_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at < ? '
        'UNION SELECT strftime(\'%Y-%m-%d\', datetime($_todoLegacyEffectiveCompletedAtSql / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at IS NULL AND $_todoLegacyEffectiveCompletedAtSql < ? '
        'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM pomodoro_records WHERE is_deleted = 0 AND start_time < ? '
        'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM time_logs WHERE is_deleted = 0 AND start_time < ? '
        'UNION SELECT strftime(\'%Y-%m-%d\', datetime(timestamp / 1000, \'unixepoch\', \'localtime\')) as day FROM search_history WHERE timestamp < ?'
        ') WHERE day IS NOT NULL',
        [cutoff, cutoff, cutoff, cutoff, cutoff, cutoff],
      );

      final activeDays = rows.map((r) => r['day']?.toString()).toSet();
      final dayKeyFormat = AppTimeFormats.dateFormatter('yyyy-MM-dd');
      var cursor = anchor;
      var streak = 0;
      while (activeDays.contains(dayKeyFormat.format(cursor))) {
        streak++;
        cursor = AppTimeFormats.localDayStartOffset(cursor, -1);
      }
      return streak;
    }

    final rangeEndDay = reportLastDay.isAfter(todayDay)
        ? todayDay
        : reportLastDay;
    if (rangeEndDay.isBefore(startDay)) return 0;
    final rangeStartMs = startDay.millisecondsSinceEpoch;
    final rangeEndMs = AppTimeFormats.localDayStartOffset(
      rangeEndDay,
      1,
    ).millisecondsSinceEpoch;

    final rows = await db.rawQuery(
      'SELECT DISTINCT day FROM ('
      'SELECT strftime(\'%Y-%m-%d\', datetime(created_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND created_at >= ? AND created_at < ? '
      'UNION SELECT strftime(\'%Y-%m-%d\', datetime(completed_at / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at >= ? AND completed_at < ? '
      'UNION SELECT strftime(\'%Y-%m-%d\', datetime($_todoLegacyEffectiveCompletedAtSql / 1000, \'unixepoch\', \'localtime\')) as day FROM todos WHERE is_deleted = 0 AND is_completed = 1 AND completed_at IS NULL AND $_todoLegacyEffectiveCompletedAtSql >= ? AND $_todoLegacyEffectiveCompletedAtSql < ? '
      'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM pomodoro_records WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? '
      'UNION SELECT strftime(\'%Y-%m-%d\', datetime(start_time / 1000, \'unixepoch\', \'localtime\')) as day FROM time_logs WHERE is_deleted = 0 AND start_time >= ? AND start_time < ? '
      'UNION SELECT strftime(\'%Y-%m-%d\', datetime(timestamp / 1000, \'unixepoch\', \'localtime\')) as day FROM search_history WHERE timestamp >= ? AND timestamp < ?'
      ') WHERE day IS NOT NULL',
      [
        rangeStartMs,
        rangeEndMs,
        rangeStartMs,
        rangeEndMs,
        rangeStartMs,
        rangeEndMs,
        rangeStartMs,
        rangeEndMs,
        rangeStartMs,
        rangeEndMs,
        rangeStartMs,
        rangeEndMs,
      ],
    );

    final activeDays = rows.map((r) => r['day']?.toString()).toSet();
    final dayKeyFormat = AppTimeFormats.dateFormatter('yyyy-MM-dd');
    var cursor = startDay;
    var current = 0;
    var longest = 0;
    while (!cursor.isAfter(rangeEndDay)) {
      if (activeDays.contains(dayKeyFormat.format(cursor))) {
        current++;
        if (current > longest) longest = current;
      } else {
        current = 0;
      }
      cursor = AppTimeFormats.localDayStartOffset(cursor, 1);
    }
    return longest;
  }
}

class TimelineSummary {
  final int searchCount;
  final DateTime? lastSearchTime;
  final int todoCreatedCount;
  final int todoEditedCount;
  final int todoCompletedCount;
  final double todoCompletionRate;
  final int consecutiveActiveDays;
  final int monthlyActiveDays;
  final int weekendFocusMinutes;
  final int totalFocusMinutes;
  final int pomodoroRecordCount;
  final int timeLogCount;
  final int pomodoroFocusMinutes;
  final int timeLogMinutes;
  final int countdownCreatedCount;
  final int countdownEditedCount;
  final int countdownCompletedCount;
  final List<String> attendedCourses;
  final int pomodoroCount;
  final TimelineHabitSummary habitSummary;

  final int longestPomodoroMinutes;
  final String? longestPomodoroTitle;
  final DateTime? longestPomodoroDate;
  final DateTime? latestTodoCompletionTime;
  final String? latestTodoTitle;
  final DateTime? mostProductiveDay;
  final int mostProductiveDayDurationMinutes;
  final int mostProductiveDayCompletedCount;
  final String? topSearchQuery;
  final int peakHour; // Most active hour (0-23)
  final double avgPomodoroMinutes;
  final int deepWorkCount; // Sessions >= 60 mins
  final double homeworkRatio; // % of homework tasks
  final double examRatio; // % of exam tasks
  final Map<String, int> examSubjectDist;
  final List<Map<String, dynamic>> topCompletedTodos;
  final List<int> hourlyDistribution; // Counts for 0-23 hours
  final DateTime? actualStartTime;
  final DateTime? actualEndTime;
  final List<double>
  dailyTrend; // Duration per day (minutes), normalized or raw
  final List<Map<String, dynamic>> topFocusSessions;
  final List<Map<String, dynamic>> topProductiveDays;
  final List<Map<String, dynamic>> topSearchQueries;
  final List<Map<String, dynamic>>
  topCompletedTodosDetails; // To distinguish from topCompletedTodos

  TimelineSummary({
    required this.searchCount,
    this.lastSearchTime,
    required this.todoCreatedCount,
    required this.todoEditedCount,
    required this.todoCompletedCount,
    this.todoCompletionRate = 0.0,
    this.consecutiveActiveDays = 0,
    this.monthlyActiveDays = 0,
    this.weekendFocusMinutes = 0,
    this.totalFocusMinutes = 0,
    this.pomodoroRecordCount = 0,
    this.timeLogCount = 0,
    this.pomodoroFocusMinutes = 0,
    this.timeLogMinutes = 0,
    required this.countdownCreatedCount,
    required this.countdownEditedCount,
    required this.countdownCompletedCount,
    required this.attendedCourses,
    required this.pomodoroCount,
    this.habitSummary = const TimelineHabitSummary(),
    this.longestPomodoroMinutes = 0,
    this.longestPomodoroTitle,
    this.longestPomodoroDate,
    this.latestTodoCompletionTime,
    this.latestTodoTitle,
    this.mostProductiveDay,
    this.mostProductiveDayDurationMinutes = 0,
    this.mostProductiveDayCompletedCount = 0,
    this.topSearchQuery,
    this.peakHour = 0,
    this.avgPomodoroMinutes = 0,
    this.deepWorkCount = 0,
    this.homeworkRatio = 0,
    this.examRatio = 0,
    this.subjectDistribution = const {},
    this.examPrepCount = 0,
    this.hourlyDistribution = const [],
    this.actualStartTime,
    this.actualEndTime,
    this.dailyTrend = const [],
    this.topFocusSessions = const [],
    this.topProductiveDays = const [],
    this.topSearchQueries = const [],
    this.topCompletedTodos = const [],
    this.topCompletedTodosDetails = const [],
    this.examSubjectDist = const {},
    this.interruptionCount = 0,
    this.interruptionRate = 0.0,
    this.earlyCompletionCount = 0,
  });

  final Map<String, double> subjectDistribution;
  final int examPrepCount;

  // New Quality Metrics
  final int interruptionCount;
  final double interruptionRate;
  final int earlyCompletionCount;

  int get focusSessionCount => pomodoroRecordCount + timeLogCount;

  String get topSubject {
    if (subjectDistribution.isEmpty) return '全能型';
    return subjectDistribution.entries
        .reduce((a, b) => a.value > b.value ? a : b)
        .key;
  }
}

class TimelineHabitSummary {
  final int habitCount;
  final int plannedCount;
  final int completedCount;
  final int missedCount;
  final int recordedCount;

  const TimelineHabitSummary({
    this.habitCount = 0,
    this.plannedCount = 0,
    this.completedCount = 0,
    this.missedCount = 0,
    this.recordedCount = 0,
  });

  double get completionRate =>
      plannedCount > 0 ? completedCount / plannedCount : 0;
}
