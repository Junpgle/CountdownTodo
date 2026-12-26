import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:countdown_todo/widgets/celebration/confetti_particle_canvas.dart';
import 'package:countdown_todo/widgets/celebration/liquid_glass_celebration_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConfettiParticleCanvas', () {
    testWidgets('renders CustomPaint with particles', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ConfettiParticleCanvas(particleCount: 20)),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(ConfettiParticleCanvas),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });
  });

  group('LiquidGlassCelebrationDialog', () {
    testWidgets('中途关闭动画不再绘制彩带，仍保留完整阅读时间', (tester) async {
      var dismissals = 0;
      Future<void> show(bool reduced) => tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: LiquidGlassCelebrationDialog(
            title:'任务完成',
            onDismiss: () => dismissals++,
          ),
        ),
      ));
      await show(false);
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byType(ConfettiParticleCanvas), findsOneWidget);
      await show(true);
      await tester.pump();
      expect(find.byType(ConfettiParticleCanvas), findsNothing);
      expect(find.text('任务完成'), findsOneWidget);
      expect(tester.hasRunningAnimations,isFalse);
      await tester.pump(const Duration(milliseconds: 2219));
      expect(dismissals, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(dismissals, 1);
    });

    testWidgets('关闭动画时首帧可操作，手动关闭后不会重复回调', (tester) async {
      var dismissals = 0;
      await tester.pumpWidget(MaterialApp(
        home:MediaQuery(
          data: const MediaQueryData(disableAnimations:true),
          child:LiquidGlassCelebrationDialog(
            title:'完成',
            onDismiss: () => dismissals++,
          ),
        ),
      ));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.tap(find.text('太棒了'));
      expect(dismissals, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(dismissals, 1);
    });

    testWidgets(
      'renders header badge, title, content, description and dismisses',
      (tester) async {
        var dismissed = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LiquidGlassCelebrationDialog(
                headerBadge: LiquidGlassCelebrationDialog.buildGradientBadge(
                  icon: Icons.star_rounded,
                ),
                title: '庆祝大标题',
                content: const Text('中间业务槽内容'),
                description: '这是一段励志名言或说明描述',
                actionLabel: '好的',
                actionKey: const ValueKey('dialog_action_btn'),
                onDismiss: () => dismissed = true,
              ),
            ),
          ),
        );

        // Verify components render
        expect(find.byIcon(Icons.star_rounded), findsOneWidget);
        expect(find.text('庆祝大标题'), findsOneWidget);
        expect(find.text('中间业务槽内容'), findsOneWidget);
        expect(find.text('这是一段励志名言或说明描述'), findsOneWidget);
        expect(find.text('好的'), findsOneWidget);

        // Tap action button
        await tester.tap(find.byKey(const ValueKey('dialog_action_btn')));
        await tester.pump();
        expect(dismissed, isTrue);
      },
    );

    testWidgets('show helper displays and closes dialog', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  LiquidGlassCelebrationDialog.show(
                    context: context,
                    builder: (dialogCtx) => LiquidGlassCelebrationDialog(
                      title: '弹窗测试',
                      onDismiss: () => Navigator.of(dialogCtx).pop(),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('弹窗测试'), findsOneWidget);

      // Tap default action button
      await tester.tap(find.text('太棒了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('弹窗测试'), findsNothing);
    });
  });
}
