part of 'year_letter.dart';

/// Each date contributes at most one vote per group. Keep the actual dates
/// so the private explanation and the chart always use the same denominator.
class LetterSample {
  final String label;
  final List<DateTime> dates;
  final Set<DateTime> matches;

  LetterSample(this.label, Map<DateTime, bool> days)
    : dates = days.keys.toList()..sort(),
      matches = {
        for (final row in days.entries)
          if (row.value) row.key,
      };

  int get total => dates.length;
  int get hits => matches.length;
  double get rate => total == 0 ? 0 : hits / total;
  String get percent => '${(100 * rate).round()}%';

  bool get _spread =>
      total >= 8 &&
      dates.map((d) => CalendarDateMath.weekRange(d).start).toSet().length >= 4;

  bool get _repeated =>
      hits >= 6 &&
      matches.map((d) => CalendarDateMath.weekRange(d).start).toSet().length >=
          4;

  double _part(bool later) {
    final half = total ~/ 2;
    final part = later ? dates.skip(total - half) : dates.take(half);
    return part.where(matches.contains).length / half;
  }
}

class LetterEvidence {
  final String measure;
  final String method;
  final LetterSample first;
  final LetterSample? second;

  const LetterEvidence(this.measure, this.method, this.first, [this.second]);

  String get differenceLabel {
    final other = second;
    if (other == null) return first.percent;
    final points = ((first.rate - other.rate).abs() * 100).round();
    return '$points 个百分点';
  }

  // Editorial filters for descriptive observations, not statistical tests.
  // A one-off burst or a reversal between earlier and later samples should
  // not be presented as a recurring pattern.
  bool get _clear {
    final a = first, b = second;
    if (!a._spread) return false;
    if (b == null) {
      return a.total >= 12 &&
          a.rate >= 2 / 3 &&
          a._repeated &&
          a._part(false) >= .5 &&
          a._part(true) >= .5;
    }
    final diff = a.rate - b.rate;
    return b._spread &&
        diff.abs() >= .25 &&
        (diff > 0 ? a : b)._repeated &&
        (a._part(false) - b._part(false)) * diff > 0 &&
        (a._part(true) - b._part(true)) * diff > 0;
  }

  DateTime get start {
    final other = second?.dates.first;
    return other != null && other.isBefore(first.dates.first)
        ? other
        : first.dates.first;
  }

  DateTime get end {
    final other = second?.dates.last;
    return other != null && other.isAfter(first.dates.last)
        ? other
        : first.dates.last;
  }
}

extension _Discoveries on YearLetterBuilder {
  void _offer(
    List<LetterStory> cards,
    LetterKind kind,
    String key,
    LetterEvidence evidence, {
    required String question,
    required String prompt,
    required String answer,
    required String detail,
    required String quote,
    Set<String> subjects = const {},
  }) {
    if (!evidence._clear) return;
    final a = evidence.first, b = evidence.second;
    final strength = b == null ? a.rate - .5 : (a.rate - b.rate).abs();
    final cross = kind == LetterKind.handoff || kind == LetterKind.companions;
    final highlights = b == null
        ? <LetterHighlight>[
            (label: '符合比例', value: a.percent),
            (label: '观察样本', value: '${a.total} 天'),
          ]
        : <LetterHighlight>[
            (label: a.label, value: a.percent),
            (label: b.label, value: b.percent),
            (label: '相差', value: evidence.differenceLabel),
          ];
    cards.add(
      LetterStory(
        kind,
        'discovery:${kind.name}:$key',
        (date: evidence.start, title: question, body: prompt),
        (date: evidence.end, title: answer, body: detail),
        evidence: evidence,
        related: subjects,
        quote: quote,
        highlights: highlights,
        rank:
            8500 +
            (cross ? 600 : 0) +
            (strength * 650).round() +
            (a.total + (b?.total ?? 0)).clamp(0, 180),
      ),
    );
  }

  void _discover(
    List<LetterStory> cards,
    Iterable<TodoItem> todos,
    List<PomodoroRecord> sessions,
    List<PomodoroTag> tags,
    Map<HabitGoal, List<HabitDayProgress>> habits,
    Map<String, List<HabitGoalRuleRevision>> rules,
  ) {
    final tasks = <DateTime, List<TodoItem>>{};
    for (final t in todos) {
      final date = CalendarDateMath.dateOnly(_local(t.completedAt!));
      if (date.isBefore(today)) (tasks[date] ??= []).add(t);
    }
    for (final list in tasks.values) {
      list.sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    }
    _taskPatterns(cards, tasks);
    _clockPatterns(
      cards,
      'todo',
      '待办',
      '第一个勾',
      tasks.values.map((ts) => ts.first.completedAt!),
    );

    final byDay = <DateTime, List<PomodoroRecord>>{};
    for (final r in sessions) {
      final date = CalendarDateMath.dateOnly(_local(r.startTime));
      if (date.isBefore(today)) (byDay[date] ??= []).add(r);
    }
    _clockPatterns(
      cards,
      'focus',
      '专注',
      '第一段专注',
      byDay.values.map((rs) => rs.first.startTime),
    );
    _focusPatterns(cards, byDay, tasks);
    _tagPatterns(cards, byDay, tags);
    _habitDiscoveries(cards, habits, rules);
  }

  String _reverseDays(int n) => n == 0 ? '反过来的情况，一次也没有。' : '反过来的情况有 $n 天。';

  void _taskPatterns(
    List<LetterStory> cards,
    Map<DateTime, List<TodoItem>> tasks,
  ) {
    final first = <DateTime, bool>{},
        last = <DateTime, bool>{},
        clustered = <DateTime, bool>{};
    for (final e in tasks.entries) {
      final list = e.value;
      if (list.length < 2) continue;
      // Exclude near-simultaneous bulk edits. Don't let a single busy day
      // count as dozens of repetitions.
      final times = list.map((t) => t.completedAt!).toList();
      final gaps = [
        for (var i = 1; i < times.length; i++) times[i] - times[i - 1],
      ];
      if (gaps.any((gap) => gap < 30000)) continue;
      clustered[e.key] = gaps.any(
        (gap) => gap <= const Duration(minutes: 10).inMilliseconds,
      );
      if (times.last - times.first < const Duration(hours: 1).inMilliseconds) {
        continue;
      }
      first[e.key] = list.first.createdAt < e.key.millisecondsSinceEpoch;
      last[e.key] = list.last.createdAt < e.key.millisecondsSinceEpoch;
    }
    final a = LetterSample('当天第一件', first), b = LetterSample('当天最后一件', last);
    final early = a.rate > b.rate;
    final oldFirst = a.matches.difference(b.matches).length;
    final oldLast = b.matches.difference(a.matches).length;
    _offer(
      cards,
      LetterKind.bookends,
      'todo',
      LetterEvidence(
        '勾掉的是以前写下的待办',
        '只看一天至少完成两件一次性个人待办、首尾相隔至少一小时的日子。分别看第一件和最后一件是否在当天之前写下。相邻勾选不足 30 秒的日期整天排除。',
        a,
        b,
      ),
      question: '留到今天的事，\n你先勾还是留到最后？',
      prompt: '把每天第一个勾和最后一个勾放在一起，哪一个更常来自以前的清单？',
      answer: early ? '旧清单，常常先被翻开。' : '旧清单，常常留到收尾。',
      detail: early
          ? '有 $oldFirst 天，第一个勾留给了以前写下的事，最后一个勾留给了当天写下的事。${_reverseDays(oldLast)}'
          : '有 $oldLast 天，第一个勾留给了当天写下的事，最后一个勾留给了以前写下的事。${_reverseDays(oldFirst)}',
      quote: early ? '我常用一个新的勾，\n接住昨天的计划。' : '一天的最后一笔，\n常留给以前的计划。',
    );
    final group = LetterSample('有连续两个勾', clustered);
    _offer(
      cards,
      LetterKind.clusters,
      'todo',
      LetterEvidence(
        '十分钟内，至少连打两个勾',
        '只看一天勾掉至少两件一次性个人待办的日子。相邻勾选不足 30 秒的日期整天排除。十分钟内出现多组也只记一天。勾选时间并不代表实际用时。',
        group,
      ),
      question: '一个勾后面，\n经常还跟着什么？',
      prompt: '有些日子，你给清单打勾时，笔尖好像还没离开纸面。',
      answer: '十分钟里，勾常常成双。',
      detail: '有至少两个勾的 ${group.total} 天里，${group.hits} 天出现了相隔不超过十分钟的一对。',
      quote: '有 ${group.hits} 天，\n我的勾是成双出现的。',
    );
  }

  void _focusPatterns(
    List<LetterStory> cards,
    Map<DateTime, List<PomodoroRecord>> byDay,
    Map<DateTime, List<TodoItem>> tasks,
  ) {
    final short = <DateTime, bool>{}, long = <DateTime, bool>{};
    final before = <DateTime, bool>{}, after = <DateTime, bool>{};
    const minute = Duration.millisecondsPerMinute;
    for (final e in byDay.entries) {
      final day = e.key, list = e.value, opening = list.first;
      final start = opening.startTime, end = opening.endTime!;
      final midnight = CalendarDateMath.addDays(day, 1).millisecondsSinceEpoch;
      if (list.length > 1 && list[1].startTime < end) continue;
      final length = opening.actualDuration!;
      if (end + 60 * minute <= midnight && opening.isCompleted) {
        final again = list.length > 1 && list[1].startTime - end <= 60 * minute;
        if (length >= 300 && length <= 900) short[day] = again;
        if (length >= 1500) long[day] = again;
      }
      if (start - 30 * minute < day.millisecondsSinceEpoch ||
          end + 30 * minute >= midnight ||
          length < 300) {
        continue;
      }
      final checks = (tasks[day] ?? const <TodoItem>[])
          .where((t) => t.id != opening.todoUuid)
          .map((t) => t.completedAt!);
      before[day] = checks.any((t) => t >= start - 30 * minute && t < start);
      after[day] = checks.any((t) => t > end && t <= end + 30 * minute);
    }
    final a = LetterSample('先专注 5–15 分钟', short),
        b = LetterSample('先专注至少 25 分钟', long);
    final brief = a.rate > b.rate;
    final leading = brief ? a : b;
    final quick = leading.matches.where((day) {
      final list = byDay[day]!;
      return list[1].startTime - list.first.endTime! <= 30 * minute;
    }).length;
    _offer(
      cards,
      LetterKind.encore,
      'focus',
      LetterEvidence(
        '一小时内再开一段',
        '按当天第一段专注的实际时长分组，只看 5 到 15 分钟和至少 25 分钟的开场。跳过第一段未正常完成、与下一段重叠或当天剩余不足一小时的日子。从第一段结束算到第二段开始。',
        a,
        b,
      ),
      question: '哪种开场，\n更常有第二场？',
      prompt: '一天的第一段专注，有时只有十来分钟，有时会持续 25 分钟以上。',
      answer: brief ? '短开场，反而常有下文。' : '长开场后，你更常回来。',
      detail:
          '${brief ? "短" : "长"}开场后，你有 ${leading.hits} 次在一小时内开启第二段。${quick == leading.hits ? "每一次，间隔都没超过半小时。" : "其中 $quick 次，间隔没超过半小时。"}',
      quote: brief ? '有时，十来分钟\n只是我的开场。' : '长长的第一段，\n常常还有下半场。',
    );
    final pre = LetterSample('开始前 30 分钟', before),
        post = LetterSample('结束后 30 分钟', after);
    final following = post.rate > pre.rate;
    final onlyAfter = post.matches.difference(pre.matches).length;
    final onlyBefore = pre.matches.difference(post.matches).length;
    _offer(
      cards,
      LetterKind.handoff,
      'focus-todo',
      LetterEvidence(
        '有其他待办打勾的日子',
        '比较每天第一段专注前后各半小时，要求时长至少 5 分钟、前后都不跨日且与下一段无重叠。只看一次性个人待办，排除直接关联的那一项。两边都有勾的日子分别计入。',
        pre,
        post,
      ),
      question: '专注前，还是专注后？',
      prompt: '第一段专注开始前和结束后，哪边的清单更容易多一个勾？',
      answer: following ? '计时停了，清单还在动。' : '先打个勾，再按下计时。',
      detail: following
          ? '有 $onlyAfter 天，专注前半小时没勾别的事，结束后半小时却有了新勾。${_reverseDays(onlyBefore)}'
          : '有 $onlyBefore 天，专注前半小时勾掉了其他待办，结束后半小时没有新勾。${_reverseDays(onlyAfter)}',
      quote: following ? '倒计时停下之后，\n我的清单还在往前走。' : '先给清单画个勾，\n再给自己一段专注。',
    );
  }
}

extension _LetterTiming on YearLetterBuilder {
  void _tagPatterns(
    List<LetterStory> cards,
    Map<DateTime, List<PomodoroRecord>> byDay,
    List<PomodoroTag> tags,
  ) {
    if (byDay.length < 16) return;
    final tagged = <String, Set<DateTime>>{};
    for (final e in byDay.entries) {
      for (final r in e.value) {
        for (final id in r.tagUuids) {
          (tagged[id] ??= {}).add(e.key);
        }
      }
    }
    for (final tag in tags) {
      final days = tagged[tag.uuid];
      if (days == null ||
          days.length < 6 ||
          tag.isDeleted ||
          tag.hasConflict ||
          !YearLetterBuilder.safeTitle(tag.name)) {
        continue;
      }
      final weekend = LetterSample('周六和周日', {
        for (final d in byDay.keys)
          if (d.weekday >= 6) d: days.contains(d),
      });
      final weekday = LetterSample('周一到周五', {
        for (final d in byDay.keys)
          if (d.weekday < 6) d: days.contains(d),
      });
      final more = weekend.rate > weekday.rate;
      _offer(
        cards,
        LetterKind.weekend,
        tag.uuid,
        LetterEvidence(
          '有这个标签的专注日占比',
          '把有专注记录的日子按星期分开，分别看其中多少天用过「${tag.name}」。按专注开始日归类，同一天用几次这个标签都算一天。',
          weekend,
          weekday,
        ),
        question: '周末一到，\n哪个标签变得不一样？',
        prompt: '只在你按过计时键的日子里找。周末和周一到周五，有个标签出现的比例差得很远。',
        answer: more
            ? '一到周末，\n「${tag.name}」更常出现。'
            : '周一到周五，\n「${tag.name}」更常出现。',
        detail:
            '有专注记录的周末里，${weekend.hits} 天用过它，占 ${weekend.percent}。周一到周五的比例是 ${weekday.percent}。',
        subjects: {'tag:${tag.uuid}'},
        quote: more ? '有件熟悉的事，\n周末常常见。' : '周一到周五，\n我有自己的小惯例。',
      );
    }
  }

  void _clockPatterns(
    List<LetterStory> cards,
    String key,
    String source,
    String event,
    Iterable<int> times,
  ) {
    final first = <DateTime, DateTime>{};
    for (final t in times) {
      final at = _local(t), d = CalendarDateMath.dateOnly(at);
      if (!d.isBefore(today)) continue;
      if (!first.containsKey(d) || at.isBefore(first[d]!)) first[d] = at;
    }
    if (first.length < 12) return;
    final days = first.keys.toList()..sort();
    String slot(int h, int length) => '$h 点到 ${h + length} 点';
    LetterSample sample(
      String label,
      Iterable<DateTime> group,
      int h,
      int length,
    ) => LetterSample(label, {
      for (final d in group)
        d: first[d]!.hour >= h && first[d]!.hour < h + length,
    });
    final recurring = key.startsWith('series:');
    final subjects = <String>{if (recurring) key};
    final rules = switch (key) {
      'todo' => '只看一次性个人待办的实际勾选时间。',
      'log' => '按时间日志的开始时间归类。',
      _ => recurring ? '只看同一系列重复待办的实际勾选时间。' : '按专注的开始时间归类。',
    };
    if (days.length >= 20 &&
        CalendarDateMath.daysBetween(days.first, days.last) >= 60) {
      final size = days.length ~/ 2;
      final early = days.take(size), late = days.skip(days.length - size);
      LetterEvidence? best;
      var gap = 0.0;
      var hour = 0;
      for (var h = 0; h < 24; h += 6) {
        final a = sample('较早的 $size 天', early, h, 6);
        final b = sample('较近的 $size 天', late, h, 6);
        final difference = (a.rate - b.rate).abs();
        if (difference <= gap || (a.rate < .5 && b.rate < .5)) continue;
        final evidence = LetterEvidence(
          '$event落在${slot(h, 6)}之间',
          '$rules按时间排好有记录的日期，取最早和最晚各 $size 天，比较每天第一条记录落在哪个时段。一天分成四段，每段六小时，选出占比变化最明显的一段。',
          a,
          b,
        );
        if (evidence._clear) {
          gap = difference;
          best = evidence;
          hour = h;
        }
      }
      if (best != null) {
        final a = best.first, b = best.second!;
        final rising = a.rate < b.rate;
        _offer(
          cards,
          LetterKind.shift,
          key,
          best,
          subjects: subjects,
          question: '$event，\n悄悄换了个钟点？',
          prompt: '把有$source记录的日子按先后排开，再看看每天的开头。',
          answer: '${slot(hour, 6)}，\n${rising ? "后来更常见了。" : "后来少见了。"}',
          detail:
              '较早的 $size 天里，${a.hits} 天的$event落在这段时间。较近的 $size 天里变成了 ${b.hits} 天。',
          quote: '一天从哪里开始，\n原来也会慢慢改变。',
        );
        return;
      }
    }
    for (var h = 0; h < 24; h += 2) {
      final band = slot(h, 2);
      final a = sample('落在这个时段', days, h, 2);
      if (a.rate < 2 / 3) continue;
      _offer(
        cards,
        LetterKind.ritual,
        key,
        LetterEvidence(
          '$event出现在$band之间',
          '$rules每个有记录的日期只取最早一次。把一天按整点分成 12 个两小时的时段，至少三分之二的日期集中在同一段才会出现这张卡。',
          a,
        ),
        question: '如果遮住钟表，\n你能猜中这两个小时吗？',
        subjects: subjects,
        prompt: '把每天的$event叠在一张钟面上，有一小段时间特别亮。',
        answer: '$band，\n像是约好了一样。',
        detail: '有$source记录的 ${a.total} 天里，${a.hits} 天的$event都在这两小时里。',
        quote: '$band，\n我和自己有个默契。',
      );
      break;
    }
  }

  void _anticipation(List<LetterStory> cards, Map<DateTime, int> leads) {
    if (leads.length < 8) return;
    final days = leads.keys.toList()..sort();
    final half = days.length ~/ 2;
    LetterSample sample(String label, Iterable<DateTime> dates) =>
        LetterSample(label, {for (final day in dates) day: leads[day]! >= 30});
    const method = '只看已经过去的倒数日。用当前目标日减去创建日，同一个目标日只取最早写下的那条。';
    final a = sample('较早的 $half 个日子', days.take(half));
    final b = sample('较晚的 $half 个日子', days.skip(days.length - half));
    final compare = LetterEvidence(
      '提前至少 30 天记下的日子',
      '$method按目标日先后，比较最早和最晚各 $half 个日子。',
      a,
      b,
    );
    if (compare._clear) {
      _offer(
        cards,
        LetterKind.anticipation,
        'countdown',
        compare,
        question: '你从什么时候，\n就开始期待了？',
        prompt: '把这一年的倒数日按目标日排开，看看你提前多久把它们写进日历。',
        answer: a.rate < b.rate ? '后来，你更早记下它们。' : '后来，更多日子临近了才记下。',
        detail:
            '较早的 $half 个日子里，${a.hits} 个提前了至少 30 天。较晚的 $half 个里，有 ${b.hits} 个。',
        quote: '有些日子，还没来到，\n已经陪我度过许多天。',
      );
    } else {
      final all = sample('提早至少 30 天', days);
      _offer(
        cards,
        LetterKind.anticipation,
        'countdown',
        LetterEvidence('提前至少 30 天记下的日子', method, all),
        question: '那些日子，\n提前多久走进了你的生活？',
        prompt: '日历上只占一格的日子，有些很早就写下了。',
        answer: '常常还有 30 天，\n你就已经在倒数了。',
        detail: '在已经过去的 ${all.total} 个倒数日中，${all.hits} 个至少提前 30 天就记下了。',
        quote: '有 ${all.hits} 个日子，\n我提前至少 30 天就记下了。',
      );
    }
  }
}
