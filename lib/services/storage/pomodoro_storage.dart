import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../models.dart';
import '../../utils/json_value_parser.dart';
import '../database_helper.dart';

typedef TimeLogMigrationSaver = Future<void> Function(
  String username,
  List<TimeLogItem> items, {
  bool sync,
});

class PomodoroStorage {
  const PomodoroStorage._();

  static const String _timeLogsKey = "user_time_logs";

  static Future<void> savePomodoroTags(
    String username,
    List<Map<String, dynamic>> tags,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("pomodoro_tags_$username", jsonEncode(tags));
  }

  static Future<void> saveTimeLogs(
    String username,
    List<TimeLogItem> items, {
    bool sync = true,
    required void Function(String username) requestSync,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final Map<String, TimeLogItem> dedupeMap = {};

    for (var item in items) {
      final existing = dedupeMap[item.id];
      if (existing == null ||
          item.version > existing.version ||
          (item.version == existing.version &&
              item.updatedAt > existing.updatedAt)) {
        dedupeMap[item.id] = item;
      }
    }

    final result = dedupeMap.values.toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));

    final batch = db.batch();
    for (final item in result) {
      batch.insert('time_logs', {
        'uuid': item.id,
        'title': item.title,
        'tag_uuids': jsonEncode(item.tagUuids),
        'start_time': item.startTime,
        'end_time': item.endTime,
        'remark': item.remark,
        'is_deleted': item.isDeleted ? 1 : 0,
        'version': item.version,
        'updated_at': item.updatedAt,
        'created_at': item.createdAt,
        'device_id': item.deviceId ?? '',
        'team_uuid': item.teamUuid ?? '',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (result.isNotEmpty) {
      await batch.commit(noResult: true);
    }

    final scopedTimeLogsKey = "${_timeLogsKey}_$username";
    if (prefs.containsKey(scopedTimeLogsKey)) {
      await prefs.remove(scopedTimeLogsKey);
    }
    if (prefs.containsKey(_timeLogsKey)) {
      await prefs.remove(_timeLogsKey);
    }

    if (sync) requestSync(username);
  }

  static Future<void> _ensureTimeLogsMigrated(
    String username,
    SharedPreferences prefs,
    Database db, {
    required TimeLogMigrationSaver saveMigratedTimeLogs,
  }) async {
    final String migrationKey = "migrated_timelogs_$username";
    final bool migrated = prefs.getBool(migrationKey) ?? false;
    final scopedLegacyKey = "${_timeLogsKey}_$username";

    if (!migrated) {
      List<String> legacyJsonList = prefs.getStringList(scopedLegacyKey) ?? [];
      if (legacyJsonList.isEmpty && username.isNotEmpty) {
        legacyJsonList = prefs.getStringList(_timeLogsKey) ?? [];
      }

      if (legacyJsonList.isNotEmpty) {
        final legacyItems = <TimeLogItem>[];
        for (var e in legacyJsonList) {
          try {
            legacyItems.add(TimeLogItem.fromJson(jsonDecode(e)));
          } catch (_) {}
        }
        await saveMigratedTimeLogs(username, legacyItems, sync: false);
        if (prefs.containsKey(scopedLegacyKey)) {
          await prefs.remove(scopedLegacyKey);
        }
        if (prefs.containsKey(_timeLogsKey)) {
          await prefs.remove(_timeLogsKey);
        }
      }
      await prefs.setBool(migrationKey, true);
    } else if (prefs.containsKey(scopedLegacyKey)) {
      final existingRows = await db.rawQuery('SELECT 1 FROM time_logs LIMIT 1');
      final hasSqlRows = existingRows.isNotEmpty;
      final legacyJsonList = prefs.getStringList(scopedLegacyKey) ?? [];
      if (!hasSqlRows && legacyJsonList.isNotEmpty) {
        final legacyItems = <TimeLogItem>[];
        for (final e in legacyJsonList) {
          try {
            legacyItems.add(TimeLogItem.fromJson(jsonDecode(e)));
          } catch (_) {}
        }
        if (legacyItems.isNotEmpty) {
          await saveMigratedTimeLogs(username, legacyItems, sync: false);
        }
      }
    }
  }

  static Future<bool> deleteTimeLog(
    String username,
    String uuid, {
    bool sync = true,
    required void Function(String username) requestSync,
    required TimeLogMigrationSaver saveMigratedTimeLogs,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final db = await DatabaseHelper.instance.databaseForUser(username);
    await _ensureTimeLogsMigrated(
      username,
      prefs,
      db,
      saveMigratedTimeLogs: saveMigratedTimeLogs,
    );

    final rows = await db.query(
      'time_logs',
      columns: ['uuid', 'version', 'is_deleted'],
      where: 'uuid = ? AND (is_deleted = 0 OR is_deleted IS NULL)',
      whereArgs: [uuid],
      limit: 1,
    );
    if (rows.isEmpty) return false;

    final currentVersion = _parseNullableInt(rows.first['version']) ?? 1;
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = await db.update(
      'time_logs',
      {'is_deleted': 1, 'version': currentVersion + 1, 'updated_at': now},
      where: 'uuid = ? AND (is_deleted = 0 OR is_deleted IS NULL)',
      whereArgs: [uuid],
    );
    if (updated == 0) return false;

    if (sync) requestSync(username);
    return true;
  }

  static Future<List<TimeLogItem>> getTimeLogs(
    String username, {
    int? limit,
    DateTime? from,
    DateTime? to,
    required TimeLogMigrationSaver saveMigratedTimeLogs,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final dbHelper = DatabaseHelper.instance;

    try {
      final db = await dbHelper.databaseForUser(username);
      await _ensureTimeLogsMigrated(
        username,
        prefs,
        db,
        saveMigratedTimeLogs: saveMigratedTimeLogs,
      );
      final timeConditions = <String>[];
      final timeArgs = <Object?>[];
      if (from != null) {
        timeConditions.add('start_time >= ?');
        timeArgs.add(from.millisecondsSinceEpoch);
      }
      if (to != null) {
        timeConditions.add('start_time < ?');
        timeArgs.add(to.millisecondsSinceEpoch);
      }
      final where = <String>[];
      final whereArgs = <Object?>[];
      if (timeConditions.isEmpty) {
        where.add('is_deleted = 0');
      } else {
        final timeRange = timeConditions.join(' AND ');
        where.add(
          '((is_deleted = 0 AND ($timeRange)) OR '
          '(is_deleted IS NULL AND ($timeRange)))',
        );
        whereArgs
          ..addAll(timeArgs)
          ..addAll(timeArgs);
      }
      final List<Map<String, dynamic>> maps = await db.query(
        'time_logs',
        where: where.join(' AND '),
        whereArgs: whereArgs,
        orderBy: 'start_time DESC',
        limit: limit,
      );

      return maps.map(_timeLogFromDbMap).toList();
    } catch (e) {
      //       debugPrint("⚠️ TimeLogs SQL 异常: $e");
      final list = prefs.getStringList("${_timeLogsKey}_$username") ?? [];
      final items = list
          .map((e) => TimeLogItem.fromJson(jsonDecode(e)))
          .toList();
      if (from == null && to == null) return items;
      final fromMs = from?.millisecondsSinceEpoch;
      final toMs = to?.millisecondsSinceEpoch;
      final filtered =
          items
              .where(
                (item) =>
                    !item.isDeleted &&
                    (fromMs == null || item.startTime >= fromMs) &&
                    (toMs == null || item.startTime < toMs),
              )
              .toList()
            ..sort((a, b) => b.startTime.compareTo(a.startTime));
      if (limit != null && limit >= 0 && filtered.length > limit) {
        return filtered.take(limit).toList();
      }
      return filtered;
    }
  }

  static TimeLogItem _timeLogFromDbMap(Map<String, dynamic> m) {
    return TimeLogItem(
      id: (m['uuid'] ?? m['id'])?.toString(),
      title: (m['task_name'] ?? m['title'] ?? '').toString(),
      tagUuids: _decodeStringList(m['tag_uuids']),
      startTime: _parseNullableInt(m['start_time']) ?? 0,
      endTime: _parseNullableInt(m['end_time']) ?? 0,
      remark: (m['notes'] ?? m['remark'])?.toString(),
      version: _parseNullableInt(m['version']) ?? 1,
      updatedAt:
          _parseNullableInt(m['updated_at']) ??
          DateTime.now().millisecondsSinceEpoch,
      createdAt:
          _parseNullableInt(m['created_at']) ??
          DateTime.now().millisecondsSinceEpoch,
      isDeleted: (m['is_deleted'] == 1),
      deviceId: _emptyToNull(m['device_id']),
      teamUuid: _emptyToNull(m['team_uuid']),
    );
  }

  static List<String> _decodeStringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    if (value is String && value.isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }
    return <String>[];
  }

  static int? _parseNullableInt(dynamic raw) {
    return JsonValueParser.toNullableInt(raw);
  }

  static String? _emptyToNull(dynamic value) {
    final text = value?.toString();
    if (text == null || text.isEmpty || text == 'null') return null;
    return text;
  }
}
