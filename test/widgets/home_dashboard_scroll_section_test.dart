import 'dart:async';

import 'package:countdown_todo/widgets/home_dashboard_scroll_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoadingSection extends StatefulWidget {
  const _LoadingSection({required this.onLoad});

  final VoidCallback onLoad;

  @override
  State<_LoadingSection> createState() => _LoadingSectionState();
}

class _LoadingSectionState extends State<_LoadingSection> {
  bool loaded = false;
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    widget.onLoad();
    timer = Timer(const Duration(milliseconds: 10), () {
      setState(() => loaded = true);
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(height: loaded ? 120 : 223);
}

void main() {
  testWidgets(
    'Suspending a dashboard transition leaves the selected tab visible',
    (tester) async {
      Widget tabs(bool focus, {bool active = true}) => MediaQuery(
        data: const MediaQueryData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TickerMode(
            enabled: active,
            child: HomeDashboardTabs(
              showFocus: focus,
              animate: true,
              home: const Text('home'),
              focus: const Text('focus'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(tabs(false));
      await tester.pumpWidget(tabs(true));
      await tester.pump(const Duration(milliseconds: 85));
      await tester.pumpWidget(tabs(true, active: false));
      expect(find.text('home'), findsNothing);
      expect(find.text('focus'), findsOneWidget);
      await tester.pumpWidget(tabs(false, active: false));
      expect(find.text('focus'), findsNothing);
      await tester.pumpWidget(tabs(false));
      expect(
        tester
            .widget<FadeTransition>(find.byType(FadeTransition))
            .opacity
            .value,
        1,
      );
      expect(tester.hasRunningAnimations, isFalse);
    },
  );

  testWidgets(
    'Rapid dashboard switches keep both lists alive and only the selected one interactive',
    (tester) async {
      var loads = 0, taps = 0;
      final focusKey = GlobalKey();
      final homeKey = GlobalKey();
      Widget frame(bool focus, {bool reduced = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: HomeDashboardTabs(
            animate: true,
            showFocus: focus,
            home: GestureDetector(
              key: homeKey,
              onTap: () => taps++,
              behavior: HitTestBehavior.opaque,
              child: _LoadingSection(onLoad: () => loads++),
            ),
            focus: GestureDetector(
              key: focusKey,
              onTap: () => taps += 10,
              behavior: HitTestBehavior.opaque,
              child: _LoadingSection(onLoad: () => loads++),
            ),
          ),
        ),
      );
      await tester.pumpWidget(frame(false));
      await tester.pumpAndSettle();
      for (final next in [true, false, true]) {
        await tester.pumpWidget(frame(next));
        await tester.pump(const Duration(milliseconds: 85));
        await tester.tapAt(const Offset(200, 200));
      }
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(taps, 21);
      expect(find.byKey(homeKey), findsNothing);
      expect(find.byKey(focusKey), findsOneWidget);
      await tester.pumpWidget(frame(false, reduced: true));
      expect(find.byKey(homeKey), findsOneWidget);
      expect(find.byKey(focusKey), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      expect(loads, 2);
    },
  );

  testWidgets(
    'gentle drag across cache boundary retains loaded section height',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var loads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 384,
              height: 400,
              child: ListView.builder(
                controller: controller,
                itemCount: 3,
                itemBuilder: (context, index) => HomeDashboardScrollSection(
                  key: ValueKey(index),
                  child: index == 0
                      ? _LoadingSection(onLoad: () => loads++)
                      : const SizedBox(height: 2000),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));

      controller.jumpTo(500);
      await tester.pump();
      final gesture = await tester.startGesture(
        tester.getTopLeft(find.byType(ListView)) + const Offset(180, 50),
      );
      var previous = controller.offset;
      for (var i = 0; i < 80; i++) {
        await gesture.moveBy(const Offset(0, 4));
        await tester.pump(const Duration(milliseconds: 20));
        expect(
          controller.offset,
          lessThanOrEqualTo(previous + 0.01),
          reason: 'A steady drag must not jump back when a section reenters.',
        );
        previous = controller.offset;
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.offset, lessThan(250));

      // Cross the same boundary after release, while inertia is still active.
      controller.jumpTo(500);
      await tester.pump();
      await tester.fling(find.byType(ListView), const Offset(0, 60), 600);
      expect(controller.offset, greaterThan(370));
      previous = controller.offset;
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          controller.offset,
          lessThanOrEqualTo(previous + 0.01),
          reason: 'Inertia must not jump back when a section reenters.',
        );
        previous = controller.offset;
      }
      expect(controller.offset, lessThan(370));
      expect(
        loads,
        1,
        reason: 'Leaving the cache must not restart async loading.',
      );
    },
  );

  testWidgets(
    'SliverCrossAxisGroup lazily defers building far offscreen dashboard sections',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final builtIds = <String>{};

      Widget buildCard(String id) {
        return HomeDashboardScrollSection(
          key: ValueKey<String>(id),
          keepAlive: true,
          child: Builder(
            builder: (context) {
              builtIds.add(id);
              return const SizedBox(height: 500);
            },
          ),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 1100,
            height: 600,
            child: CustomScrollView(
              controller: controller,
              slivers: [
                SliverCrossAxisGroup(
                  slivers: [
                    SliverCrossAxisExpanded(
                      flex: 10,
                      sliver: SliverList.builder(
                        itemCount: 6,
                        itemBuilder: (context, index) =>
                            buildCard('left-$index'),
                      ),
                    ),
                    const SliverConstrainedCrossAxis(
                      maxExtent: 40,
                      sliver: SliverToBoxAdapter(child: SizedBox.shrink()),
                    ),
                    SliverCrossAxisExpanded(
                      flex: 11,
                      sliver: SliverList.builder(
                        itemCount: 6,
                        itemBuilder: (context, index) =>
                            buildCard('right-$index'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      expect(builtIds, contains('left-0'));
      expect(builtIds, contains('right-0'));
      expect(builtIds, isNot(contains('left-5')));
      expect(builtIds, isNot(contains('right-5')));

      controller.jumpTo(2600);
      await tester.pump();
      expect(builtIds, contains('left-5'));
      expect(builtIds, contains('right-5'));
    },
  );
}
