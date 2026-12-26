import 'package:countdown_todo/features/habits/models/habit_goal.dart';
import 'package:countdown_todo/features/habits/models/habit_goal_rule.dart';
import 'package:countdown_todo/features/habits/models/habit_progress.dart';
import 'package:countdown_todo/features/thirty_day_challenge/models/thirty_day_challenge.dart';
import 'package:countdown_todo/features/year_letter/year_letter.dart';
import 'package:countdown_todo/features/year_letter/year_letter_repository.dart';
import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/services/pomodoro_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 26, 12);
  final builder = YearLetterBuilder(2026, now);
  final created = DateTime(2026, 3, 10).millisecondsSinceEpoch;
  final finish = DateTime(2026, 6, 18, 21, 16).millisecondsSinceEpoch;
  TodoItem todo(String id, {String title = '一件小事'}) => TodoItem(
    id: id,
    title: title,
    isDone: true,
    createdAt: created,
    completedAt: finish,
    updatedAt: now.millisecondsSinceEpoch,
  );
  CountdownItem date(int year) => CountdownItem(
    id: 'event-$year',
    title: '约定',
    targetDate: DateTime(year, 6, 18),
    createdAt: created,
  );
  PomodoroRecord session(
    String id,
    DateTime when, {
    String? todoId,
    int seconds = 600,
  }) => PomodoroRecord(
    uuid: id,
    tagUuids: ['tag'],
    todoUuid: todoId,
    startTime: when.millisecondsSinceEpoch,
    actualDuration: seconds,
    endTime: when.millisecondsSinceEpoch + seconds * 1000,
    plannedDuration: 2700,
  );
  test('uses the year being closed in January and suppresses off-season invitations', () {
    expect(YearLetterRepository.season(DateTime(2026, 12, 25, 23, 59)), isNull);
    expect(YearLetterRepository.season(DateTime(2026, 12, 26)), 2026);
    expect(YearLetterRepository.season(DateTime(2026, 12, 31, 23, 59)), 2026);
    expect(YearLetterRepository.season(DateTime(2027, 1, 1)), 2026);
    expect(YearLetterRepository.season(DateTime(2027, 1, 10, 23, 59)), 2026);
    expect(YearLetterRepository.season(DateTime(2027, 1, 11)), isNull);
    expect(YearLetterRepository.season(DateTime(2027, 2)), isNull);
  });
  test('no content for empty, skipped, deleted, team, sensitive, conflicting or future-only sources', () {
    expect(builder.build().select({}), isEmpty);
    final result = builder.build(
      todos: [
        todo('1')..isSkipped = true,
        todo('2')..isDeleted = true,
        todo('3')..hasConflict = true,
        todo('4')..teamUuid = 'team',
        todo('5', title: '取件码 234'),
        todo('6', title: '找 138 0000 1234'),
        todo('7')..completedAt = null,
        todo('8')..completedAt = DateTime(2026, 12, 27).millisecondsSinceEpoch,
      ],
      countdowns: [date(2027), date(2026)..teamUuid = 'team'],
      records: [
        session('late', DateTime(2026, 12, 26, 13)),
        session('private', DateTime(2026, 6), todoId: '4'),
        session('ongoing', DateTime(2026, 4))..endTime = null,
      ],
    );
    expect(result.select({}), isEmpty);
    expect(
      YearLetterBuilder(2027, now).build(todos: [todo('t')]).candidates,
      isEmpty,
    );
  });
  test('calendar match uses completedAt, consumes the todo once, keeps shares anonymous', () {
    final result = builder.build(
      todos: [todo('t', title: '私人原文')],
      countdowns: [date(2026), date(2027)],
    );
    final deck = result.select({});
    expect(deck.map((s) => s.kind), [LetterKind.countdown, LetterKind.next]);
    expect(deck.first.front.body, contains('100 天'));
    expect(deck.first.back.title, contains('私人原文'));
    expect(deck.first.back.body, contains('21:16'));
    expect(deck.first.back.body, contains('191 天'));
    expect(deck.last.front.title, contains('174 天'));
    expect(deck.first.quote, isNot(contains('私人原文')));
    expect(result.select({'todo:t'}), isEmpty);
  });
  test('single module, cross-year spans and year-end cutoffs', () {
    final single = builder.build(
      todos: [
        todo('t')
          ..createdAt = DateTime(2025, 12, 31).millisecondsSinceEpoch
          ..completedAt = DateTime(2026, 1, 1).millisecondsSinceEpoch,
      ],
    );
    expect(single.select({}).single.back.title, contains('1 天'));
    expect(single.canAddCountdown, isFalse);
    final year = YearLetterBuilder(
      2026,
      DateTime(2027, 3),
    ).build(countdowns: [date(2026), date(2027)]);
    expect(year.select({}).single.back.body, contains('196 天'));
    expect(year.canAddCountdown, isFalse);
    expect(builder.build(countdowns: [date(2026)]).canAddCountdown, isTrue);
  });
  test('linked focus requires exact IDs and valid intervals, deduplicates and avoids overlapping sums', () {
    final r = session('one', DateTime(2026, 4), todoId: 'x');
    final linked = [
      r,
      r,
      session('two', DateTime(2026, 5), todoId: 'x'),
      session('three', DateTime(2026, 6), todoId: 'x'),
      session('before', DateTime(2026, 2), todoId: 'x'),
      session('after', DateTime(2026, 7), todoId: 'x'),
      session('wrong', DateTime(2026, 5), todoId: 'y'),
    ];
    LetterStory card() => builder
        .build(todos: [todo('x')], records: linked)
        .select({})
        .firstWhere((s) => s.kind == LetterKind.todo);
    expect(card().back.body, contains('3 段专注，共 30分'));
    linked.add(session('overlap', DateTime(2026, 4, 1, 0, 3), todoId: 'x'));
    expect(card().back.body, isNot(contains('共')));
    expect(card().back.body, contains('3 天'));
    expect(
      builder.build(records: [r, r]).select({}).single.kind,
      LetterKind.focus,
    );
  });
  test('weekday story counts distinct local evenings and only compares adequately recorded seasons', () {
    final tags = [PomodoroTag(uuid: 'tag', name: '画画')];
    final records = [
      for (int i = 0; i < 9; i++)
        session('wed-$i', DateTime(2026, 9, 2 + 7 * i, 19)),
      session('duplicate-day', DateTime(2026, 9, 2, 20)),
    ];
    LetterStory story() => builder
        .build(records: records, tags: tags)
        .select({})
        .firstWhere((s) => s.kind == LetterKind.rhythm);
    expect(story().front.body, contains('13 个周三'));
    expect(story().front.body, contains('9 个晚上'));
    expect(story().back.body, isNot(contains('春天')));
    records.addAll([
      for (int i = 0; i < 6; i++)
        session('sun-$i', DateTime(2026, 3, 1 + 7 * i, 14)),
    ]);
    expect(story().back.body, contains('春天'));
    expect(story().back.body, isNot(contains(r'\n')));
  });
  test('habit returns ignore frozen, skipped and changed-rule gaps', () {
    final habit = HabitGoal(uuid: 'h', name: '读十页');
    final rules = [HabitGoalRuleRevision(habitUuid: 'h', uuid: 'rule')];
    LetterStory story([HabitDayStatus? barrier]) {
      final days = [
        for (int i = 1; i <= 11; i++)
          _day(
            habit,
            i,
            i == 5 && barrier != null
                ? barrier
                : (i == 1 || i >= 9
                      ? HabitDayStatus.met
                      : HabitDayStatus.missed),
          ),
      ];
      return builder
          .build(habits: {habit: days}, rules: {'h': rules})
          .select({})
          .single;
    }

    expect(story().front.body, contains('空了 7 天'));
    expect(story().back.body, contains('3 天达标'));
    for (final status in [
      HabitDayStatus.frozen,
      HabitDayStatus.skipped,
      HabitDayStatus.notPlanned,
    ]) {
      expect(story(status).front.body, isNot(contains('空了')));
    }
    rules.add(
      HabitGoalRuleRevision(
        habitUuid: 'h',
        uuid: 'new',
        effectiveFromDate: '2026-01-04',
      ),
    );
    expect(story().front.body, isNot(contains('空了')));
  });
  test('six distinct memories plus future date, no repeated evidence and alternatives remain available', () {
    final challenge = ThirtyDayChallengeState(
      startedAt: DateTime(2026, 3),
      tasks: [
        ThirtyDayChallengeTask(
          id: 1,
          originalTitle: '学会游泳',
          completedAt: DateTime(2026, 5),
          isCompleted: true,
        ),
      ],
    );
    final result = builder.build(
      todos: [
        todo('single')..completedAt = DateTime(2026, 4).millisecondsSinceEpoch,
        todo('series')..recurrenceSeriesId = 'group',
      ],
      countdowns: [date(2026), date(2027)],
      challenge: challenge,
      records: [session('s', DateTime(2026, 3))],
      logs: [
        TimeLogItem(
          id: 'drawing',
          title: '素描练习',
          startTime: DateTime(2026, 7, 1, 15).millisecondsSinceEpoch,
          endTime: DateTime(2026, 7, 1, 16).millisecondsSinceEpoch,
        ),
      ],
      journal: [(id: 'j', date: DateTime(2026, 1))],
    );
    final cards = result.select({});
    expect(cards, hasLength(7));
    expect(cards.last.kind, LetterKind.next);
    expect(cards.map((e) => e.kind).toSet(), hasLength(cards.length));
    expect(
      result.available(cards, {}).map((c) => c.kind),
      contains(LetterKind.journal),
    );
    expect(
      result.select({'countdown:event-2026'}).map((s) => s.kind),
      isNot(contains(LetterKind.countdown)),
    );
  });

  test('new milestone, peakDay, deepFocus, lateNight and seasons stories stay anonymous', () {
    final richTodos = [
      todo('first', title: '年初目标清单')
        ..createdAt = DateTime(2026, 1, 2, 9).millisecondsSinceEpoch
        ..completedAt = DateTime(2026, 1, 3, 23, 30).millisecondsSinceEpoch,
      todo('peak1', title: '大扫除')
        ..createdAt = DateTime(2026, 5, 1, 8).millisecondsSinceEpoch
        ..completedAt = DateTime(2026, 5, 2, 10).millisecondsSinceEpoch,
      todo('peak2', title: '整理书架')
        ..createdAt = DateTime(2026, 5, 1, 8).millisecondsSinceEpoch
        ..completedAt = DateTime(2026, 5, 2, 12).millisecondsSinceEpoch,
      todo('peak3', title: '写完复盘')
        ..createdAt = DateTime(2026, 5, 1, 8).millisecondsSinceEpoch
        ..completedAt = DateTime(2026, 5, 2, 16).millisecondsSinceEpoch,
      for (var m = 1; m <= 4; m++)
        for (var d = 10; d <= 12; d++)
          todo('s-$m-$d', title: '日常小事$m$d')
            ..createdAt = DateTime(2026, m, d, 8).millisecondsSinceEpoch
            ..completedAt = DateTime(2026, m, d, 23, 45).millisecondsSinceEpoch,
    ];
    final letter = builder.build(
      todos: richTodos,
      records: [
        session('deep', DateTime(2026, 6, 4, 14), seconds: 3000),
        session('short', DateTime(2026, 6, 5, 10), seconds: 600),
      ],
      tags: [PomodoroTag(uuid: 'tag', name: '深度阅读')],
    );

    final byKind = {for (final c in letter.candidates) c.kind: c};
    expect(byKind[LetterKind.milestone], isNotNull);
    expect(byKind[LetterKind.milestone]!.quote, isNot(contains('年初目标')));
    expect(byKind[LetterKind.milestone]!.visual, isA<LetterTimelineRibbon>());

    expect(byKind[LetterKind.peakDay], isNotNull);
    expect(byKind[LetterKind.peakDay]!.back.title, contains('5月2日'));
    expect(byKind[LetterKind.peakDay]!.extraLines, hasLength(3));
    expect(byKind[LetterKind.peakDay]!.quote, isNot(contains('大扫除')));

    expect(byKind[LetterKind.deepFocus], isNotNull);
    expect(byKind[LetterKind.deepFocus]!.back.title, contains('50分'));
    expect(byKind[LetterKind.deepFocus]!.quote, isNot(contains('深度阅读')));

    expect(byKind[LetterKind.lateNight], isNotNull);
    expect(byKind[LetterKind.lateNight]!.back.body, contains('深夜'));

    expect(byKind[LetterKind.seasons], isNotNull);
    expect(byKind[LetterKind.seasons]!.visual, isA<LetterMonthPulse>());

    expect(letter.summary.activeDays, greaterThanOrEqualTo(12));
    expect(letter.summary.completedTodos, richTodos.length);
    expect(letter.summary.focusSeconds, 3600);
    expect(letter.summary.busiestMonth, 1);
    expect(letter.summary.topTagName, '深度阅读');
  });

  test('peakDay excludes bulk-edit days and lateNight falls back to dawn', () {
    final letter = builder.build(
      todos: [
        todo('b1')
          ..completedAt = DateTime(2026, 3, 1, 10, 0, 0).millisecondsSinceEpoch,
        todo(
          'b2',
        )..completedAt = DateTime(2026, 3, 1, 10, 0, 10).millisecondsSinceEpoch,
        todo(
          'b3',
        )..completedAt = DateTime(2026, 3, 1, 10, 0, 20).millisecondsSinceEpoch,
        todo('d1')
          ..completedAt = DateTime(2026, 4, 1, 5, 30).millisecondsSinceEpoch,
        todo('d2')
          ..completedAt = DateTime(2026, 4, 2, 5, 15).millisecondsSinceEpoch,
      ],
    );
    expect(
      letter.candidates.where((c) => c.kind == LetterKind.peakDay),
      isEmpty,
    );
    final dawn = letter.candidates
        .where((c) => c.kind == LetterKind.lateNight)
        .single;
    expect(dawn.front.title, contains('天刚亮'));
    expect(dawn.back.title, contains('05:15'));
  });
}

HabitDayProgress _day(HabitGoal goal, int index, HabitDayStatus status) {
  final date = DateTime(2026, 1, index);
  final met = status == HabitDayStatus.met;
  return HabitDayProgress(
    habit: goal,
    logicalDate: date,
    status: status,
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
}
