import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../services/database_helper.dart';
import '../../../services/storage/user_session_storage.dart';
import '../../../services/storage/storage_key_scope.dart';
import '../models/thirty_day_challenge.dart';

/// 30 天挑战的本地存储。
///
/// 按当前登录用户隔离，避免不同账号在同一设备上看到彼此的挑战记录。
/// 目前不接入云端同步；数据格式独立，后续可以在不改动页面的前提下扩展同步。
abstract final class ThirtyDayChallengeRepository {
  static const String _storageKey = 'thirty_day_self_challenge_v1';
  static const String _corruptBackupSuffix = '_corrupt_backup';
  static final ValueNotifier<int> activityRevision = ValueNotifier<int>(0);

  static Future<String> _userScope([String? username]) async {
    final raw = (username ?? await UserSessionStorage.getCurrentUsername())
        ?.trim();
    if (raw == null || raw.isEmpty) return 'guest';
    return raw;
  }

  static Future<Database?> _tryGetDatabase({String? username}) async {
    if (kIsWeb) return null;
    try {
      final trimmed = username?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        return await DatabaseHelper.instance.databaseForUser(trimmed);
      }
      return await DatabaseHelper.instance.database;
    } catch (_) {
      return null;
    }
  }

  static ThirtyDayChallengeState _parseValidatedState(String raw) {
    final json = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final rawTasks = json['tasks'];
    if (rawTasks is! List || rawTasks.any((task) => task is! Map)) {
      throw const FormatException('挑战任务列表格式无效');
    }
    if (json.containsKey('challenge_title') && rawTasks.isEmpty) {
      throw const FormatException('自定义挑战任务列表不能为空');
    }
    final state = ThirtyDayChallengeState.fromJson(json);
    if (json.containsKey('challenge_title') &&
        state.tasks.length != rawTasks.length) {
      throw const FormatException('挑战任务记录不完整');
    }
    return state;
  }

  static Future<ThirtyDayChallengeState> load({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    final db = await _tryGetDatabase(username: username);
    if (db != null) {
      final scope = await _userScope(username);
      final rows = await db.query(
        'thirty_day_challenges',
        columns: ['state_json', 'corrupt_backup'],
        where: 'user_scope = ?',
        whereArgs: [scope],
        limit: 1,
      );

      String? raw;
      String? existingBackup;
      var migratedFromPrefs = false;
      final legacyKey = await _scopedKey(username);
      final legacyBackupKey = await _scopedCorruptBackupKey(username);

      if (rows.isNotEmpty) {
        raw = rows.first['state_json'] as String?;
        existingBackup = rows.first['corrupt_backup'] as String?;
      } else {
        raw = prefs.getString(legacyKey);
        existingBackup = prefs.getString(legacyBackupKey);
        if (raw != null && raw.isNotEmpty) {
          migratedFromPrefs = true;
        }
      }

      if (raw == null || raw.isEmpty) {
        final state = ThirtyDayChallengeState.initial();
        await _saveToSqlite(
          db,
          scope,
          state,
          corruptBackup: existingBackup,
          setCorruptBackup: existingBackup != null,
        );
        if (prefs.containsKey(legacyKey)) await prefs.remove(legacyKey);
        if (prefs.containsKey(legacyBackupKey)) {
          await prefs.remove(legacyBackupKey);
        }
        return state;
      }

      try {
        final state = _parseValidatedState(raw);
        if (migratedFromPrefs) {
          await _saveToSqlite(
            db,
            scope,
            state,
            corruptBackup: existingBackup,
            setCorruptBackup: existingBackup != null,
          );
          await prefs.remove(legacyKey);
          if (prefs.containsKey(legacyBackupKey)) {
            await prefs.remove(legacyBackupKey);
          }
        }
        return state;
      } catch (_) {
        final nextBackup =
            (existingBackup != null && existingBackup.isNotEmpty)
                ? existingBackup
                : raw;
        final state = ThirtyDayChallengeState.initial();
        await _saveToSqlite(
          db,
          scope,
          state,
          corruptBackup: nextBackup,
          setCorruptBackup: true,
        );
        if (prefs.containsKey(legacyKey)) await prefs.remove(legacyKey);
        if (prefs.containsKey(legacyBackupKey)) {
          await prefs.remove(legacyBackupKey);
        }
        return state;
      }
    }

    final raw = prefs.getString(await _scopedKey(username));
    if (raw == null || raw.isEmpty) {
      final state = ThirtyDayChallengeState.initial();
      await _save(prefs, state, username: username);
      return state;
    }

    try {
      return _parseValidatedState(raw);
    } catch (_) {
      final backupKey = await _scopedCorruptBackupKey(username);
      if (!prefs.containsKey(backupKey)) {
        await prefs.setString(backupKey, raw);
      }
      final state = ThirtyDayChallengeState.initial();
      await _save(prefs, state, username: username);
      return state;
    }
  }

  static Future<bool> hasSeenIntro({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(await _scopedIntroKey(username)) ?? false;
  }

  static Future<void> markIntroSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(await _scopedIntroKey(), true);
    await prefs.setBool(await _scopedStartedKey(), true);
    await prefs.setBool(await _scopedPausedKey(), false);
    activityRevision.value++;
  }

  static Future<bool> hasStarted({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(await _scopedStartedKey(username)) ??
        prefs.getBool(await _scopedIntroKey(username)) ??
        false;
  }

  static Future<bool> isPaused({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(await _scopedPausedKey(username)) ?? false;
  }

  static Future<bool> isHabitCenterPromotionDismissed({
    String? username,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(await _scopedHabitCenterPromotionKey(username)) ??
        false;
  }

  static Future<String?> getCorruptStateBackup({String? username}) async {
    final db = await _tryGetDatabase(username: username);
    if (db != null) {
      final scope = await _userScope(username);
      final rows = await db.query(
        'thirty_day_challenges',
        columns: ['corrupt_backup'],
        where: 'user_scope = ?',
        whereArgs: [scope],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final backup = rows.first['corrupt_backup'] as String?;
        if (backup != null && backup.isNotEmpty) {
          return backup;
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(await _scopedCorruptBackupKey(username));
  }

  static Future<void> dismissHabitCenterPromotion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(await _scopedHabitCenterPromotionKey(), true);
  }

  static Future<Map<String, dynamic>?> exportBackup({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    final hasStartedChallenge = await hasStarted(username: username);
    var corruptStateBackup = await getCorruptStateBackup(username: username);
    ThirtyDayChallengeState? state;
    if (!hasStartedChallenge && corruptStateBackup == null) {
      final db = await _tryGetDatabase(username: username);
      var hasPersistedRaw = false;
      if (db != null) {
        final scope = await _userScope(username);
        final rows = await db.query(
          'thirty_day_challenges',
          columns: ['state_json'],
          where: 'user_scope = ?',
          whereArgs: [scope],
          limit: 1,
        );
        hasPersistedRaw =
            rows.isNotEmpty &&
            ((rows.first['state_json'] as String?)?.isNotEmpty ?? false);
      }
      if (!hasPersistedRaw) {
        final raw = prefs.getString(await _scopedKey(username));
        hasPersistedRaw = raw != null && raw.isNotEmpty;
      }
      if (!hasPersistedRaw) return null;
      state = await load(username: username);
      corruptStateBackup = await getCorruptStateBackup(username: username);
      if (corruptStateBackup == null) return null;
    }
    state ??= await load(username: username);
    if (!hasStartedChallenge && corruptStateBackup == null) return null;
    final bundle = <String, dynamic>{
      'state': state.toJson(),
      'intro_seen': await hasSeenIntro(username: username),
      'started': await hasStarted(username: username),
      'paused': await isPaused(username: username),
      'habit_center_promotion_dismissed': await isHabitCenterPromotionDismissed(
        username: username,
      ),
    };
    if (corruptStateBackup != null) {
      bundle['corrupt_state_backup'] = corruptStateBackup;
    }
    return bundle;
  }

  static Future<int> importBackup(
    Map<String, dynamic> bundle, {
    String? username,
  }) async {
    final rawState = bundle['state'];
    if (rawState is! Map) {
      throw const FormatException('thirty_day_challenge.state 必须是对象');
    }
    final stateJson = Map<String, dynamic>.from(rawState);
    final corruptStateBackup = bundle['corrupt_state_backup'];
    if (bundle.containsKey('corrupt_state_backup') &&
        corruptStateBackup is! String) {
      throw const FormatException(
        'thirty_day_challenge.corrupt_state_backup 必须是字符串',
      );
    }
    final rawTasks = stateJson['tasks'];
    if (rawTasks is! List ||
        rawTasks.isEmpty ||
        rawTasks.any((task) => task is! Map)) {
      throw const FormatException('thirty_day_challenge.state.tasks 格式无效');
    }
    final state = ThirtyDayChallengeState.fromJson(stateJson);
    final hasCorruptStateBackup =
        corruptStateBackup is String && corruptStateBackup.isNotEmpty;
    if (state.tasks.length != rawTasks.length ||
        (bundle['started'] == false && !hasCorruptStateBackup)) {
      throw const FormatException('thirty_day_challenge 记录不完整');
    }

    final prefs = await SharedPreferences.getInstance();
    final db = await _tryGetDatabase(username: username);
    if (db != null) {
      final scope = await _userScope(username);
      final hasCorruptBackupKey = bundle.containsKey('corrupt_state_backup');
      final nextBackup = hasCorruptBackupKey &&
              corruptStateBackup is String &&
              corruptStateBackup.isNotEmpty
          ? corruptStateBackup
          : null;
      await _saveToSqlite(
        db,
        scope,
        state,
        corruptBackup: nextBackup,
        setCorruptBackup: hasCorruptBackupKey,
      );
      await prefs.remove(await _scopedKey(username));
      await prefs.remove(await _scopedCorruptBackupKey(username));
    } else {
      await _save(prefs, state, username: username);
      final corruptBackupKey = await _scopedCorruptBackupKey(username);
      // An omitted field preserves target-only recovery data; an explicit empty
      // string clears it.
      if (bundle.containsKey('corrupt_state_backup')) {
        if (corruptStateBackup is String && corruptStateBackup.isNotEmpty) {
          await prefs.setString(corruptBackupKey, corruptStateBackup);
        } else {
          await prefs.remove(corruptBackupKey);
        }
      }
    }
    await prefs.setBool(
      await _scopedIntroKey(username),
      bundle['intro_seen'] != false,
    );
    await prefs.setBool(
      await _scopedStartedKey(username),
      bundle['started'] != false,
    );
    await prefs.setBool(
      await _scopedPausedKey(username),
      bundle['paused'] == true,
    );
    await prefs.setBool(
      await _scopedHabitCenterPromotionKey(username),
      bundle['habit_center_promotion_dismissed'] == true,
    );
    activityRevision.value++;
    return state.tasks.length;
  }

  static Future<void> setPaused(bool paused) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(await _scopedPausedKey(), paused);
    activityRevision.value++;
  }

  /// 放弃当前挑战并清除本地保存的全部任务记录。
  static Future<void> abandonChallenge() async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final scope = await _userScope();
      await db.delete(
        'thirty_day_challenges',
        where: 'user_scope = ?',
        whereArgs: [scope],
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(await _scopedKey());
    await prefs.remove(await _scopedIntroKey());
    await prefs.remove(await _scopedStartedKey());
    await prefs.remove(await _scopedPausedKey());
    await prefs.remove(await _scopedCorruptBackupKey());
    activityRevision.value++;
  }

  static Future<void> save(ThirtyDayChallengeState state) async {
    final prefs = await SharedPreferences.getInstance();
    await _save(prefs, state);
  }

  static Future<void> updatePlanningConfig(
    ThirtyDayChallengeState state, {
    bool? includeInPlanning,
    int? preferredStartMinute,
    bool clearPreferredStartMinute = false,
    int? plannedDurationMinutes,
    bool clearPlannedDurationMinutes = false,
    List<String>? focusTagUuids,
    bool? autoCompleteOnFocus,
  }) async {
    if (includeInPlanning != null) {
      state.includeInPlanning = includeInPlanning;
    }
    if (clearPreferredStartMinute) {
      state.preferredStartMinute = null;
    } else if (preferredStartMinute != null) {
      state.preferredStartMinute = preferredStartMinute;
    }
    if (clearPlannedDurationMinutes) {
      state.plannedDurationMinutes = null;
    } else if (plannedDurationMinutes != null) {
      state.plannedDurationMinutes = plannedDurationMinutes;
    }
    if (focusTagUuids != null) {
      state.focusTagUuids = List<String>.from(focusTagUuids);
    }
    if (autoCompleteOnFocus != null) {
      state.autoCompleteOnFocus = autoCompleteOnFocus;
    }
    await save(state);
    activityRevision.value++;
  }

  /// 用新的自定义内容开启一场挑战，并将其设为当前设备上的活动挑战。
  static Future<ThirtyDayChallengeState> startNewChallenge({
    required String title,
    required Iterable<String> taskTitles,
  }) async {
    final state = ThirtyDayChallengeState.custom(
      title: title,
      taskTitles: taskTitles,
    );
    final prefs = await SharedPreferences.getInstance();
    await _activateChallenge(prefs, state);
    return state;
  }

  /// 开启经典挑战，并保留其类型标记以便后续恢复正确的页面说明。
  static Future<ThirtyDayChallengeState> startBuiltInChallenge() async {
    final state = ThirtyDayChallengeState.initial();
    final prefs = await SharedPreferences.getInstance();
    await _activateChallenge(prefs, state);
    return state;
  }

  static Future<void> _activateChallenge(
    SharedPreferences prefs,
    ThirtyDayChallengeState state,
  ) async {
    await _save(prefs, state);
    await prefs.setBool(await _scopedIntroKey(), true);
    await prefs.setBool(await _scopedStartedKey(), true);
    await prefs.setBool(await _scopedPausedKey(), false);
    activityRevision.value++;
  }

  static Future<void> updateTask(
    ThirtyDayChallengeState state,
    int taskId, {
    String? customTitle,
    String? feeling,
    String? imageBase64,
  }) async {
    final task = _findTask(state, taskId);
    if (task == null) return;

    if (customTitle != null) {
      final trimmed = customTitle.trim();
      task.customTitle = trimmed.isEmpty || trimmed == task.originalTitle
          ? null
          : trimmed;
    }
    if (feeling != null) {
      task.feeling = feeling.trim();
      task.feelingUpdatedAt = DateTime.now();
    }
    if (imageBase64 != null) {
      final trimmed = imageBase64.trim();
      task.imageBase64 = trimmed.isEmpty ? null : trimmed;
      task.imageUpdatedAt = trimmed.isEmpty ? null : DateTime.now();
    }
    await save(state);
    activityRevision.value++;
  }

  static Future<void> setCompleted(
    ThirtyDayChallengeState state,
    int taskId,
    bool completed, {
    DateTime? completedAt,
  }) async {
    final task = _findTask(state, taskId);
    if (task == null) return;

    task.isCompleted = completed;
    task.completedAt = completed ? (completedAt ?? DateTime.now()) : null;
    await save(state);
    activityRevision.value++;
  }

  /// 重新开始这一轮挑战，但保留用户调整过的任务、感受和图片记录。
  static Future<void> resetProgress(ThirtyDayChallengeState state) async {
    for (final task in state.tasks) {
      task.isCompleted = false;
      task.completedAt = null;
    }
    await save(state);
    activityRevision.value++;
  }

  static Future<String> _scopedKey([String? username]) async {
    final scope = username ?? await UserSessionStorage.getCurrentUsername();
    return StorageKeyScope.scoped(_storageKey, scope);
  }

  static Future<String> _scopedIntroKey([String? username]) async {
    return '${await _scopedKey(username)}_intro_seen';
  }

  static Future<String> _scopedStartedKey([String? username]) async {
    return '${await _scopedKey(username)}_started';
  }

  static Future<String> _scopedPausedKey([String? username]) async {
    return '${await _scopedKey(username)}_paused';
  }

  static Future<String> _scopedHabitCenterPromotionKey([
    String? username,
  ]) async {
    return '${await _scopedKey(username)}_habit_center_promotion_dismissed';
  }

  static Future<String> _scopedCorruptBackupKey([String? username]) async {
    return '${await _scopedKey(username)}$_corruptBackupSuffix';
  }

  static Future<void> _saveToSqlite(
    Database db,
    String scope,
    ThirtyDayChallengeState state, {
    String? corruptBackup,
    bool setCorruptBackup = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stateJson = jsonEncode(state.toJson());
    if (setCorruptBackup) {
      await db.insert(
        'thirty_day_challenges',
        {
          'user_scope': scope,
          'state_json': stateJson,
          'corrupt_backup': corruptBackup,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.rawInsert(
        '''
        INSERT INTO thirty_day_challenges (user_scope, state_json, corrupt_backup, updated_at)
        VALUES (?, ?, NULL, ?)
        ON CONFLICT(user_scope) DO UPDATE SET
          state_json = excluded.state_json,
          updated_at = excluded.updated_at
        ''',
        [scope, stateJson, now],
      );
    }
  }

  static Future<void> _save(
    SharedPreferences prefs,
    ThirtyDayChallengeState state, {
    String? username,
  }) async {
    final db = await _tryGetDatabase(username: username);
    if (db != null) {
      final scope = await _userScope(username);
      await _saveToSqlite(db, scope, state);
      final legacyKey = await _scopedKey(username);
      if (prefs.containsKey(legacyKey)) {
        await prefs.remove(legacyKey);
      }
      return;
    }
    await prefs.setString(
      await _scopedKey(username),
      jsonEncode(state.toJson()),
    );
  }

  static ThirtyDayChallengeTask? _findTask(
    ThirtyDayChallengeState state,
    int taskId,
  ) {
    for (final task in state.tasks) {
      if (task.id == taskId) return task;
    }
    return null;
  }
}
