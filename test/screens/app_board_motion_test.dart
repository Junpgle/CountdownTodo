import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/screens/app_board_screen.dart';
import 'package:countdown_todo/utils/calendar_date_math.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _screen(Widget content, {bool reduced = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(body: content),
  ),
);

TodoItem _task(DateTime today, {String id = 'active', int start = -1}) =>
    TodoItem(
      id: id,
      title: id,
      createdAt: CalendarDateMath.addDays(today, start).millisecondsSinceEpoch,
      dueDate: CalendarDateMath.addDays(today, 3),
      isDone: id == 'completed',
    );

Widget _timeline(
  List<TodoItem> tasks, {
  double width = 40,
  bool reduced = false,
}) => _screen(
  GanttChart(todos: tasks, dayWidth: width, onTaskClick: (_) {}),
  reduced: reduced,
);

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Rect _taskClip(WidgetTester tester) {
  final finder = find
      .descendant(
        of: find.byType(AppChartReveal),
        matching: find.byType(ClipRect),
      )
      .first;
  return tester
      .widget<ClipRect>(finder)
      .clipper!
      .getClip(tester.getSize(finder));
}

void main() {
  testWidgets('甘特图按可见范围展开，共用动画并且相同数据刷新不会重播', (tester) async {
    final today = CalendarDateMath.dateOnly(DateTime.now());
    List<TodoItem> tasks() => [
      _task(today, start: -90),
      _task(today, id: 'completed'),
    ];
    await tester.pumpWidget(_timeline(tasks()));
    expect(find.byType(AppChartReveal), findsOneWidget);
    final position = _position(tester);
    expect(position.pixels, greaterThan(position.viewportDimension));
    expect(_taskClip(tester).right, position.pixels);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      _taskClip(tester).right,
      inExclusiveRange(
        position.pixels,
        position.pixels + position.viewportDimension,
      ),
    );
    await tester.pumpAndSettle();
    final full = _taskClip(tester);
    expect(full.width, position.viewportDimension + position.maxScrollExtent);
    final updated = tasks();
    await tester.pumpWidget(_timeline(updated));
    expect(_taskClip(tester), full);
    updated.first.isDone = true;
    await tester.pumpWidget(_timeline(updated));
    expect(_taskClip(tester).right, position.pixels);
    await tester.pumpWidget(_timeline(updated, reduced: true));
    expect(_taskClip(tester).width, full.width);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('缩放、平移和插入较早的任务时甘特图保持视口中心日期', (tester) async {
    final today = CalendarDateMath.dateOnly(DateTime.now());
    final task = _task(today);
    await tester.pumpWidget(_timeline([task]));
    final position = _position(tester);
    double midpoint(double width) =>
        (position.pixels + position.viewportDimension / 2) / width;
    expect(midpoint(40), 14.5);
    position.jumpTo(position.pixels + 200);
    await tester.pumpAndSettle();
    expect(midpoint(40), 19.5);
    await tester.pumpWidget(_timeline([task], width: 150));
    expect(tester.takeException(), isNull);
    expect(midpoint(150), closeTo(19.5, .001));
    expect(
      _taskClip(tester).width,
      position.maxScrollExtent + position.viewportDimension,
    );
    await tester.pumpWidget(
      _timeline([task, _task(today, start: -17, id: 'new')], width: 150),
    );
    expect(midpoint(150), closeTo(29.5, .001));
    await tester.pumpWidget(_timeline([task], width: 40));
    expect(midpoint(40), closeTo(19.5, .001));
    await tester.pumpWidget(_timeline([task], width: 10));
    expect(_position(tester).pixels, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('作战指挥中心切换时只保留当前列表，减弱动画时立即可点', (tester) async {
    final today = CalendarDateMath.dateOnly(DateTime.now());
    final tasks = [_task(today), _task(today, id: 'completed')];
    String? selected;
    Widget build(String tab, {bool reduced = false}) => _screen(
      MissionControl(
        todos: tasks,
        activeTab: tab,
        onTabChanged: (_) {},
        onTaskClick: (task) => selected = task.id,
      ),
      reduced: reduced,
    );
    await tester.pumpWidget(build('active'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build('completed'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('active'), findsNothing);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(build('active', reduced: true));
    expect(find.text('completed'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tap(find.text('active'));
    expect(selected, 'active');
  });

  testWidgets('减弱动态效果时大屏装饰背景停止，恢复设置后可再次播放', (tester) async {
    await tester.pumpWidget(_screen(const AnimatedBackground(), reduced: true));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(_screen(const AnimatedBackground()));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(_screen(const AnimatedBackground(), reduced: true));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
