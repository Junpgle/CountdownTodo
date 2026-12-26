part of 'year_letter.dart';

extension _LetterPatterns on YearLetterBuilder {
  void _habits(
    List<LetterStory> cards,
    Map<HabitGoal, List<HabitDayProgress>> history,
    Map<String, List<HabitGoalRuleRevision>> rules,
  ) {
    for (final entry in history.entries) {
      final habit = entry.key;
      if (habit.isDeleted ||
          habit.hasConflict ||
          !YearLetterBuilder.safeTitle(habit.name)) {
        continue;
      }
      final revisions = rules[habit.uuid] ?? const [];
      DateTime? lastMet, previous, restart;
      String? activeRule;
      var gap = 0, after = 0, bestGap = 0;
      final met = <DateTime>{};
      final observed = <bool>[];
      var currentStreak = 0;
      var bestStreak = 0;
      for (final day in entry.value) {
        final date = day.logicalDate;
        if (!_inside(date.millisecondsSinceEpoch)) continue;
        final rule = HabitRuleResolver.effectiveRule(revisions, date);
        final valid =
            rule != null &&
            !rule.hasConflict &&
            rule.periodType == HabitPeriodType.daily;
        if (!valid ||
            rule.uuid != activeRule ||
            (previous != null &&
                CalendarDateMath.daysBetween(previous, date) != 1)) {
          lastMet = null;
          gap = 0;
          currentStreak = 0;
        }
        activeRule = rule?.uuid;
        previous = date;
        if (day.status == HabitDayStatus.met &&
            day.progress.hasRecord &&
            rule != null &&
            !rule.hasConflict) {
          met.add(date);
          observed.add(true);
          if (valid) {
            currentStreak++;
            if (currentStreak > bestStreak) bestStreak = currentStreak;
          }
          if (valid &&
              lastMet != null &&
              gap >= 7 &&
              gap > bestGap &&
              !habit.isArchived) {
            bestGap = gap;
            restart = date;
            after = 0;
          }
          if (restart != null && valid) after++;
          lastMet = valid ? date : null;
          gap = 0;
        } else if (valid &&
            lastMet != null &&
            day.status == HabitDayStatus.missed &&
            !day.progress.hasRecord) {
          observed.add(false);
          currentStreak = 0;
          gap++;
        } else {
          if (valid && day.status == HabitDayStatus.missed) {
            observed.add(false);
          }
          lastMet = null;
          gap = 0;
          currentStreak = 0;
        }
      }
      if (met.isEmpty) continue;
      final dotStates = observed.length <= 24
          ? observed
          : observed.sublist(observed.length - 24);
      final id = 'habit:${habit.uuid}';
      final related = {
        if (habit.sourceType == HabitSourceType.pomodoroTag)
          for (final key in habit.sourceIds) 'tag:$key',
      };
      if (restart != null && after >= 3) {
        final before = CalendarDateMath.addDays(restart, -bestGap - 1);
        cards.add(
          LetterStory(
            LetterKind.habit,
            id,
            (
              date: before,
              title: '「${habit.name}」',
              body: '${_date(before)} 之后，打卡日历上空了 $bestGap 天。\n下一格是在哪天点亮的？',
            ),
            (
              date: restart,
              title: '${_date(restart)}，又亮了一格。',
              body: '从这天算起，到$_until又有 $after 天达标。\n它们不用连在一起。',
            ),
            rank: 8200 + after,
            related: related,
            quote: '又有 $after 天亮了起来。\n它们不用连在一起。',
            highlights: [
              (label: '中断天数', value: '$bestGap 天'),
              (label: '重拾达标', value: '$after 天'),
              (label: '全年达标', value: '${met.length} 天'),
            ],
            visual: dotStates.length >= 5
                ? LetterDotStrip(
                    states: dotStates,
                    caption: '最近 ${dotStates.length} 个计划日 · 实心为达标',
                  )
                : null,
          ),
        );
      } else {
        cards.add(
          LetterStory(
            LetterKind.habit,
            id,
            (
              date: met.first,
              title: '「${habit.name}」',
              body: '这一年，第一次达标的记录留在哪一天？',
            ),
            (
              date: met.first,
              title: '${_date(met.first)}，点亮了。',
              body: '到$_until，这个习惯留下了 ${met.length} 个达标周期。',
            ),
            rank: 3700 + met.length,
            related: related,
            quote: met.length == 1 ? '有件小事，我点亮了第一格。' : '一年里的小事，\n我一次次把它点亮。',
            highlights: [
              (label: '首次点亮', value: _date(met.first)),
              (label: '全年达标', value: '${met.length} 天'),
              if (bestStreak >= 3) (label: '最长连击', value: '$bestStreak 天'),
            ],
            visual: dotStates.length >= 5
                ? LetterDotStrip(
                    states: dotStates,
                    caption: '最近 ${dotStates.length} 个计划日 · 实心为达标',
                  )
                : null,
          ),
        );
      }
    }
  }

  void _patterns(
    List<LetterStory> cards,
    List<PomodoroRecord> sessions,
    List<PomodoroTag> tags,
    List<CourseItem> courses,
  ) {
    final names = {
      for (final t in tags)
        if (!t.isDeleted &&
            !t.hasConflict &&
            YearLetterBuilder.safeTitle(t.name))
          t.uuid: t.name,
    };
    final byTag = <String, List<PomodoroRecord>>{};
    for (final r in sessions) {
      for (final tag in r.tagUuids.toSet()) {
        if (names.containsKey(tag)) (byTag[tag] ??= []).add(r);
      }
    }
    final daysByTag = <String, Set<DateTime>>{};
    for (final entry in byTag.entries) {
      final stamp = <DateTime>{};
      final slots = <(int, int, int), Set<DateTime>>{};
      final earlier = <DateTime>{};
      for (final r in entry.value) {
        final time = _local(r.startTime);
        final date = CalendarDateMath.dateOnly(time);
        stamp.add(date);
        if (date.month >= 3 && date.month <= 5) earlier.add(date);
        // Group local dates by season, weekday and six-hour time band.
        // Do not merge the two winter fragments across a year boundary.
        final seasonStart = date.month < 3 ? 1 : date.month ~/ 3 * 3;
        (slots[(date.weekday, time.hour ~/ 6, seasonStart)] ??= {}).add(date);
      }
      daysByTag[entry.key] = stamp;
      if (slots.isEmpty) continue;
      final best = slots.entries.reduce(
        (a, b) => a.value.length > b.value.length ? a : b,
      );
      final count = best.value.length;
      if (count < 4) continue;
      final day = AppTimeFormats.weekdayZh(best.key.$1);
      final phase = const ['凌晨', '上午', '下午', '晚上'][best.key.$2];
      final month = best.key.$3;
      final begin = DateTime(year, month);
      final endOfSeason = DateTime(year, month == 1 ? 3 : month + 3, 0);
      final finish = endOfSeason.isAfter(lastDay) ? lastDay : endOfSeason;
      final period = finish.month == month
          ? '$month 月'
          : '$month 月到 ${finish.month} 月';
      final first = CalendarDateMath.addDays(
        begin,
        (best.key.$1 - begin.weekday) % 7,
      );
      final total = CalendarDateMath.daysBetween(first, finish) ~/ 7 + 1;
      final change =
          month == 9 &&
          earlier.length >= 6 &&
          earlier.every((d) => d.weekday >= 6) &&
          best.key.$1 < 6;
      cards.add(
        LetterStory(
          LetterKind.rhythm,
          'tag:${entry.key}',
          (
            date: begin,
            title: '$day$phase，\n你常在做什么？',
            body: '$period 有 $total 个$day。\n其中 $count 个$phase，出现过同一个专注标签。',
          ),
          (
            date: best.value.last,
            title: '原来是「${names[entry.key]}」。',
            body:
                '${change ? "春天，它只在周末出现。\n" : ""}${change ? "到了秋天，" : ""}有 $count 个$day$phase，你为它留过时间。',
          ),
          rank: 7100 + count,
          related: {
            for (final r in entry.value)
              if (best.value.contains(
                    CalendarDateMath.dateOnly(_local(r.startTime)),
                  ) ||
                  (change &&
                      earlier.contains(
                        CalendarDateMath.dateOnly(_local(r.startTime)),
                      )))
                'focus:${r.uuid}',
          },
          quote: '有 $count 个$day$phase，\n我留给了同一件事。',
          highlights: [
            (label: '常现时段', value: '$day$phase'),
            (label: '出现频次', value: '$count / $total 周'),
            (label: '全年天数', value: '${stamp.length} 天'),
          ],
        ),
      );
    }
    if (sessions.isNotEmpty) {
      final short = sessions
          .where((r) => r.actualDuration! >= 300 && r.actualDuration! <= 900)
          .toList();
      final brief = short.length >= 2;
      final list = brief ? short : sessions;
      final date = _local(list.first.startTime);
      final days = list
          .map((r) => CalendarDateMath.dateOnly(_local(r.startTime)))
          .toSet()
          .length;
      final span = _durationLine(list);
      final totalSec = _nonOverlappingSeconds(list);
      cards.add(
        LetterStory(
          LetterKind.focus,
          'focus',
          (
            date: date,
            title: brief ? '那些五到十五分钟' : '这一年的第一段专注',
            body: brief ? '短短的专注，分散在多少天里？' : '还记得第一条专注记录，是在什么时候开始的吗？',
          ),
          (
            date: date,
            title: brief
                ? '在 $days 个日子里。'
                : '${_date(date)} ${AppTimeFormats.clock(date)}',
            body: brief
                ? '你给这些零碎的时间按下了计时键。$span'
                : '这一段持续了 ${formatDurationChinese(list.first.actualDuration!)}。\n这一年，有 $days 天留下了专注记录。',
          ),
          related: {
            for (final r in list) 'focus:${r.uuid}',
            for (final r in list)
              for (final t in r.tagUuids) 'tag:$t',
          },
          rank: brief ? 3350 : 1900,
          quote: '有 $days 天，\n我给自己留了一段专注时间。',
          highlights: [
            (label: '专注段数', value: '${list.length} 段'),
            (label: '分布天数', value: '$days 天'),
            if (totalSec > 0)
              (label: '累计时长', value: formatDurationChinese(totalSec)),
          ],
        ),
      );
    }
    final classes = <String, List<CourseItem>>{};
    for (final c in courses) {
      if (c.isDeleted ||
          _team(c.teamUuid) ||
          !YearLetterBuilder.safeTitle(c.courseName)) {
        continue;
      }
      final date = DateTime.tryParse(c.date);
      if (date == null ||
          !_inside(date.millisecondsSinceEpoch) ||
          !date.isBefore(today)) {
        continue;
      }
      (classes[c.courseName] ??= []).add(c);
    }
    for (final entry in classes.entries) {
      final list = entry.value..sort((a, b) => a.date.compareTo(b.date));
      final first = DateTime.parse(list.first.date);
      final last = DateTime.parse(list.last.date);
      final count = list.map((e) => e.date).toSet().length;
      final options = <String, int>{};
      for (final tag in daysByTag.entries) {
        final later = tag.value.where((d) => d.isAfter(last)).length;
        if (later > 0) options[names[tag.key]!] = later;
      }
      cards.add(
        LetterStory(
          LetterKind.course,
          'course:${list.first.uuid}',
          (
            date: first,
            title: '「${entry.key}」',
            body: '这门课第一次出现在这一年的课表上，\n是哪一天？',
          ),
          (
            date: first,
            title: '${_date(first)}，${AppTimeFormats.weekdayLabel(first)}。',
            body: '截至$_until，课表里有 $count 天安排了这门课。',
          ),
          courseTags: options,
          rank: 1600 + count,
          quote: '课表翻过一页，\n又多了一个值得记住的日子。',
          highlights: [
            (label: '首次排课', value: _date(first)),
            (label: '累计排课', value: '$count 天'),
            (label: '末次排课', value: _date(last)),
          ],
        ),
      );
    }
  }
}
