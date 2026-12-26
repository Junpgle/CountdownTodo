import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../models.dart';
import '../../services/course_service.dart';
import '../../services/database_helper.dart';
import '../../services/pomodoro_service.dart';
import '../../services/storage/storage_key_scope.dart';
import '../../services/timeline_service.dart';
import '../../storage_service.dart';
import '../../utils/calendar_date_math.dart';
import '../thirty_day_challenge/repositories/thirty_day_challenge_repository.dart';
import 'year_letter.dart';

class YearLetterRepository {
  final String username;
  final int year;
  const YearLetterRepository(this.username, this.year);

  String get _hiddenKey =>
      StorageKeyScope.scoped('year_letter_hidden_$year', username);

  Future<Set<String>> hidden() async =>
      (await SharedPreferences.getInstance())
          .getStringList(_hiddenKey)
          ?.toSet() ??
      {};

  Future<void> saveHidden(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = ids.isEmpty
        ? await prefs.remove(_hiddenKey)
        : await prefs.setStringList(_hiddenKey, ids.toList());
    if (!saved) throw StateError('无法保存隐藏设置');
  }

  static int? season(DateTime now) {
    final local = now.toLocal();
    if (local.month == 12 && local.day >= 26) return local.year;
    if (local.month == 1 && local.day <= 10) return local.year - 1;
    return null;
  }

  static const _personal = "is_deleted=0 AND COALESCE(team_uuid,'')=''";
  // Deliberately require the stored completed_at before TodoItem.fromJson
  // can synthesize one from a legacy updated_at.
  static const _done =
      '$_personal AND has_conflict IS NOT 1 AND is_completed=1 '
      'AND is_skipped IS NOT 1 AND created_at>0 AND completed_at>=? AND completed_at<?';
  static const _past =
      '$_personal AND has_conflict IS NOT 1 AND created_at>0 '
      'AND created_at<target_time AND target_time>=? AND target_time<?';
  static const _focus =
      'p.is_deleted=0 AND p.has_conflict IS NOT 1 '
      'AND p.start_time>=? AND p.end_time<=? AND p.end_time>p.start_time AND p.actual_duration>0 '
      "AND (COALESCE(p.todo_uuid,'')='' OR EXISTS (SELECT 1 FROM todos t "
      "WHERE t.uuid=p.todo_uuid AND t.is_deleted=0 AND COALESCE(t.team_uuid,'')=''))";

  /// Sample a few records on Home. An EXISTS check alone would also invite
  /// people whose only completed items are pickup codes or excluded titles.
  Future<String?> invitation(DateTime now) async {
    if (year > now.year || (await hidden()).isNotEmpty) return null;
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final range = YearLetterBuilder(year, now);
    final bounds = [range.fromMs, range.untilMs];
    final cutoff = year == now.year ? range.today : range.end;
    const dateHint = '还记得你曾经倒数过的那一天吗？';
    const todoHint = '有一件你打过勾的小事，想再看一眼吗？';
    const generalHint = '这一年，有些片段值得再看一遍。';
    final dates = await db.query(
      'countdowns',
      columns: ['uuid', 'title', 'target_time', 'created_at'],
      where: _past,
      whereArgs: [range.fromMs, cutoff.millisecondsSinceEpoch],
      limit: 3,
    );
    if (range
        .build(countdowns: dates.map(CountdownItem.fromJson).toList())
        .usedCountdown) {
      return dateHint;
    }

    final todos = await db.query(
      'todos',
      columns: [
        'uuid',
        'content',
        'created_at',
        'completed_at',
        'is_completed',
        'recurrence',
        'recurrence_series_id',
      ],
      where: _done,
      whereArgs: bounds,
      limit: 3,
    );
    final sample = range.build(todos: todos.map(TodoItem.fromJson).toList());
    if (sample.candidates.any((s) => s.kind == LetterKind.todo)) {
      return todoHint;
    }

    final rows = await db.rawQuery(
      '''
      SELECT CASE
        WHEN EXISTS(SELECT 1 FROM journal_entries WHERE is_deleted=0 AND occurred_at>=? AND occurred_at<?)
          OR EXISTS(SELECT 1 FROM pomodoro_records p WHERE $_focus
                    AND COALESCE(p.todo_uuid,'')='' AND p.actual_duration*1000<=p.end_time-p.start_time+1000)
          THEN 1
        WHEN EXISTS(SELECT 1 FROM pomodoro_records p WHERE $_focus)
          OR EXISTS(SELECT 1 FROM time_logs WHERE $_personal AND start_time>=? AND end_time<=? AND end_time>start_time)
          OR EXISTS(SELECT 1 FROM courses WHERE $_personal AND date>=? AND date<?)
          OR EXISTS(SELECT 1 FROM habit_checkins WHERE is_deleted=0 AND occurred_at>=? AND occurred_at<? AND source NOT IN ('skip','freeze'))
          THEN 2 ELSE 0 END AS reason
    ''',
      [
        ...bounds,
        ...bounds,
        ...bounds,
        ...bounds,
        AppTimeFormats.date(range.start),
        AppTimeFormats.date(cutoff),
        ...bounds,
      ],
    );
    final reason = rows.single['reason'];
    if (reason == 1) return generalHint;
    if (reason == 0 &&
        dates.isEmpty &&
        todos.isEmpty &&
        !await ThirtyDayChallengeRepository.hasStarted(username: username)) {
      return null;
    }
    // Only ambiguous cases need the full validation, e.g. a check-in may
    // be below its goal, or a recurring task may be managed by a habit.
    final selected = (await load(asOf: now)).select({});
    return switch (selected.firstOrNull?.kind) {
      null => null,
      LetterKind.countdown => dateHint,
      LetterKind.todo => todoHint,
      LetterKind.challenge => '还记得这一年给自己出的挑战吗？',
      _ => generalHint,
    };
  }

  Future<T?> _optional<T>(String type, Future<T> Function() load) async {
    try {
      return await load();
    } catch (error) {
      debugPrint('年终来信跳过 $type (${error.runtimeType})');
      return null;
    }
  }

  Future<YearLetter> load({DateTime? asOf}) async {
    final range = YearLetterBuilder(year, asOf ?? DateTime.now());
    if (year > range.now.year) return range.build();
    final active = await StorageService.getCurrentUsername();
    if (active != null && active.isNotEmpty && active != username) {
      throw StateError('账户已切换');
    }
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final until = CalendarDateMath.addDays(range.lastDay, 1);
    final bounds = [range.fromMs, range.untilMs];
    final (
      todos,
      countdowns,
      sessions,
      tags,
      logs,
      courses,
      history,
      challenge,
      journal,
    ) = await (
      _optional('待办', () async {
        final rows = await db.query(
          'todos',
          columns: [
            'uuid',
            'content',
            'is_completed',
            'completed_at',
            'created_at',
            'recurrence',
            'recurrence_series_id',
          ],
          where: _done,
          whereArgs: bounds,
        );
        return rows.map((row) {
          final todo = TodoItem.fromJson(row);
          // Preserve the stored ID even for legacy non-UUID rows. Import
          // normalization would otherwise break links and local hiding.
          todo.id = row['uuid'] as String;
          return todo;
        }).toList();
      }),
      _optional('倒数日', () async {
        final rows = await db.query(
          'countdowns',
          columns: [
            'uuid',
            'title',
            'target_time',
            'created_at',
            'is_completed',
          ],
          where:
              '$_personal AND has_conflict IS NOT 1 AND created_at>0 AND target_time>=? AND target_time<?',
          whereArgs: [range.fromMs, DateTime(year + 2).millisecondsSinceEpoch],
        );
        return rows.map((row) {
          final item = CountdownItem.fromJson(row);
          item.id = row['uuid'] as String;
          return item;
        }).toList();
      }),
      _optional('专注', () async {
        final rows = await db.rawQuery(
          'SELECT p.uuid,p.todo_uuid,p.tag_uuids,p.start_time,p.end_time,'
          'p.actual_duration,p.status FROM pomodoro_records p WHERE $_focus',
          bounds,
        );
        return rows.map(PomodoroRecord.fromJson).toList();
      }),
      _optional('标签', () async {
        final rows = await db.query(
          'pomodoro_tags',
          columns: ['uuid', 'name'],
          where: 'is_deleted=0 AND has_conflict IS NOT 1',
        );
        return rows.map(PomodoroTag.fromJson).toList();
      }),
      _optional(
        '时间日志',
        () =>
            StorageService.getTimeLogs(username, from: range.start, to: until),
      ),
      _optional(
        '课表',
        () => CourseService.getCoursesForDateRange(
          username,
          from: range.start,
          to: until,
        ),
      ),
      _optional('习惯', () async {
        if (active != username) return null;
        return TimelineService.instance.loadHabitHistory(
          start: range.start,
          end: until,
          now: range.now,
        );
      }),
      _optional('挑战', () async {
        if (!await ThirtyDayChallengeRepository.hasStarted(
          username: username,
        )) {
          return null;
        }
        return ThirtyDayChallengeRepository.load(username: username);
      }),
      _optional('日记日期', () => _datesOnly(db, bounds)),
    ).wait;
    if (active != await StorageService.getCurrentUsername()) {
      throw StateError('账户已切换');
    }
    return range.build(
      todos: todos ?? const [],
      countdowns: countdowns ?? const [],
      records: sessions ?? const [],
      tags: tags ?? const [],
      logs: logs ?? const [],
      courses: courses ?? const [],
      habits: history?.progress ?? const {},
      rules: history?.rules ?? const {},
      challenge: challenge,
      journal: journal ?? const [],
    );
  }

  Future<List<JournalMoment>> _datesOnly(Database db, List<int> bounds) async {
    final rows = await db.query(
      'journal_entries',
      columns: ['uuid', 'occurred_at'],
      where: 'is_deleted=0 AND occurred_at>=? AND occurred_at<?',
      whereArgs: bounds,
      orderBy: 'occurred_at ASC',
    );
    return [
      for (final row in rows)
        (
          id: row['uuid'] as String,
          date: DateTime.fromMillisecondsSinceEpoch(row['occurred_at'] as int),
        ),
    ];
  }

  // Only called after the reader opts in and chooses a specific entry.
  Future<String?> readJournalMoment(JournalMoment moment) async {
    if (moment.date.year != year ||
        await StorageService.getCurrentUsername() != username) {
      return null;
    }
    final db = await DatabaseHelper.instance.databaseForUser(username);
    final rows = await db.query(
      'journal_entries',
      columns: ['content'],
      where: 'uuid=? AND occurred_at=? AND is_deleted=0',
      whereArgs: [moment.id, moment.date.millisecondsSinceEpoch],
      limit: 1,
    );
    if (await StorageService.getCurrentUsername() != username) return null;
    return rows.firstOrNull?['content'] as String?;
  }
}
