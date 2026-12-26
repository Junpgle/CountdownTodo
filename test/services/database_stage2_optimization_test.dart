@TestOn('vm')
library;

import 'dart:io';

import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/services/medal_bandit_service.dart';
import 'package:countdown_todo/services/medal_recommendation_service.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DatabaseFactory previousFactory;
  TargetPlatform? previousPlatform;

  setUp(() async {
    previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    try {
      previousFactory = databaseFactory;
    } on StateError {
      previousFactory = databaseFactoryFfiNoIsolate;
    }
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('cdt_stage2_db_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tempDir.path,
        );
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.closeDatabase();
  });

  tearDown(() async {
    await DatabaseHelper.instance.closeDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    databaseFactory = previousFactory;
    debugDefaultTargetPlatformOverride = previousPlatform;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('searchTodos supports trigram middle-substring CJK/ASCII, short terms, quotes, and limit', () async {
    const username = 'stage2-search-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);

    final tableRows = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'todos_fts'",
    );
    expect(tableRows, isNotEmpty);
    expect(
      tableRows.first['sql']?.toString().toLowerCase(),
      contains('trigram'),
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    await StorageService.saveTodos(username, [
      TodoItem(
        id: 'todo-cn-sub',
        title: '完成离散数学作业复习',
        remark: '第三章图论',
        createdAt: now - 5000,
        updatedAt: now - 5000,
      ),
      TodoItem(
        id: 'todo-en-sub',
        title: 'Refactor synchronization pipeline',
        remark: 'Quote "edge" case',
        createdAt: now - 4000,
        updatedAt: now - 4000,
      ),
      TodoItem(
        id: 'todo-limit-1',
        title: '算法导论习题集一',
        createdAt: now - 3000,
        updatedAt: now - 3000,
      ),
      TodoItem(
        id: 'todo-limit-2',
        title: '算法导论习题集二',
        createdAt: now - 2000,
        updatedAt: now - 2000,
      ),
      TodoItem(
        id: 'todo-limit-3',
        title: '算法导论习题集三',
        createdAt: now - 1000,
        updatedAt: now - 1000,
      ),
    ], sync: false);

    // 3+ rune Chinese middle-substring match (via FTS5 trigram)
    final cnHits = await DatabaseHelper.instance.searchTodos('散数学');
    expect(cnHits.map((r) => r['uuid']), ['todo-cn-sub']);

    // 3+ rune English middle-substring match (case-insensitive)
    final enHits = await DatabaseHelper.instance.searchTodos('CHRONIZ');
    expect(enHits.map((r) => r['uuid']), ['todo-en-sub']);

    // Short (< 3 rune) query falls back cleanly to bounded LIKE
    final shortHits = await DatabaseHelper.instance.searchTodos('图论');
    expect(shortHits.map((r) => r['uuid']), ['todo-cn-sub']);

    // Query containing double quotes does not throw FTS syntax error
    final quoteHits = await DatabaseHelper.instance.searchTodos('"edge"');
    expect(quoteHits.map((r) => r['uuid']), ['todo-en-sub']);

    // Limit enforcement (newest updated_at first)
    final limited = await DatabaseHelper.instance.searchTodos('算法导论', limit: 2);
    expect(limited.map((r) => r['uuid']), ['todo-limit-3', 'todo-limit-2']);
  });

  test('searchTodosByTerms and entity search helpers return accurate bounded results', () async {
    const username = 'stage2-terms-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final now = DateTime.now().millisecondsSinceEpoch;

    await StorageService.saveTodos(username, [
      TodoItem(
        id: 'term-todo-1',
        title: 'Compile benchmark suite',
        createdAt: now - 300,
        updatedAt: now - 300,
      ),
      TodoItem(
        id: 'term-todo-2',
        title: 'Verify benchmark report',
        createdAt: now - 200,
        updatedAt: now - 200,
      ),
      TodoItem(
        id: 'term-todo-3',
        title: 'Archive benchmark logs',
        createdAt: now - 100,
        updatedAt: now - 100,
      ),
    ], sync: false);

    final termTodos = await DatabaseHelper.instance.searchTodosByTerms(const [
      'benchmark',
      'Verify',
    ], limit: 2);
    expect(termTodos.map((r) => r['uuid']), ['term-todo-3', 'term-todo-2']);

    for (var i = 0; i < 3; i++) {
      await db.insert('todo_groups', {
        'uuid': 'grp-$i',
        'name': '工作分组 $i',
        'is_deleted': 0,
        'version': 1,
        'created_at': now + i,
        'updated_at': now + i,
      });
      await db.insert('courses', {
        'uuid': 'crs-$i',
        'course_name': '高等数学 $i',
        'teacher_name': '张老师',
        'room_name': 'A10$i',
        'date': '2026-12-09',
        'weekday': 3,
        'week_index': 1,
        'start_time': 480,
        'end_time': 570,
        'is_deleted': 0,
        'version': 1,
        'created_at': now + i,
        'updated_at': now + i,
      });
      await db.insert('countdowns', {
        'uuid': 'cd-$i',
        'title': '期末倒计时 $i',
        'target_time': now + 86400000,
        'is_deleted': 0,
        'version': 1,
        'created_at': now + i,
        'updated_at': now + i,
      });
      await db.insert('time_logs', {
        'uuid': 'tl-$i',
        'title': '深度专注 $i',
        'tag_uuids': '[]',
        'start_time': now + i,
        'end_time': now + i + 1000,
        'is_deleted': 0,
        'version': 1,
        'created_at': now + i,
        'updated_at': now + i,
        'device_id': '',
        'team_uuid': '',
      });
    }

    expect(
      await DatabaseHelper.instance.searchTodoGroups('工作分组', limit: 2),
      hasLength(2),
    );
    expect(
      await DatabaseHelper.instance.searchCourses('高等数学', limit: 2),
      hasLength(2),
    );
    expect(
      await DatabaseHelper.instance.searchCountdowns('期末倒计时', limit: 2),
      hasLength(2),
    );
    expect(
      await DatabaseHelper.instance.searchTimeLogs('深度专注', limit: 2),
      hasLength(2),
    );
    expect(
      await DatabaseHelper.instance.searchTodoGroupsByTerms(const [
        '工作分组',
      ], limit: 2),
      hasLength(2),
    );
  });

  test(
    'ConflictAlgorithm.replace keeps todos_fts free of stale or deleted rows',
    () async {
      const username = 'stage2-fts-replace-user';
      SharedPreferences.setMockInitialValues({'current_login_user': username});
      final db = await DatabaseHelper.instance.databaseForUser(username);
      final now = DateTime.now().millisecondsSinceEpoch;
      const todoUuid = 'todo-replace-fts';

      await db.insert('todos', {
        'uuid': todoUuid,
        'content': '旧版本待办索引内容',
        'remark': '初版备注信息',
        'is_completed': 0,
        'is_deleted': 0,
        'version': 1,
        'created_at': now,
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      expect(
        (await DatabaseHelper.instance.searchTodos('旧版本待办'))
            .map((r) => r['uuid']),
        [todoUuid],
      );

      await db.insert('todos', {
        'uuid': todoUuid,
        'content': '更新后的全新内容',
        'remark': '新版备注',
        'is_completed': 0,
        'is_deleted': 0,
        'version': 2,
        'created_at': now,
        'updated_at': now + 1000,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      expect(await DatabaseHelper.instance.searchTodos('旧版本待办'), isEmpty);
      expect(
        (await DatabaseHelper.instance.searchTodos('更新后的全'))
            .map((r) => r['uuid']),
        [todoUuid],
      );
      final afterReplaceRows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM todos_fts WHERE uuid = ?',
        [todoUuid],
      );
      expect((afterReplaceRows.first['cnt'] as num).toInt(), 1);

      await db.insert('todos', {
        'uuid': todoUuid,
        'content': '更新后的全新内容',
        'remark': '新版备注',
        'is_completed': 0,
        'is_deleted': 1,
        'version': 3,
        'created_at': now,
        'updated_at': now + 2000,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      expect(await DatabaseHelper.instance.searchTodos('更新后的全'), isEmpty);
      final afterDeleteRows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM todos_fts WHERE uuid = ?',
        [todoUuid],
      );
      expect((afterDeleteRows.first['cnt'] as num).toInt(), 0);
    },
  );

  test('idx_todos_active_updated exists and deduplicateCourses batches removals atomically', () async {
    const username = 'stage2-course-dedupe-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);

    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_todos_active_updated'",
    );
    expect(indexes, isNotEmpty);

    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('courses', {
      'uuid': 'c-old-1',
      'course_name': '高等数学',
      'date': '2026-12-25',
      'weekday': 1,
      'start_time': 800,
      'end_time': 940,
      'week_index': 1,
      'room_name': 'A101',
      'is_deleted': 0,
      'version': 1,
      'updated_at': now - 2000,
      'created_at': now - 5000,
    });
    await db.insert('courses', {
      'uuid': 'c-old-2',
      'course_name': '高等数学',
      'date': '2026-12-25',
      'weekday': 1,
      'start_time': 800,
      'end_time': 940,
      'week_index': 1,
      'room_name': 'A101',
      'is_deleted': 0,
      'version': 2,
      'updated_at': now - 1000,
      'created_at': now - 5000,
    });
    await db.insert('courses', {
      'uuid': 'c-latest',
      'course_name': '高等数学',
      'date': '2026-12-25',
      'weekday': 1,
      'start_time': 800,
      'end_time': 940,
      'week_index': 1,
      'room_name': 'A101',
      'is_deleted': 0,
      'version': 3,
      'updated_at': now,
      'created_at': now - 5000,
    });

    final removed = await DatabaseHelper.instance.deduplicateCourses();
    expect(removed, 2);

    final rows = await db.query(
      'courses',
      columns: ['uuid', 'is_deleted', 'version'],
      orderBy: 'uuid ASC',
    );
    final byUuid = {for (final r in rows) r['uuid'] as String: r};
    expect(byUuid['c-latest']?['is_deleted'], 0);
    expect(byUuid['c-old-1']?['is_deleted'], 1);
    expect(byUuid['c-old-1']?['version'], 2);
    expect(byUuid['c-old-2']?['is_deleted'], 1);
    expect(byUuid['c-old-2']?['version'], 3);

    final logs = await db.query(
      'op_logs',
      where: "target_table = 'courses'",
      orderBy: 'target_uuid ASC',
    );
    expect(logs.map((r) => r['target_uuid']), ['c-old-1', 'c-old-2']);
  });

  test('MedalBanditService batches recordImpressions and updateOutcomes accurately', () async {
    const username = 'stage2-bandit-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);

    await MedalBanditService.instance.recordImpressions([
      'focus_starter',
      'focus_starter',
      'two_hour_guardian',
    ]);

    final afterFirst = await db.query(
      'medal_recommendations',
      orderBy: 'medal_id ASC',
    );
    final counts = {
      for (final r in afterFirst)
        r['medal_id'] as String: r['impression_count'] as int,
    };
    expect(counts, {'focus_starter': 2, 'two_hour_guardian': 1});

    final medalEarned = MedalRecommendationService.allMedals.firstWhere(
      (m) => m.id == 'focus_starter',
    );
    final medalUnmet = MedalRecommendationService.allMedals.firstWhere(
      (m) => m.id == 'two_hour_guardian',
    );
    // Force two_hour_guardian past the 30-day window so it receives beta penalty.
    final fortyDaysAgo = DateTime.now()
        .subtract(const Duration(days: 40))
        .millisecondsSinceEpoch;
    await db.update(
      'medal_recommendations',
      {'last_shown_at': fortyDaysAgo, 'last_outcome_at': 0},
      where: 'medal_id = ?',
      whereArgs: ['two_hour_guardian'],
    );

    await MedalBanditService.instance.updateOutcomes([
      MedalProgress(
        medal: medalEarned,
        progress: 1.0,
        earned: true,
        stepsRemaining: 0,
        nextMilestone: '已达成',
      ),
      MedalProgress(
        medal: medalUnmet,
        progress: 0.2,
        earned: false,
        stepsRemaining: 80,
        nextMilestone: '还差 80 分钟',
      ),
    ]);

    final afterOutcome = await db.query(
      'medal_recommendations',
      orderBy: 'medal_id ASC',
    );
    final byId = {for (final r in afterOutcome) r['medal_id'] as String: r};
    expect(byId['focus_starter']?['alpha'], 2.0);
    expect(byId['focus_starter']?['success_count'], 1);
    expect(byId['two_hour_guardian']?['beta_'], closeTo(1.3, 1e-6));
    expect(byId['two_hour_guardian']?['success_count'], 0);
  });
}
