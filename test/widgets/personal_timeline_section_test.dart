import 'dart:io';

import 'package:countdown_todo/features/finance/services/finance_storage.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/utils/time_utils.dart';
import 'package:countdown_todo/widgets/app_skeleton.dart';
import 'package:countdown_todo/widgets/optional_liquid_glass_surface.dart';
import 'package:countdown_todo/widgets/personal_timeline_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  const username = 'timeline_test_user';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp(
      'personal-timeline-test-',
    );
    await databaseFactory.setDatabasesPath(directory.path);
    await FinanceStorage.ensureReady();
  });

  tearDownAll(() async {
    try {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_login_user', username);

    final db = await DatabaseHelper.instance.database;
    await db.delete('todos');
    await db.delete('pomodoro_records');
    await db.delete('search_history');
  });

  Future<void> settle(WidgetTester tester, {Finder? until}) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if ((until == null || until.evaluate().isNotEmpty) &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          find.byType(AppSkeletonScope).evaluate().isEmpty) {
        break;
      }
    }
  }

  testWidgets('PersonalTimelineSection renders empty state cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PersonalTimelineSection(username: username),
          ),
        ),
      ),
    );

    await settle(tester);

    expect(find.text('个人时间轴'), findsOneWidget);
    expect(find.text('今日暂无时光轨迹'), findsOneWidget);
    expect(find.textContaining('完成待办、习惯打卡或记录账单后'), findsOneWidget);
  });

  testWidgets(
    'PersonalTimelineSection renders opaque fallback decoration when isLight is true',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PersonalTimelineSection(username: username, isLight: true),
            ),
          ),
        ),
      );

      await settle(tester);

      final cardFinder = find.byType(OptionalLiquidGlassCard);
      expect(cardFinder, findsOneWidget);
      final card = tester.widget<OptionalLiquidGlassCard>(cardFinder);
      final decoration = card.fallbackDecoration as BoxDecoration;
      // When isLight is true in light mode, color opacity should be 0.92, NOT 0.15!
      expect(decoration.color?.a, closeTo(0.92, 0.01));
    },
  );

  testWidgets(
    'PersonalTimelineSection preserves content without showing spinner during background refreshTrigger update',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PersonalTimelineSection(
                username: username,
                refreshTrigger: 0,
              ),
            ),
          ),
        ),
      );

      await settle(tester);
      expect(find.text('今日暂无时光轨迹'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);

      // There is deliberately no spinner during a refresh. Wait for a new
      // row to render before teardown, so pending SQLite reads can complete.
      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.databaseForUser(username);
        final now = DateTime.now();
        await db.insert('todos', {
          'uuid': 'letter-refresh-test',
          'content': '刷新后的足迹',
          'is_completed': 1,
          'created_at': AppTimeFormats.localDayStartOffset(
            now,
            -1,
          ).millisecondsSinceEpoch,
          'completed_at': now.millisecondsSinceEpoch,
          'updated_at': now.millisecondsSinceEpoch,
        });
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PersonalTimelineSection(
                username: username,
                refreshTrigger: 1,
              ),
            ),
          ),
        ),
      );

      // Next frame should NOT switch to CircularProgressIndicator or AppSkeletonScope
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(find.text('今日暂无时光轨迹'), findsOneWidget);

      await settle(tester, until: find.text('刷新后的足迹'));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(find.text('刷新后的足迹'), findsOneWidget);
    },
  );
}
