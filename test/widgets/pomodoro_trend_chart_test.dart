import 'package:countdown_todo/screens/pomodoro/views/stats_view.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime? selected;
  Widget chart(int day, int value, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(
        body: PomodoroTrendChart(
          onSelect: (date) => selected = date,
          data: [
            ChartData('first', value, false, DateTime(2026, 12, day)),
            ChartData('second', 100, true, DateTime(2026, 12, day + 1)),
          ],
        ),
      ),
    ),
  );

  testWidgets('A zero-duration column can be selected anywhere in its slot', (
    tester,
  ) async {
    await tester.pumpWidget(chart(1, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(
      tester.getCenter(find.text('first')) - const Offset(0, 90),
    );
    expect(selected, DateTime(2026, 12, 1));
  });

  testWidgets('A different date grows from its own target height only once', (
    tester,
  ) async {
    await tester.pumpWidget(chart(1, 100));
    await tester.pumpAndSettle();
    double height() =>
        tester.getSize(find.byType(AppColumnGrowth).first).height;
    final maximum = height();
    await tester.pumpWidget(chart(10, 25));
    expect(height(), closeTo(maximum / 4, .01));
    await tester.pump(const Duration(milliseconds: 100));
    final scale = tester.widget<Transform>(
      find
          .descendant(
            of: find.byType(AppColumnGrowth).first,
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(scale.transform.entry(1, 1), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(chart(10, 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(height(), inExclusiveRange(maximum / 4, maximum));
    await tester.pumpWidget(chart(10, 100, reduced: true));
    expect(height(), maximum);
  });
}
