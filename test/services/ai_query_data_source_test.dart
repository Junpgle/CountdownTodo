import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/ai_query_data_source.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AiQueryDataSource 脱敏内部字段并按 allowTeamData 过滤团队数据', () async {
    final personalTodo = TodoItem(
      id: 'todo-personal',
      title: '个人任务',
      imagePath: '/tmp/secret.png',
      originalText: '原始文本',
    );
    final teamTodo = TodoItem(
      id: 'todo-team',
      title: '团队任务',
      teamUuid: 'team-1',
      teamName: '研发组',
    );
    final personalGroup = TodoGroup(id: 'grp-1', name: '生活');
    final teamGroup = TodoGroup(id: 'grp-2', name: '团队分组', teamUuid: 'team-1');
    final team = Team(
      uuid: 'team-1',
      name: '研发组',
      creatorId: 1,
      createdAt: 1700000000000,
      userRole: TeamRole.member,
    );

    final restricted = AiQueryDataSource(
      resolveUsername: () async => 'alice',
      allowTeamData: false,
      loadTodosOverride: (_) async => [personalTodo, teamTodo],
      loadTodoGroupsOverride: (_) async => [personalGroup, teamGroup],
      loadTeamsOverride: (_) async => [team],
      loadCoursesOverride: (_) async => [
        CourseItem(
          uuid: 'course-1',
          courseName: '高数',
          teacherName: '张老师',
          date: '2026-12-05',
          weekday: 6,
          startTime: 800,
          endTime: 940,
          weekIndex: 14,
          roomName: 'A101',
        ),
      ],
      loadPomodoroRecordsOverride: () async => [
        PomodoroRecord(
          uuid: 'pomo-1',
          startTime: 1700000000000,
          endTime: 1700001500000,
          plannedDuration: 1500,
          actualDuration: 1500,
          status: PomodoroRecordStatus.completed,
        ),
      ],
    );

    final todos = await restricted.loadAppData('todos');
    expect(todos, hasLength(1));
    expect(todos.single['id'], 'todo-personal');
    expect(todos.single.containsKey('image_path'), isFalse);
    expect(todos.single.containsKey('original_text'), isFalse);
    expect(todos.single.containsKey('version'), isFalse);
    expect(todos.single.containsKey('updated_at'), isFalse);

    final groups = await restricted.loadAppData('todo_groups');
    expect(groups, hasLength(1));
    expect(groups.single['id'], 'grp-1');

    final teamsWhenDenied = await restricted.loadAppData('teams');
    expect(teamsWhenDenied, isEmpty);

    final courses = await restricted.loadAppData('courses');
    expect(courses, hasLength(1));
    expect(courses.single['start_time'], '2026-12-05T08:00:00');
    expect(courses.single.containsKey('startTime'), isFalse);

    final allowed = AiQueryDataSource(
      resolveUsername: () async => 'alice',
      allowTeamData: true,
      loadTodosOverride: (_) async => [personalTodo, teamTodo],
      loadTeamsOverride: (_) async => [team],
    );
    expect(await allowed.loadAppData('todos'), hasLength(2));
    expect(await allowed.loadAppData('teams'), hasLength(1));
  });

  test('AiQueryDataSource 正确汇总屏幕时间历史', () async {
    final source = AiQueryDataSource(
      resolveUsername: () async => 'alice',
      loadScreenTimeHistoryOverride:
          ({required username, required fromDate, required toDate}) async => {
            '2026-12-05': [
              {
                'package_name': 'com.example.ide',
                'app_name': 'IDE',
                'device_name': 'MacBook',
                'category': '效率',
                'duration': 600,
              },
              {
                'package_name': 'com.example.ide',
                'app_name': 'IDE',
                'device_name': 'MacBook',
                'category': '效率',
                'duration': 300,
              },
            ],
          },
    );

    final rows = await source.loadScreenTimeData(
      DateTime(2026, 12, 5),
      DateTime(2026, 12, 6),
    );
    expect(rows, hasLength(1));
    expect(rows.single['app_name'], 'IDE');
    expect(rows.single['duration_seconds'], 900);
  });
}
