import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/services/timeline_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late String username;
  late Database db;
  late String dbPath;

  setUp(() async {
    username = 'tl_sum_${DateTime.now().microsecondsSinceEpoch}';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    db = await DatabaseHelper.instance.databaseForUser(username);
    dbPath = db.path;
  });

  tearDown(() async {
    await DatabaseHelper.instance.closeDatabase();
    await databaseFactory.deleteDatabase(dbPath);
  });

  test(
    'getSummaryForRange populates latestTodoCompletionTime and latestTodoTitle',
    () async {
      final earlierMs = DateTime(2026, 7, 17, 10, 0).millisecondsSinceEpoch;
      final latestMs = DateTime(2026, 7, 17, 22, 30).millisecondsSinceEpoch;
      final staleUpdatedMs = DateTime(
        2026,
        7,
        18,
        12,
        0,
      ).millisecondsSinceEpoch;

      await db.insert('todos', {
        'uuid': 'todo-early',
        'content': '早间任务',
        'is_completed': 1,
        'is_deleted': 0,
        'completed_at': earlierMs,
        'created_at': earlierMs,
        'updated_at': staleUpdatedMs,
        'version': 1,
      });
      await db.insert('todos', {
        'uuid': 'todo-latest',
        'content': '晚间任务',
        'is_completed': 1,
        'is_deleted': 0,
        'completed_at': latestMs,
        'created_at': earlierMs,
        'updated_at': earlierMs,
        'version': 1,
      });

      final summary = await TimelineService.instance.getSummaryForRange(
        username,
        DateTime(2026, 7, 17),
        DateTime(2026, 7, 18),
      );

      expect(summary.latestTodoTitle, '晚间任务');
      expect(
        summary.latestTodoCompletionTime,
        DateTime.fromMillisecondsSinceEpoch(latestMs),
      );
    },
  );

  test('getSummaryForRange calculates weekendFocusMinutes from Saturday and Sunday only', () async {
    // 2026-07-17 is Friday, 2026-07-18 is Saturday, 2026-07-19 is Sunday.
    final friStart = DateTime(2026, 7, 17, 14, 0).millisecondsSinceEpoch;
    final satStart = DateTime(2026, 7, 18, 9, 0).millisecondsSinceEpoch;
    final sunStart = DateTime(2026, 7, 19, 15, 0).millisecondsSinceEpoch;

    // Friday pomodoro (60m) - must be excluded from weekendFocusMinutes.
    await db.insert('pomodoro_records', {
      'uuid': 'pomo-fri',
      'todo_title': '周五专注',
      'start_time': friStart,
      'end_time': friStart + 3600 * 1000,
      'planned_duration': 3600,
      'actual_duration': 3600,
      'status': 'completed',
      'is_deleted': 0,
      'version': 1,
      'created_at': friStart,
      'updated_at': friStart,
    });
    // Saturday pomodoro (30m) - included.
    await db.insert('pomodoro_records', {
      'uuid': 'pomo-sat',
      'todo_title': '周六专注',
      'start_time': satStart,
      'end_time': satStart + 1800 * 1000,
      'planned_duration': 1800,
      'actual_duration': 1800,
      'status': 'completed',
      'is_deleted': 0,
      'version': 1,
      'created_at': satStart,
      'updated_at': satStart,
    });
    // Sunday time log (45m) - included.
    await db.insert('time_logs', {
      'uuid': 'log-sun',
      'title': '周日阅读',
      'start_time': sunStart,
      'end_time': sunStart + 45 * 60 * 1000,
      'is_deleted': 0,
      'version': 1,
      'device_id': 'test_dev',
      'team_uuid': '',
      'created_at': sunStart,
      'updated_at': sunStart,
    });

    final summary = await TimelineService.instance.getSummaryForRange(
      username,
      DateTime(2026, 7, 17),
      DateTime(2026, 7, 20),
    );

    expect(summary.totalFocusMinutes, 135);
    expect(summary.pomodoroFocusMinutes, 90);
    expect(summary.timeLogMinutes, 45);
    expect(summary.weekendFocusMinutes, 75);
  });

  test(
    'getEventsForDay returns sorted events across parallelized queries',
    () async {
      final tSearch = DateTime(2026, 7, 17, 8, 0).millisecondsSinceEpoch;
      final tTodo = DateTime(2026, 7, 17, 9, 0).millisecondsSinceEpoch;
      final tPomo = DateTime(2026, 7, 17, 10, 0).millisecondsSinceEpoch;
      final tLog = DateTime(2026, 7, 17, 11, 0).millisecondsSinceEpoch;

      await db.insert('search_history', {
        'query': 'Flutter',
        'timestamp': tSearch,
      });
      await db.insert('todos', {
        'uuid': 'todo-day',
        'content': '写测试',
        'is_completed': 0,
        'is_deleted': 0,
        'created_at': tTodo,
        'updated_at': tTodo,
        'version': 1,
      });
      await db.insert('pomodoro_records', {
        'uuid': 'pomo-day',
        'todo_title': '深度编码',
        'start_time': tPomo,
        'end_time': tPomo + 1500 * 1000,
        'planned_duration': 1500,
        'actual_duration': 1500,
        'status': 'completed',
        'is_deleted': 0,
        'version': 1,
        'created_at': tPomo,
        'updated_at': tPomo,
      });
      await db.insert('time_logs', {
        'uuid': 'log-day',
        'title': '代码评审',
        'start_time': tLog,
        'end_time': tLog + 1800 * 1000,
        'is_deleted': 0,
        'version': 1,
        'device_id': 'test_dev',
        'team_uuid': '',
        'created_at': tLog,
        'updated_at': tLog,
      });

      final events = await TimelineService.instance.getEventsForDay(
        username,
        DateTime(2026, 7, 17),
      );

      expect(events.map((e) => e.type).toList(), [
        TimelineEventType.searchQuery,
        TimelineEventType.todoCreated,
        TimelineEventType.pomodoroStart,
        TimelineEventType.pomodoroEnd,
        TimelineEventType.timeLog,
      ]);
      for (var i = 1; i < events.length; i++) {
        expect(events[i].timestamp.isBefore(events[i - 1].timestamp), isFalse);
      }
    },
  );
}
