@TestOn('vm')
library;

import 'dart:collection';
import 'dart:io';

import 'package:countdown_todo/features/finance/models/finance_models.dart';
import 'package:countdown_todo/features/finance/services/finance_repository.dart';
import 'package:countdown_todo/features/finance/services/finance_storage.dart';
import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/services/timeline_service.dart';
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
    tempDir = await Directory.systemTemp.createTemp('cdt_stage2_perf_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tempDir.path,
        );
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.closeDatabase();
    StorageService.invalidateTodoReadCacheForTesting();
    FinanceStorage.databaseOverride = null;
  });

  tearDown(() async {
    FinanceStorage.databaseOverride = null;
    StorageService.invalidateTodoReadCacheForTesting();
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

  test('StorageService todo read cache returns isolated copies, UnmodifiableListView, and invalidates on writes/close', () async {
    const username = 'stage2-todo-cache-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final initial = TodoItem(
      id: 'todo-cache-1',
      title: '初始待办',
      createdAt: nowMs,
      updatedAt: nowMs,
    );
    await StorageService.saveTodos(username, [initial], sync: false);

    final firstRead = await StorageService.getTodos(username);
    expect(firstRead, hasLength(1));
    expect(firstRead.single.title, '初始待办');

    // Mutate caller copy & list to ensure cached snapshot stays pristine.
    firstRead.single.title = '外部篡改';
    firstRead.clear();

    final secondRead = await StorageService.getTodos(username);
    expect(secondRead, hasLength(1));
    expect(secondRead.single.title, '初始待办');

    final readOnly = await StorageService.getTodosReadOnly(username);
    expect(readOnly, isA<UnmodifiableListView<TodoItem>>());
    expect(readOnly.single.title, '初始待办');
    expect(() => readOnly.clear(), throwsUnsupportedError);

    // Writing updates invalidates cache synchronously.
    final updated = TodoItem(
      id: 'todo-cache-1',
      title: '更新后待办',
      createdAt: nowMs,
      updatedAt: nowMs + 1000,
      version: 2,
    );
    await StorageService.saveTodos(username, [updated], sync: false);

    final thirdRead = await StorageService.getTodos(username);
    expect(thirdRead.single.title, '更新后待办');

    // Switching / closing database invalidates cache via openGeneration.
    await DatabaseHelper.instance.closeDatabase();
    const otherUser = 'stage2-todo-cache-other';
    SharedPreferences.setMockInitialValues({'current_login_user': otherUser});
    final otherRead = await StorageService.getTodos(otherUser);
    expect(otherRead, isEmpty);
  });

  test('TimelineService completed-todo range query uses idx_todos_completed_at and returns both modern & legacy rows', () async {
    const username = 'stage2-timeline-index';
    SharedPreferences.setMockInitialValues({'current_login_user': username});
    final db = await DatabaseHelper.instance.databaseForUser(username);

    final targetDay = DateTime(2026, 11, 15);
    final dayStartMs = targetDay.millisecondsSinceEpoch;
    final dayEndMs = DateTime(2026, 11, 16).millisecondsSinceEpoch;

    final planSql = TimelineService.completedTodosRangeUnionSql(
      selectCompletedExpr: 'uuid',
      selectLegacyExpr: 'uuid',
    );
    final planRows = await db.rawQuery(
      'EXPLAIN QUERY PLAN $planSql',
      [dayStartMs, dayEndMs, dayStartMs, dayEndMs],
    );
    final details = planRows.map((r) => r['detail']?.toString() ?? '').toList();
    expect(
      details.any(
        (d) =>
            d.contains('USING INDEX idx_todos_completed_at') &&
            d.contains('completed_at>'),
      ),
      isTrue,
      reason: 'Expected B-Tree range seek on idx_todos_completed_at, got $details',
    );
    expect(
      details.any((d) => d.startsWith('SCAN todos')),
      isFalse,
      reason: 'Unexpected full table scan on todos: $details',
    );

    await db.insert('todos', {
      'uuid': 'modern-completed',
      'content': '有 completed_at 的待办',
      'is_completed': 1,
      'is_deleted': 0,
      'version': 1,
      'created_at': dayStartMs - 100000,
      'updated_at': dayStartMs + 500000,
      'completed_at': dayStartMs + 3600000,
    });
    await db.insert('todos', {
      'uuid': 'legacy-completed',
      'content': '无 completed_at 的旧待办',
      'is_completed': 1,
      'is_deleted': 0,
      'version': 1,
      'created_at': dayStartMs - 100000,
      'updated_at': dayStartMs + 7200000,
      'completed_at': null,
    });

    final events = await TimelineService.instance.getEventsForDay(
      username,
      targetDay,
    );
    final completedIds = events
        .where((e) => e.type == TimelineEventType.todoCompleted)
        .map((e) => e.id)
        .toSet();
    expect(
      completedIds,
      containsAll(['todo_complete_modern-completed', 'todo_complete_legacy-completed']),
    );
  });

  test('FinanceStorage.getSummary, getCumulativeBalanceEvents, and offset pagination match model semantics', () async {
    SharedPreferences.setMockInitialValues({
      'current_login_user': 'stage2-finance-sql',
    });
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await DatabaseHelper.ensureFinanceSchema(db);
    FinanceStorage.databaseOverride = db;

    final txs = <FinanceTransaction>[
      FinanceTransaction(
        uuid: 'tx-income',
        type: FinanceTransactionType.income,
        amountMinor: 50000,
        categoryUuid: 'cat-salary',
        transactionDate: '2026-11-05',
        occurredAt: DateTime.utc(2026, 11, 5, 10).millisecondsSinceEpoch,
        timezoneOffsetMinutes: 0,
        createdAt: 1000,
        updatedAt: 1000,
      ),
      FinanceTransaction(
        uuid: 'tx-expense',
        type: FinanceTransactionType.expense,
        amountMinor: 12000,
        categoryUuid: 'cat-food',
        transactionDate: '2026-11-06',
        occurredAt: DateTime.utc(2026, 11, 6, 12).millisecondsSinceEpoch,
        timezoneOffsetMinutes: 0,
        createdAt: 2000,
        updatedAt: 2000,
      ),
      FinanceTransaction(
        uuid: 'tx-refund',
        type: FinanceTransactionType.refund,
        amountMinor: 2500,
        categoryUuid: 'cat-food',
        relatedTransactionUuid: 'tx-expense',
        transactionDate: '2026-11-07',
        occurredAt: DateTime.utc(2026, 11, 7, 15).millisecondsSinceEpoch,
        timezoneOffsetMinutes: 0,
        createdAt: 3000,
        updatedAt: 3000,
      ),
      FinanceTransaction(
        uuid: 'tx-transfer',
        type: FinanceTransactionType.transfer,
        amountMinor: 8000,
        paymentMethodUuid: 'pm-a',
        targetPaymentMethodUuid: 'pm-b',
        transactionDate: '2026-11-08',
        occurredAt: DateTime.utc(2026, 11, 8, 9).millisecondsSinceEpoch,
        timezoneOffsetMinutes: 0,
        createdAt: 4000,
        updatedAt: 4000,
      ),
    ];
    for (final tx in txs) {
      await db.insert('finance_transactions', tx.toMap());
    }

    final from = DateTime(2026, 11, 1);
    final to = DateTime(2026, 12, 1);
    final sqlSummary = await FinanceStorage.getSummary(from: from, to: to);
    final expectedSummary = FinanceSummary.fromTransactions(txs);

    expect(sqlSummary.incomeMinor, expectedSummary.incomeMinor);
    expect(sqlSummary.expenseMinor, expectedSummary.expenseMinor);
    expect(sqlSummary.refundMinor, expectedSummary.refundMinor);
    expect(sqlSummary.transactionCount, expectedSummary.transactionCount);
    expect(sqlSummary.expenseByCategory, expectedSummary.expenseByCategory);
    expect(sqlSummary.incomeByCategory, expectedSummary.incomeByCategory);
    expect(sqlSummary.expenseByDate, expectedSummary.expenseByDate);

    // Offset pagination check (ordered DESC by transaction_date)
    final page = await FinanceStorage.getTransactions(
      from: from,
      to: to,
      limit: 2,
      offset: 1,
    );
    expect(page.map((t) => t.uuid), ['tx-refund', 'tx-expense']);

    // Cumulative balance events exclude transfers and sort ascending by eventAt.
    final events = await FinanceRepository.getCumulativeBalanceEvents(
      throughAt: DateTime(2026, 11, 30).millisecondsSinceEpoch,
    );
    expect(events, hasLength(3));
    expect(events.map((e) => e.changeMinor), [50000, -12000, 2500]);
  });
}
