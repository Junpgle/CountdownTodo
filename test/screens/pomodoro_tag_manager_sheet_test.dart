import 'package:countdown_todo/screens/pomodoro/widgets/tag_manager_sheet.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'TagManagerSheet renders tags, adds a tag, and disposes dialog cleanly',
    (WidgetTester tester) async {
      List<PomodoroTag> latestTags = [];
      List<String> latestSelected = [];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TagManagerSheet(
              allTags: [
                PomodoroTag(uuid: 'tag-1', name: '学习', color: '#2196F3'),
              ],
              selectedUuids: const ['tag-1'],
              onChanged: (tags, selected) {
                latestTags = List.of(tags);
                latestSelected = List.of(selected);
              },
            ),
          ),
        ),
      );

      expect(find.text('管理标签'), findsOneWidget);
      expect(find.text('学习'), findsOneWidget);

      // Cancel flow first to ensure controller disposal on cancel does not throw.
      await tester.tap(find.byIcon(Icons.add_circle));
      await tester.pumpAndSettle();
      expect(find.text('新增标签'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('新增标签'), findsNothing);

      // Add flow: open dialog, type tag name, submit, verify state & callback.
      await tester.tap(find.byIcon(Icons.add_circle));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '阅读');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();

      expect(find.text('新增标签'), findsNothing);
      expect(find.text('阅读'), findsOneWidget);
      expect(latestTags.map((t) => t.name), ['学习', '阅读']);
      expect(latestSelected, ['tag-1']);
    },
  );
}
