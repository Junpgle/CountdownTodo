part of 'course_screens.dart';

// ignore_for_file: unused_element, unused_element_parameter, annotate_overrides

abstract class _WeeklyCourseScreenStateBase extends State<WeeklyCourseScreen>
    with TickerProviderStateMixin {
  int _currentWeek = 1;
  List<int> _availableWeeks = [];
  List<CourseItem> _weekCourses = [];

  List<TodoItem> _allTodos = [];

  // 拆分：全天/跨天待办 和 日内局部待办
  Map<int, List<TodoItem>> _allDayTodosPerDay = {};
  Map<int, List<TodoItem>> _intraDayTodosPerDay = {};
  List<DeviceCalendarEvent> _deviceCalendarEvents = [];
  Map<int, List<DeviceCalendarEvent>> _allDayDeviceCalendarEventsPerDay = {};
  Map<int, List<DeviceCalendarEvent>> _timedDeviceCalendarEventsPerDay = {};

  bool _isLoading = true;
  DateTime? _semesterMonday;

  // 多学期支持
  List<SemesterInfo> _semesters = [];
  String _activeSemesterId = 'default';

  SemesterInfo? _semesterForDate(DateTime date);

  int _relativeWeekForDate(DateTime date, SemesterInfo semester);

  void _invalidatePlanPomodoroProgressIndex();

  List<TimeLogItem> _allTimeLogs = [];
  List<PomodoroRecord> _allPomodoroRecords = [];
  List<PomodoroTag> _pomodoroTags = [];
  List<TodoPlanBlock> _allPlanBlocks = [];
  List<FixedScheduleItem> _allFixedSchedules = [];
  Map<int, List<TimeLogItem>> _timeLogsPerDay = {};
  Map<int, List<PomodoroRecord>> _pomodorosPerDay = {};
  Map<int, List<TodoPlanBlock>> _planBlocksPerDay = {};
  Map<int, List<FixedScheduleItem>> _fixedSchedulesPerDay = {};
  final Set<String> _activeDataViews = {
    'courses',
    'fixedSchedules',
    'todos',
    'plans',
    'timeLogs',
    'pomodoros',
    'deviceCalendar',
  };
  String _weekPerspective = 'all'; // 'all' | 'schedule' | 'review' | 'custom'
  bool get _isReviewPerspective => _weekPerspective == 'review';
  bool _collapseFreeTime = true;

  // --- 🚀 视图模式分级 (1周, 2周, 1个月) ---
  int _viewMode = 0; // 0: 1周, 1: 2周, 2: 1个月
  DateTime _selectedMonth = DateTime.now();
  List<CourseItem> _allCourses = [];
  bool _isNextSlide = true;
  late final AnimationController _dragOffset;
  bool _dragCancelled = false;
  bool _reduceMotion = false;
  DateTime? _selectedMonthDay; // 平板模式下月视图选中的日期

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  late AnimationController _courseExpandCtrl;
  late Animation<double> _courseExpandAnim;

  final Map<String, GlobalKey> _courseCardKeys = {};
  final Map<String, GlobalKey> _todoCardKeys = {};
  final Map<String, GlobalKey> _planBlockCardKeys = {};
  final Map<String, GlobalKey> _timeLogCardKeys = {};
  final Map<String, GlobalKey> _pomodoroCardKeys = {};
  final Map<String, GlobalKey> _deviceCalendarCardKeys = {};
  final Map<String, GlobalKey> _fixedScheduleCardKeys = {};
  final Map<String, GlobalKey> _detailSidebarCardKeys = {};

  final GlobalKey _filterKey = GlobalKey();
  final GlobalKey _viewModeKey = GlobalKey();
  final GlobalKey _timeLogKey = GlobalKey();
  final GlobalKey _gridKey = GlobalKey();
  final GlobalKey _allDayKey = GlobalKey();
  final GlobalKey _dayHeaderKey = GlobalKey();

  bool _showCoachMarks = false;
  int _weekViewGeneration = 0;
  ValueKey<String>? _previousPeriodKey;

  ValueKey<String> get _periodKey => ValueKey(
    _viewMode == 0
        ? 'WeekView_${_currentWeek}_$_weekViewGeneration'
        : 'MonthView_${_selectedMonth.year}_${_selectedMonth.month}_mode${_viewMode}_$_weekViewGeneration',
  );

  void _beginPeriodChange(bool forward) {
    _previousPeriodKey = _periodKey;
    _isNextSlide = forward;
    _weekViewGeneration++;
    // Outgoing grids retain their own keys until the fade finishes. The new
    // grid only needs lookup entries for its own generation.
    _courseCardKeys.clear();
    _todoCardKeys.clear();
    _planBlockCardKeys.clear();
    _timeLogCardKeys.clear();
    _pomodoroCardKeys.clear();
    _fixedScheduleCardKeys.removeWhere((key, _) => key.startsWith('w'));
    _deviceCalendarCardKeys.removeWhere(
      (key, _) => key.startsWith('week') || key.startsWith('month-'),
    );
  }

  String get _weekKeyPrefix => 'w${_currentWeek}_g$_weekViewGeneration';

  GlobalKey _getCourseCardKey(
    String courseName,
    int weekday,
    int startTime, {
    String? courseUuid,
  }) {
    // Include current week and generation to avoid key collisions while
    // AnimatedSwitcher keeps outgoing and incoming week grids in the tree.
    final idPart = (courseUuid != null && courseUuid.isNotEmpty)
        ? courseUuid
        : courseName;
    final keyStr = '${_weekKeyPrefix}_${idPart}_${weekday}_$startTime';
    return _courseCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getTodoCardKey(String id, {int? weekday}) {
    final keyStr = weekday != null
        ? '${_weekKeyPrefix}_${id}_d$weekday'
        : '${_weekKeyPrefix}_$id';
    return _todoCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getPlanBlockCardKey(String id, int weekday) {
    final keyStr = '${_weekKeyPrefix}_${id}_d$weekday';
    return _planBlockCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getTimeLogCardKey(String id, {int? weekday}) {
    final keyStr = weekday != null
        ? '${_weekKeyPrefix}_${id}_d$weekday'
        : '${_weekKeyPrefix}_$id';
    return _timeLogCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getPomodoroCardKey(String id, {int? weekday}) {
    final keyStr = weekday != null
        ? '${_weekKeyPrefix}_${id}_d$weekday'
        : '${_weekKeyPrefix}_$id';
    return _pomodoroCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getDeviceCalendarCardKey(
    String eventId,
    String dateKey, {
    String surface = 'week',
  }) {
    final periodKey = surface.startsWith('week')
        ? _weekKeyPrefix
        : 'm${_selectedMonth.year}_${_selectedMonth.month}_mode$_viewMode';
    final keyStr = '${surface}_${periodKey}_${eventId}_$dateKey';
    return _deviceCalendarCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getFixedScheduleCardKey(String scheduleId, int weekday) {
    final keyStr = '${_weekKeyPrefix}_${scheduleId}_d$weekday';
    return _fixedScheduleCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getFixedScheduleSidebarKey(
    String scheduleId,
    String? sourceDate, {
    String surface = 'sidebar',
  }) {
    final keyStr = '${surface}_${scheduleId}_${sourceDate ?? 'schedule'}';
    return _fixedScheduleCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getDetailSidebarCardKey(
    String type,
    String itemId,
    String? sourceDate, {
    String surface = 'sidebar',
  }) {
    final keyStr = '${surface}_${type}_${sourceDate ?? 'selected'}_$itemId';
    return _detailSidebarCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  // 时间轴参数配置
  final double timeColumnWidth = 45.0;
  final int startHour = 6;
  final int endHour = 24;

  // 自适应空闲时间压缩：统一记录所有被扣除的绝对时间区间。
  List<_HiddenTimeRange> _hiddenTimeRanges = const [];
  double? _lunchCardStartMinute;
  double _lunchCardDuration = 0.0;
  String _lunchCollapseText = '';

  DateTime? _lastModeSwitch;

  // --- 🚀 性能优化: 预先按日期分组数据 (避免在动画期间重复计算) ---
  Map<String, List<CourseItem>> _monthCourseMap = {};
  Map<String, List<TodoItem>> _monthTodoMap = {};
  Map<String, List<TodoItem>> _monthCrossDayTodoMap = {};
  Map<String, List<TimeLogItem>> _monthLogMap = {};
  Map<String, List<PomodoroRecord>> _monthPomMap = {};
  Map<String, List<TodoPlanBlock>> _monthPlanMap = {};
  Map<String, List<FixedScheduleItem>> _monthFixedScheduleMap = {};
  Map<String, List<DeviceCalendarEvent>> _monthDeviceCalendarMap = {};
  bool _monthDataPrepared = false;
  final int _maxExpandedSpanDays = 366;
  final _todoIndexCache = _IdentityIndexCache<TodoItem>();
  final _timeLogIndexCache = _IdentityIndexCache<TimeLogItem>();
  final _pomodoroIndexCache = _IdentityIndexCache<PomodoroRecord>();
  final _courseIndexCache = _IdentityIndexCache<CourseItem>();
  void initState();
  void dispose();
  Future<void> _loadData();
  Future<void> _reloadFixedSchedules();
  void _reloadFixedSchedulesOnRefresh();

  DateTime? _fixedScheduleDate(FixedScheduleItem item) {
    final parsed = DateTime.tryParse(item.date);
    if (parsed == null) return null;
    return CalendarDateMath.dateOnly(parsed);
  }

  String _fixedScheduleTimeLabel(FixedScheduleItem item) {
    if (item.startTime == null) return '时间待定';
    final start = DateTime.fromMillisecondsSinceEpoch(item.startTime!);
    if (item.endTime == null) {
      return '${AppTimeFormats.clock(start)} · 结束待定';
    }
    final end = DateTime.fromMillisecondsSinceEpoch(item.endTime!);
    return AppTimeFormats.range(start, end);
  }

  String _formatEventDuration(int seconds) {
    return formatDurationHMin(seconds);
  }

  String _formatPomodoroDuration(int seconds) {
    return formatDurationHMin(seconds);
  }

  Future<void> _openFixedScheduleDetail(
    FixedScheduleItem item, {
    GlobalKey? sourceKey,
    Color? sourceColor,
    BorderRadius? sourceBorderRadius,
  }) async {
    final page = FixedScheduleDetailScreen(
      username: widget.username,
      item: item,
      onCreateRelatedTodo: widget.onCreateRelatedTodo,
    );
    final result = sourceKey == null
        ? await Navigator.of(context).push<FixedScheduleItem>(
            PageTransitions.material(builder: (_) => page),
          )
        : await PageTransitions.pushFromRect<FixedScheduleItem>(
            context: context,
            page: page,
            sourceKey: sourceKey,
            sourceColor: sourceColor,
            sourceBorderRadius:
                sourceBorderRadius ??
                const BorderRadius.all(Radius.circular(4)),
            placeholderIcon: Icons.event_available_rounded,
          );
    if (mounted && result != null) await _reloadFixedSchedules();
  }

  Future<void> _loadDeviceCalendarEventsForCurrentWeek();
  Future<void> _loadDeviceCalendarEventsForCurrentView();
  void _updateWeekCourses();
  void _checkCoachMarks();
  void _groupDataForMonthView();
  void _forEachExpandedDay({
    required DateTime start,
    required DateTime end,
    required String debugLabel,
    required void Function(DateTime day) onDay,
  });
  TodoItem _createRecurringOccurrence(TodoItem todo, DateTime targetDay);
  List<TodoItem> _expandRecurringTodo(TodoItem todo, DateTime weekStart);
  void _updateWeekTodos();
  void _updateWeekDeviceCalendarEvents();
  void _updateMonthDeviceCalendarEvents();
  void _updateWeekTimeLogsPomodorosAndPlans();
  void _updateWeekFixedSchedules();
  void _syncPowerSavePulse();
  void _changeWeek(int delta);
  void _jumpToWeek(int newWeek);
  void _toggleViewMode(int mode);
  void _changeMonth(int delta);
  String _getWeekLabel();
  String _getBiWeekLabel();
  void _showWeekJumpDialog();
  void _jumpToCurrentWeek();
  List<dynamic> _dayDetailItems(DateTime day);
  Widget _buildMonthDaySidebar(
    DateTime day, {
    List<dynamic>? dayItems,
    VoidCallback? onClose,
    String keyScope = 'sidebar',
  });
  Widget _buildDetailSidebarItem(
    BuildContext context,
    dynamic item, [
    String? sourceDate,
    String surface = 'sidebar',
  ]);
  void _handleFilterSelection(String value);
  double _filterMenuWidth(BuildContext context);
  int get _selectedFilterCount;
  Widget _buildFilterMenuHeader();
  Widget _buildFilterMenuDivider();
  Widget _buildFilterSectionLabel(String label);
  Widget _buildPerspectivePresetsRow();
  Widget _buildCheckableMenuItem(String key, String label);
  Widget _buildFilterActionItem(
    String value,
    String label,
    IconData icon,
    Color color,
  );
  DateTime? _getMondayOfCurrentWeek();
  void _checkCollapsedSlots();
  double get _totalHiddenMinutes;
  double _mapTimeToVirtualMinutes(int hour, int minute);
  double _timeToY(int hour, int minute, double minuteHeight);
  Color _getCourseColor(String courseName);
  Color _harmonizeWeekEventColor(
    Color rawColor, {
    double opacity = 0.85,
    double maxSaturation = 0.52,
  });
  Color get _weekLazyLoadPlaceholderColor;
  ({int titleMaxLines, int subMaxLines, bool showSubtitle})
  _computeCardTextLayout({
    required String title,
    required String? subtitle,
    required double width,
    required double height,
    required double effectiveHeight,
    required double titleFontSize,
    required double subFontSize,
    double extraReservedHeight = 0.0,
    double horizontalPadding = 6.0,
  });
  void _showAggregatedTimelineSheet(
    BuildContext context,
    int weekday,
    List<Object> items,
  );
  void _collectTodoGridEvents(_WeeklyGridLayerContext ctx);
  void _collectTimeLogGridEvents(_WeeklyGridLayerContext ctx);
  void _collectPlanBlockGridEvents(_WeeklyGridLayerContext ctx);
  void _collectFixedScheduleGridEvents(_WeeklyGridLayerContext ctx);
  void _collectPomodoroGridEvents(_WeeklyGridLayerContext ctx);
  void _collectDeviceCalendarGridEvents(_WeeklyGridLayerContext ctx);
  void _collectCourseGridEvents(_WeeklyGridLayerContext ctx);
  void _showAllDayTodos(
    BuildContext context,
    List<TodoItem> todos,
    String dateStr,
  );
  void _showDeviceCalendarEventDetail(
    BuildContext context,
    DeviceCalendarEvent event, {
    GlobalKey? sourceKey,
    Color? sourceColor,
  });
  Widget _buildAllDayHeaderRow(DateTime? monday);
  bool _timeRangesOverlap(
    int startA,
    int endAExclusive,
    int startB,
    int endBExclusive,
  );
  bool _isRecordAssociatedWithPlan(PomodoroRecord record, TodoPlanBlock plan);
  Map<String, dynamic> _calculatePlanPomodoroProgress(TodoPlanBlock plan);
  bool _isPomodoroAssociatedWithPlan(PomodoroRecord record);
  Widget _buildHeader(DateTime? monday);
  bool _isHourCollapsed(int hour);
  String _formatMinute(double minute);
  String _buildLunchCollapseText(
    double rangeStart,
    double rangeEnd,
    double pre,
    double post,
  );
  Widget _buildGrid(double cellWidth, double minuteHeight);
  Widget _buildTodaySidebar();
  Widget build(BuildContext context);
  Widget _buildSkeleton();
  Widget _buildSkeletonBox(
    double cellWidth,
    double top,
    double height,
    int dayIndex,
    Color color,
  );
  void _showDayDetailSheet(DateTime day);
}
