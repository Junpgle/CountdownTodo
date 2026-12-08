@TestOn('vm')
library;

import 'dart:io';

import 'package:countdown_todo/services/app_error_boundary.dart';
import 'package:countdown_todo/services/database_helper.dart';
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
