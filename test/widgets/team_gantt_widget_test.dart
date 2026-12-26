import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:countdown_todo/widgets/team_gantt_widget.dart';
import 'package:countdown_todo/widgets/team_heatmap_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double visibleFraction(WidgetTester tester, Finder chart) {
  final clip = find.descendant(of: chart, matching: find.byType(ClipRect));
  final size = tester.getSize(clip);
  return tester.widget<ClipRect>(clip).clipper!.getClip(size).width /
      size.width;
}

void main() {
  testWidgets('跨窗口任务仅展示窗口内工期，重排延续动画且保留点击范围', (tester) async {
    final task = TodoItem(
      id: 'long',
      title: '跨窗口',
      createdAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      dueDate: DateTime(2026, 4, 5),
    );
    final early = TodoItem(
      id: 'early',
      title: '较早',
      createdAt: DateTime(2026, 4, 1).millisecondsSinceEpoch,
      dueDate: DateTime(2026, 4, 2),
    );
    String? tapped;
    Future<void> show(
      List<TodoItem> tasks, {
      int days = 14,
      bool reduced = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: TeamGanttWidget(
              todos: tasks,
              viewDays: days,
              now: DateTime(2026, 4, 3),
              onTodoTap: (t) => tapped = t.id,
            ),
          ),
        ),
      ),
    );
    await show([task]);
    final bar = find.byKey(const ValueKey('team-gantt-bar-long'));
    expect(tester.getSize(bar).width, closeTo(800 * 4 / 14, .01));
    expect(visibleFraction(tester, bar), 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final partial = visibleFraction(tester, bar);
    expect(partial, allOf(greaterThan(0), lessThan(1)));
    await tester.tapAt(tester.getRect(bar).centerRight - const Offset(2, 0));
    expect(tapped, 'long');
    await show([task, early]);
    expect(visibleFraction(tester, bar), closeTo(partial, .001));
    await tester.pumpAndSettle();
    await show([task, early]);
    expect(visibleFraction(tester, bar), 1);
    await show([task], days: 7);
    expect(visibleFraction(tester, bar), 0);
    await show([task], days: 7, reduced: true);
    expect(visibleFraction(tester, bar), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('热力图忽略等值刷新和窗口外变化，可见密度变化时重新展开', (tester) async {
    final first = TodoItem(id: 'one', title: '今日', dueDate: DateTime.now());
    final old = TodoItem(id: 'old', title: '历史', dueDate: DateTime(2000));
    final second = TodoItem(id: 'two', title: '新增', dueDate: DateTime.now());
    Future<void> show(List<TodoItem> tasks, {bool reduced = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(body: TeamHeatmapWidget(todos: tasks)),
            ),
          ),
        );
    await show([first]);
    final heatmap = find.byType(AppTrendReveal);
    expect(visibleFraction(tester, heatmap), 0);
    await tester.pumpAndSettle();
    await show([first, old]);
    expect(visibleFraction(tester, heatmap), 1);
    await show([first, second]);
    expect(visibleFraction(tester, heatmap), 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(
      visibleFraction(tester, heatmap),
      allOf(greaterThan(0), lessThan(1)),
    );
    await show([first, second], reduced: true);
    expect(visibleFraction(tester, heatmap), 1);
  });

  testWidgets('task bars keep calendar-day width across DST', (tester) async {
    const viewDays = 14;
    const timelineWidth = 800.0;
    final todo = TodoItem(
      id: 'dst-task',
      title: '夏令时任务',
      createdAt: DateTime(2026, 3, 8).millisecondsSinceEpoch,
      dueDate: DateTime(2026, 3, 9),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamGanttWidget(
            todos: [todo],
            viewDays: viewDays,
            now: DateTime(2026, 3, 8, 12),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bar = find.byKey(const ValueKey('team-gantt-bar-dst-task'));
    expect(tester.getSize(bar).width, closeTo(timelineWidth / viewDays, 0.01));
  });
}
