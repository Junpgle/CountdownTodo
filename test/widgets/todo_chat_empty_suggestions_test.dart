import 'package:countdown_todo/screens/todo_chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/plan_availability_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('buildTodoChatEmptySuggestions', () {
    test(
      'returns base and general prompts without duplicates on empty data',
      () {
        final result = buildTodoChatEmptySuggestions(
          todos: const [],
          hasCourses: false,
          hasPomodoroRecords: false,
          hasHabits: false,
          hasCountdowns: false,
          hasConflicts: false,
          hasPlanBlocks: false,
          hasFixedSchedules: false,
          now: DateTime(2026, 11, 29, 12),
        );

        expect(result.toSet().length, result.length);
        expect(
          result,
          containsAll([
            '帮我规划今天的待办',
            '今天还有哪些空档可以专注？',
            '分析一下我最近的效率',
            '有哪些紧急任务需要处理？',
            '帮我记一笔今天午饭 25 元',
            '看看我这个月的消费汇总',
            '创建每天喝水 8 杯的习惯',
            '整理一下我最近的时间日志',
            '帮我制定一个复习计划',
            '有哪些建议能让我更自律？',
          ]),
        );
        expect(result, isNot(contains('明天的课程表是什么？')));
        expect(result, isNot(contains('列出所有高优先级任务')));
        expect(result, isNot(contains('有哪些任务已经逾期了？')));
        expect(result, isNot(contains('我这周专注时长达标了吗？')));
        expect(result, isNot(contains('看看我最近的习惯打卡情况')));
        expect(result, isNot(contains('最近的考试/目标还有多久？')));
        expect(result, isNot(contains('帮我解决目前的规划冲突')));
        expect(result, isNot(contains('检查一下今天的规划块安排')));
        expect(result, isNot(contains('这周有哪些固定日程？')));
      },
    );

    test('includes contextual prompts when user data exists', () {
      final now = DateTime(2026, 11, 29, 12);
      final result = buildTodoChatEmptySuggestions(
        todos: const [
          {
            'id': 't1',
            'title': '提交周报',
            'priority': 2,
            'dueDate': '2026-11-28T18:00:00',
            'isCompleted': false,
          },
        ],
        hasCourses: true,
        hasPomodoroRecords: true,
        hasHabits: true,
        hasCountdowns: true,
        hasConflicts: true,
        hasPlanBlocks: true,
        hasFixedSchedules: true,
        now: now,
      );

      expect(result.toSet().length, result.length);
      expect(
        result,
        containsAll([
          '明天的课程表是什么？',
          '这周我还有多少节课？',
          '按课程空档规划今天的待办',
          '列出所有高优先级任务',
          '有哪些任务已经逾期了？',
          '帮我给这些待办分个类',
          '预测一下我完成所有任务需要多久',
          '我这周专注时长达标了吗？',
          '分析我的专注分布情况',
          '看看我最近的习惯打卡情况',
          '哪些习惯今天还没打卡？',
          '最近的考试/目标还有多久？',
          '帮我解决目前的规划冲突',
          '检查一下今天的规划块安排',
          '这周有哪些固定日程？',
        ]),
      );
    });

    test('completed high-priority and overdue todos do not trigger alerts', () {
      final now = DateTime(2026, 11, 29, 12);
      final result = buildTodoChatEmptySuggestions(
        todos: const [
          {
            'id': 't1',
            'title': '已完成高优逾期任务',
            'priority': 3,
            'dueDate': '2026-11-20T09:00:00',
            'isCompleted': true,
          },
        ],
        hasCourses: false,
        hasPomodoroRecords: false,
        hasHabits: false,
        hasCountdowns: false,
        hasConflicts: false,
        hasPlanBlocks: false,
        hasFixedSchedules: false,
        now: now,
      );

      expect(result, contains('帮我给这些待办分个类'));
      expect(result, contains('预测一下我完成所有任务需要多久'));
      expect(result, isNot(contains('列出所有高优先级任务')));
      expect(result, isNot(contains('有哪些任务已经逾期了？')));
    });
  });

  testWidgets('TodoChatScreen displays preset prompts in empty state', (
    tester,
  ) async {
    final fixture = PlanAvailabilityFixture();
    await tester.runAsync(fixture.initialize);
    try {
      SharedPreferences.setMockInitialValues({
        'current_login_user': PlanAvailabilityFixture.username,
        'feature_tip_todo_chat_guide': true,
      });
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 932);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TodoChatScreen(
            username: PlanAvailabilityFixture.username,
            todos: [],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('AI效率助手'), findsWidgets);
      expect(find.text('查看使用教程'), findsOneWidget);
      expect(find.text('帮我规划今天的待办'), findsWidgets);
      expect(find.text('帮我记一笔今天午饭 25 元'), findsWidgets);
      final danmakuFinder = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_DanmakuSuggestions',
      );
      expect(danmakuFinder, findsOneWidget);
      expect(tester.getSize(danmakuFinder).width, 430);
      expect(
        find.descendant(of: danmakuFinder, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
    } finally {
      await tester.runAsync(fixture.dispose);
    }
  });
}
