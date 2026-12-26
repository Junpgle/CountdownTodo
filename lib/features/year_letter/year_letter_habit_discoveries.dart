part of 'year_letter.dart';

typedef _HabitSeries = ({
  HabitGoal habit,
  HabitGoalRuleRevision rule,
  Map<DateTime, bool> days,
});

extension _HabitDiscoveries on YearLetterBuilder {
  void _habitDiscoveries(
    List<LetterStory> cards,
    Map<HabitGoal, List<HabitDayProgress>> habits,
    Map<String, List<HabitGoalRuleRevision>> rules,
  ) {
    final series = <_HabitSeries>[];
    for (final entry in habits.entries) {
      final habit = entry.key;
      if (habit.isDeleted ||
          habit.isArchived ||
          habit.hasConflict ||
          entry.value.length < 12 ||
          !YearLetterBuilder.safeTitle(habit.name)) {
        continue;
      }
      final versions = rules[habit.uuid] ?? const [];
      final groups = <String, _HabitSeries>{};
      for (final item in entry.value) {
        final d = item.logicalDate;
        final p = item.progress;
        if (!_inside(d.millisecondsSinceEpoch) ||
            !d.isBefore(today) ||
            !p.isFinished ||
            !p.isPlanned ||
            p.isSkipped ||
            p.isFrozen ||
            (item.status != HabitDayStatus.missed &&
                !(item.status == HabitDayStatus.met && p.hasRecord))) {
          continue;
        }
        final rule = HabitRuleResolver.effectiveRule(versions, d);
        if (rule == null ||
            rule.hasConflict ||
            rule.periodType != HabitPeriodType.daily) {
          continue;
        }
        final group = groups[rule.uuid] ??= (
          habit: habit,
          rule: rule,
          days: <DateTime, bool>{},
        );
        group.days[d] = item.status == HabitDayStatus.met;
      }
      // Compare within one stable rule only. Prefer the longest observed span.
      if (groups.isEmpty) continue;
      final main = groups.values.reduce(
        (a, b) => a.days.length > b.days.length ? a : b,
      );
      if (main.days.length < 12) continue;
      _rebound(cards, main);
      if (main.days.length < 16 ||
          habit.sourceType == HabitSourceType.pomodoroTag ||
          habit.sourceType == HabitSourceType.recurringTodo ||
          (main.rule.reminderPolicy.autoCheckInOnFocus &&
              main.rule.reminderPolicy.focusTagUuids.isNotEmpty)) {
        continue;
      }
      series.add(main);
    }
    series.sort((a, b) => a.habit.uuid.compareTo(b.habit.uuid));
    for (var i = 0; i < series.length; i++) {
      for (var j = i + 1; j < series.length; j++) {
        final a = series[i], b = series[j];
        if (a.rule.dayBoundaryMinute != b.rule.dayBoundaryMinute ||
            a.habit.name.trim() == b.habit.name.trim()) {
          continue;
        }
        final forward = _compareHabits(a, b), reverse = _compareHabits(b, a);
        if (forward == null && reverse == null) continue;
        final swap =
            forward == null ||
            (reverse != null &&
                reverse.first.rate - reverse.second!.rate >
                    forward.first.rate - forward.second!.rate);
        final evidence = swap ? reverse! : forward;
        final anchor = swap ? b.habit : a.habit;
        final partner = swap ? a.habit : b.habit;
        final both = evidence.first, other = evidence.second!;
        _offer(
          cards,
          LetterKind.companions,
          '${a.habit.uuid}:${b.habit.uuid}',
          evidence,
          subjects: {'habit:${anchor.uuid}', 'habit:${partner.uuid}'},
          question: '「${anchor.name}」\n和谁常常一起亮起来？',
          prompt: '把两本打卡日历叠在一起，有些格子总是成双出现。',
          answer: '原来是「${partner.name}」。',
          detail:
              '「${anchor.name}」达标时，它也亮起的比例是 ${both.percent}。前者未达标时，这个比例是 ${other.percent}。',
          quote: '有 ${both.hits} 天，\n我的两个小习惯一起亮了。',
        );
      }
    }
  }

  LetterEvidence? _compareHabits(_HabitSeries a, _HabitSeries b) {
    final met = <DateTime, bool>{}, missed = <DateTime, bool>{};
    // Restrict both groups to weeks containing both states, so periods
    // before a habit existed and long gaps don't create a spurious pair.
    final weeks = <DateTime, int>{};
    for (final e in a.days.entries) {
      if (!b.days.containsKey(e.key)) continue;
      final week = CalendarDateMath.weekRange(e.key).start;
      weeks[week] = (weeks[week] ?? 0) | (e.value ? 1 : 2);
    }
    if (weeks.values.where((v) => v == 3).length < 4) return null;
    for (final e in a.days.entries) {
      final value = b.days[e.key];
      if (value == null ||
          weeks[CalendarDateMath.weekRange(e.key).start] != 3) {
        continue;
      }
      (e.value ? met : missed)[e.key] = value;
    }
    final yes = LetterSample('搭档达标时', met), no = LetterSample('搭档未达标时', missed);
    if (yes.rate < .6 || yes.rate <= no.rate) return null;
    final evidence = LetterEvidence(
      '「${b.habit.name}」达标的比例',
      '按「${a.habit.name}」达标与否分组，只看两项都在计划内且已结束的日期。每项只用同一版规则，跳过和免扣日不计。只比较两种情况都出现过的周。未达标可能是没有打卡。',
      yes,
      no,
    );
    return evidence._clear ? evidence : null;
  }

  void _rebound(List<LetterStory> cards, _HabitSeries item) {
    final days = item.days;
    final returns = <DateTime, bool>{
      for (final d in days.keys)
        if (days[CalendarDateMath.addDays(d, -2)] == true &&
            days[CalendarDateMath.addDays(d, -1)] == false)
          d: days[d]!,
    };
    final sample = LetterSample('隔天又亮起', returns);
    _offer(
      cards,
      LetterKind.rebound,
      item.habit.uuid,
      LetterEvidence(
        '中断后的第二天又达标',
        '先找连续三天都有计划且都已结束的记录。第一天达标、第二天未达标时，看看第三天有没有再次达标。下方列出的是第三天。只看相同规则，跳过和免扣不算中断。',
        sample,
      ),
      subjects: {'habit:${item.habit.uuid}'},
      question: '「${item.habit.name}」\n空一格之后呢？',
      prompt: '这次看的是没亮起的那一格，和紧挨着它的明天。',
      answer: '你常在隔天就回来。',
      detail: '达标后隔天没亮的 ${sample.total} 次里，${sample.hits} 次在接下来的一天又亮了。',
      quote: '空了一格，\n我常在下一格就回来。',
    );
  }
}
