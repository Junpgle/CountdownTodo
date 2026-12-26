import 'package:countdown_todo/utils/app_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'AppDialogDisposer keeps controller usable while open and disposes after exit',
    (tester) async {
      final controller = TextEditingController(text: 'initial');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  showAppDialog<void>(
                    context: context,
                    builder: (ctx) => AppDialogDisposer(
                      disposables: [controller],
                      child: AlertDialog(
                        content: TextField(controller: controller),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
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
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'updated');
      expect(controller.text, 'updated');

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );

  testWidgets(
    'AppDialogDisposer disposes cleanly when animations are disabled',
    (tester) async {
      final controller = TextEditingController(text: 'alpha');
      String? captured;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    showAppDialog<void>(
                      context: context,
                      builder: (ctx) => AppDialogDisposer(
                        disposables: [controller],
                        child: AlertDialog(
                          content: TextField(controller: controller),
                          actions: [
                            TextButton(
                              onPressed: () {
                                captured = controller.text;
                                Navigator.pop(ctx);
                              },
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  child: const Text('Launch'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'beta');
      await tester.tap(find.text('Save'));
      await tester.pump();

      expect(captured, 'beta');
      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );
}
