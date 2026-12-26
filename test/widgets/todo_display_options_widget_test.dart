import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/models/todo_display_options.dart';
import 'package:countdown_todo/services/api_service.dart';
import 'package:countdown_todo/services/todo_display_settings_service.dart';
import 'package:countdown_todo/widgets/todo_group_widget.dart';
import 'package:countdown_todo/widgets/todo_section_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

void main() {
  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    SharedPreferences.setMockInitialValues({});
    ApiService.setBaseUrlOverride('http://127.0.0.1:1');
    TodoDisplaySettingsService.notifier.value = TodoDisplayOptions.standard;
  });

  tearDown(ApiService.clearBaseUrlOverride);

  TodoItem buildSampleTodo({
    String id = 'todo-1',
    String title = '准备汇报材料',
    String? remark = '补充 Q4 数据图表',
    String? teamUuid = 'team-1',
    String? teamName = '项目组',
    String? creatorName = '张三',
    RecurrenceType recurrence = RecurrenceType.daily,
  }) {
    final now = DateTime(2026, 12, 6, 10, 0);
    return TodoItem(
      id: id,
      title: title,
      remark: remark,
      teamUuid: teamUuid,
      teamName: teamName,
      creatorName: creatorName,
      recurrence: recurrence,
      recurrenceSeriesId: recurrence == RecurrenceType.none
          ? null
          : 'series-$id',
      createdDate: DateTime(
        now.year,
        now.month,
        now.day,
        20,
        0,
      ).millisecondsSinceEpoch,
      dueDate: DateTime(now.year, now.month, now.day, 20, 0),
    );
  }

  Widget wrapSection({
    required List<TodoItem> todos,
    List<TodoGroup> groups = const [],
    TodoDisplayOptions? displayOptionsOverride,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TodoSectionWidget(
            todos: todos,
            todoGroups: groups,
            username: 'display-test',
            isLight: false,
            clock: () => DateTime(2026, 12, 6, 12, 0),
            onTodosChanged: (_) {},
            onRefreshRequested: () {},
            displayOptionsOverride: displayOptionsOverride,
          ),
        ),
      ),
    );
  }

  testWidgets(
    'TodoSectionWidget shows all elements in standard mode and hides them in minimal mode',
    (tester) async {
      final todo = buildSampleTodo();

      await tester.pumpWidget(
        wrapSection(
          todos: [todo],
          displayOptionsOverride: TodoDisplayOptions.standard,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('准备汇报材料'), findsOneWidget);
      expect(find.text('项目组 · 张三'), findsOneWidget);
      expect(find.text('今天截止'), findsOneWidget);
      expect(find.text('12/06 20:00前完成'), findsOneWidget);
      expect(find.text('补充 Q4 数据图表'), findsOneWidget);
      expect(find.byIcon(Icons.drag_indicator_rounded), findsOneWidget);
      expect(find.byIcon(Icons.repeat_rounded), findsWidgets);
      expect(find.text('全部'), findsOneWidget);

      await tester.pumpWidget(
        wrapSection(
          todos: [todo],
          displayOptionsOverride: TodoDisplayOptions.minimal,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('准备汇报材料'), findsOneWidget);
      expect(find.text('项目组 · 张三'), findsNothing);
      expect(find.text('今天截止'), findsNothing);
      expect(find.text('12/06 20:00前完成'), findsNothing);
      expect(find.text('补充 Q4 数据图表'), findsNothing);
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
      expect(find.byIcon(Icons.repeat_rounded), findsNothing);
      expect(find.text('全部'), findsNothing);
    },
  );

  testWidgets('TodoSectionWidget allows mixing individual optional elements', (
    tester,
  ) async {
    final todo = buildSampleTodo();
    final customOptions = TodoDisplayOptions.minimal.copyWith(
      showDueDate: true,
      showRemark: true,
    );

    await tester.pumpWidget(
      wrapSection(todos: [todo], displayOptionsOverride: customOptions),
    );
    await tester.pumpAndSettle();

    expect(find.text('准备汇报材料'), findsOneWidget);
    expect(find.text('12/06 20:00前完成'), findsOneWidget);
    expect(find.text('补充 Q4 数据图表'), findsOneWidget);
    expect(find.text('项目组 · 张三'), findsNothing);
    expect(find.text('今天截止'), findsNothing);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
  });

  testWidgets(
    'TodoSectionWidget keeps header clean without tune button and reacts live to TodoDisplaySettingsService',
    (tester) async {
      final todo = buildSampleTodo(recurrence: RecurrenceType.none);

      await tester.pumpWidget(wrapSection(todos: [todo]));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('todo_display_options_button')),
        findsNothing,
      );
      expect(find.text('项目组 · 张三'), findsOneWidget);
      expect(find.text('补充 Q4 数据图表'), findsOneWidget);

      await TodoDisplaySettingsService.save(
        TodoDisplayOptions.standard.copyWith(showTeamAttribution: false),
        username: 'display-test',
      );
      await tester.pumpAndSettle();

      expect(find.text('项目组 · 张三'), findsNothing);
      expect(find.text('补充 Q4 数据图表'), findsOneWidget);
    },
  );

  testWidgets('TodoGroupWidget respects displayOptions for grouped todos', (
    tester,
  ) async {
    final todo = buildSampleTodo(recurrence: RecurrenceType.none);
    final group = TodoGroup(id: 'grp-1', name: '冲刺清单', isExpanded: true);

    Widget buildGroup(TodoDisplayOptions options) => MaterialApp(
      home: Scaffold(
        body: TodoGroupWidget(
          group: group,
          clock: () => DateTime(2026, 12, 6, 12),
          groupTodos: [todo],
          isLight: false,
          teamRoles: const {},
          displayOptions: options,
          onToggle: () {},
          onTodoToggle: (_) {},
          onTodoDropped: (_) {},
          onDelete: () {},
          onTodoTap: (_) {},
          onTodoDelete: (_) {},
        ),
      ),
    );

    await tester.pumpWidget(buildGroup(TodoDisplayOptions.standard));
    await tester.pumpAndSettle();

    expect(find.text('准备汇报材料'), findsOneWidget);
    expect(find.text('项目组 · 张三'), findsOneWidget);
    expect(find.text('今天截止'), findsOneWidget);
    expect(find.text('12/06 20:00前完成'), findsOneWidget);
    expect(find.text('补充 Q4 数据图表'), findsOneWidget);

    await tester.pumpWidget(buildGroup(TodoDisplayOptions.minimal));
    await tester.pumpAndSettle();

    expect(find.text('准备汇报材料'), findsOneWidget);
    expect(find.text('项目组 · 张三'), findsNothing);
    expect(find.text('今天截止'), findsNothing);
    expect(find.text('12/06 20:00前完成'), findsNothing);
    expect(find.text('补充 Q4 数据图表'), findsNothing);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
  });
}
