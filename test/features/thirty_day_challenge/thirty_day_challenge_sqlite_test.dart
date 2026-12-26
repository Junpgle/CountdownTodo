@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:countdown_todo/features/thirty_day_challenge/models/thirty_day_challenge.dart';
import 'package:countdown_todo/features/thirty_day_challenge/repositories/thirty_day_challenge_repository.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/services/storage/storage_key_scope.dart';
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
    tempDir = await Directory.systemTemp.createTemp('cdt_challenge_sqlite_');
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

  test('migrates legacy SharedPreferences challenge state and cleans large keys', () async {
    const username = 'challenge-mig-user';
    final stateKey = StorageKeyScope.scoped(
      'thirty_day_self_challenge_v1',
      username,
    );
    final backupKey = '${stateKey}_corrupt_backup';
    final legacyState = ThirtyDayChallengeState.custom(
      title: '旧版挑战',
      taskTitles: ['任务一', '任务二'],
    );
    legacyState.tasks.first.feeling = '留下感受';

    SharedPreferences.setMockInitialValues({
      'current_login_user': username,
      stateKey: jsonEncode(legacyState.toJson()),
      backupKey: '{legacy-corrupt',
      '${stateKey}_started': true,
      '${stateKey}_intro_seen': true,
    });

    final loaded = await ThirtyDayChallengeRepository.load(username: username);
    expect(loaded.challengeTitle, '旧版挑战');
    expect(loaded.tasks, hasLength(2));
    expect(loaded.tasks.first.feeling, '留下感受');
    expect(
      await ThirtyDayChallengeRepository.getCorruptStateBackup(
        username: username,
      ),
      '{legacy-corrupt',
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(stateKey), isNull);
    expect(prefs.getString(backupKey), isNull);

    final exported = await ThirtyDayChallengeRepository.exportBackup(
      username: username,
    );
    expect(exported, isNotNull);
    expect(exported!['corrupt_state_backup'], '{legacy-corrupt');
  });

  test('importBackup preserves or clears corrupt backup and abandonChallenge clears SQLite row', () async {
    const username = 'challenge-sqlite-crud';
    SharedPreferences.setMockInitialValues({'current_login_user': username});

    final state = ThirtyDayChallengeState.custom(
      title: '可恢复挑战',
      taskTitles: ['完成第一项'],
    );
    await ThirtyDayChallengeRepository.importBackup({
      'state': state.toJson(),
      'started': true,
      'corrupt_state_backup': '{broken',
    }, username: username);
    expect(
      await ThirtyDayChallengeRepository.getCorruptStateBackup(
        username: username,
      ),
      '{broken',
    );

    // Save without touching corrupt_backup must preserve existing backup.
    await ThirtyDayChallengeRepository.updateTask(
      state,
      state.tasks.first.id,
      feeling: '更新感受',
    );
    expect(
      await ThirtyDayChallengeRepository.getCorruptStateBackup(
        username: username,
      ),
      '{broken',
    );

    // Explicit empty string clears corrupt_backup.
    await ThirtyDayChallengeRepository.importBackup({
      'state': state.toJson(),
      'started': true,
      'corrupt_state_backup': '',
    }, username: username);
    expect(
      await ThirtyDayChallengeRepository.getCorruptStateBackup(
        username: username,
      ),
      isNull,
    );

    await ThirtyDayChallengeRepository.abandonChallenge();
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final rows = await db.query('thirty_day_challenges');
    expect(rows, isEmpty);
  });
}
