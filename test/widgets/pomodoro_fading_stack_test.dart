import 'package:countdown_todo/screens/pomodoro/widgets/fading_indexed_stack.dart';
import 'package:countdown_todo/services/android_window_rendering_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget tabs(int index, {bool reduce = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: FadingIndexedStack(
        index: index,
        children: const [Text('work'), Text('stats')],
      ),
    ),
  );
  testWidgets('Tab changes retain local descendants throughout the fade', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(0));
    final work = tester.element(find.text('work', skipOffstage: false));
    await tester.pumpWidget(tabs(1));
    await tester.pumpAndSettle();
    expect(tester.element(find.text('work', skipOffstage: false)), same(work));
    expect(find.text('stats'), findsOneWidget);
  });
  testWidgets('Switching back immediately cancels the fade out', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(0));
    await tester.pumpWidget(tabs(1));
    await tester.pump(const Duration(milliseconds: 90));
    final before = tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;
    await tester.pumpWidget(tabs(0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value,
      greaterThan(before),
    );
    await tester.pumpAndSettle();
    expect(find.text('work'), findsOneWidget);
  });
  testWidgets('Reduce motion switches immediately even during a fade', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(0));
    await tester.pumpWidget(tabs(1));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpWidget(tabs(1, reduce: true));
    expect(find.text('stats'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
  testWidgets('Compact-window policy changes settle the current tab', (
    tester,
  ) async {
    final policy = AndroidWindowRenderingPolicy.disableShaderContentFade;
    final previous = policy.value;
    addTearDown(() => policy.value = previous);
    await tester.pumpWidget(tabs(0));
    await tester.pumpWidget(tabs(1));
    policy.value = true;
    await tester.pump();
    expect(find.text('stats'), findsOneWidget);
    policy.value = false;
    await tester.pump();
    expect(find.text('stats'), findsOneWidget);
  });
}
