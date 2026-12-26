import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/models/todo_display_options.dart';
import 'package:countdown_todo/services/api_service.dart';
import 'package:countdown_todo/services/todo_completion_celebration_service.dart';
import 'package:countdown_todo/widgets/todo_group_widget.dart';
import 'package:countdown_todo/widgets/todo_section_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

void main() {
  final now = DateTime(2026, 9, 14, 12);
  TodoItem item(String id, {bool done = false, bool grouped = false}) =>
      TodoItem(
        id: id,
        groupId: grouped ? 'folder' : null,
        title: '任务$id',
        isDone: done,
        createdDate: now
            .subtract(const Duration(hours: 4))
            .millisecondsSinceEpoch,
        dueDate: now.add(const Duration(hours: 4)),
      );

  Widget frame(Widget child, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  Widget section(
    List<TodoItem> items, {
    bool reduced = false,
    bool highlight = false,
  }) => frame(
    TodoSectionWidget(
      todos: items,
      username: 'todo-motion',
      clock: () => now,
      todoGroups: [
        if (items.any((item) => item.groupId != null))
          TodoGroup(id: 'folder', name: '工作', isExpanded: true),
      ],
      highlightedTodoIds: highlight ? {'one'} : const {},
      displayOptionsOverride: TodoDisplayOptions.standard,
      isLight: false,
      onTodosChanged: (_) {},
      onRefreshRequested: () {},
    ),
    reduced: reduced,
  );

  Widget folder({int done = 1, bool reduced = false}) => frame(
    TodoGroupWidget(
      group: TodoGroup(id: 'folder', name: '工作'),
      groupTodos: [
        for (var i = 0; i < 2; i++)
          TodoItem(id: 'item$i', title: '组内待办$i', isDone: i < done),
      ],
      isLight: false,
      teamRoles: const {},
      onToggle: () {},
      onTodoToggle: (_) {},
      onTodoDropped: (_) {},
      onDelete: () {},
      onTodoTap: (_) {},
      onTodoDelete: (_) {},
    ),
    reduced: reduced,
  );

  double width(WidgetTester tester) => tester
      .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
      .widthFactor!;

  setUp(() async {
    final old = VisibilityDetectorController.instance.updateInterval;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    addTearDown(
      () => VisibilityDetectorController.instance.updateInterval = old,
    );
    SharedPreferences.setMockInitialValues({});
    ApiService.setBaseUrlOverride('http://127.0.0.1:1');
    await TodoCompletionCelebrationService.ensureInitialized();
    await TodoCompletionCelebrationService.setCelebrationEnabled(true);
  });
  tearDown(ApiService.clearBaseUrlOverride);

  testWidgets(
    'Standalone todo fill reveals on first display and settles on reduced motion',
    (tester) async {
      final items = [item('one')];
      await tester.pumpWidget(section(items));
      expect(width(tester), 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(width(tester), inExclusiveRange(0, .5));
      await tester.pumpWidget(section(items, reduced: true));
      expect(width(tester), .5);
      await tester.pumpWidget(section(items));
      expect(width(tester), .5);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Folder completion and reversal retarget the existing fill', (
    tester,
  ) async {
    await tester.pumpWidget(folder());
    await tester.pumpAndSettle();
    expect(width(tester), .2);
    await tester.pumpWidget(folder(done: 2));
    expect(width(tester), .2);
    await tester.pump(const Duration(milliseconds: 80));
    final intermediate = width(tester);
    expect(intermediate, inExclusiveRange(.2, 1));
    await tester.pumpWidget(folder(done: 0));
    expect(width(tester), closeTo(intermediate, 1e-6));
    await tester.pumpWidget(folder(reduced: true));
    expect(width(tester), .2);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Folder and task reflect the same time without waiting for animation',
    (tester) async {
      await tester.pumpWidget(
        section([item('one', grouped: true)], reduced: true),
      );
      expect(find.text('今天截止'), findsOneWidget);
      expect(
        tester
            .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
            .map((fill) => fill.widthFactor),
        [.5, .5],
      );
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Remote updates keep the badge but skip both flashes with reduced motion',
    (tester) async {
      await tester.pumpWidget(
        section([item('one')], reduced: true, highlight: true),
      );
      expect(find.text('远端更新'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('remote_update_sweep_one_0')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('remote_update_flash_one_0')),
        findsNothing,
      );
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Rapid collapse and reopen never leave a second interactive list',
    (tester) async {
      await tester.pumpWidget(section([item('one')]));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.expand_less));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(Checkbox).hitTestable(), findsNothing);
      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      expect(find.byType(Checkbox), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('任务one'), findsOneWidget);
    },
  );

  testWidgets(
    'Disabling animations during a collapse removes the outgoing list immediately',
    (tester) async {
      final items = [item('one')];
      await tester.pumpWidget(section(items));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.expand_less));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpWidget(section(items, reduced: true));
      expect(find.text('任务one'), findsNothing);
      expect(
        find.byKey(const ValueKey('collapsed_card')).hitTestable(),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Partial completion still allows undo during the press animation',
    (tester) async {
      final first = item('one');
      await tester.pumpWidget(section([first, item('two')]));
      await tester.pumpAndSettle();
      final check = find.descendant(
        of: find.byKey(const ValueKey('todo_item_one')),
        matching: find.byType(Checkbox),
      );
      await tester.tap(check);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(first.isDone, isTrue);
      expect(find.text('今日待办全部达成！'), findsNothing);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(first.isDone, isFalse);
      expect(find.text('今日 · 0/2 已完成'), findsOneWidget);
    },
  );

  testWidgets(
    'Reduced motion keeps the completed summary without automatic confetti',
    (tester) async {
      await tester.pumpWidget(section([item('one')], reduced: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.text('任务已全部达成！'), findsOneWidget);
      expect(find.text('今日待办全部达成！'), findsNothing);
    },
  );

  for (final grouped in [false, true]) {
    testWidgets(
      'Completing the last task celebrates exactly once (grouped: $grouped)',
      (tester) async {
        await tester.pumpWidget(section([item('one', grouped: grouped)]));
        await tester.pumpAndSettle();
        if (grouped) {
          await tester.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.label == '待办 任务one',
            ),
          );
        } else {
          await tester.tap(find.byType(Checkbox));
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('今日待办全部达成！'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('任务已全部达成！'), findsOneWidget);
      },
    );
  }
}
