import 'dart:ui' as ui;

import 'package:countdown_todo/screens/personal_timeline_screen.dart';
import 'package:countdown_todo/screens/screen_time_detail_screen.dart';
import 'package:countdown_todo/screens/time_log_screen.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String _duration(int minutes) => '$minutes min';

class _ChartCanvas extends TestRecordingCanvas {
  final dots = <Offset>[];
  final labels = <Offset>[];
  int gridLines = 0;
  Rect? clip;
  @override
  void drawLine(Offset a, Offset b, Paint paint) {
    gridLines++;
  }

  @override
  void drawCircle(Offset c, double radius, Paint paint) {
    dots.add(c);
  }

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    labels.add(offset);
  }

  @override
  void clipRect(
    Rect rect, {
    ui.ClipOp clipOp = ui.ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    clip = rect;
  }
}

void main() {
  testWidgets(
    'Screen time reveals only the data and keeps date labels and average steady',
    (tester) async {
      _ChartCanvas draw(double value, List<int> data) {
        final canvas = _ChartCanvas();
        LineChartPainter(
          motion: AlwaysStoppedAnimation(value),
          data: data,
          labels: const ['A', 'B', 'C'],
          primaryColor: Colors.green,
          textColor: Colors.black,
        ).paint(canvas, const Size(300, 180));
        return canvas;
      }

      final start = draw(0, [2, 3, 4]);
      final mid = draw(.5, [2, 3, 4]);
      expect(start.dots, isEmpty);
      expect(start.labels, hasLength(3));
      expect(mid.labels, start.labels);
      expect(mid.gridLines, greaterThan(0));
      expect(mid.gridLines, start.gridLines);
      expect(mid.clip!.right, 150);
      expect(mid.dots, hasLength(4));
      expect(draw(1, [2, 3, 4]).dots, hasLength(6));
      expect(draw(1, [2]).dots.first.dx, 150);
    },
  );

  testWidgets(
    'A long time log trend begins at the visible end and uses the sheet width',
    (tester) async {
      Future<void> show(
        int length, {
        bool reduced = false,
        String Function(int) formatter = _duration,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Center(
                child: SizedBox(
                  width: 270,
                  child: TimeLogTrendChart(
                    data: List.generate(length, (i) => i),
                    xLabels: List.generate(length, (i) => '$i'),
                    color: Colors.blue,
                    formatLabel: formatter,
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await show(30);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final viewport = find.descendant(
        of: find.byType(TimeLogTrendChart),
        matching: find.byType(SingleChildScrollView),
      );
      ScrollPosition position() =>
          tester.widget<SingleChildScrollView>(viewport).controller!.position;
      final clip = tester.widget<ClipRect>(
        find.descendant(
          of: find.byType(AppChartReveal),
          matching: find.byType(ClipRect),
        ),
      );
      expect(position().pixels, position().maxScrollExtent);
      final edge = clip.clipper!
          .getClip(tester.getSize(find.byType(AppChartReveal)))
          .right;
      expect(
        edge,
        inExclusiveRange(position().pixels, position().pixels + 270),
      );
      await tester.pumpAndSettle();
      await show(30, formatter: (value) => '$value 分钟');
      final plotSize = tester.getSize(find.byType(AppChartReveal));
      expect(clip.clipper!.getClip(plotSize), Offset.zero & plotSize);
      await show(4, reduced: true);
      await tester.pump();
      expect(position().maxScrollExtent, 0);
      await show(20, reduced: true);
      expect(position().pixels, position().maxScrollExtent);
      expect(position().isScrollingNotifier.value, isFalse);
    },
  );

  testWidgets(
    'Timeline export shows finished chart and bar on its first frame',
    (tester) async {
      late double drawn;
      late double value;
      await tester.pumpWidget(
        MediaQuery(
          data: timelinePosterMedia,
          child: Column(
            children: [
              AppChartReveal(
                trigger: 1,
                builder: (animation) {
                  drawn = animation.value;
                  return const SizedBox(height: 10);
                },
              ),
              AppAnimatedBar(
                value: .75,
                builder: (v) {
                  value = v;
                  return const SizedBox(height: 10);
                },
              ),
            ],
          ),
        ),
      );
      expect(drawn, 1);
      expect(value, .75);
    },
  );
}
