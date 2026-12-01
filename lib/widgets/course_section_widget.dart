import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../models/todo_create_save_result.dart';
import '../utils/app_dialogs.dart';
import 'app_skeleton.dart';
import 'home_sections.dart';

import '../screens/add_todo_screen.dart';
import '../screens/course_screens.dart';
import '../screens/fixed_schedule_detail_screen.dart';
import '../screens/todo_plan_screen.dart';
import '../services/course_service.dart';
import '../services/device_calendar_read_service.dart';
import '../storage_service.dart';
import '../utils/page_transitions.dart';
import '../utils/time_utils.dart';
import 'optional_liquid_glass_surface.dart';
import 'version_history_sheet.dart';

// ─────────────────────────────────────────────
// HHMM 整数 → 时间字符串  例: 800→"8:00"  950→"9:50"
// ─────────────────────────────────────────────
String _periodToTime(int hhmm) {
  final int h = hhmm ~/ 100;
  final int m = hhmm % 100;
  return '$h:${m.toString().padLeft(2, '0')}';
}

String _lessonTypeLabel(String? type) {
  if (type == 'EXPERIMENT') return '实验';
  if (type == 'THEORY') return '理论';
  return type?.trim() ?? '';
}

// ─────────────────────────────────────────────
// 主组件
// ─────────────────────────────────────────────
class CourseSectionWidget extends StatelessWidget {
  final Map<String, dynamic> dashboardCourseData;
  final List<TodoItem> todos;
  final bool isLight;
  final String? username;
  final int refreshTrigger;
  final Key? actionKey;
  final Future<void> Function(TodoItem todo)? onTodoAdded;
  final FutureOr<TodoCreateSaveResult> Function(TodoItem todo)?
  onManualTodoSaved;
  final FixedScheduleTodoLinkSaver? onCreateRelatedTodo;

  const CourseSectionWidget({
    super.key,
    required this.dashboardCourseData,
    this.todos = const [],
    required this.isLight,
    this.username,
    this.refreshTrigger = 0,
    this.actionKey,
    this.onTodoAdded,
    this.onManualTodoSaved,
    this.onCreateRelatedTodo,
  });

  void _showCourseDetail(
    BuildContext context,
    CourseItem course,
    GlobalKey cardKey,
  ) {
    PageTransitions.pushFromRect(
      context: context,
      page: CourseDetailScreen(course: course),
      sourceKey: cardKey,
      sourceBorderRadius: const BorderRadius.all(Radius.circular(14)),
    );
  }

  @override
  Widget build(BuildContext context) {
    List<CourseItem> courses = [];
    try {
      if (dashboardCourseData['courses'] != null &&
          dashboardCourseData['courses'] is List) {
        for (var item in dashboardCourseData['courses']) {
          if (item is CourseItem) courses.add(item);
        }
      }
    } catch (e) {
      debugPrint('解析主页课程数据失败: $e');
    }

    if (username != null) {
      return _TodayScheduleList(
        username: username!,
        courses: courses,
        todos: todos,
        isLight: isLight,
        refreshTrigger: refreshTrigger,
        actionKey: actionKey,
        onTodoAdded: onTodoAdded,
        onManualTodoSaved: onManualTodoSaved,
        onCreateRelatedTodo: onCreateRelatedTodo,
        onCourseTap: (course, cardKey) =>
            _showCourseDetail(context, course, cardKey),
      );
    }

    final title = dashboardCourseData['title']?.toString() ?? '课程提醒';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          icon: Icons.class_outlined,
          onAction: null,
          actionIcon: null,
          actionTooltip: null,
          isLight: isLight,
        ),
        if (courses.isEmpty)
          EmptyState(
            text: dashboardCourseData['title'] == '暂无课表'
                ? "尚未导入课表，点击上方图标开始"
                : "近期暂无课程（今天与明天）",
            isLight: isLight,
          )
        else
          for (final course in courses)
            _CourseCompactCard(
              course: course,
              isLight: isLight,
              onTap: (cardKey) => _showCourseDetail(context, course, cardKey),
            ),
      ],
    );
  }
}

enum _TodayScheduleItemType {
  course,
  fixedSchedule,
  plan,
  todo,
  deviceCalendar,
}

class _TodayScheduleItem {
  const _TodayScheduleItem.course(this.course)
    : block = null,
      todo = null,
      fixedSchedule = null,
      deviceCalendar = null,
      type = _TodayScheduleItemType.course;

  const _TodayScheduleItem.fixedSchedule(this.fixedSchedule)
    : course = null,
      block = null,
      todo = null,
      deviceCalendar = null,
      type = _TodayScheduleItemType.fixedSchedule;

  const _TodayScheduleItem.plan(this.block)
    : course = null,
      todo = null,
      fixedSchedule = null,
      deviceCalendar = null,
      type = _TodayScheduleItemType.plan;

  const _TodayScheduleItem.todo(this.todo)
    : course = null,
      block = null,
      fixedSchedule = null,
      deviceCalendar = null,
      type = _TodayScheduleItemType.todo;

  const _TodayScheduleItem.deviceCalendar(this.deviceCalendar)
    : course = null,
      block = null,
      fixedSchedule = null,
      todo = null,
      type = _TodayScheduleItemType.deviceCalendar;

  final _TodayScheduleItemType type;
  final CourseItem? course;
  final FixedScheduleItem? fixedSchedule;
  final TodoPlanBlock? block;
  final TodoItem? todo;
  final DeviceCalendarEvent? deviceCalendar;

  int get startMs {
    final plan = block;
    if (plan != null) return plan.startTime;
    final schedule = fixedSchedule;
    if (schedule != null) return schedule.startTime ?? _dateStartMs(schedule);
    final todoValue = todo;
    if (todoValue != null) return _todoStartMs(todoValue);
    final deviceEvent = deviceCalendar;
    if (deviceEvent != null) return deviceEvent.start.millisecondsSinceEpoch;
    final courseValue = course!;
    return _courseTimeMs(courseValue, courseValue.startTime);
  }

  int get endMs {
    final plan = block;
    if (plan != null) return plan.endTime;
    final schedule = fixedSchedule;
    if (schedule != null) return schedule.endTime ?? 0;
    final todoValue = todo;
    if (todoValue != null) {
      return todoValue.dueDate?.millisecondsSinceEpoch ?? 0;
    }
    final deviceEvent = deviceCalendar;
    if (deviceEvent != null) return deviceEvent.end.millisecondsSinceEpoch;
    final courseValue = course!;
    return _courseTimeMs(courseValue, courseValue.endTime);
  }

  static int _todoStartMs(TodoItem todo) => todo.createdDate ?? todo.createdAt;

  static int _dateStartMs(FixedScheduleItem item) =>
      DateTime.tryParse(item.date)?.toLocal().millisecondsSinceEpoch ?? 0;

  static int _courseTimeMs(CourseItem course, int hhmm) {
    final date = DateTime.tryParse(course.date);
    if (date == null) return 0;
    final hour = hhmm ~/ 100;
    final minute = hhmm % 100;
    return DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    ).millisecondsSinceEpoch;
  }
}

class _TodayScheduleList extends StatefulWidget {
  const _TodayScheduleList({
    required this.username,
    required this.courses,
    required this.todos,
    required this.isLight,
    required this.refreshTrigger,
    required this.onCourseTap,
    this.actionKey,
    this.onTodoAdded,
    this.onManualTodoSaved,
    this.onCreateRelatedTodo,
  });

  final String username;
  final List<CourseItem> courses;
  final List<TodoItem> todos;
  final bool isLight;
  final int refreshTrigger;
  final void Function(CourseItem course, GlobalKey cardKey) onCourseTap;
  final Key? actionKey;
  final Future<void> Function(TodoItem todo)? onTodoAdded;
  final FutureOr<TodoCreateSaveResult> Function(TodoItem todo)?
  onManualTodoSaved;
  final FixedScheduleTodoLinkSaver? onCreateRelatedTodo;

  @override
  State<_TodayScheduleList> createState() => _TodayScheduleListState();
}

class _TodayScheduleListState extends State<_TodayScheduleList> {
  List<TodoPlanBlock> _blocks = [];
  List<TodoPlanBlock> _tomorrowBlocks = [];
  Set<String> _plannedTodoIds = <String>{};
  List<FixedScheduleItem> _todayFixedSchedules = [];
  List<FixedScheduleItem> _tomorrowFixedSchedules = [];
  List<CourseItem> _todayCourses = [];
  List<CourseItem> _tomorrowCourses = [];
  List<DeviceCalendarEvent> _todayDeviceCalendarEvents = [];
  List<DeviceCalendarEvent> _tomorrowDeviceCalendarEvents = [];
  final Map<String, GlobalKey> _fixedScheduleCardKeys = {};
  bool _loading = true;
  bool _showEnded = false;

  GlobalKey _getFixedScheduleCardKey(FixedScheduleItem item) {
    final keyId = '${item.id}_${item.date}';
    return _fixedScheduleCardKeys.putIfAbsent(keyId, () => GlobalKey());
  }

  @override
  void initState() {
    super.initState();
    DeviceCalendarReadService.revision.addListener(_loadBlocks);
    _loadBlocks();
  }

  @override
  void dispose() {
    DeviceCalendarReadService.revision.removeListener(_loadBlocks);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _TodayScheduleList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.username != widget.username ||
        oldWidget.refreshTrigger != widget.refreshTrigger) {
      _loadBlocks();
    }
  }

  Future<void> _loadBlocks() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    final todayStart = AppTimeFormats.dayStart(now);
    final tomorrowStart = AppTimeFormats.localDayStartOffset(todayStart, 1);
    final afterTomorrowStart = AppTimeFormats.localDayStartOffset(
      todayStart,
      2,
    );
    // Read one shared current-month grid window when the app first needs
    // calendar data. The week, half-month and month views reuse this in-memory
    // range instead of starting another provider query after the homepage.
    final calendarGridStart = DeviceCalendarReadService.monthGridStart(
      todayStart,
    );
    final calendarGridEnd = DeviceCalendarReadService.monthGridEnd(todayStart);
    final results = await Future.wait([
      StorageService.getPlanBlocksByDay(widget.username, now),
      StorageService.getPlanBlocksByDay(widget.username, tomorrowStart),
      StorageService.getFixedSchedulesByDay(widget.username, now),
      StorageService.getFixedSchedulesByDay(widget.username, tomorrowStart),
      CourseService.getAllCourses(widget.username),
      DeviceCalendarReadService.readEvents(
        start: calendarGridStart,
        end: calendarGridEnd,
      ),
    ]);
    final blocks = results[0] as List<TodoPlanBlock>;
    final tomorrowBlocks = results[1] as List<TodoPlanBlock>;
    final todayFixedSchedules = results[2] as List<FixedScheduleItem>;
    final tomorrowFixedSchedules = results[3] as List<FixedScheduleItem>;
    final allCourses = results[4] as List<CourseItem>;
    final deviceCalendarEvents = results[5] as List<DeviceCalendarEvent>;
    final dateFormat = AppTimeFormats.dateFormatter('yyyy-MM-dd');
    final today = dateFormat.format(now);
    final tomorrow = dateFormat.format(tomorrowStart);

    final missed = <TodoPlanBlock>[];
    for (final block in blocks) {
      if (!block.isDeleted &&
          block.status == TodoPlanStatus.planned &&
          block.actualFocusSeconds <= 0 &&
          block.endTime < now.millisecondsSinceEpoch) {
        block.status = TodoPlanStatus.missed;
        block.markAsChanged();
        missed.add(block);
      }
    }
    if (missed.isNotEmpty) {
      await StorageService.savePlanBlocks(widget.username, missed);
    }

    final visibleBlocks = blocks.where((block) => !block.isDeleted).toList();
    final visibleTomorrowBlocks = tomorrowBlocks
        .where((block) => !block.isDeleted)
        .toList();
    final plannedTodoIds = <String>{
      for (final block in visibleBlocks)
        if (block.todoId.isNotEmpty) block.todoId,
      for (final block in visibleTomorrowBlocks)
        if (block.todoId.isNotEmpty) block.todoId,
    };

    if (!mounted) return;
    setState(() {
      _blocks = visibleBlocks;
      _tomorrowBlocks = visibleTomorrowBlocks;
      _plannedTodoIds = plannedTodoIds;
      _todayFixedSchedules = todayFixedSchedules
          .where(
            (item) =>
                !item.isDeleted && item.status != FixedScheduleStatus.cancelled,
          )
          .toList();
      _tomorrowFixedSchedules = tomorrowFixedSchedules
          .where(
            (item) =>
                !item.isDeleted && item.status != FixedScheduleStatus.cancelled,
          )
          .toList();
      _todayCourses =
          allCourses
              .where((course) => !course.isDeleted && course.date == today)
              .toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));
      _tomorrowCourses =
          allCourses
              .where((course) => !course.isDeleted && course.date == tomorrow)
              .toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));
      _todayDeviceCalendarEvents = deviceCalendarEvents
          .where((event) => event.overlaps(todayStart, tomorrowStart))
          .toList();
      _tomorrowDeviceCalendarEvents = deviceCalendarEvents
          .where((event) => event.overlaps(tomorrowStart, afterTomorrowStart))
          .toList();
      _loading = false;
    });
  }

  void _openTodoPlanScreen() {
    Navigator.push(
      context,
      PageTransitions.material(
        builder: (_) => TodoPlanScreen(username: widget.username),
      ),
    );
  }

  Future<void> _openScheduleActions() async {
    final action = await showAppModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: const Text('新增固定日程'),
              subtitle: const Text('考试、会议、面试、预约等不可自由移动的事项'),
              onTap: () => Navigator.pop(sheetContext, 'fixed'),
            ),
            ListTile(
              leading: const Icon(Icons.view_week_outlined),
              title: const Text('打开规划界面'),
              subtitle: const Text('安排可以调整的待办执行时间'),
              onTap: () => Navigator.pop(sheetContext, 'plan'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'plan') {
      _openTodoPlanScreen();
    } else if (action == 'fixed') {
      await Navigator.of(context).push(
        PageTransitions.material(
          builder: (_) => AddTodoScreen(
            username: widget.username,
            initialMode: AddTodoInitialMode.fixedSchedule,
            onTodoAdded: widget.onTodoAdded,
            onManualTodoSaved: widget.onManualTodoSaved,
            onFixedScheduleAdded: (item) async {
              await StorageService.saveFixedSchedules(widget.username, [item]);
            },
          ),
        ),
      );
      if (mounted) await _loadBlocks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final fallbackToday = AppTimeFormats.dateFormatter('yyyy-MM-dd')
        .format(now);
    final fallbackCourses = widget.courses
        .where((course) => course.date == fallbackToday)
        .toList();
    final todayCourses = _todayCourses.isNotEmpty
        ? _todayCourses
        : (_loading ? fallbackCourses : <CourseItem>[]);
    final timedTodosByDay = _timedTodosForTodayAndTomorrow(
      widget.todos,
      DateTime.now(),
      AppTimeFormats.localDayStartOffset(now, 1),
      excludeTodoIds: _plannedTodoIds,
    );
    final todayTimedTodos = timedTodosByDay.today;
    final tomorrowTimedTodos = timedTodosByDay.tomorrow;
    final todayItems = <_TodayScheduleItem>[
      ...todayCourses.map(_TodayScheduleItem.course),
      ..._todayFixedSchedules.map(_TodayScheduleItem.fixedSchedule),
      ..._blocks.map(_TodayScheduleItem.plan),
      ...todayTimedTodos.map(_TodayScheduleItem.todo),
      ..._todayDeviceCalendarEvents.map(_TodayScheduleItem.deviceCalendar),
    ]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final endedItems = todayItems
        .where((item) => item.endMs > 0 && item.endMs < nowMs)
        .toList();
    final activeItems = todayItems
        .where((item) => item.endMs <= 0 || item.endMs >= nowMs)
        .toList();
    final tomorrowItems = <_TodayScheduleItem>[
      ..._tomorrowCourses.map(_TodayScheduleItem.course),
      ..._tomorrowFixedSchedules.map(_TodayScheduleItem.fixedSchedule),
      ..._tomorrowBlocks.map(_TodayScheduleItem.plan),
      ...tomorrowTimedTodos.map(_TodayScheduleItem.todo),
      ..._tomorrowDeviceCalendarEvents.map(_TodayScheduleItem.deviceCalendar),
    ]..sort((a, b) => a.startMs.compareTo(b.startMs));

    final showingTomorrow = activeItems.isEmpty && tomorrowItems.isNotEmpty;
    final items = showingTomorrow ? tomorrowItems : activeItems;

    final scheduleTitle = showingTomorrow ? '明日日程' : '今日日程';
    final isLoading = _loading && todayItems.isEmpty && tomorrowItems.isEmpty;
    final Widget loadedContent;
    if (items.isEmpty && endedItems.isEmpty) {
      loadedContent = EmptyState(
        text: '今日和明日暂无课程、日程与规划',
        isLight: widget.isLight,
      );
    } else {
      loadedContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (endedItems.isNotEmpty && !showingTomorrow) ...[
            _EndedScheduleSummary(
              count: endedItems.length,
              expanded: _showEnded,
              isLight: widget.isLight,
              onTap: () => setState(() => _showEnded = !_showEnded),
            ),
            if (_showEnded)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: endedItems
                    .map((item) => _buildItemCard(item, isDimmed: true))
                    .toList(growable: false),
              ),
          ],
          if (showingTomorrow)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                todayItems.isEmpty ? '明日安排' : '今日已全部结束，显示明日安排',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ...items.map(_buildItemCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: scheduleTitle,
          icon: Icons.class_outlined,
          onAction: _openScheduleActions,
          actionIcon: Icons.add_circle_outline_rounded,
          actionTooltip: '新增日程或打开规划',
          actionKey: widget.actionKey,
          isLight: widget.isLight,
        ),
        AppSkeletonSwitcher(
          isLoading: isLoading,
          expand: false,
          slideOffset: 6.0,
          skeletonBuilder: (_) => const _TodayScheduleSkeleton(),
          childBuilder: (_) => loadedContent,
        ),
      ],
    );
  }

  Widget _buildItemCard(_TodayScheduleItem item, {bool isDimmed = false}) {
    final course = item.course;
    if (course != null) {
      return _CourseCompactCard(
        course: course,
        isLight: widget.isLight,
        isDimmed: isDimmed,
        onTap: (cardKey) => widget.onCourseTap(course, cardKey),
      );
    }
    final fixedSchedule = item.fixedSchedule;
    if (fixedSchedule != null) {
      final fixedScheduleCardKey = _getFixedScheduleCardKey(fixedSchedule);
      return _FixedScheduleCompactCard(
        item: fixedSchedule,
        isLight: widget.isLight,
        isDimmed: isDimmed,
        cardKey: fixedScheduleCardKey,
        onTap: (cardKey) async {
          final result = await PageTransitions.pushFromRect<FixedScheduleItem>(
            context: context,
            page: FixedScheduleDetailScreen(
              username: widget.username,
              item: fixedSchedule,
              onCreateRelatedTodo: widget.onCreateRelatedTodo,
            ),
            sourceKey: cardKey,
            sourceColor:
                Theme.of(context).colorScheme.brightness == Brightness.dark
                ? Theme.of(context).colorScheme.surface
                : Colors.white,
            sourceBorderRadius: const BorderRadius.all(Radius.circular(14)),
            placeholderIcon: Icons.event_available_rounded,
          );
          if (mounted && result != null) await _loadBlocks();
        },
      );
    }
    final todo = item.todo;
    if (todo != null) {
      return _TodoCompactCard(
        todo: todo,
        isLight: widget.isLight,
        isDimmed: isDimmed,
        onTap: (cardKey) => PageTransitions.pushFromRect(
          context: context,
          page: TodoDetailScreen(
            todo: todo,
            onCreateRelatedTodo: widget.onCreateRelatedTodo,
          ),
          sourceKey: cardKey,
          sourceBorderRadius: const BorderRadius.all(Radius.circular(14)),
        ),
      );
    }
    final deviceEvent = item.deviceCalendar;
    if (deviceEvent != null) {
      return _DeviceCalendarCompactCard(
        event: deviceEvent,
        isLight: widget.isLight,
        isDimmed: isDimmed,
        onTap: (cardKey) => PageTransitions.pushFromRect(
          context: context,
          page: DeviceCalendarEventDetailScreen(event: deviceEvent),
          sourceKey: cardKey,
          sourceBorderRadius: const BorderRadius.all(Radius.circular(14)),
        ),
      );
    }
    return _PlanCompactCard(
      block: item.block!,
      isLight: widget.isLight,
      isDimmed: isDimmed,
      onTap: () => Navigator.of(context).push(
        PageTransitions.material(
          builder: (_) => TodoPlanScreen(username: widget.username),
        ),
      ),
    );
  }

  ({List<TodoItem> today, List<TodoItem> tomorrow})
  _timedTodosForTodayAndTomorrow(
    List<TodoItem> todos,
    DateTime today,
    DateTime tomorrow, {
    required Set<String> excludeTodoIds,
  }) {
    final todayTodos = <TodoItem>[];
    final tomorrowTodos = <TodoItem>[];
    for (final todo in todos) {
      if (todo.isDeleted || todo.dueDate == null) continue;
      if (excludeTodoIds.contains(todo.id)) continue;
      if (todo.isAllDayTask) continue;

      final startMs = todo.createdDate ?? todo.createdAt;
      if (startMs <= 0) continue;

      final start = DateTime.fromMillisecondsSinceEpoch(startMs);
      final end = todo.dueDate!.toLocal();
      if (!end.isAfter(start)) continue;
      if (!_isSameLocalDay(start, end)) continue;
      if (_isSameLocalDay(start, today)) todayTodos.add(todo);
      if (_isSameLocalDay(start, tomorrow)) tomorrowTodos.add(todo);
    }

    int compareTodoStart(TodoItem a, TodoItem b) =>
        _TodayScheduleItem._todoStartMs(a)
            .compareTo(_TodayScheduleItem._todoStartMs(b));
    todayTodos.sort(compareTodoStart);
    tomorrowTodos.sort(compareTodoStart);
    return (today: todayTodos, tomorrow: tomorrowTodos);
  }

  bool _isSameLocalDay(DateTime a, DateTime b) {
    return AppTimeFormats.isSameDay(a, b);
  }
}

class _EndedScheduleSummary extends StatelessWidget {
  const _EndedScheduleSummary({
    required this.count,
    required this.expanded,
    required this.isLight,
    required this.onTap,
  });

  final int count;
  final bool expanded;
  final bool isLight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OptionalLiquidGlassCard(
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 12,
      tint: colorScheme.primary.withValues(alpha: 0.12),
      fallbackDecoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: isLight ? 0.78 : 0.48),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.10)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 17,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '已结束 $count 项',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    expanded ? '收起' : '展开',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.72,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayScheduleSkeleton extends StatelessWidget {
  const _TodayScheduleSkeleton();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: List.generate(
        2,
        (index) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          height: 58,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

Color _dimScheduleColor(Color color, bool isDimmed) {
  return isDimmed ? color.withValues(alpha: color.a * 0.58) : color;
}

class _ScheduleTimeColumn extends StatelessWidget {
  const _ScheduleTimeColumn({
    required this.start,
    required this.accent,
    this.end,
  });

  final String start;
  final String? end;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          start,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: accent,
            height: 1.2,
          ),
        ),
        if (end != null)
          Text(
            end!,
            style: TextStyle(
              fontSize: 10.5,
              color: accent.withValues(alpha: 0.55),
              height: 1.2,
            ),
          ),
      ],
    );
  }
}

class _DeviceCalendarCompactCard extends StatefulWidget {
  const _DeviceCalendarCompactCard({
    required this.event,
    required this.isLight,
    required this.onTap,
    this.isDimmed = false,
  });

  final DeviceCalendarEvent event;
  final bool isLight;
  final bool isDimmed;
  final void Function(GlobalKey cardKey) onTap;

  @override
  State<_DeviceCalendarCompactCard> createState() =>
      _DeviceCalendarCompactCardState();
}

class _DeviceCalendarCompactCardState
    extends State<_DeviceCalendarCompactCard> {
  late final GlobalKey _cardKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dimmed = widget.isDimmed;
    final baseAccent = widget.event.colorValue == null
        ? colors.tertiary
        : Color(widget.event.colorValue!);
    final accent = _dimScheduleColor(baseAccent, dimmed);
    final timeFormat = AppTimeFormats.dateFormatter('HH:mm');
    final timeStart = timeFormat.format(widget.event.start);
    final timeEnd = timeFormat.format(widget.event.end);
    return OptionalLiquidGlassCard(
      key: _cardKey,
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 14,
      tint: accent.withValues(alpha: dimmed ? 0.08 : 0.14),
      fallbackDecoration: BoxDecoration(
        color: colors.surface.withValues(
          alpha: (widget.isLight ? 0.97 : 0.75) * (dimmed ? 0.72 : 1.0),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: baseAccent.withValues(alpha: dimmed ? 0.12 : 0.22),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.onTap(_cardKey),
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 3,
                      height: 38,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 50,
                    child: widget.event.allDay
                        ? Text(
                            '全天',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: accent,
                              height: 1.2,
                            ),
                          )
                        : _ScheduleTimeColumn(
                            start: timeStart,
                            end: timeEnd,
                            accent: accent,
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.phone_android_rounded,
                                size: 14,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                widget.event.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: _dimScheduleColor(
                                    colors.onSurface,
                                    dimmed,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (widget.event.location != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            widget.event.location!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: _dimScheduleColor(
                                colors.onSurfaceVariant,
                                dimmed,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '手机日历',
                    style: TextStyle(
                      fontSize: 10,
                      color: _dimScheduleColor(colors.onSurfaceVariant, dimmed),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FixedScheduleCompactCard extends StatelessWidget {
  const _FixedScheduleCompactCard({
    required this.item,
    required this.isLight,
    required this.cardKey,
    required this.onTap,
    this.isDimmed = false,
  });

  final FixedScheduleItem item;
  final bool isLight;
  final bool isDimmed;
  final GlobalKey cardKey;
  final void Function(GlobalKey cardKey) onTap;

  String _recurrenceLabel() => switch (item.recurrence) {
    RecurrenceType.none => '',
    RecurrenceType.daily => '每天重复',
    RecurrenceType.weekly => '每周重复',
    RecurrenceType.monthly => '每月重复',
    RecurrenceType.yearly => '每年重复',
    RecurrenceType.weekdays => '工作日重复',
    RecurrenceType.customDays => '自定义重复',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dimmed = isDimmed;
    final accent = _dimScheduleColor(colors.primary, dimmed);
    final startLabel = item.startTime == null
        ? '时间待定'
        : AppTimeFormats.dateFormatter('HH:mm').format(
            DateTime.fromMillisecondsSinceEpoch(item.startTime!).toLocal(),
          );
    final endLabel = item.startTime == null
        ? null
        : item.endTime == null
        ? '结束待定'
        : AppTimeFormats.dateFormatter('HH:mm').format(
            DateTime.fromMillisecondsSinceEpoch(item.endTime!).toLocal(),
          );
    final supportingText = [
      if (_recurrenceLabel().isNotEmpty) _recurrenceLabel(),
      if (item.teamUuid?.trim().isNotEmpty == true) '团队日程',
      if (item.location?.trim().isNotEmpty == true) item.location!.trim(),
      if (item.remark?.trim().isNotEmpty == true) item.remark!.trim(),
    ].join(' · ');
    return OptionalLiquidGlassCard(
      key: cardKey,
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 14,
      tint: colors.primary.withValues(alpha: dimmed ? 0.09 : 0.16),
      fallbackDecoration: BoxDecoration(
        color: colors.surface.withValues(
          alpha: (isLight ? 0.97 : 0.75) * (dimmed ? 0.72 : 1.0),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.primary.withValues(alpha: dimmed ? 0.10 : 0.18),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onTap(cardKey),
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 3,
                      height: 38,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 50,
                    child: _ScheduleTimeColumn(
                      start: startLabel,
                      end: endLabel,
                      accent: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: _dimScheduleColor(
                                    colors.onSurface,
                                    dimmed,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _dimScheduleColor(
                                  colors.primaryContainer,
                                  dimmed,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '固定',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: _dimScheduleColor(
                                    colors.onPrimaryContainer,
                                    dimmed,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (supportingText.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            supportingText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: _dimScheduleColor(
                                colors.onSurfaceVariant,
                                dimmed,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: _dimScheduleColor(colors.onSurfaceVariant, dimmed),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseCompactCard extends StatefulWidget {
  final CourseItem course;
  final bool isLight;
  final bool isDimmed;
  final Function(GlobalKey cardKey) onTap;

  const _CourseCompactCard({
    required this.course,
    required this.isLight,
    this.isDimmed = false,
    required this.onTap,
  });

  @override
  State<_CourseCompactCard> createState() => _CourseCompactCardState();
}

class _CourseCompactCardState extends State<_CourseCompactCard> {
  late final GlobalKey _cardKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dimmed = widget.isDimmed;
    final String typeLabel = _lessonTypeLabel(widget.course.lessonType);

    return OptionalLiquidGlassCard(
      key: _cardKey,
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 14,
      tint: colorScheme.primary.withValues(alpha: dimmed ? 0.09 : 0.16),
      fallbackDecoration: BoxDecoration(
        color: colorScheme.surface.withValues(
          alpha: (widget.isLight ? 0.97 : 0.75) * (dimmed ? 0.72 : 1.0),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outline.withValues(
            alpha: (widget.isLight ? 0.06 : 0.12) * (dimmed ? 0.65 : 1.0),
          ),
          width: 1,
        ),
        boxShadow: widget.isLight && !dimmed
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.onTap(_cardKey),
          onLongPress: () => VersionHistorySheet.show(
            context,
            widget.course.uuid,
            'courses',
            widget.course.courseName,
          ),
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  // 左侧竖条
                  ExcludeSemantics(
                    child: Container(
                      width: 3,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(
                          alpha: dimmed ? 0.4 : 0.7,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  // 时间列
                  SizedBox(
                    width: 50,
                    child: _ScheduleTimeColumn(
                      start: _periodToTime(widget.course.startTime),
                      end: _periodToTime(widget.course.endTime),
                      accent: _dimScheduleColor(colorScheme.primary, dimmed),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // 课程名 + 地点教师
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.course.courseName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: _dimScheduleColor(
                                    colorScheme.onSurface,
                                    dimmed,
                                  ),
                                  height: 1.2,
                                ),
                              ),
                            ),
                            if (typeLabel.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.secondaryContainer
                                      .withValues(alpha: dimmed ? 0.46 : 0.8),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  typeLabel,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: _dimScheduleColor(
                                      colorScheme.onSecondaryContainer,
                                      dimmed,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.location_on_rounded,
                                size: 11,
                                color: colorScheme.onSurface.withValues(
                                  alpha: dimmed ? 0.24 : 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${widget.course.roomName}  ·  ${widget.course.teacherName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurface.withValues(
                                    alpha: dimmed ? 0.28 : 0.45,
                                  ),
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: colorScheme.onSurface.withValues(
                        alpha: dimmed ? 0.16 : 0.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanCompactCard extends StatelessWidget {
  const _PlanCompactCard({
    required this.block,
    required this.isLight,
    required this.onTap,
    this.isDimmed = false,
  });

  final TodoPlanBlock block;
  final bool isLight;
  final bool isDimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dimmed = isDimmed;
    final timeFormat = AppTimeFormats.dateFormatter('HH:mm');
    final start = timeFormat.format(
      DateTime.fromMillisecondsSinceEpoch(block.startTime),
    );
    final end = timeFormat.format(
      DateTime.fromMillisecondsSinceEpoch(block.endTime),
    );
    final baseStatusColor = _statusColor(block.status);
    final statusColor = _dimScheduleColor(baseStatusColor, dimmed);

    return OptionalLiquidGlassCard(
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 14,
      tint: baseStatusColor.withValues(alpha: dimmed ? 0.09 : 0.16),
      fallbackDecoration: BoxDecoration(
        color: colorScheme.surface.withValues(
          alpha: (isLight ? 0.97 : 0.75) * (dimmed ? 0.72 : 1.0),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: baseStatusColor.withValues(
            alpha: (isLight ? 0.16 : 0.24) * (dimmed ? 0.65 : 1.0),
          ),
          width: 1,
        ),
        boxShadow: isLight && !dimmed
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 3,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 50,
                    child: _ScheduleTimeColumn(
                      start: start,
                      end: end,
                      accent: statusColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                _statusIcon(block.status),
                                size: 14,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                block.titleSnapshot ?? '未命名规划',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: _dimScheduleColor(
                                    colorScheme.onSurface,
                                    dimmed,
                                  ),
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.event_note_rounded,
                                size: 11,
                                color: colorScheme.onSurface.withValues(
                                  alpha: dimmed ? 0.24 : 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${block.plannedMinutes} 分钟规划${block.remark?.isNotEmpty == true ? ' · ${block.remark}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurface.withValues(
                                    alpha: dimmed ? 0.28 : 0.45,
                                  ),
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: colorScheme.onSurface.withValues(
                        alpha: dimmed ? 0.16 : 0.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _statusIcon(TodoPlanStatus status) {
    switch (status) {
      case TodoPlanStatus.finished:
        return Icons.check_circle_rounded;
      case TodoPlanStatus.focusing:
        return Icons.play_circle_fill_rounded;
      case TodoPlanStatus.missed:
        return Icons.cancel_rounded;
      case TodoPlanStatus.skipped:
        return Icons.skip_next_rounded;
      case TodoPlanStatus.cancelled:
        return Icons.remove_circle_outline;
      default:
        return Icons.radio_button_unchecked;
    }
  }

  static Color _statusColor(TodoPlanStatus status) {
    switch (status) {
      case TodoPlanStatus.finished:
        return Colors.green;
      case TodoPlanStatus.focusing:
        return Colors.blue;
      case TodoPlanStatus.missed:
        return Colors.redAccent;
      case TodoPlanStatus.skipped:
        return Colors.orange;
      case TodoPlanStatus.cancelled:
        return Colors.grey;
      default:
        return Colors.deepPurple;
    }
  }
}

class _TodoCompactCard extends StatefulWidget {
  const _TodoCompactCard({
    required this.todo,
    required this.isLight,
    required this.onTap,
    this.isDimmed = false,
  });

  final TodoItem todo;
  final bool isLight;
  final bool isDimmed;
  final Function(GlobalKey cardKey) onTap;

  @override
  State<_TodoCompactCard> createState() => _TodoCompactCardState();
}

class _TodoCompactCardState extends State<_TodoCompactCard> {
  late final GlobalKey _cardKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dimmed = widget.isDimmed;
    final start = DateTime.fromMillisecondsSinceEpoch(
      widget.todo.createdDate ?? widget.todo.createdAt,
    ).toLocal();
    final end = widget.todo.dueDate!.toLocal();
    final now = DateTime.now();
    final baseStatusColor = widget.todo.isDone
        ? Colors.green
        : (end.isBefore(now) ? Colors.redAccent : Colors.amber.shade700);
    final statusColor = _dimScheduleColor(baseStatusColor, dimmed);
    final minutes = end.difference(start).inMinutes;

    return OptionalLiquidGlassCard(
      key: _cardKey,
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: 14,
      tint: baseStatusColor.withValues(alpha: dimmed ? 0.09 : 0.16),
      fallbackDecoration: BoxDecoration(
        color: colorScheme.surface.withValues(
          alpha: (widget.isLight ? 0.97 : 0.75) * (dimmed ? 0.72 : 1.0),
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: baseStatusColor.withValues(
            alpha: (widget.isLight ? 0.16 : 0.24) * (dimmed ? 0.65 : 1.0),
          ),
          width: 1,
        ),
        boxShadow: widget.isLight && !dimmed
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.onTap(_cardKey),
          onLongPress: () => VersionHistorySheet.show(
            context,
            widget.todo.id,
            'todos',
            widget.todo.title,
          ),
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 3,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 50,
                    child: _ScheduleTimeColumn(
                      start: AppTimeFormats.dateFormatter('HH:mm')
                          .format(start),
                      end: AppTimeFormats.dateFormatter('HH:mm').format(end),
                      accent: statusColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                widget.todo.isDone
                                    ? Icons.check_circle_rounded
                                    : Icons.task_alt_rounded,
                                size: 14,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                widget.todo.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: _dimScheduleColor(
                                    colorScheme.onSurface,
                                    dimmed,
                                  ),
                                  decoration: widget.todo.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.schedule_rounded,
                                size: 11,
                                color: colorScheme.onSurface.withValues(
                                  alpha: dimmed ? 0.24 : 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${minutes > 0 ? '$minutes 分钟' : '定时待办'}${widget.todo.remark?.isNotEmpty == true ? ' · ${widget.todo.remark}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurface.withValues(
                                    alpha: dimmed ? 0.28 : 0.45,
                                  ),
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: colorScheme.onSurface.withValues(
                        alpha: dimmed ? 0.16 : 0.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
