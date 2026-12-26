@TestOn('vm')
library;

import 'dart:io';

import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/app_error_boundary.dart';
import 'package:countdown_todo/services/database_helper.dart';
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
    tempDir = await Directory.systemTemp.createTemp('cdt_stage1_db_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tempDir.path,
        );
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.closeDatabase();
    AppErrorBoundary.clearRecordedErrorsForTesting();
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
    AppErrorBoundary.clearRecordedErrorsForTesting();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('fresh DB creates local storage tables, synced oplog index, and sets schema marker', () async {
    const username = 'stage1-db-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});

    final db = await DatabaseHelper.instance.databaseForUser(username);
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tableNames = tables.map((r) => r['name'] as String).toSet();
    expect(
      tableNames,
      containsAll([
        'ai_chat_sessions',
        'ai_chat_messages',
        'thirty_day_challenges',
      ]),
    );

    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    final indexNames = indexes.map((r) => r['name'] as String).toSet();
    expect(indexNames, contains('idx_op_logs_synced_timestamp'));

    final prefs = await SharedPreferences.getInstance();
    final hasMarker = prefs.getKeys().any(
      (k) => k.startsWith('db_schema_verified_v') && prefs.getBool(k) == true,
    );
    expect(hasMarker, isTrue);
  });

  test('pruneSyncedOpLogs deletes only old synced rows while keeping pending and recent rows', () async {
    const username = 'stage1-oplog-prune';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);

    final now = DateTime.now();
    final oldMs = now.subtract(const Duration(days: 10)).millisecondsSinceEpoch;
    final recentMs = now
        .subtract(const Duration(days: 1))
        .millisecondsSinceEpoch;

    await db.insert('op_logs', {
      'op_type': 'UPDATE',
      'target_table': 'todos',
      'target_uuid': 'old-synced',
      'timestamp': oldMs,
      'is_synced': 1,
      'sync_error': '',
    });
    await db.insert('op_logs', {
      'op_type': 'UPDATE',
      'target_table': 'todos',
      'target_uuid': 'old-pending',
      'timestamp': oldMs,
      'is_synced': 0,
      'sync_error': '',
    });
    await db.insert('op_logs', {
      'op_type': 'UPDATE',
      'target_table': 'todos',
      'target_uuid': 'recent-synced',
      'timestamp': recentMs,
      'is_synced': 1,
      'sync_error': '',
    });

    final deleted = await DatabaseHelper.instance.pruneSyncedOpLogs(
      databaseOverride: db,
    );
    expect(deleted, 1);

    final remaining = await db.query('op_logs', orderBy: 'target_uuid ASC');
    expect(remaining.map((row) => row['target_uuid']), [
      'old-pending',
      'recent-synced',
    ]);
  });

  test('AppErrorBoundary.recordError caps buffer at maxRecordedErrors', () {
    for (var i = 0; i < AppErrorBoundary.maxRecordedErrors + 25; i++) {
      AppErrorBoundary.recordError('err-$i', null, source: 'test');
    }

    final records = AppErrorBoundary.recentErrors;
    expect(records, hasLength(AppErrorBoundary.maxRecordedErrors));
    expect(records.first.error, 'err-25');
    expect(
      records.last.error,
      'err-${AppErrorBoundary.maxRecordedErrors + 24}',
    );
  });

  test(
    'deleteTimeLogGlobally soft-deletes only target row and increments version',
    () async {
      const username = 'stage1-timelog-delete';
      SharedPreferences.setMockInitialValues({'current_login_user': username});

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final itemA = TimeLogItem(
        id: 'tl-delete-a',
        title: '专注 A',
        startTime: nowMs - 600000,
        endTime: nowMs - 300000,
        version: 3,
        updatedAt: nowMs - 10000,
      );
      final itemB = TimeLogItem(
        id: 'tl-keep-b',
        title: '专注 B',
        startTime: nowMs - 200000,
        endTime: nowMs - 100000,
        version: 2,
        updatedAt: nowMs - 5000,
      );
      await StorageService.saveTimeLogs(username, [itemA, itemB], sync: false);

      final deletedFirst = await StorageService.deleteTimeLogGlobally(
        username,
        itemA.id,
      );
      expect(deletedFirst, isTrue);

      final db = await DatabaseHelper.instance.databaseForUser(username);
      final rows = await db.query('time_logs', orderBy: 'uuid ASC');
      expect(rows, hasLength(2));

      final rowA = rows.firstWhere((r) => r['uuid'] == itemA.id);
      expect(rowA['is_deleted'], 1);
      expect(rowA['version'], 4);
      expect((rowA['updated_at'] as int) >= itemA.updatedAt, isTrue);

      final rowB = rows.firstWhere((r) => r['uuid'] == itemB.id);
      expect(rowB['is_deleted'], 0);
      expect(rowB['version'], 2);

      expect(
        await StorageService.deleteTimeLogGlobally(username, itemA.id),
        isFalse,
      );
      expect(
        await StorageService.deleteTimeLogGlobally(username, 'missing-uuid'),
        isFalse,
      );
    },
  );

  test(
    'DatabaseHelper.trimMemory safely no-ops when closed and runs when open',
    () async {
      await DatabaseHelper.instance.closeDatabase();
      await DatabaseHelper.instance.trimMemory(checkpointWal: false);
      await DatabaseHelper.instance.trimMemory(checkpointWal: true);

      const username = 'stage1-trim-mem';
      SharedPreferences.setMockInitialValues({'current_login_user': username});
      await DatabaseHelper.instance.databaseForUser(username);

      await DatabaseHelper.instance.trimMemory(checkpointWal: false);
      await DatabaseHelper.instance.trimMemory(checkpointWal: true);
    },
  );
}
