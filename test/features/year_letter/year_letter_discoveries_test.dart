import 'package:countdown_todo/features/habits/models/habit_goal.dart';
import 'package:countdown_todo/features/habits/models/habit_goal_rule.dart';
import 'package:countdown_todo/features/habits/models/habit_progress.dart';
import 'package:countdown_todo/features/year_letter/year_letter.dart';
import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final builder = YearLetterBuilder(2026, DateTime(2026, 12, 26, 15));
  // Mondays, spaced by calendar weeks, including daylight-saving changes.
  DateTime day(int i, {int offset = 0, int hour = 9, int minute = 0}) =>
      DateTime(2026, 1, 5 + 7 * i + offset, hour, minute);
  TodoItem task(String id, DateTime done, {bool old = false}) => TodoItem(
    id: id,
    title: '私人原文$id',
    isDone: true,
    completedAt: done.millisecondsSinceEpoch,
    createdAt: DateTime(
      done.year,
      done.month,
      done.day - (old ? 2 : 0),
    ).millisecondsSinceEpoch,
  );
  PomodoroRecord focus(
    String id,
    DateTime at, {
    int minutes = 10,
    String? todo,
    bool tag = false,
  }) => PomodoroRecord(
    uuid: id,
    startTime: at.millisecondsSinceEpoch,
    endTime: at.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
    todoUuid: todo,
    tagUuids: tag ? ['tag'] : [],
    actualDuration: minutes * 60,
    plannedDuration: minutes * 60,
  );
  LetterStory? get(YearLetter letter, LetterKind kind) =>
      letter.candidates.where((s) => s.kind == kind).firstOrNull;

  test('first vs last and clusters count days, excluding batch, recurring and sensitive items', () {
    final todos = [
      for (var i = 0; i < 16; i++) ...[
        task('old$i', day(i), old: true),
        task('next$i', day(i, minute: 4)),
        task('end$i', day(i, hour: 20)),
        task('secret$i', day(i, hour: 21), old: true)..title = '取件码 123456',
        task('series$i', day(i, hour: 22), old: true)
          ..recurrenceSeriesId = 'series',
      ],
      task('batch1', day(17)),
      task('batch2', day(17)),
      task('batch3', day(17, hour: 17)),
    ];
    final letter = builder.build(todos: [...todos.reversed, ...todos]);
    final open = get(letter, LetterKind.bookends)!;
    expect(open.evidence!.first.total, 16);
    expect(open.evidence!.first.hits, 16);
    expect(open.evidence!.second!.hits, 0);
    expect(get(letter, LetterKind.clusters)!.evidence!.first.hits, 16);
    expect(open.quote, isNot(contains('私人')));
    expect(
      letter.select({open.id}).map((s) => s.kind),
      isNot(contains(LetterKind.bookends)),
    );
    expect(
      letter.select({}).map((s) => s.kind),
      isNot(contains(LetterKind.focus)),
    );
  });

  test(
    'observations need spread, repeated direction and a meaningful difference',
    () {
      List<TodoItem> mixed(
        int n,
        bool Function(int) first,
        bool Function(int) last,
      ) => [
        for (var i = 0; i < n; i++) ...[
          task('f$i', day(i, hour: i.isEven ? 8 : 11), old: first(i)),
          task('l$i', day(i, hour: 16), old: last(i)),
        ],
      ];
      for (final todos in [
        mixed(7, (_) => true, (_) => false),
        mixed(20, (i) => i % 2 == 0, (i) => i % 2 == 0 || i % 10 == 1),
        mixed(20, (i) => i < 10, (i) => i == 11),
        [
          for (var i = 1; i <= 12; i++) ...[
            task('a$i', DateTime(2026, 1, i, 8), old: true),
            task('b$i', DateTime(2026, 1, i, 17)),
          ],
        ],
      ]) {
        expect(
          builder
              .build(todos: todos)
              .candidates
              .where((s) => s.evidence != null),
          isEmpty,
        );
      }
      expect(
        builder
            .build(
              todos: [
                for (var i = 0; i < 20; i++)
                  task('d$i', DateTime(2026, 12, 26, 10, i)),
              ],
            )
            .candidates
            .where((s) => s.evidence != null),
        isEmpty,
      );
    },
  );

  test('a concentrated burst is not a year-long pattern even across a long observation window', () {
    final year = builder.build(
      todos: [
        for (final d in [5, 12, 19, 20, 21, 22, 23, 24, 26, 33]) ...[
          task('a$d', DateTime(2026, 1, d, 9), old: d >= 19 && d <= 24),
          task('b$d', DateTime(2026, 1, d, 14)),
        ],
      ],
    );
    expect(get(year, LetterKind.bookends), isNull);
  });

  test('recurring-only accounts get a private time pattern without reusing a hidden series', () {
    final year = builder.build(
      todos: [
        for (var i = 0; i < 15; i++)
          task('run$i', day(i))..recurrenceSeriesId = 'run',
      ],
    );
    final card = year.select({}).singleWhere((s) => s.evidence != null);
    expect(card.kind, LetterKind.ritual);
    expect(card.evidence!.first.total, 15);
    expect(card.quote, isNot(contains('私人')));
    expect(
      year.select({'series:run'}).expand((s) => s.sources),
      isNot(contains('series:run')),
    );
  });

  test('focus encore uses a full hour, actual length and non-overlapping first sessions', () {
    final list = [
      for (var i = 0; i < 12; i++) ...[
        focus('s$i', day(i)),
        focus('s2$i', day(i, hour: 10, minute: 10)),
        focus('l$i', day(i, offset: 1), minutes: 25),
        focus('l2$i', day(i, offset: 1, hour: 10, minute: 26)),
      ],
      focus('late', day(20, hour: 23)),
      focus('overlap', day(21)),
      focus('within', day(21, minute: 2)),
      focus('partial', day(22))..status = PomodoroRecordStatus.interrupted,
    ];
    final result = get(
      builder.build(records: [...list, ...list]),
      LetterKind.encore,
    )!.evidence!;
    expect(result.first.total, 12);
    expect(result.first.hits, 12);
    expect(result.second!.total, 12);
    expect(result.second!.hits, 0);
    expect(result.differenceLabel, '100 个百分点');
  });

  test('handoff looks at the same days and excludes direct links', () {
    final records = [
      for (var i = 0; i < 12; i++) focus('s$i', day(i), todo: 't$i'),
    ];
    final linked = [
      for (var i = 0; i < 12; i++) task('t$i', day(i, minute: 12)),
    ];
    expect(
      get(builder.build(todos: linked, records: records), LetterKind.handoff),
      isNull,
    );
    final memory = get(
      builder.build(
        todos: [
          ...linked,
          for (var i = 0; i < 12; i++) ...[
            task('a$i', day(i, minute: 39)),
            task('b$i', day(i, minute: 40)),
          ],
        ],
        records: records,
      ),
      LetterKind.handoff,
    )!;
    expect(memory.evidence!.first.hits, 0);
    expect(memory.evidence!.second!.hits, 12);
    expect(memory.evidence!.second!.total, 12);
    expect(memory.back.body, contains('一次也没有'));
  });

  test('tag affinity normalizes by active days with duplicate sessions, no title in quote', () {
    final records = [
      for (var i = 0; i < 12; i++) ...[
        focus('w$i', day(i, offset: 5), tag: true),
        focus('w2$i', day(i, offset: 5, hour: 13), tag: true),
        focus('m$i', day(i), tag: i.isEven),
        focus('t$i', day(i, offset: 1)),
      ],
    ];
    final tag = PomodoroTag(uuid: 'tag', name: '私下练吉他');
    YearLetter run() => builder.build(records: records, tags: [tag]);
    final s = get(run(), LetterKind.weekend)!;
    expect(s.evidence!.first.hits, 12);
    expect(s.evidence!.second!.total, 24);
    expect(s.evidence!.second!.percent, '25%');
    expect(s.quote, isNot(contains(tag.name)));
    expect(
      run().select({'tag:tag'}).map((c) => c.kind),
      isNot(contains(s.kind)),
    );
    tag.name = '复诊';
    expect(get(run(), LetterKind.weekend), isNull);
  });

  test('clock changes compare disjoint early and late active days and avoid duplicate ritual', () {
    final list = [
      for (var i = 0; i < 21; i++) focus('s$i', day(i, hour: i < 10 ? 9 : 20)),
    ];
    final year = builder.build(records: list.reversed.toList());
    final e = get(year, LetterKind.shift)!.evidence!;
    expect(e.first.hits, 10);
    expect(e.second!.hits, 0);
    expect(e.first.dates.last.isBefore(e.second!.dates.first), isTrue);
    expect(get(year, LetterKind.ritual), isNull);
    final times = builder.build(
      logs: [
        for (var i = 0; i < 12; i++)
          TimeLogItem(
            id: 'l$i',
            title: '写生',
            startTime: day(i).millisecondsSinceEpoch,
            endTime: day(i, minute: 45).millisecondsSinceEpoch,
          ),
      ],
    );
    expect(get(times, LetterKind.ritual)!.evidence!.first.total, 12);
  });

  test('countdowns use the earliest lead for each distinct past target', () {
    final year = builder.build(
      countdowns: [
        for (var i = 8; i < 24; i++)
          for (final n in [2, i < 16 ? 4 : 35])
            CountdownItem(
              id: 'd$i-$n',
              title: '演出',
              targetDate: day(i),
              createdAt: day(i, offset: -n).millisecondsSinceEpoch,
            ),
      ],
    );
    final e = get(year, LetterKind.anticipation)!.evidence!;
    expect(e.first.total, 8);
    expect(e.second!.hits, 8);
    expect(e.first.hits, 0);
  });

  final a = HabitGoal(uuid: 'a', name: '读书');
  final b = HabitGoal(uuid: 'b', name: '散步');
  List<HabitDayProgress> series(HabitGoal h, {int count = 42, int cycle = 3}) =>
      [
        for (int i = 0; i < count; i++)
          _progress(h, DateTime(2026, 1, 5 + i), i % cycle != 1),
      ];
  test('paired manual habits use common eligible weeks, same boundary, no auto-tracking', () {
    YearLetter pair({int boundary = 0, bool auto = false}) => builder.build(
      habits: {a: series(a), b: series(b)},
      rules: {
        'a': [HabitGoalRuleRevision(habitUuid: 'a', uuid: 'ra')],
        'b': [
          HabitGoalRuleRevision(
            habitUuid: 'b',
            uuid: 'rb',
            dayBoundaryMinute: boundary,
            reminderPolicy: HabitReminderPolicy(
              focusTagUuids: auto ? ['tag'] : [],
            ),
          ),
        ],
      },
    );
    final memory = get(pair(), LetterKind.companions)!;
    expect(memory.evidence!.first.hits, 28);
    expect(memory.evidence!.second!.hits, 0);
    expect(memory.quote, isNot(contains('读书')));
    expect(memory.quote, isNot(contains('散步')));
    expect(get(pair(boundary: 240), LetterKind.companions), isNull);
    expect(get(pair(auto: true), LetterKind.companions), isNull);
    expect(
      pair().select({'habit:a'}).map((s) => s.kind),
      isNot(contains(LetterKind.companions)),
    );
  });

  test('rebound needs three consecutive eligible dates with a stable rule', () {
    final days = series(a, count: 36);
    final rules = [HabitGoalRuleRevision(uuid: 'ra', habitUuid: 'a')];
    LetterStory? run() => get(
      builder.build(habits: {a: days}, rules: {'a': rules}),
      LetterKind.rebound,
    );
    expect(run()!.evidence!.first.hits, 12);
    rules.add(
      HabitGoalRuleRevision(
        uuid: 'rb',
        habitUuid: 'a',
        effectiveFromDate: '2026-01-19',
      ),
    );
    expect(run(), isNull);
    rules.removeLast();
    days.removeAt(4);
    expect(run(), isNull);
  });
}

HabitDayProgress _progress(HabitGoal goal, DateTime date, bool met) =>
    HabitDayProgress(
      habit: goal,
      logicalDate: date,
      status: met ? HabitDayStatus.met : HabitDayStatus.missed,
      progress: HabitProgress(
        period: date,
        currentValue: met ? 1 : 0,
        targetValue: 1,
        completionRatio: met ? 1 : 0,
        hasRecord: met,
        goalMet: met,
        isPlanned: true,
        isFinished: true,
      ),
    );
