import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:countdown_todo/widgets/app_state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('操作进度只平滑中间值，开始、重置、完成和减弱动态均立即显示', (tester) async {
    Future<void> report(double? value, {bool reduced = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: AppOperationProgress(value: value),
            ),
          ),
        );
    LinearProgressIndicator bar() =>
        tester.widget(find.byType(LinearProgressIndicator));
    await report(null);
    expect(bar().value, isNull);
    await report(.2);
    expect(bar().value, .2);
    await report(.7);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(bar().value, allOf(greaterThan(.2), lessThan(.7)));
    expect(bar().semanticsValue, '70%');
    await report(1);
    expect(bar().value, 1);
    await report(0);
    expect(bar().value, 0);
    await report(.1);
    await report(.3, reduced: true);
    expect(bar().value, .3);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'Rapid metrics keep only the outgoing and current values visible',
    (tester) async {
      Widget frame(String value) =>
          MaterialApp(home: Center(child: AppMetricText(value, style: null)));
      await tester.pumpWidget(frame('100'));
      await tester.pumpWidget(frame('200'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpWidget(frame('300'));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('100'), findsNothing);
      expect(find.text('200'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      expect(find.bySemanticsLabel('200'), findsNothing);
      expect(find.bySemanticsLabel('300'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('200'), findsNothing);
    },
  );

  testWidgets('A cached chart starts after its section moves into view', (
    tester,
  ) async {
    late Animation<double> progress;
    final tile = RepaintBoundary(
      key: GlobalKey(),
      child: AppChartReveal(
        trigger: 0,
        builder: (p) {
          progress = p;
          return const SizedBox(width: 160, height: 100);
        },
      ),
    );
    Widget frame(bool below) => MaterialApp(
      home: SingleChildScrollView(
        child: Column(
          children: [
            if (below) const SizedBox(height: 900),
            if (below)
              Padding(padding: const EdgeInsets.all(4), child: tile)
            else
              Align(child: tile),
          ],
        ),
      ),
    );
    await tester.pumpWidget(frame(true));
    await tester.pumpAndSettle();
    expect(progress.value, 0);
    await tester.pumpWidget(frame(false));
    await tester.pumpAndSettle();
    expect(progress.value, 1);
  });

  testWidgets('Empty bars stay idle then animate the first nonzero value', (
    tester,
  ) async {
    late double width;
    Widget frame(double value) => MediaQuery(
      data: const MediaQueryData(),
      child: AppAnimatedBar(
        value: value,
        builder: (t) {
          width = t;
          return const SizedBox.expand();
        },
      ),
    );
    await tester.pumpWidget(frame(0));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(frame(.8));
    await tester.pump(const Duration(milliseconds: 140));
    expect(width, inExclusiveRange(0, .8));
    await tester.pumpAndSettle();
    expect(width, .8);
    await tester.pumpWidget(frame(0));
    await tester.pumpAndSettle();
    expect(width, 0);
  });

  testWidgets(
    'Hidden tabs wait for activation and unchanged data stays visible',
    (tester) async {
      late Animation<double> progress;
      Widget tab(bool active) => MediaQuery(
        data: const MediaQueryData(),
        child: TickerMode(
          enabled: active,
          child: AppChartReveal(
            trigger: 1,
            builder: (animation) {
              progress = animation;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpWidget(tab(false));
      await tester.pump(const Duration(seconds: 2));
      expect(progress.value, 0);
      await tester.pumpWidget(tab(true));
      await tester.pump(const Duration(milliseconds: 130));
      expect(progress.value, inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      await tester.pumpWidget(tab(true));
      expect(progress.value, 1);
    },
  );
  testWidgets(
    'Signed columns grow in opposite directions while retaining their layout',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Row(
            children: [
              AppColumnGrowth(
                trigger: 1,
                child: SizedBox(width: 20, height: 100),
              ),
              AppColumnGrowth(
                trigger: 2,
                downward: true,
                child: SizedBox(width: 20, height: 80),
              ),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 140));
      final transforms = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(AppColumnGrowth),
              matching: find.byType(Transform),
            ),
          )
          .toList();
      expect(transforms.map((t) => t.alignment), [
        Alignment.bottomCenter,
        Alignment.topCenter,
      ]);
      for (final transform in transforms) {
        expect(transform.transform.entry(1, 1), inExclusiveRange(0, 1));
        expect(transform.transform.entry(0, 0), 1);
      }
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Horizontal chart waits for its outer vertical viewport', (
    tester,
  ) async {
    late Animation<double> progress;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              const SizedBox(height: 900),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: AppChartReveal(
                  trigger: 1,
                  builder: (animation) {
                    progress = animation;
                    return const SizedBox(width: 1200, height: 120);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(progress.value, 0);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(progress.value, 1);
  });

  testWidgets('Progress updates continue from the currently displayed value', (
    tester,
  ) async {
    late double shown;
    Widget bar(double value, {bool reduced = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: AppAnimatedBar(
        value: value,
        builder: (v) {
          shown = v;
          return const SizedBox.expand();
        },
      ),
    );
    await tester.pumpWidget(bar(.5));
    await tester.pumpAndSettle();
    expect(shown, .5);
    await tester.pumpWidget(bar(.9));
    expect(shown, .5);
    await tester.pump(const Duration(milliseconds: 120));
    expect(shown, inExclusiveRange(.5, .9));
    final before = shown;
    await tester.pumpWidget(bar(.2));
    expect(shown, closeTo(before, 1e-6));
    await tester.pumpWidget(bar(.7, reduced: true));
    expect(shown, .7);
    await tester.pumpWidget(bar(.7));
    expect(shown, .7);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'A smaller target during the initial reveal never pushes a bar higher',
    (tester) async {
      late double shown;
      Widget bar(double value) => MediaQuery(
        data: const MediaQueryData(),
        child: AppAnimatedBar(
          value: value,
          builder: (v) {
            shown = v;
            return const SizedBox.expand();
          },
        ),
      );
      await tester.pumpWidget(bar(1));
      await tester.pump(const Duration(milliseconds: 55));
      final before = shown;
      expect(before, inExclusiveRange(0, 1));
      final target = before * .9;
      await tester.pumpWidget(bar(target));
      expect(shown, closeTo(before, 1e-6));
      for (var i = 0; i < 20; i++) {
        final previous = shown;
        await tester.pump(const Duration(milliseconds: 16));
        expect(shown, inInclusiveRange(target, previous));
      }
      expect(shown, target);
    },
  );

  testWidgets('A delayed entrance never intercepts taps before it appears', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: AppEntrance(
          index: 8,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 0);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
  });

  testWidgets('Re-enabling animations does not hide an already shown card', (
    tester,
  ) async {
    Widget card(bool reduced) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: const AppEntrance(index: 8, child: SizedBox.expand()),
    );
    await tester.pumpWidget(card(false));
    await tester.pumpWidget(card(true));
    await tester.pumpWidget(card(false));
    expect(
      tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value,
      1,
    );
  });

  testWidgets(
    'A cached chart becomes visible when the viewport grows without scrolling',
    (tester) async {
      late Animation<double> progress;
      final chart = AppChartReveal(
        trigger: 0,
        builder: (p) {
          progress = p;
          return const SizedBox(width: 120, height: 50);
        },
      );
      final body = SingleChildScrollView(
        child: Column(children: [const SizedBox(height: 300), chart]),
      );
      Widget frame(double height) => MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(height: height, child: body),
        ),
      );
      await tester.pumpWidget(frame(160));
      await tester.pumpAndSettle();
      expect(progress.value, 0);
      await tester.pumpWidget(frame(450));
      await tester.pumpAndSettle();
      expect(progress.value, 1);
    },
  );

  testWidgets(
    'An inner vertical list does not reveal below the outer viewport',
    (tester) async {
      late Animation<double> progress;
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                const SizedBox(height: 800),
                SizedBox(
                  height: 160,
                  child: SingleChildScrollView(
                    child: AppChartReveal(
                      trigger: 1,
                      builder: (p) {
                        progress = p;
                        return const SizedBox(width: 120, height: 300);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(progress.value, 0);
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(progress.value, 1);
    },
  );
}
