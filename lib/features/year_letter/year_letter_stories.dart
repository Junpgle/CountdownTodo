part of 'year_letter.dart';

extension _LetterMemories on YearLetterBuilder {
  bool _dates(
    List<LetterStory> cards,
    List<CountdownItem> countdowns,
    Iterable<TodoItem> todos,
    List<PomodoroRecord> sessions,
  ) {
    final byDayAll = <DateTime, List<TodoItem>>{};
    for (final todo in todos) {
      final day = CalendarDateMath.dateOnly(_local(todo.completedAt!));
      (byDayAll[day] ??= []).add(todo);
    }
    for (final list in byDayAll.values) {
      list.sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    }
    final focusByDay = <DateTime, List<PomodoroRecord>>{};
    for (final r in sessions) {
      final day = CalendarDateMath.dateOnly(_local(r.startTime));
      (focusByDay[day] ??= []).add(r);
    }

    var used = false;
    final leads = <DateTime, int>{};
    for (final item in countdowns) {
      if (item.isDeleted ||
          item.hasConflict ||
          _team(item.teamUuid) ||
          item.createdAt <= 0 ||
          item.createdAt >= untilMs ||
          !YearLetterBuilder.safeTitle(item.title)) {
        continue;
      }
      final date = CalendarDateMath.dateOnly(item.targetDate.toLocal());
      final created = _local(item.createdAt);
      final lead = CalendarDateMath.daysBetween(created, date);
      if (lead <= 0) continue;
      final id = 'countdown:${item.id}';
      if (year == now.year && date.year == year + 1 && !item.isCompleted) {
        final left = CalendarDateMath.daysBetween(today, date);
        final written = CalendarDateMath.daysBetween(created, today);
        cards.add(
          LetterStory(
            LetterKind.next,
            id,
            (
              date: today,
              title: '再过 $left 天，\n就到明年的这一天。',
              body: '你已经给 ${_date(date)} 设了倒数日。\n还记得写的是什么吗？',
            ),
            (
              date: date,
              title: '「${item.title}」',
              body: '明年还有一个日子，\n你已经提前记下了。',
            ),
            rank: -left,
            highlights: [
              (label: '还有', value: '$left 天'),
              (label: '目标日期', value: _date(date)),
              if (written > 0) (label: '已记下', value: '$written 天'),
            ],
            visual: LetterTimelineRibbon(
              startLabel: '${_date(created)} 记下',
              middleLabel: '还剩 $left 天',
              endLabel: _date(date),
            ),
          ),
        );
        continue;
      }
      if (date.year != year || !date.isBefore(today)) continue;
      used = true;
      if ((leads[date] ?? 0) < lead) leads[date] = lead;
      final dayTodos = byDayAll[date] ?? const <TodoItem>[];
      final todo = dayTodos.isEmpty ? null : dayTodos.last;
      final dayFocus = focusByDay[date] ?? const <PomodoroRecord>[];
      final dayFocusSeconds = _nonOverlappingSeconds(dayFocus);
      final ago = CalendarDateMath.daysBetween(date, lastDay);
      final elapsed = ago == 0 ? '这天正好是这一年的最后一天。' : '到$_until，这一天已经过去 $ago 天了。';
      final extraLines = <String>[
        if (dayTodos.length > 1)
          for (final other in dayTodos.reversed.skip(1).take(2))
            '当天还完成了「${other.title}」',
        if (dayFocus.isNotEmpty)
          dayFocusSeconds > 0
              ? '那天还留下了 ${dayFocus.length} 段专注，共 ${formatDurationChinese(dayFocusSeconds)}。'
              : '那天还留下了 ${dayFocus.length} 段专注记录。',
      ];
      cards.add(
        LetterStory(
          LetterKind.countdown,
          id,
          (
            date: created,
            title: '「${item.title}」',
            body:
                '从记下它到 ${_date(date)}，相隔 $lead 天。\n${todo == null ? "还记得这个日子吗？" : "还记得那天勾掉的这件小事吗？"}',
          ),
          (
            date: date,
            title: todo == null ? '${_date(date)}，倒数归零。' : '「${todo.title}」',
            body: todo == null
                ? elapsed
                : '那天 ${AppTimeFormats.clock(_local(todo.completedAt!))}，你勾掉了这一项。\n$elapsed',
          ),
          related: {for (final t in dayTodos.reversed.take(3)) 'todo:${t.id}'},
          rank: (todo == null ? 6500 : 10000) + lead.clamp(0, 999),
          quote: todo == null
              ? '有一个日子，我提前 $lead 天就记下了。'
              : '记得那个大日子，\n也想记得那天的小事。',
          highlights: [
            (label: '提前记下', value: '$lead 天'),
            if (todo != null)
              (
                label: '打勾时刻',
                value: AppTimeFormats.clock(_local(todo.completedAt!)),
              ),
            (
              label: year == now.year ? '距今已过' : '距年底',
              value: ago == 0 ? '收官之日' : '$ago 天',
            ),
            if (dayTodos.length > 1)
              (label: '当天完成', value: '${dayTodos.length} 项'),
          ],
          extraLines: extraLines,
          visual: LetterTimelineRibbon(
            startLabel: '${_date(created)} 记下',
            middleLabel: '等待 $lead 天',
            endLabel: '${_date(date)} 归零',
          ),
        ),
      );
    }
    _anticipation(cards, leads);
    return used;
  }

  void _todos(
    List<LetterStory> cards,
    Map<String, TodoItem> todos,
    List<PomodoroRecord> sessions,
    Map<String, Map<String, TodoItem>> series,
  ) {
    final linked = <String, List<PomodoroRecord>>{};
    for (final r in sessions) {
      final todo = todos[r.todoUuid];
      if (todo != null &&
          r.startTime >= todo.createdAt &&
          r.endTime! <= todo.completedAt!) {
        (linked[todo.id] ??= []).add(r);
      }
    }
    for (final todo in todos.values) {
      final created = _local(todo.createdAt);
      final done = _local(todo.completedAt!);
      final span = CalendarDateMath.daysBetween(created, done);
      final list = linked[todo.id] ?? const <PomodoroRecord>[];
      final focusDays =
          list
              .map((r) => CalendarDateMath.dateOnly(_local(r.startTime)))
              .toSet()
              .toList()
            ..sort();
      final days = focusDays.length;
      final totalSeconds = _nonOverlappingSeconds(list);
      final cross = created.year < year;
      final privateLine = list.isEmpty
          ? '${_date(done)} ${AppTimeFormats.clock(done)}，你给它打上了勾。'
          : '${cross ? "这一年，" : ""}你在 $days 天里为它留下过专注记录。${_durationLine(list)}';
      cards.add(
        LetterStory(
          LetterKind.todo,
          'todo:${todo.id}',
          (
            date: created,
            title: '「${todo.title}」',
            body: span == 0
                ? '写下这件事的那天，\n你在几点勾掉了它？'
                : '${_date(created)}，你写下了这件事。\n从写下到打勾，中间隔了多久？',
          ),
          (
            date: done,
            title: span == 0
                ? '当天 ${AppTimeFormats.clock(done)}。'
                : '隔了 $span 天。',
            body: span == 0 && list.isEmpty
                ? '${AppTimeFormats.clock(created)} 写下的这一项，当天就打上了勾。'
                : privateLine,
          ),
          rank:
              (days >= 3 && span >= 7
                  ? 8800
                  : cross
                  ? 7700
                  : list.isNotEmpty
                  ? 5500
                  : 3000) +
              span.clamp(0, 699),
          related: {for (final r in list) 'focus:${r.uuid}'},
          quote: span == 0
              ? '有件想做的事，\n我在写下它的那天就做完了。'
              : '有一个勾，\n我用了 $span 天才画完。',
          highlights: [
            (label: '跨度', value: span == 0 ? '当天完成' : '$span 天'),
            if (days > 0) (label: '专注天数', value: '$days 天'),
            if (totalSeconds > 0)
              (label: '累计专注', value: formatDurationChinese(totalSeconds)),
            if (cross) (label: '跨越年份', value: '${created.year} → $year'),
          ],
          extraLines: [
            if (days >= 2)
              '从 ${_date(focusDays.first)} 到 ${_date(focusDays.last)}，分散在 $days 个日子里推进了它。',
          ],
          visual: LetterTimelineRibbon(
            startLabel: '${_date(created)} 写下',
            middleLabel: days > 0
                ? '$days 天专注'
                : (span > 0 ? '跨越 $span 天' : '当天完成'),
            endLabel: '${_date(done)} 打勾',
          ),
        ),
      );
    }
    for (final entry in series.entries) {
      final occurrences = entry.value.values.toList()
        ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
      final dates = occurrences.map((t) => _local(t.completedAt!)).toList();
      final daySet = dates.map(CalendarDateMath.dateOnly).toSet();
      final months = daySet.map((d) => d.month).toSet().toList()..sort();
      final monthCounts = List<int>.filled(12, 0);
      for (final d in daySet) {
        monthCounts[d.month - 1]++;
      }
      var busiestMonth = 1;
      var busiestCount = 0;
      for (var i = 0; i < 12; i++) {
        if (monthCounts[i] > busiestCount) {
          busiestCount = monthCounts[i];
          busiestMonth = i + 1;
        }
      }
      final count = daySet.length;
      if (count >= 12) {
        _clockPatterns(
          cards,
          'series:${entry.key}',
          '这条重复待办的完成',
          '「${occurrences.last.title}」的勾',
          occurrences.map((t) => t.completedAt!),
        );
      }
      cards.add(
        LetterStory(
          LetterKind.recurring,
          'series:${entry.key}',
          (
            date: dates.first,
            title: '「${occurrences.last.title}」',
            body: '这条重复待办，在哪些月份留下了勾？',
          ),
          (
            date: dates.last,
            title: months.map((m) => '$m 月').join('、'),
            body: '这一年，有 $count 天，你勾掉了这件事。',
          ),
          rank: 2600 + count,
          quote: '一年里，有 $count 天，\n我给同一件事打了勾。',
          highlights: [
            (label: '活跃月份', value: '${months.length} 个月'),
            (label: '累计打勾', value: '$count 天'),
            if (busiestCount > 0) (label: '最勤月份', value: '$busiestMonth 月'),
          ],
          visual: LetterMonthPulse(
            counts: monthCounts,
            highlightMonth: busiestCount > 0 ? busiestMonth : 0,
            caption: busiestCount > 0
                ? '$busiestMonth 月打勾最多，共 $busiestCount 天'
                : null,
          ),
        ),
      );
    }
  }

  /// Only non-overlapping, completed time intervals may be added up.
  int _nonOverlappingSeconds(List<PomodoroRecord> list) {
    var end = 0;
    var seconds = 0;
    for (final r in list) {
      if (r.startTime < end) return 0;
      end = r.endTime!;
      seconds += r.actualDuration!;
    }
    return seconds;
  }

  int _nonOverlappingLogSeconds(List<TimeLogItem> list) {
    var end = 0;
    var seconds = 0;
    for (final l in list) {
      if (l.startTime < end) return 0;
      end = l.endTime;
      seconds += (l.endTime - l.startTime) ~/ 1000;
    }
    return seconds;
  }

  String _durationLine(List<PomodoroRecord> list) {
    final seconds = _nonOverlappingSeconds(list);
    if (seconds <= 0) return '';
    return '\n${list.length} 段专注，共 ${formatDurationChinese(seconds)}。';
  }

  void _others(
    List<LetterStory> cards,
    List<TimeLogItem> entries,
    ThirtyDayChallengeState? challenge,
  ) {
    if (entries.isNotEmpty) {
      _clockPatterns(
        cards,
        'log',
        '时间日志',
        '第一段日志',
        entries.map((l) => l.startTime),
      );
      final first = entries.first;
      final date = _local(first.startTime);
      final count = entries
          .map((e) => CalendarDateMath.dateOnly(_local(e.startTime)))
          .toSet()
          .length;
      final firstSec = (first.endTime - first.startTime) ~/ 1000;
      final totalLogSec = _nonOverlappingLogSeconds(entries);
      cards.add(
        LetterStory(
          LetterKind.log,
          'log:${first.id}',
          (
            date: date,
            title: '给时间留个名字',
            body: '${_date(date)}，有一段你亲手记下的时间。\n还记得写了什么吗？',
          ),
          (
            date: date,
            title: '「${first.title}」',
            body:
                '从 ${AppTimeFormats.clock(date)} 开始，记录了 ${formatDurationChinese(firstSec)}。\n今年的时间日志里，留下了 $count 天的记录。',
          ),
          rank: 1350,
          quote: '这一年，有 $count 天，\n我为时间写下了注脚。',
          highlights: [
            (label: '记录天数', value: '$count 天'),
            (label: '首条时长', value: formatDurationChinese(firstSec)),
            if (entries.length > 1 && totalLogSec > 0)
              (label: '全年记录', value: formatDurationChinese(totalLogSec)),
          ],
        ),
      );
    }
    if (challenge == null) return;
    final completedTotal = challenge.tasks.where((t) => t.isCompleted).length;
    final taskTotal = challenge.tasks.length;
    for (final task in challenge.tasks) {
      final done = task.completedAt?.toLocal();
      if (!task.isCompleted ||
          done == null ||
          !_inside(done.millisecondsSinceEpoch) ||
          !YearLetterBuilder.safeTitle(task.title)) {
        continue;
      }
      final started = challenge.startedAt.toLocal();
      if (started.isAfter(done)) continue;
      cards.add(
        LetterStory(
          LetterKind.challenge,
          'challenge:${started.millisecondsSinceEpoch}:${task.id}',
          (
            date: started,
            title: '「${task.title}」',
            body: '还记得这道给自己的挑战吗？\n猜猜是哪一天完成的。',
          ),
          (date: done, title: '${_date(done)}，做到了。', body: '这一天，你在挑战清单上勾掉了它。'),
          challenge: task,
          rank: 4100 + (task.feeling.isNotEmpty ? 10 : 0),
          quote: '这一年，我完成了一件\n特意留给自己的挑战。',
          highlights: [
            (label: '完成日期', value: _date(done)),
            if (taskTotal > 0)
              (label: '挑战进度', value: '$completedTotal / $taskTotal'),
          ],
          extraLines: [if (task.feeling.isNotEmpty) '当时写下了一段感受，点下方按钮可以回看。'],
        ),
      );
    }
  }

  YearLetterSummary _computeSummary({
    required Map<String, TodoItem> single,
    required Map<String, Map<String, TodoItem>> series,
    required List<CountdownItem> countdowns,
    required List<PomodoroRecord> sessions,
    required List<PomodoroTag> tags,
    required List<TimeLogItem> logs,
    required Map<HabitGoal, List<HabitDayProgress>> habits,
    required Map<String, List<HabitGoalRuleRevision>> rules,
    required ThirtyDayChallengeState? challenge,
    required List<JournalMoment> journal,
  }) {
    final activeDays = <DateTime>{};
    var completedTodos = 0;
    for (final t in single.values) {
      completedTodos++;
      activeDays.add(CalendarDateMath.dateOnly(_local(t.completedAt!)));
    }
    for (final group in series.values) {
      for (final t in group.values) {
        completedTodos++;
        activeDays.add(CalendarDateMath.dateOnly(_local(t.completedAt!)));
      }
    }
    var countdownsPassed = 0;
    for (final item in countdowns) {
      if (item.isDeleted ||
          item.hasConflict ||
          _team(item.teamUuid) ||
          item.createdAt <= 0 ||
          item.createdAt >= untilMs ||
          !YearLetterBuilder.safeTitle(item.title)) {
        continue;
      }
      final date = CalendarDateMath.dateOnly(item.targetDate.toLocal());
      final created = _local(item.createdAt);
      if (CalendarDateMath.daysBetween(created, date) <= 0) continue;
      if (date.year == year && date.isBefore(today)) {
        countdownsPassed++;
        activeDays.add(date);
      }
    }
    final focusSeconds = _nonOverlappingSeconds(sessions);
    final tagNames = {
      for (final t in tags)
        if (!t.isDeleted &&
            !t.hasConflict &&
            YearLetterBuilder.safeTitle(t.name))
          t.uuid: t.name,
    };
    final tagDays = <String, Set<DateTime>>{};
    for (final r in sessions) {
      final d = CalendarDateMath.dateOnly(_local(r.startTime));
      activeDays.add(d);
      for (final tid in r.tagUuids.toSet()) {
        if (tagNames.containsKey(tid)) (tagDays[tid] ??= {}).add(d);
      }
    }
    String? topTagName;
    var topTagCount = 0;
    for (final entry in tagDays.entries) {
      if (entry.value.length > topTagCount) {
        topTagCount = entry.value.length;
        topTagName = tagNames[entry.key];
      }
    }
    final logDaySet = <DateTime>{};
    for (final l in logs) {
      final d = CalendarDateMath.dateOnly(_local(l.startTime));
      logDaySet.add(d);
      activeDays.add(d);
    }
    final habitMetDaySet = <DateTime>{};
    for (final entry in habits.entries) {
      final habit = entry.key;
      if (habit.isDeleted ||
          habit.hasConflict ||
          !YearLetterBuilder.safeTitle(habit.name)) {
        continue;
      }
      final revisions = rules[habit.uuid] ?? const [];
      for (final day in entry.value) {
        final d = day.logicalDate;
        if (!_inside(d.millisecondsSinceEpoch)) continue;
        final rule = HabitRuleResolver.effectiveRule(revisions, d);
        if (day.status == HabitDayStatus.met &&
            day.progress.hasRecord &&
            rule != null &&
            !rule.hasConflict) {
          habitMetDaySet.add(d);
          activeDays.add(d);
        }
      }
    }
    var challengeCompleted = 0;
    if (challenge != null) {
      for (final task in challenge.tasks) {
        final done = task.completedAt?.toLocal();
        if (!task.isCompleted ||
            done == null ||
            !_inside(done.millisecondsSinceEpoch) ||
            !YearLetterBuilder.safeTitle(task.title)) {
          continue;
        }
        challengeCompleted++;
        activeDays.add(CalendarDateMath.dateOnly(done));
      }
    }
    final journalDaySet = <DateTime>{};
    for (final m in journal) {
      final d = CalendarDateMath.dateOnly(m.date);
      journalDaySet.add(d);
      activeDays.add(d);
    }
    final sortedDays = activeDays.toList()..sort();
    final monthly = List<int>.filled(12, 0);
    for (final d in sortedDays) {
      if (d.year == year) monthly[d.month - 1]++;
    }
    int? busiestMonth;
    var bestMonthCount = 0;
    for (var i = 0; i < 12; i++) {
      if (monthly[i] > bestMonthCount) {
        bestMonthCount = monthly[i];
        busiestMonth = i + 1;
      }
    }
    return YearLetterSummary(
      activeDays: sortedDays.length,
      firstActiveDate: sortedDays.firstOrNull,
      lastActiveDate: sortedDays.lastOrNull,
      completedTodos: completedTodos,
      focusSessions: sessions.length,
      focusSeconds: focusSeconds,
      habitMetDays: habitMetDaySet.length,
      countdownsPassed: countdownsPassed,
      journalDays: journalDaySet.length,
      logDays: logDaySet.length,
      challengeCompleted: challengeCompleted,
      monthlyActiveDays: monthly,
      busiestMonth: busiestMonth,
      topTagName: topTagName,
    );
  }

  void _milestonesAndPeaks(
    List<LetterStory> cards, {
    required Map<String, TodoItem> single,
    required List<PomodoroRecord> sessions,
    required List<PomodoroTag> tags,
    required List<TimeLogItem> logs,
    required YearLetterSummary summary,
  }) {
    _milestone(cards, single, summary.completedTodos);
    _peakDay(cards, single, sessions, logs);
    _deepFocus(cards, sessions, tags, single);
    _lateNight(cards, single, sessions, logs);
    _seasons(cards, summary);
  }

  void _milestone(
    List<LetterStory> cards,
    Map<String, TodoItem> single,
    int totalTodos,
  ) {
    if (single.length < 2) return;
    final ordered = single.values.toList()
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    final first = ordered.first;
    final last = ordered.last;
    if (first.id == last.id) return;
    final firstDone = _local(first.completedAt!);
    final lastDone = _local(last.completedAt!);
    final span = CalendarDateMath.daysBetween(firstDone, lastDone);
    if (span < 30) return;
    cards.add(
      LetterStory(
        LetterKind.milestone,
        'milestone:${first.id}:${last.id}',
        (
          date: firstDone,
          title: '相隔 $span 天的两个勾，\n还记得吗？',
          body: '这一年，最先和最近勾掉的一次性待办，分别是什么？',
        ),
        (
          date: lastDone,
          title: '「${first.title}」',
          body:
              '${_date(firstDone)}，你勾掉了它。\n到了 ${_date(lastDone)}，最近的勾留给了「${last.title}」。',
        ),
        related: {'todo:${first.id}', 'todo:${last.id}'},
        rank: 4600,
        quote: '两个勾之间，\n我的日历翻过了 $span 天。',
        highlights: [
          (label: '首个完成', value: _date(firstDone)),
          (label: '最近完成', value: _date(lastDone)),
          (label: '全年待办', value: '$totalTodos 项'),
        ],
        visual: LetterTimelineRibbon(
          startLabel: _date(firstDone),
          middleLabel: '跨越 $span 天',
          endLabel: _date(lastDone),
        ),
      ),
    );
  }

  void _peakDay(
    List<LetterStory> cards,
    Map<String, TodoItem> single,
    List<PomodoroRecord> sessions,
    List<TimeLogItem> logs,
  ) {
    final dayTodos = <DateTime, List<TodoItem>>{};
    for (final t in single.values) {
      final d = CalendarDateMath.dateOnly(_local(t.completedAt!));
      if (!d.isAfter(lastDay)) (dayTodos[d] ??= []).add(t);
    }
    // Exclude days with near-simultaneous bulk edits (< 30s apart).
    dayTodos.removeWhere((_, list) {
      if (list.length < 2) return false;
      list.sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
      for (var i = 1; i < list.length; i++) {
        if (list[i].completedAt! - list[i - 1].completedAt! < 30000) {
          return true;
        }
      }
      return false;
    });
    final dayFocus = <DateTime, List<PomodoroRecord>>{};
    for (final r in sessions) {
      final d = CalendarDateMath.dateOnly(_local(r.startTime));
      if (!d.isAfter(lastDay)) (dayFocus[d] ??= []).add(r);
    }
    final dayLogs = <DateTime, List<TimeLogItem>>{};
    for (final l in logs) {
      final d = CalendarDateMath.dateOnly(_local(l.startTime));
      if (!d.isAfter(lastDay)) (dayLogs[d] ??= []).add(l);
    }
    final allDays = <DateTime>{
      ...dayTodos.keys,
      ...dayFocus.keys,
      ...dayLogs.keys,
    };
    if (allDays.length < 2) return;

    DateTime? bestDay;
    var bestScore = 0;
    var bestFocusSec = 0;
    var bestTodoCount = 0;
    var bestLogCount = 0;
    for (final d in allDays) {
      final todos = dayTodos[d] ?? const [];
      final focus = dayFocus[d] ?? const [];
      final focusSec = _nonOverlappingSeconds(focus);
      final dayLogList = dayLogs[d] ?? const [];
      final qualifies = todos.length >= 3 || focusSec >= 3600;
      if (!qualifies) continue;
      final score =
          todos.length * 100 + (focusSec ~/ 60) * 5 + dayLogList.length * 40;
      if (score > bestScore ||
          (score == bestScore && bestDay != null && d.isBefore(bestDay))) {
        bestScore = score;
        bestDay = d;
        bestFocusSec = focusSec;
        bestTodoCount = todos.length;
        bestLogCount = dayLogList.length;
      }
    }
    if (bestDay == null) return;
    final todos = dayTodos[bestDay] ?? const [];
    final focus = dayFocus[bestDay] ?? const [];
    final details = <String>[
      if (bestTodoCount > 0) '勾掉了 $bestTodoCount 件待办',
      if (bestFocusSec > 0)
        '专注了 ${formatDurationChinese(bestFocusSec)}'
      else if (focus.isNotEmpty)
        '留下了 ${focus.length} 段专注',
      if (bestLogCount > 0) '记下了 $bestLogCount 段日志',
    ];
    final hasBoth = bestTodoCount > 0 && focus.isNotEmpty;
    cards.add(
      LetterStory(
        LetterKind.peakDay,
        'peak:${AppTimeFormats.dayKey(bestDay)}',
        (date: bestDay, title: '这一年里，有那么一天\n格外充实。', body: '翻翻日历，猜猜这一天发生了什么？'),
        (
          date: bestDay,
          title: '${_date(bestDay)}，${AppTimeFormats.weekdayLabel(bestDay)}。',
          body: '这一天，你${details.join('，')}。',
        ),
        rank: 5200 + (hasBoth ? 400 : 0) + bestTodoCount * 10,
        quote: '这一年里，有那么一天，\n我把时间装得满满当当。',
        highlights: [
          if (bestTodoCount > 0) (label: '完成待办', value: '$bestTodoCount 项'),
          if (bestFocusSec > 0)
            (label: '专注时长', value: formatDurationChinese(bestFocusSec))
          else if (focus.isNotEmpty)
            (label: '专注段数', value: '${focus.length} 段'),
          if (bestLogCount > 0) (label: '时间日志', value: '$bestLogCount 段'),
        ],
        related: {for (final t in todos.take(3)) 'todo:${t.id}'},
        extraLines: [for (final t in todos.take(3)) '· 「${t.title}」'],
      ),
    );
  }

  void _deepFocus(
    List<LetterStory> cards,
    List<PomodoroRecord> sessions,
    List<PomodoroTag> tags,
    Map<String, TodoItem> single,
  ) {
    PomodoroRecord? best;
    for (final r in sessions) {
      if (!r.isCompleted) continue;
      final duration = r.actualDuration!;
      if (duration < 1500) continue;
      if (best == null || duration > best.actualDuration!) {
        best = r;
      }
    }
    if (best == null) return;
    final tagNames = {
      for (final t in tags)
        if (!t.isDeleted &&
            !t.hasConflict &&
            YearLetterBuilder.safeTitle(t.name))
          t.uuid: t.name,
    };
    final start = _local(best.startTime);
    final end = _local(best.endTime!);
    final duration = best.actualDuration!;
    final label =
        (best.todoUuid != null ? single[best.todoUuid]?.title : null) ??
        best.tagUuids.map((id) => tagNames[id]).whereType<String>().firstOrNull;
    final focusDays = sessions
        .map((r) => CalendarDateMath.dateOnly(_local(r.startTime)))
        .toSet()
        .length;
    cards.add(
      LetterStory(
        LetterKind.deepFocus,
        'deep:${best.uuid}',
        (date: start, title: '这一年，你曾一头扎进\n某件事里很久。', body: '还记得最长的一次专注，持续了多久吗？'),
        (
          date: start,
          title: '${formatDurationChinese(duration)}。',
          body:
              '${_date(start)}，${AppTimeFormats.clock(start)} 到 ${AppTimeFormats.clock(end)}。'
              '${label != null ? '\n那段时间留给了「$label」。' : ''}',
        ),
        related: {
          'focus:${best.uuid}',
          if (single.containsKey(best.todoUuid)) 'todo:${best.todoUuid}',
        },
        rank: 5800 + (duration ~/ 60).clamp(0, 300),
        quote: '这一年，我曾一头扎进一件事里，\n一口气专注了 ${formatDurationChinese(duration)}。',
        highlights: [
          (label: '单次最长', value: formatDurationChinese(duration)),
          (
            label: '起止时刻',
            value:
                '${AppTimeFormats.clock(start)}–${AppTimeFormats.clock(end)}',
          ),
          (label: '全年专注天数', value: '$focusDays 天'),
        ],
      ),
    );
  }

  void _lateNight(
    List<LetterStory> cards,
    Map<String, TodoItem> single,
    List<PomodoroRecord> sessions,
    List<TimeLogItem> logs,
  ) {
    final nightDays = <DateTime>{};
    final dawnDays = <DateTime>{};
    ({DateTime at, String action, int score, String source})? latestNight;
    ({DateTime at, String action, int score, String source})? earliestDawn;

    void consider(DateTime at, String action, String source) {
      final day = CalendarDateMath.dateOnly(at);
      final minutes = at.hour * 60 + at.minute;
      if (at.hour >= 23 || at.hour < 4) {
        nightDays.add(day);
        final score = at.hour >= 23 ? minutes : minutes + 1440;
        if (latestNight == null || score > latestNight!.score) {
          latestNight = (at: at, action: action, score: score, source: source);
        }
      } else if (at.hour >= 5 && at.hour < 7) {
        dawnDays.add(day);
        if (earliestDawn == null || minutes < earliestDawn!.score) {
          earliestDawn = (
            at: at,
            action: action,
            score: minutes,
            source: source,
          );
        }
      }
    }

    for (final t in single.values) {
      consider(_local(t.completedAt!), '你勾掉了「${t.title}」', 'todo:${t.id}');
    }
    for (final r in sessions) {
      consider(
        _local(r.startTime),
        '你开启了一段 ${formatDurationChinese(r.actualDuration!)} 的专注',
        'focus:${r.uuid}',
      );
    }
    for (final l in logs) {
      consider(_local(l.startTime), '你记下了「${l.title}」', 'log:${l.id}');
    }

    if (nightDays.length >= 2 && latestNight != null) {
      final pick = latestNight!;
      cards.add(
        LetterStory(
          LetterKind.lateNight,
          'night:${AppTimeFormats.dayKey(pick.at)}',
          (
            date: pick.at,
            title: '夜深人静的时候，\n日历上还留着一笔。',
            body: '从 23 点到次日凌晨 4 点前，最晚的一条记录落在几点？',
          ),
          (
            date: pick.at,
            title: '${_date(pick.at)}，${AppTimeFormats.clock(pick.at)}。',
            body: '${pick.action}。\n这一年，有 ${nightDays.length} 个深夜留下了你的痕迹。',
          ),
          rank: 4900,
          related: {pick.source},
          quote: '有些夜深人静的时刻，\n日历上还留着一笔。',
          highlights: [
            (label: '最晚时刻', value: AppTimeFormats.clock(pick.at)),
            (label: '日期', value: _date(pick.at)),
            (label: '深夜天数', value: '${nightDays.length} 天'),
          ],
        ),
      );
    } else if (dawnDays.length >= 2 && earliestDawn != null) {
      final pick = earliestDawn!;
      cards.add(
        LetterStory(
          LetterKind.lateNight,
          'dawn:${AppTimeFormats.dayKey(pick.at)}',
          (
            date: pick.at,
            title: '天刚亮的时候，\n日历上有了第一笔。',
            body: '清晨 5 点到 7 点前，最早的一条记录落在几点？',
          ),
          (
            date: pick.at,
            title: '${_date(pick.at)}，${AppTimeFormats.clock(pick.at)}。',
            body: '${pick.action}。\n这一年，有 ${dawnDays.length} 个清晨留下了你的痕迹。',
          ),
          rank: 4900,
          related: {pick.source},
          quote: '有几个天刚亮的清晨，\n我留下了当天的第一笔。',
          highlights: [
            (label: '最早时刻', value: AppTimeFormats.clock(pick.at)),
            (label: '日期', value: _date(pick.at)),
            (label: '清晨天数', value: '${dawnDays.length} 天'),
          ],
        ),
      );
    }
  }

  void _seasons(List<LetterStory> cards, YearLetterSummary summary) {
    final activeMonths = summary.monthlyActiveDays.where((c) => c > 0).length;
    final bestMonth = summary.busiestMonth;
    final first = summary.firstActiveDate;
    final last = summary.lastActiveDate;
    if (summary.activeDays < 12 ||
        activeMonths < 3 ||
        bestMonth == null ||
        first == null ||
        last == null) {
      return;
    }
    final bestCount = summary.monthlyActiveDays[bestMonth - 1];
    cards.add(
      LetterStory(
        LetterKind.seasons,
        'seasons:$year',
        (
          date: first,
          title: '春夏秋冬，\n哪个月份留下的脚印最多？',
          body: '这一年，有 ${summary.activeDays} 个日子里，你在这里留下了痕迹。',
        ),
        (
          date: last,
          title: '$bestMonth 月，最热闹。',
          body:
              '这个月有 $bestCount 天留下了你的记录。\n全年最早的一笔在 ${_date(first)}，最近的一笔在 ${_date(last)}。',
        ),
        rank: 6100,
        quote: '春夏秋冬，有 ${summary.activeDays} 个日子，\n我在这里留下了足迹。',
        highlights: [
          (label: '活跃天数', value: '${summary.activeDays} 天'),
          (label: '最忙月份', value: '$bestMonth 月'),
          (label: '活跃月份', value: '$activeMonths 个月'),
        ],
        visual: LetterMonthPulse(
          counts: summary.monthlyActiveDays,
          highlightMonth: bestMonth,
          caption: '$bestMonth 月最活跃，共有 $bestCount 天留下记录',
        ),
      ),
    );
  }
}
