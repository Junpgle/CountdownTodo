import 'dart:ui' show ClipOp;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:countdown_todo/features/habits/widgets/habit_time_point_chart.dart';

void main() {
  testWidgets('时间点折线图可以渲染记录、目标线和缺失日期', (tester) async {
    final baseDate = DateTime(2026, 8, 4);
    final data = [
      HabitTimePointChartData(
        date: baseDate,
        actualTime: DateTime(2026, 8, 4, 7, 10),
        onTime: true,
        targetTimeMinute: 7 * 60,
      ),
      HabitTimePointChartData(
        date: baseDate.add(const Duration(days: 1)),
        actualTime: null,
        onTime: false,
        targetTimeMinute: 7 * 60,
      ),
      HabitTimePointChartData(
        date: baseDate.add(const Duration(days: 2)),
        actualTime: DateTime(2026, 8, 6, 8, 5),
        onTime: false,
        targetTimeMinute: 7 * 60,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HabitTimePointChart(data: data)),
      ),
    );

    expect(find.byType(HabitTimePointChart), findsOneWidget);
    expect(
      find.byKey(const ValueKey('habit-time-point-chart-canvas')),
      findsOneWidget,
    );
    expect(data[0].actualTimeMinute, 7 * 60 + 10);
    expect(data[1].actualTimeMinute, isNull);

    final bedtimeTarget = HabitTimePointChartData(
      date: DateTime(2026, 8, 4),
      actualTime: DateTime(2026, 8, 5, 0, 30),
      onTime: true,
      targetTimeMinute: 23 * 60,
    );
    expect(bedtimeTarget.displayTargetTimeMinute, 23 * 60);
    expect(bedtimeTarget.displayActualTimeMinute, 24 * 60 + 30);
  });

  testWidgets(
    'Grid and target render before the trend, with room for the outer markers',
    (tester) async {
      final data = [
        for (var i = 1; i <= 3; i++)
          HabitTimePointChartData(
            date: DateTime(2026, 9, i),
            actualTime: DateTime(2026, 9, i, 8),
            targetTimeMinute: 480,
            onTime: true,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HabitTimePointChart(data: data)),
        ),
      );
      final chart = find.byKey(const ValueKey('habit-time-point-chart-canvas'));
      final paint = tester.widget<CustomPaint>(chart).painter!;
      const size = Size(120, 172);
      final first = _TrendCanvas();
      paint.paint(first, size);
      expect(first.lines, greaterThan(0));
      expect(first.dots, isEmpty);
      await tester.pump(const Duration(milliseconds: 120));
      final mid = _TrendCanvas();
      paint.paint(mid, size);
      expect(mid.clip!.width, inExclusiveRange(0, size.width));
      expect(mid.linesOverMarkers, 0);
      await tester.pumpAndSettle();
      final last = _TrendCanvas();
      paint.paint(last, size);
      expect(last.dots, hasLength(6));
      expect(last.linesOverMarkers, 0);
      for (final dot in last.dots) {
        expect(dot.left, greaterThanOrEqualTo(0));
        expect(dot.right, lessThanOrEqualTo(size.width));
      }
    },
  );
}

class _TrendCanvas extends TestRecordingCanvas {
  int lines = 0;
  int linesOverMarkers = 0;
  final dots = <Rect>[];
  Rect? clip;
  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    lines++;
    if (dots.any((dot) => dot.contains(p1) || dot.contains(p2))) {
      linesOverMarkers++;
    }
  }

  @override
  void drawCircle(Offset c, double radius, Paint paint) {
    dots.add(Rect.fromCircle(center: c, radius: radius));
  }

  @override
  void clipRect(
    Rect rect, {
    ClipOp clipOp = ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    clip = rect;
  }
}
