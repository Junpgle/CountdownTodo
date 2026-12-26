import '../../models.dart';
import '../../services/item_semantics_service.dart';
import '../../services/pomodoro_service.dart';
import '../../utils/calendar_date_math.dart';
import '../habits/models/habit_goal.dart';
import '../habits/models/habit_goal_rule.dart';
import '../habits/models/habit_progress.dart';
import '../habits/services/habit_rule_resolver.dart';
import '../thirty_day_challenge/models/thirty_day_challenge.dart';

part 'year_letter_stories.dart';
part 'year_letter_patterns.dart';
part 'year_letter_discoveries.dart';
part 'year_letter_habit_discoveries.dart';

enum LetterKind {
  countdown('那一天'),
  milestone('年初与年末'),
  todo('那个勾'),
  habit('习惯'),
  rhythm('小规律'),
  peakDay('高光的一天'),
  deepFocus('沉浸时刻'),
  lateNight('夜深与清晨'),
  seasons('四季脚印'),
  recurring('常做的事'),
  challenge('挑战'),
  focus('专注'),
  log('时间日志'),
  course('课表'),
  journal('日记'),
  bookends('清单的两端'),
  clusters('连着打勾'),
  encore('第二场专注'),
  handoff('专注前后'),
  weekend('周末偏好'),
  shift('悄悄换了时间'),
  ritual('固定时刻'),
  companions('习惯搭档'),
  rebound('隔天再来'),
  anticipation('提前多久'),
  next('明年');

  const LetterKind(this.label);
  final String label;
}

typedef LetterFace = ({DateTime date, String title, String body});
typedef JournalMoment = ({String id, DateTime date});
typedef LetterHighlight = ({String label, String value});

/// Compact editorial visual rendered only on the private reverse face of a card.
sealed class LetterMiniVisual {
  const LetterMiniVisual();
}

class LetterMonthPulse extends LetterMiniVisual {
  /// Exactly 12 non-negative entries corresponding to months 1..12.
  final List<int> counts;

  /// 1..12 for the accented peak month, or 0 for none.
  final int highlightMonth;
  final String? caption;

  const LetterMonthPulse({
    required this.counts,
    this.highlightMonth = 0,
    this.caption,
  });
}

class LetterTimelineRibbon extends LetterMiniVisual {
  final String startLabel;
  final String? middleLabel;
  final String endLabel;

  const LetterTimelineRibbon({
    required this.startLabel,
    this.middleLabel,
    required this.endLabel,
  });
}

class LetterDotStrip extends LetterMiniVisual {
  final List<bool> states;
  final String caption;

  const LetterDotStrip({required this.states, required this.caption});
}

/// Factual rollup used on the closing keepsake card and reading header.
/// Never passed to PublicLetterCard.
class YearLetterSummary {
  final int activeDays;
  final DateTime? firstActiveDate;
  final DateTime? lastActiveDate;
  final int completedTodos;
  final int focusSessions;
  final int focusSeconds;
  final int habitMetDays;
  final int countdownsPassed;
  final int journalDays;
  final int logDays;
  final int challengeCompleted;
  final List<int> monthlyActiveDays;
  final int? busiestMonth;
  final String? topTagName;

  const YearLetterSummary({
    required this.activeDays,
    this.firstActiveDate,
    this.lastActiveDate,
    this.completedTodos = 0,
    this.focusSessions = 0,
    this.focusSeconds = 0,
    this.habitMetDays = 0,
    this.countdownsPassed = 0,
    this.journalDays = 0,
    this.logDays = 0,
    this.challengeCompleted = 0,
    this.monthlyActiveDays = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.busiestMonth,
    this.topTagName,
  });

  const YearLetterSummary.empty()
    : activeDays = 0,
      firstActiveDate = null,
      lastActiveDate = null,
      completedTodos = 0,
      focusSessions = 0,
      focusSeconds = 0,
      habitMetDays = 0,
      countdownsPassed = 0,
      journalDays = 0,
      logDays = 0,
      challengeCompleted = 0,
      monthlyActiveDays = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      busiestMonth = null,
      topTagName = null;

  bool get isEmpty => activeDays == 0;
}

/// Public cards are rendered solely from this type. No private face, ID,
/// date, attachment or free-form title crosses the export boundary.
class LetterQuote {
  final int year;
  final LetterKind kind;
  final String text;
  const LetterQuote(this.year, this.kind, this.text);
}

class LetterStory {
  final LetterKind kind;
  final String id;
  final LetterFace front;
  final LetterFace back;
  final String? quote;
  final int rank;
  final Set<String> related;
  final ThirtyDayChallengeTask? challenge;
  final Map<String, int> courseTags;
  final LetterEvidence? evidence;
  final List<LetterHighlight> highlights;
  final List<String> extraLines;
  final LetterMiniVisual? visual;

  const LetterStory(
    this.kind,
    this.id,
    this.front,
    this.back, {
    this.quote,
    this.rank = 0,
    this.related = const {},
    this.challenge,
    this.courseTags = const {},
    this.evidence,
    this.highlights = const [],
    this.extraLines = const [],
    this.visual,
  });

  Iterable<String> get sources => [id, ...related];
}

class YearLetter {
  final int year;
  final DateTime asOf;
  final List<LetterStory> candidates;
  final List<JournalMoment> journal;
  final bool usedCountdown;
  final YearLetterSummary summary;

  const YearLetter({
    required this.year,
    required this.asOf,
    required this.candidates,
    this.journal = const [],
    this.usedCountdown = false,
    this.summary = const YearLetterSummary.empty(),
  });

  bool get isCurrent => year == asOf.year;
  bool get canAddCountdown =>
      isCurrent &&
      usedCountdown &&
      !candidates.any((s) => s.kind == LetterKind.next);

  /// Keep related evidence together: a completion or focus session already
  /// used by one card cannot be selected as another memory.
  Iterable<LetterStory> available(
    List<LetterStory> other,
    Set<String> hidden,
  ) sync* {
    final used = {...hidden, for (final card in other) ...card.sources};
    final taken = other.map((card) => card.kind).toSet();
    for (final card in candidates) {
      if (!taken.contains(card.kind) && !card.sources.any(used.contains)) {
        yield card;
      }
    }
  }

  List<LetterStory> select(Set<String> hidden) {
    final result = <LetterStory>[];
    final discoveries = <LetterStory>[];
    final used = {...hidden};
    final kinds = <LetterKind>{};
    LetterStory? ending;
    for (final card in candidates) {
      if (kinds.contains(card.kind) || card.sources.any(used.contains)) {
        continue;
      }
      if (card.kind == LetterKind.next) {
        ending ??= card;
        continue;
      }
      if (card.evidence != null) {
        if (discoveries.length >= 4) continue;
        discoveries.add(card);
      } else {
        if (result.length >= 6) continue;
        result.add(card);
      }
      kinds.add(card.kind);
      used.addAll(card.sources);
    }
    result.sort((a, b) => a.kind.index.compareTo(b.kind.index));
    // Let the first memory open the letter, then reveal the less obvious
    // patterns before the remaining individual stories.
    result.insertAll(result.isEmpty ? 0 : 1, discoveries);
    if (result.isNotEmpty && ending != null) result.add(ending);
    return result;
  }
}

class YearLetterBuilder {
  final int year;
  final DateTime now;
  YearLetterBuilder(this.year, DateTime now) : now = now.toLocal();

  DateTime get start => DateTime(year);
  DateTime get end => DateTime(year + 1);
  DateTime get today => CalendarDateMath.dateOnly(now);
  DateTime get lastDay =>
      year == now.year ? today : CalendarDateMath.inclusiveEndDate(end);
  int get fromMs => start.millisecondsSinceEpoch;
  int get untilMs => year == now.year
      ? now.millisecondsSinceEpoch + 1
      : end.millisecondsSinceEpoch;
  bool _inside(int value) => value >= fromMs && value < untilMs;
  String _date(DateTime date) => date.year == year
      ? AppTimeFormats.format(date, 'M月d日')
      : AppTimeFormats.dateCn(date);
  String get _until => year == now.year ? '今天' : '年底';

  static final _private = RegExp(
    r'验证码|取餐码|口令|密码|身份证|银行卡|私密|病历|复诊|就医|电话|手机号|联系方式|门禁|快递|订单号|@|https?://|(?:\d[\s-]*){6,}',
    caseSensitive: false,
  );
  static bool safeTitle(String raw) {
    final title = raw.trim();
    return title.isNotEmpty &&
        !title.contains('\n') &&
        title.length <= 80 &&
        !_private.hasMatch(title) &&
        ItemSemanticsService.domainKindForText(title) != TodoDomainKind.pickup;
  }

  YearLetter build({
    List<TodoItem> todos = const [],
    List<CountdownItem> countdowns = const [],
    List<PomodoroRecord> records = const [],
    List<PomodoroTag> tags = const [],
    List<TimeLogItem> logs = const [],
    List<CourseItem> courses = const [],
    Map<HabitGoal, List<HabitDayProgress>> habits = const {},
    Map<String, List<HabitGoalRuleRevision>> rules = const {},
    ThirtyDayChallengeState? challenge,
    List<JournalMoment> journal = const [],
  }) {
    if (year > now.year) {
      return YearLetter(year: year, asOf: now, candidates: const []);
    }
    final cards = <LetterStory>[];
    final excluded = <String>{};
    final single = <String, TodoItem>{};
    final series = <String, Map<String, TodoItem>>{};
    final habitSeries = {
      for (final h in habits.keys)
        if (h.sourceType == HabitSourceType.recurringTodo) ...h.sourceIds,
    };
    for (final todo in todos) {
      if (todo.isDeleted ||
          todo.isSkipped ||
          todo.hasConflict ||
          _team(todo.teamUuid) ||
          !safeTitle(todo.title) ||
          ItemSemanticsService.domainKindForTodo(todo) ==
              TodoDomainKind.pickup) {
        excluded.add(todo.id);
        continue;
      }
      final done = todo.completedAt;
      if (!todo.isDone || done == null || !_inside(done)) continue;
      final group = todo.recurrenceSeriesId?.trim();
      if (group != null && group.isNotEmpty) {
        if (!habitSeries.contains(group)) {
          (series[group] ??= {})[todo.id] = todo;
        }
      } else if (todo.recurrence == RecurrenceType.none &&
          todo.createdAt > 0 &&
          todo.createdAt <= done) {
        single[todo.id] = todo;
      }
    }
    final sessions = <String, PomodoroRecord>{};
    for (final r in records) {
      final duration = r.actualDuration;
      final stop = r.endTime;
      if (r.isDeleted ||
          r.hasConflict ||
          excluded.contains(r.todoUuid) ||
          !_inside(r.startTime) ||
          stop == null ||
          stop > untilMs ||
          stop <= r.startTime ||
          duration == null ||
          duration <= 0 ||
          duration * 1000 > stop - r.startTime + 1000) {
        continue;
      }
      sessions[r.uuid] = r;
    }
    final ordered = sessions.values.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final validLogs =
        logs
            .where(
              (l) =>
                  !l.isDeleted &&
                  !_team(l.teamUuid) &&
                  _inside(l.startTime) &&
                  l.endTime > l.startTime &&
                  l.endTime <= untilMs &&
                  safeTitle(l.title),
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final moments = journal
        .where((m) => _inside(m.date.millisecondsSinceEpoch))
        .toList();
    final usedCountdown = _dates(cards, countdowns, single.values, ordered);
    _todos(cards, single, ordered, series);
    _habits(cards, habits, rules);
    _patterns(cards, ordered, tags, courses);
    _others(cards, validLogs, challenge);
    final summary = _computeSummary(
      single: single,
      series: series,
      countdowns: countdowns,
      sessions: ordered,
      tags: tags,
      logs: validLogs,
      habits: habits,
      rules: rules,
      challenge: challenge,
      journal: moments,
    );
    _milestonesAndPeaks(
      cards,
      single: single,
      sessions: ordered,
      tags: tags,
      logs: validLogs,
      summary: summary,
    );
    _discover(cards, single.values, ordered, tags, habits, rules);
    if (moments.isNotEmpty) {
      final dates =
          moments.map((m) => CalendarDateMath.dateOnly(m.date)).toSet().toList()
            ..sort();
      final firstDate = dates.first;
      final lastDate = dates.last;
      cards.add(
        LetterStory(
          LetterKind.journal,
          'journal',
          (
            date: firstDate,
            title: '写给那时的自己',
            body: '这一年，有 ${dates.length} 天留下了日记。\n还记得写下的第一天吗？',
          ),
          (
            date: firstDate,
            title: '${_date(firstDate)}，留下一页。',
            body: '想找回一句当时写下的话吗？\n只有你选择的文字会在这里出现。',
          ),
          highlights: [
            (label: '记录天数', value: '${dates.length} 天'),
            (label: '首篇日期', value: _date(firstDate)),
            if (dates.length > 1) (label: '最近一篇', value: _date(lastDate)),
          ],
          extraLines: const ['默认不读取任何日记正文，点下方按钮选定具体日期后才在本机读取。'],
        ),
      );
    }
    cards.sort((a, b) {
      final byRank = b.rank.compareTo(a.rank);
      return byRank != 0 ? byRank : a.id.compareTo(b.id);
    });
    return YearLetter(
      year: year,
      asOf: now,
      candidates: cards,
      journal: moments,
      usedCountdown: usedCountdown,
      summary: summary,
    );
  }

  bool _team(String? id) => id != null && id.trim().isNotEmpty;
  DateTime _local(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
}
