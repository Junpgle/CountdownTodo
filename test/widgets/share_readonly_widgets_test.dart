import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/widgets/share_readonly_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ShareTodoSection remark rendering', () {
    testWidgets(
      'displays trimmed remark for standalone and grouped todos and hides blank remarks',
      (tester) async {
        final now = DateTime(2026, 12, 8, 10, 0);
        final group = TodoGroup(id: 'group-1', name: '开发任务', isExpanded: true);
        final todos = [
          TodoItem(
            id: 'todo-standalone',
            title: '提交周报',
            remark: '  包含本周阻塞项说明  ',
            dueDate: DateTime(2026, 12, 8, 18, 0),
          ),
          TodoItem(
            id: 'todo-grouped',
            title: '联调分享接口',
            remark: '需要验证 remark 字段返回',
            groupId: 'group-1',
            dueDate: DateTime(2026, 12, 8, 19, 0),
          ),
          TodoItem(
            id: 'todo-blank-remark',
            title: '无备注待办',
            remark: '   ',
            dueDate: DateTime(2026, 12, 8, 20, 0),
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ShareTodoSection(
                  todos: todos,
                  todoGroups: [group],
                  isLight: true,
                  clock: () => now,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('包含本周阻塞项说明'), findsOneWidget);
        expect(find.text('需要验证 remark 字段返回'), findsOneWidget);
        expect(find.byIcon(Icons.notes_rounded), findsNWidgets(2));
      },
    );
  });

  group('ShareScheduleSection remark rendering', () {
    testWidgets(
      'displays trimmed remark on schedule cards and omits null/whitespace remarks',
      (tester) async {
        final now = DateTime(2026, 12, 8, 10, 0);
        final schedules = [
          FixedScheduleItem(
            id: 'sched-with-remark',
            title: '产品评审会',
            date: '2026-12-08',
            startTime: DateTime(2026, 12, 8, 14, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 12, 8, 15, 0).millisecondsSinceEpoch,
            location: '3F 会议室',
            remark: '  请提前准备设计稿  ',
          ),
          FixedScheduleItem(
            id: 'sched-blank-remark',
            title: '代码走查',
            date: '2026-12-08',
            startTime: DateTime(2026, 12, 8, 16, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 12, 8, 17, 0).millisecondsSinceEpoch,
            remark: '   ',
          ),
          FixedScheduleItem(
            id: 'sched-null-remark',
            title: '站会',
            date: '2026-12-08',
            startTime: DateTime(2026, 12, 8, 17, 30).millisecondsSinceEpoch,
            endTime: DateTime(2026, 12, 8, 18, 0).millisecondsSinceEpoch,
            remark: null,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ShareScheduleSection(
                  schedules: schedules,
                  now: now,
                  isLight: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('请提前准备设计稿'), findsOneWidget);
        expect(find.byIcon(Icons.notes_rounded), findsOneWidget);
      },
    );
  });
}
