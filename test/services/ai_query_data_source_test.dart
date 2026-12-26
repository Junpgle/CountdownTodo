import 'dart:convert';

import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/ai_chat_service.dart';
import 'package:countdown_todo/services/ai_query_data_source.dart';
import 'package:countdown_todo/services/ai_todo_context_builder.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:countdown_todo/services/pomodoro_sync_service.dart';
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

  test('AiQueryDataSource.createQueryToolService 自动按当前学期隔离课程', () async {
    final source = AiQueryDataSource(
      resolveUsername: () async => 'alice',
      loadCoursesOverride: (_) async => [
        CourseItem(
          uuid: 'old-course',
          courseName: '上学期课程',
          teacherName: '李老师',
          date: '2026-03-03',
          weekday: 2,
          startTime: 800,
          endTime: 940,
          weekIndex: 1,
          roomName: 'A101',
          semesterId: '2026-spring',
        ),
        CourseItem(
          uuid: 'cur-course',
          courseName: '本学期课程',
          teacherName: '王老师',
          date: '2026-12-08',
          weekday: 2,
          startTime: 1000,
          endTime: 1140,
          weekIndex: 14,
          roomName: 'B202',
          semesterId: '2026-fall',
        ),
      ],
      loadSemestersOverride: () async => [
        SemesterInfo(
          id: '2026-spring',
          name: '2026春季',
          startDate: DateTime(2026, 3, 2),
          endDate: DateTime(2026, 7, 5),
          isCurrent: false,
        ),
        SemesterInfo(
          id: '2026-fall',
          name: '2026秋季',
          startDate: DateTime(2026, 9, 7),
          endDate: DateTime(2027, 1, 15),
          isCurrent: true,
        ),
      ],
      loadActiveSemesterIdOverride: () async => '2026-fall',
    );

    final toolService = source.createQueryToolService();
    final result = await toolService.execute(
      AiChatFunctionCall(
        id: 'call-courses',
        name: 'query_app_data',
        arguments: jsonEncode({'domain': 'courses'}),
      ),
    );
    expect(result['total_count'], 1);
    expect((result['items'] as List).single['uuid'], 'cur-course');
  });

  test('AiQueryDataSource 正确读取运行中/暂停/跨端/空闲专注状态并格式化系统提示词', () async {
    final baseNow = DateTime(2026, 12, 8, 13, 0, 0);
    final nowMs = baseNow.millisecondsSinceEpoch;

    // 1. Running local countdown focus.
    final runningSnapshot = await AiQueryDataSource.readActiveFocusSnapshot(
      localState: PomodoroRunState(
        phase: PomodoroPhase.focusing,
        todoTitle: '修MCP专注感知',
        tagNames: ['开发'],
        note: '先修后端再修客户端',
        sessionStartMs: nowMs - 10 * 60 * 1000,
        targetEndMs: nowMs + 15 * 60 * 1000,
        plannedFocusSeconds: 25 * 60,
        mode: TimerMode.countdown,
      ),
      readSystemState: false,
      now: baseNow,
    );
    expect(runningSnapshot['active'], isTrue);
    expect(runningSnapshot['status'], 'running');
    expect(runningSnapshot['title'], '修MCP专注感知');
    expect(runningSnapshot['elapsed_seconds'], 600);
    expect(runningSnapshot['remaining_seconds'], 900);

    final promptBlock = AiQueryDataSource.formatActiveFocusPromptBlock(
      runningSnapshot,
    );
    expect(promptBlock, contains('【当前正在进行的专注】'));
    expect(promptBlock, contains('修MCP专注感知'));
    expect(promptBlock, contains('10分钟'));

    final systemPrompt = AiTodoContextBuilder.buildLeanSystemPrompt(
      customPrompt: '',
      promptEnabled: false,
      activeFocusPromptBlock: promptBlock,
      now: baseNow,
    );
    expect(systemPrompt, contains(promptBlock));

    // 2. Paused local focus freezes elapsed duration at pauseStartMs minus accumulatedMs.
    final pausedSnapshot = await AiQueryDataSource.readActiveFocusSnapshot(
      localState: PomodoroRunState(
        phase: PomodoroPhase.focusing,
        todoTitle: '代码审查',
        sessionStartMs: nowMs - 20 * 60 * 1000,
        accumulatedMs: 2 * 60 * 1000,
        isPaused: true,
        pauseStartMs: nowMs - 5 * 60 * 1000,
        mode: TimerMode.countUp,
      ),
      readSystemState: false,
      now: baseNow,
    );
    expect(pausedSnapshot['status'], 'paused');
    expect(pausedSnapshot['elapsed_seconds'], 780);
    expect(pausedSnapshot.containsKey('remaining_seconds'), isFalse);

    // 3. Remote fallback when no local active state exists.
    final remoteSnapshot = await AiQueryDataSource.readActiveFocusSnapshot(
      remoteState: CrossDevicePomodoroState(
        action: 'START',
        sessionUuid: 'remote-1',
        todoTitle: 'iPad 刷题',
        duration: 1800,
        plannedFocusSeconds: 1800,
        mode: 0,
        sourceDeviceName: 'iPad Air',
        timestamp: nowMs - 6 * 60 * 1000,
        targetEndMs: nowMs + 24 * 60 * 1000,
      ),
      readSystemState: false,
      now: baseNow,
    );
    expect(remoteSnapshot['source'], 'remote');
    expect(remoteSnapshot['title'], 'iPad 刷题');
    expect(remoteSnapshot['elapsed_seconds'], 360);
    expect(remoteSnapshot['source_device_name'], 'iPad Air');

    // 4. Idle returns active=false and empty prompt block.
    final idleSnapshot = await AiQueryDataSource.readActiveFocusSnapshot(
      readSystemState: false,
      now: baseNow,
    );
    expect(idleSnapshot['active'], isFalse);
    expect(AiQueryDataSource.formatActiveFocusPromptBlock(idleSnapshot), '');
  });
}
