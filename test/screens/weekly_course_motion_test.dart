import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/screens/course_month_view.dart';
import 'package:countdown_todo/screens/course_screens.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:countdown_todo/utils/calendar_date_math.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/plan_availability_fixture.dart';

void main() {
  late PlanAvailabilityFixture fixture;
  late ValueNotifier<bool> reduced;

  setUp(() async {
    fixture = PlanAvailabilityFixture();
    await fixture.initialize();
    debugDefaultTargetPlatformOverride = null;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('tip_shown_course_screen_guide', true);
    final now = DateTime.now();
    await StorageService.saveSemesters([
      SemesterInfo(
        id: 'course-motion',
        name: '测试学期',
        startDate: CalendarDateMath.addDays(
          CalendarDateMath.dateOnly(now),
          1 - now.weekday,
        ),
        isCurrent: true,
      ),
    ]);
    reduced = ValueNotifier(false);
  });

  tearDown(() async {
    reduced.dispose();
    await fixture.dispose();
  });

  Widget frame(Widget screen) => MaterialApp(
    home: ValueListenableBuilder<bool>(
      valueListenable: reduced,
      builder: (context, value, child) => MediaQuery(
        data: MediaQueryData(
          size: MediaQuery.sizeOf(context),
          disableAnimations: value,
        ),
        child: child!,
      ),
      child: screen,
    ),
  );

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      frame(
        const WeeklyCourseScreen(username: PlanAvailabilityFixture.username),
      ),
    );
    for (var i = 0; i < 10 && find.text('今').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('今'), findsOneWidget);
  }

  for (final byTag in [false, true]) {
    testWidgets('${byTag ? '标签' : '待办'}详情的专注条从零展开，零分钟保持空白', (tester) async {
      final records = [
        for (final minutes in [0, 5, 10])
          PomodoroRecord(
            uuid: 'session-$minutes',
            tagUuids: ['study'],
            startTime: DateTime(2026, 9, 1, 9, minutes).millisecondsSinceEpoch,
            plannedDuration: 1500,
            actualDuration: minutes * 60,
          ),
      ];
      if (byTag) {
        for (final r in records) {
          await fixture.db.insert('pomodoro_records', {
            'uuid': r.uuid,
            'tag_uuids': '["study"]',
            'start_time': r.startTime,
            'end_time': r.startTime + r.effectiveDuration * 1000,
            'planned_duration': r.plannedDuration,
            'actual_duration': r.effectiveDuration,
            'status': 'completed',
            'created_at': 1,
            'updated_at': 1,
          });
        }
      }
      await tester.pumpWidget(
        frame(
          byTag
              ? PomodoroTagDetailScreen(
                  tag: PomodoroTag(uuid: 'study', name: '学习'),
                )
              : TodoDetailScreen(
                  todo: TodoItem(title: '复习'),
                  getCurrentUsername: () async =>
                      PlanAvailabilityFixture.username,
                  loadRelatedFixedSchedules: (_, _) async => [],
                  loadFocusRecords: (_) async => records,
                ),
        ),
      );
      Finder bar(int minutes) => find.descendant(
        of: find.byKey(ValueKey('session-$minutes')),
        matching: find.byType(AppAnimatedBar),
      );
      double fill(int minutes) => tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: bar(minutes),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .widthFactor!;
      for (var i = 0; i < 20 && bar(5).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(bar(5), findsOneWidget);
      expect(fill(5), 0);
      await Scrollable.ensureVisible(tester.element(bar(5)), alignment: .5);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(fill(5), inExclusiveRange(0, .5));
      expect(fill(0), 0);
      reduced.value = true;
      await tester.pump();
      expect(fill(5), .5);
      expect(fill(10), 1);
      expect(fill(0), 0);
    });
  }

  Future<void> nextMode(WidgetTester tester) async {
    await tester.tap(find.byTooltip('切换视图模式'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
  }

  final calendar = find.byType(CourseMonthView);
  final forward = find.byIcon(Icons.arrow_forward_ios);
  final back = find.byIcon(Icons.arrow_back_ios);

  testWidgets('双周拖动与箭头使用相同跨度，取消拖动后回到原位', (tester) async {
    await show(tester);
    await nextMode(tester);
    final start = tester.widget<CourseMonthView>(calendar).currentWeekMonday!;
    final original = tester.getTopLeft(calendar);
    final drag = await tester.startGesture(tester.getCenter(calendar));
    await drag.moveBy(const Offset(-30, 0));
    await drag.moveBy(const Offset(-180, 0));
    await tester.pump();
    expect(tester.getTopLeft(calendar).dx, lessThan(original.dx));
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(calendar), original);
    expect(tester.widget<CourseMonthView>(calendar).currentWeekMonday, start);
    await tester.drag(calendar, const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CourseMonthView>(calendar).currentWeekMonday,
      CalendarDateMath.addDays(start, 14),
    );
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(tester.widget<CourseMonthView>(calendar).currentWeekMonday, start);
  });

  testWidgets('月历按方向翻页，快速反向时旧月不可点且只保留一页过渡', (tester) async {
    await show(tester);
    await nextMode(tester);
    await nextMode(tester);
    final start = tester.widget<CourseMonthView>(calendar).selectedMonth;
    await tester.tap(forward);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(calendar, findsNWidgets(2));
    expect(tester.getTopLeft(calendar.first).dx, lessThan(0));
    expect(tester.getTopLeft(calendar.last).dx, greaterThan(0));
    expect(
      tester
          .widgetList<IgnorePointer>(
            find.ancestor(
              of: calendar.first,
              matching: find.byType(IgnorePointer),
            ),
          )
          .any((w) => w.ignoring),
      isTrue,
    );
    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(calendar, findsNWidgets(2));
    expect(tester.getTopLeft(calendar.last).dx, lessThan(0));
    // The interrupted second page fades out faster than the first page.
    // The first page must not resurface while the new page is still moving.
    await tester.pump(const Duration(milliseconds: 70));
    expect(calendar, findsOneWidget);
    await tester.pumpAndSettle();
    final end = tester.widget<CourseMonthView>(calendar).selectedMonth;
    expect((end.year, end.month), (start.year, start.month));
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭动画时立即完成周切换并停止筛选菜单和时间线动画', (tester) async {
    await show(tester);
    final filter = find.ancestor(
      of: find.byTooltip('筛选显示内容'),
      matching: find.byType(MenuAnchor),
    );
    expect(tester.widget<MenuAnchor>(filter).animated, isTrue);
    await tester.tap(forward);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final grids = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('WeekView_'),
    );
    expect(grids, findsNWidgets(2));
    reduced.value = true;
    await tester.pump();
    expect(grids, findsOneWidget);
    expect(tester.widget<MenuAnchor>(filter).animated, isFalse);
    await tester.tap(back);
    await tester.pump();
    expect(grids, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
