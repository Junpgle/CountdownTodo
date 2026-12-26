import 'dart:math' as math;
import 'dart:ui' show ClipOp;

import 'package:countdown_todo/features/health/models/wearbar_health_dataset.dart';
import 'package:countdown_todo/features/health/widgets/health_calendar_tab.dart';
import 'package:countdown_todo/features/health/widgets/health_card_shell.dart';

import 'package:countdown_todo/features/health/widgets/health_charts.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget frame(Widget child, {bool reduced = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: child,
  );
  testWidgets(
    'Chart redraws only when data changes and respects reduced motion',
    (tester) async {
      late Animation<double> progress;
      Widget chart(int id, {bool reduced = false}) => frame(
        AppChartReveal(
          trigger: id,
          builder: (animation) {
            progress = animation;
            return const SizedBox.expand();
          },
        ),
        reduced: reduced,
      );
      double width() => progress.value * 100;
      await tester.pumpWidget(chart(1));
      expect(width(), 0);
      await tester.pump(const Duration(milliseconds: 180));
      expect(width(), inExclusiveRange(0, 100));
      await tester.pumpAndSettle();
      await tester.pumpWidget(chart(1));
      expect(width(), 100);
      await tester.pumpWidget(chart(2));
      expect(width(), 0);
      await tester.pumpWidget(chart(2, reduced: true));
      expect(width(), 100);
      await tester.pumpWidget(chart(3, reduced: true));
      expect(width(), 100);
    },
  );
  testWidgets(
    'Stagger delays entrance and accessibility toggle keeps child mounted',
    (tester) async {
      Widget card(bool reduced) => frame(
        const AppEntrance(index: 4, child: SizedBox.expand()),
        reduced: reduced,
      );
      await tester.pumpWidget(card(false));
      final original = tester.element(find.byType(SizedBox));
      double opacity() => tester
          .widget<FadeTransition>(find.byType(FadeTransition))
          .opacity
          .value;
      await tester.pump(const Duration(milliseconds: 150));
      expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(), inExclusiveRange(0, 1));
      await tester.pumpWidget(card(true));
      expect(opacity(), 1);
      expect(tester.element(find.byType(SizedBox)), same(original));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Off-screen bars wait until scrolled into view', (tester) async {
    double width = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 900),
              AppAnimatedBar(
                value: .6,
                builder: (t) {
                  width = t;
                  return const SizedBox(height: 100, width: 100);
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(width, 0);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -450),
    );
    await tester.pumpAndSettle();
    expect(width, .6);
  });

  testWidgets(
    'Reduced motion immediately completes an in-flight running gauge',
    (tester) async {
      Widget gauge(bool reduced) => frame(
        const HealthRingGauge(progress: .8, color: Colors.blue),
        reduced: reduced,
      );
      double current() {
        final canvas = _ChartCanvas();
        tester
            .widget<CustomPaint>(find.byType(CustomPaint))
            .painter!
            .paint(canvas, const Size(48, 48));
        return canvas.arcSweeps.last / (math.pi * 2);
      }

      await tester.pumpWidget(gauge(false));
      await tester.pump(const Duration(milliseconds: 80));
      expect(current(), inExclusiveRange(0, .8));
      await tester.pumpWidget(gauge(true));
      expect(current(), closeTo(.8, 1e-6));
      await tester.pumpWidget(gauge(false));
      expect(current(), closeTo(.8, 1e-6));
    },
  );

  testWidgets(
    'No sleep minutes means no colored segment after the date changes',
    (tester) async {
      Widget stages(int rem) => MaterialApp(
        home: HealthSleepStageBar(
          deepMinutes: 100,
          lightMinutes: 100,
          remMinutes: rem,
        ),
      );
      await tester.pumpWidget(stages(100));
      await tester.pumpAndSettle();
      await tester.pumpWidget(stages(0));
      await tester.pumpAndSettle();
      final widths = tester
          .widgetList<FractionallySizedBox>(
            find.descendant(
              of: find.byType(HealthSleepStageBar),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .map((w) => w.widthFactor);
      expect(widths, [.5, 0, .5]);
    },
  );

  testWidgets('Changing calendar day leaves the inspector visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HealthCalendarTab(dataset: WearBarHealthDataset()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final target = find.byType(HealthGlassCard).last;
    final before = tester.element(target);
    await tester.tap(find.text(DateTime.now().day == 1 ? '2' : '1'));
    await tester.pump();
    expect(tester.element(target), same(before));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'A one-measurement series retains a visible marker after the reveal',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HealthMultiLineChart(
            labels: ['1', '2', '3'],
            series: [
              HealthLineSeries(
                name: 'Load',
                color: Colors.blue,
                values: [null, 4, null],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final canvas = _ChartCanvas();
      tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(HealthMultiLineChart),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!
          .paint(canvas, const Size(320, 140));
      expect(canvas.markers, hasLength(1));
    },
  );

  testWidgets('A year of bars fits without overlap, even during a resize', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HealthBarChart(
          points: List.generate(
            365,
            (i) => HealthChartPoint(label: 'day $i', value: 10),
          ),
          color: Colors.blue,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    final canvas = _ChartCanvas();
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(HealthBarChart),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    painter.paint(canvas, const Size(320, 140));
    expect(canvas.bars[0].right, lessThanOrEqualTo(canvas.bars[1].left));
    painter.paint(canvas, const Size(8, 140));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Trend lines reveal horizontally and each column grows from its baseline',
    (tester) async {
      const points = [
        HealthChartPoint(label: 'A', value: 2),
        HealthChartPoint(label: 'B', value: 4),
      ];
      await tester.pumpWidget(
        const MaterialApp(
          home: Column(
            children: [
              HealthAreaLineChart(points: points, color: Colors.blue),
              HealthMultiLineChart(
                labels: ['A', 'B'],
                series: [
                  HealthLineSeries(
                    name: 'test',
                    color: Colors.blue,
                    values: [2, 4],
                  ),
                ],
              ),
              HealthBarChart(points: points, color: Colors.blue),
            ],
          ),
        ),
      );
      _ChartCanvas sample(Type type) {
        final widget = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(CustomPaint),
          ),
        );
        final canvas = _ChartCanvas();
        widget.painter!.paint(canvas, const Size(320, 140));
        return canvas;
      }

      await tester.pump(const Duration(milliseconds: 100));
      for (final type in [HealthAreaLineChart, HealthMultiLineChart]) {
        expect(sample(type).width, inExclusiveRange(0, 300));
      }
      final bars = sample(HealthBarChart).bars;
      expect(bars.length, 2);
      expect(bars.first.height, closeTo(bars.last.height / 2, .001));
      await tester.pumpAndSettle();
      final end = sample(HealthBarChart).bars;
      expect(bars.last.height, inExclusiveRange(0, end.last.height));
      expect(bars.last.bottom, end.last.bottom);
    },
  );
}

class _ChartCanvas extends TestRecordingCanvas {
  final arcSweeps = <double>[];
  final markers = <Offset>[];
  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) {
    arcSweeps.add(sweepAngle);
  }

  @override
  void drawCircle(Offset center, double radius, Paint paint) {
    markers.add(center);
  }

  double width = 0;
  final bars = <RRect>[];
  @override
  void clipRect(
    Rect rect, {
    ClipOp clipOp = ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    width = rect.width;
  }

  @override
  void drawRRect(RRect rrect, Paint paint) {
    bars.add(rrect);
  }
}
