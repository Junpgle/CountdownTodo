import 'package:countdown_todo/screens/settings/pages/interconnect_settings_page.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('数据与互联页展示 MCP 介绍入口并可打开说明', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: InterconnectSettingsPage(username: 'tester')),
    );
    await tester.pumpAndSettle();

    expect(find.text('MCP 接入'), findsOneWidget);
    expect(find.text('让外部 AI 助手连接并管理个人待办'), findsOneWidget);

    await tester.tap(find.text('MCP 接入'));
    // Finish the route and let the audit query run on the real I/O clock.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('MCP 接入与权限'), findsOneWidget);
    final cloud = find.text('CountdownTodo 云端 MCP 服务');
    final local = find.text('CountdownTodo 本地 MCP 服务');
    final toggle = find.text('云端 MCP（24h 在线）');
    if (toggle.evaluate().isNotEmpty) {
      expect(local, findsOneWidget);
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(local, findsNothing);
      final entrance = find
          .ancestor(of: cloud, matching: find.byType(AppEntrance))
          .first;
      final fade = find
          .descendant(of: entrance, matching: find.byType(FadeTransition))
          .first;
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        allOf(greaterThan(0), lessThan(1)),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    }
    expect(cloud, findsOneWidget);
  });

  testWidgets('数据与互联页展示重复待办合并入口', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: InterconnectSettingsPage(username: 'tester')),
    );
    await tester.pumpAndSettle();

    expect(find.text('重复待办合并'), findsOneWidget);
    expect(find.text('手动选择并归并被拆开的循环系列'), findsOneWidget);
  });

  testWidgets('退出互联设置页会取消定位高亮计时器', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: InterconnectSettingsPage(
          username: 'tester',
          initialTarget: 'mcp',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
