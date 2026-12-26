import 'dart:convert';

import 'package:countdown_todo/screens/math_menu_screen.dart';
import 'package:countdown_todo/screens/quiz_screen.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpQuiz(
  WidgetTester tester,
  String username, {
  bool reduced = false,
}) async {
  SharedPreferences.setMockInitialValues({
    StorageService.keySettings: jsonEncode({
      'operators': ['+'],
      'min_num1': 1,
      'max_num1': 1,
      'min_num2': 1,
      'max_num2': 1,
      'max_result': 2,
    }),
  });

  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: QuizScreen(username: username),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  double page(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!;

  testWidgets('减弱动态效果时首帧可以直接点击数学测验入口', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MathMenuScreen(username: 'menu'),
        ),
      ),
    );
    expect(find.text('开始答题').hitTestable(), findsOneWidget);
    expect(find.text('历史记录').hitTestable(), findsOneWidget);
  });

  testWidgets('小屏练习入口在入场中和结束时不会裁掉文字', (tester) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(home: MathMenuScreen(username: 'small-menu')),
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.text('历史记录').hitTestable(), findsOneWidget);
  });

  testWidgets('恢复测验会话时可见题卡与进度保持同步', (tester) async {
    const username = 'quiz-restore';
    await _pumpQuiz(tester, username);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(page(tester), 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpQuiz(tester, username);
    expect(find.text('第 2 / 10 题'), findsOneWidget);
    expect(page(tester), 1);
  });

  testWidgets('自动翻页时已输入的新答案不会被翻页回调清空', (tester) async {
    await _pumpQuiz(tester, 'quiz-input');
    final input = find.byType(TextField);
    await tester.enterText(input, '2');
    await tester.tap(find.text('下一题'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.enterText(input, '7');
    final editable = tester.element(find.byType(EditableText));
    await tester.pumpAndSettle();
    expect(page(tester), 1);
    expect(tester.widget<TextField>(input).controller!.text, '7');
    expect(tester.element(find.byType(EditableText)), same(editable));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
  });

  testWidgets('禁用动画时进度条和翻页直接到位，保留作答反馈时长', (tester) async {
    await _pumpQuiz(tester, 'quiz-reduced', reduced: true);
    await tester.enterText(find.byType(TextField), '7');
    await tester.tap(find.text('下一题'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 799));
    expect(page(tester), 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(page(tester), 1);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .2,
    );
    await tester.tap(find.text('上一题'));
    await tester.pump();
    expect(page(tester), 0);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '7',
    );
  });

  testWidgets('快速重复提交同一答案只前进一题', (tester) async {
    await _pumpQuiz(tester, 'quiz-double-submit');

    expect(find.text('1 + 1 = ?'), findsWidgets);
    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('下一题'));
    await tester.tap(find.text('下一题'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(find.text('第 2 / 10 题'), findsOneWidget);
  });

  testWidgets('手动切换到下一题后不会被旧提交回调再次跳题', (tester) async {
    await _pumpQuiz(tester, 'quiz-manual-swipe');

    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('下一题'));
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 10 题'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 10 题'), findsOneWidget);
  });

  testWidgets('答题反馈期间退出会取消所有计时器', (tester) async {
    await _pumpQuiz(tester, 'quiz-dispose-pending-timers');

    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('下一题'));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
