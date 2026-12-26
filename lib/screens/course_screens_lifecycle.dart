part of 'course_screens.dart';

// ignore_for_file: annotate_overrides, unused_element, unused_element_parameter

mixin _WeeklyCourseLifecycle on _WeeklyCourseScreenStateBase {
  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _pulseAnimation = Tween<double>(
      begin: 0.3,
      end: 1.0,
    ).animate(_pulseController.drive(CurveTween(curve: Curves.easeInOut)));
    _courseExpandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _courseExpandAnim = _courseExpandCtrl.drive(
      CurveTween(curve: Curves.easeOutCubic),
    );
    _dragOffset = AnimationController.unbounded(vsync: this);
    PowerSaveModeService.enabledListenable.addListener(_syncPowerSavePulse);
    DeviceCalendarReadService.revision.addListener(_reloadDeviceCalendar);
    StorageService.scopedDataRefreshNotifier.addListener(
      _reloadFixedSchedulesOnRefresh,
    );
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        !PageTransitions.animationsEnabled;
    if (_reduceMotion) {
      _courseExpandCtrl.value = 1;
      _dragOffset.value = 0;
    }
    _syncPowerSavePulse();
  }

  @override
  void dispose() {
    PowerSaveModeService.enabledListenable.removeListener(_syncPowerSavePulse);
    _pulseController.dispose();
    _courseExpandCtrl.dispose();
    _dragOffset.dispose();
    DeviceCalendarReadService.revision.removeListener(_reloadDeviceCalendar);
    StorageService.scopedDataRefreshNotifier.removeListener(
      _reloadFixedSchedulesOnRefresh,
    );
    super.dispose();
  }

  void _reloadDeviceCalendar() {
    _loadDeviceCalendarEventsForCurrentView().then((_) {
      if (!mounted) return;
      _checkCollapsedSlots();
      setState(() {});
    });
  }

  void _syncPowerSavePulse() {
    final now = DateTime.now();
    final monday = _getMondayOfCurrentWeek();
    final dayIndex = monday == null
        ? -1
        : CalendarDateMath.daysBetween(monday, now);
    final hasMarker =
        now.hour >= startHour &&
        now.hour <= endHour &&
        dayIndex >= 0 &&
        dayIndex < 7;
    if (!_reduceMotion &&
        _viewMode == 0 &&
        (_isLoading || hasMarker) &&
        AndroidEnergyPolicy.shouldRunDecorativeMotion) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(
          reverse: true,
          count: AndroidEnergyPolicy.decorativeRepeatCount(androidCount: 5),
        );
      }
    } else {
      _pulseController.value = 1;
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    // 🚀 核心优化：并行加载所有基础数据，消除重复调用
    final results = await Future.wait([
      CourseService.getAllCourses(widget.username),
      StorageService.getTodosReadOnly(widget.username),
      StorageService.getTimeLogs(widget.username),
      PomodoroService.getRecords(),
      PomodoroService.getTags(),
      StorageService.getPlanBlocks(widget.username),
      StorageService.getSemesterStart(),
      StorageService.getSemesters(), // 加载学期列表
      StorageService.getActiveSemesterId(),
      StorageService.getFixedSchedules(widget.username),
    ]);

    // 🚀 核心优化：等待 300ms 让进入页面的过渡动画彻底完成
    // 避免在动画期间进行大量 CPU 计算导致界面掉帧
    if (!_reduceMotion) {
      await Future.delayed(const Duration(milliseconds: 300));
    }

    if (!mounted) return;

    _allCourses = results[0] as List<CourseItem>;
    final List<TodoItem> allTodosRaw = results[1] as List<TodoItem>;
    final List<TimeLogItem> allLogsRaw = results[2] as List<TimeLogItem>;
    _allPomodoroRecords = results[3] as List<PomodoroRecord>;
    _pomodoroTags = results[4] as List<PomodoroTag>;
    DateTime? semStart = results[6] as DateTime?;
    _semesters = results[7] as List<SemesterInfo>;
    _activeSemesterId = CourseScheduleSemantics.canonicalSemesterId(
      results[8] as String?,
    );

    // 如果没有学期数据，从旧的 semesterStart 创建默认学期
    if (_semesters.isEmpty && semStart != null) {
      _semesters = [
        SemesterInfo(
          id: 'default',
          name: '当前学期',
          startDate: semStart,
          isCurrent: true,
        ),
      ];
    }

    // 按开学日期排序学期
    _semesters.sort((a, b) => a.startDate.compareTo(b.startDate));

    // 不过滤课程，保留所有学期的课程
    // 课程会根据周次自动判断属于哪个学期

    // 1. 处理课程相关数据 - 收集所有学期的所有周次
    if (_allCourses.isNotEmpty) {
      _availableWeeks = _allCourses.map((c) => c.weekIndex).toSet().toList();
      _availableWeeks.sort();
    } else {
      _availableWeeks = List.generate(20, (index) => index + 1);
    }

    // 2. 处理待办
    _allTodos = allTodosRaw.where((t) => !t.isDeleted).toList();

    // 3. 处理日志
    _allTimeLogs = allLogsRaw.where((l) => !l.isDeleted).toList();

    // 4. 计算学期起始周。优先使用用户明确选择的学期；没有有效选择时
    // 使用当前日期所在的学期，最后才回退到最近的学期。
    _allPlanBlocks = (results[5] as List<TodoPlanBlock>)
        .where((p) => !p.isDeleted)
        .toList();
    _allFixedSchedules = (results[9] as List<FixedScheduleItem>)
        .where(
          (item) =>
              !item.isDeleted && item.status != FixedScheduleStatus.cancelled,
        )
        .toList();

    if (_semesters.isNotEmpty) {
      SemesterInfo? anchorSemester;
      for (final semester in _semesters) {
        if (CourseScheduleSemantics.canonicalSemesterId(semester.id) ==
            _activeSemesterId) {
          anchorSemester = semester;
          break;
        }
      }
      anchorSemester ??= _semesterForDate(DateTime.now());
      semStart = anchorSemester?.startDate ?? _semesters.last.startDate;
      if (anchorSemester != null) {
        _activeSemesterId = CourseScheduleSemantics.canonicalSemesterId(
          anchorSemester.id,
        );
      }
      _semesterMonday = CourseScheduleSemantics.mondayOf(semStart);
    } else if (semStart != null) {
      _semesterMonday = CourseScheduleSemantics.mondayOf(semStart);
    } else if (_allCourses.isNotEmpty) {
      final sortedCourses = List<CourseItem>.from(_allCourses)
        ..sort((a, b) => a.weekIndex.compareTo(b.weekIndex));
      final firstCourse = sortedCourses.first;
      if (firstCourse.date.isNotEmpty) {
        DateTime firstCourseDate = AppTimeFormats.dateFormatter('yyyy-MM-dd')
            .parse(firstCourse.date);
        _semesterMonday = CalendarDateMath.addDays(
          firstCourseDate,
          -(firstCourse.weekday - 1) -
              ((firstCourse.weekIndex > 0 ? firstCourse.weekIndex : 1) - 1) * 7,
        );
      }
    }

    if (_semesterMonday == null) {
      DateTime now = DateTime.now();
      _semesterMonday = CourseScheduleSemantics.mondayOf(now);
    }

    // 5. 计算当前周 - 基于选中的/当前学期
    DateTime now = DateTime.now();
    final calculatedWeek = CourseScheduleSemantics.weekIndexForDate(
      _semesterMonday!,
      now,
    );
    _currentWeek = calculatedWeek < 1 ? 1 : calculatedWeek;

    // 6. 获取当前周课程 - 根据当前周次找到对应的学期，然后过滤课程
    _updateWeekCourses();

    // 7. 月视图数据按需构建，避免首次进入课程页就做全量逐日展开
    _monthDataPrepared = false;
    if (_viewMode == 2) {
      _groupDataForMonthView();
    }
    _updateWeekTodos();
    _updateWeekTimeLogsPomodorosAndPlans();
    _updateWeekFixedSchedules();
    await _loadDeviceCalendarEventsForCurrentView();
    _checkCollapsedSlots();

    if (mounted) {
      setState(() => _isLoading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          if (!_reduceMotion) _courseExpandCtrl.forward();
          _syncPowerSavePulse();
        }
        _checkCoachMarks();
      });
    }
  }

  void _reloadFixedSchedulesOnRefresh() {
    final signal = StorageService.scopedDataRefreshNotifier.value;
    if (!signal.affects(DataRefreshDomain.fixedSchedules)) return;
    unawaited(_reloadFixedSchedules());
  }

  Future<void> _reloadFixedSchedules() async {
    final schedules = await StorageService.getFixedSchedules(widget.username);
    if (!mounted) return;

    setState(() {
      _allFixedSchedules = schedules
          .where(
            (item) =>
                !item.isDeleted && item.status != FixedScheduleStatus.cancelled,
          )
          .toList();
      _updateWeekFixedSchedules();
      if (_monthDataPrepared) _groupDataForMonthView();
    });
    _checkCollapsedSlots();
  }

  /// 根据当前周次找到对应的学期，然后过滤课程
  void _updateWeekCourses() {
    // 根据当前周次计算对应的日期
    if (_semesterMonday == null) return;

    // 计算当前周次对应的周一日期
    final currentWeekMonday = CalendarDateMath.addDays(
      _semesterMonday!,
      (_currentWeek - 1) * 7,
    );

    final targetSemester = _semesterForDate(currentWeekMonday);
    final targetSemesterId = targetSemester?.id ?? 'default';
    final relativeWeek = targetSemester == null
        ? _currentWeek
        : _relativeWeekForDate(currentWeekMonday, targetSemester);

    // 过滤课程：只显示当前学期当前相对周次的课程
    _weekCourses = _allCourses
        .where(
          (c) =>
              CourseScheduleSemantics.canonicalSemesterId(c.semesterId) ==
                  CourseScheduleSemantics.canonicalSemesterId(
                    targetSemesterId,
                  ) &&
              c.weekIndex == relativeWeek,
        )
        .toList();
  }

  void _updateWeekFixedSchedules() {
    _fixedSchedulesPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};
    if (_semesterMonday == null) return;

    final weekStart = DateTime(
      _semesterMonday!.year,
      _semesterMonday!.month,
      _semesterMonday!.day + (_currentWeek - 1) * 7,
    );
    for (final item in _allFixedSchedules) {
      final date = _fixedScheduleDate(item);
      if (date == null) continue;
      final weekday = CalendarDateMath.daysBetween(weekStart, date) + 1;
      if (weekday < 1 || weekday > 7) continue;
      _fixedSchedulesPerDay[weekday]!.add(item);
    }

    for (final schedules in _fixedSchedulesPerDay.values) {
      schedules.sort((a, b) {
        if (a.startTime == null && b.startTime == null) {
          return a.title.compareTo(b.title);
        }
        if (a.startTime == null) return -1;
        if (b.startTime == null) return 1;
        final timeOrder = a.startTime!.compareTo(b.startTime!);
        return timeOrder != 0 ? timeOrder : a.title.compareTo(b.title);
      });
    }
  }

  SemesterInfo? _semesterForDate(DateTime date) {
    if (_semesters.isEmpty) return null;

    final normalizedDate = CalendarDateMath.dateOnly(date);
    for (final semester in _semesters) {
      final start = CalendarDateMath.dateOnly(semester.startDate);
      final end = semester.endDate == null
          ? CalendarDateMath.addDays(start, 120)
          : DateTime(
              semester.endDate!.year,
              semester.endDate!.month,
              semester.endDate!.day,
            );
      final weekEnd = CalendarDateMath.addDays(normalizedDate, 6);
      if (!weekEnd.isBefore(start) && !normalizedDate.isAfter(end)) {
        return semester;
      }
    }

    // 学期之间的空档归到最近一个已经开始的学期；在首个学期之前则
    // 使用首个学期。这样不会因为“找不到精确范围”而跳回最早学期。
    for (var index = _semesters.length - 1; index >= 0; index--) {
      final semester = _semesters[index];
      final start = CalendarDateMath.dateOnly(semester.startDate);
      if (!normalizedDate.isBefore(start)) return semester;
    }
    return _semesters.first;
  }

  int _relativeWeekForDate(DateTime date, SemesterInfo semester) {
    final start = CalendarDateMath.dateOnly(semester.startDate);
    final week = CourseScheduleSemantics.weekIndexForDate(start, date);
    return week < 1 ? 1 : week;
  }

  Future<void> _loadDeviceCalendarEventsForCurrentWeek() async {
    final requestedMode = _viewMode;
    final requestedWeek = _currentWeek;
    final requestedMonth = _selectedMonth;
    final range = _getDeviceCalendarReadRange();

    bool stillShowingRequestedPeriod() {
      return mounted &&
          _viewMode == requestedMode &&
          _currentWeek == requestedWeek &&
          _selectedMonth.year == requestedMonth.year &&
          _selectedMonth.month == requestedMonth.month;
    }

    if (!DeviceCalendarReadService.isSupported ||
        !await DeviceCalendarReadService.isEnabled()) {
      if (!stillShowingRequestedPeriod()) return;
      _deviceCalendarEvents = [];
      _updateWeekDeviceCalendarEvents();
      _updateMonthDeviceCalendarEvents();
      return;
    }

    try {
      final events = await DeviceCalendarReadService.readEvents(
        start: range.start,
        end: range.end,
      );
      if (!stillShowingRequestedPeriod()) return;
      _deviceCalendarEvents = events;
    } catch (_) {
      // A provider can disappear or reject access while the page is open.
      // Keep the app's own calendar usable and simply hide external entries.
      if (!stillShowingRequestedPeriod()) return;
      _deviceCalendarEvents = [];
    }
    _updateWeekDeviceCalendarEvents();
    _updateMonthDeviceCalendarEvents();
  }

  Future<void> _loadDeviceCalendarEventsForCurrentView() async {
    await _loadDeviceCalendarEventsForCurrentWeek();
  }

  ({DateTime start, DateTime end}) _getDeviceCalendarReadRange() {
    if (_viewMode == 2) {
      return (
        start: DeviceCalendarReadService.monthGridStart(_selectedMonth),
        end: DeviceCalendarReadService.monthGridEnd(_selectedMonth),
      );
    }

    final monday = _getMondayOfCurrentWeek();
    if (monday == null) {
      final today = DateTime.now();
      return (
        start: CalendarDateMath.dateOnly(today),
        end: AppTimeFormats.localDayStartOffset(today, 14),
      );
    }

    final weekStart = CalendarDateMath.dateOnly(monday);
    if (_viewMode == 1) {
      return (start: weekStart, end: CalendarDateMath.addDays(weekStart, 14));
    }

    // The initial homepage query and the week view use the same month-grid
    // window. This lets all three views share one in-memory provider read.
    final now = DateTime.now();
    final currentWeekStart = CourseScheduleSemantics.mondayOf(now);
    final anchor = DateUtils.isSameDay(weekStart, currentWeekStart)
        ? _selectedMonth
        : CalendarDateMath.addDays(weekStart, 3);
    return (
      start: DeviceCalendarReadService.monthGridStart(anchor),
      end: DeviceCalendarReadService.monthGridEnd(anchor),
    );
  }

  void _updateWeekDeviceCalendarEvents() {
    _allDayDeviceCalendarEventsPerDay = {
      1: [],
      2: [],
      3: [],
      4: [],
      5: [],
      6: [],
      7: [],
    };
    _timedDeviceCalendarEventsPerDay = {
      1: [],
      2: [],
      3: [],
      4: [],
      5: [],
      6: [],
      7: [],
    };
    final monday = _semesterMonday;
    if (monday == null) return;
    final weekStart = DateTime(
      monday.year,
      monday.month,
      monday.day + (_currentWeek - 1) * 7,
    );
    for (var dayIndex = 1; dayIndex <= 7; dayIndex++) {
      final dayStart = CalendarDateMath.addDays(weekStart, dayIndex - 1);
      final dayEnd = CalendarDateMath.addDays(dayStart, 1);
      for (final event in _deviceCalendarEvents) {
        if (!event.overlaps(dayStart, dayEnd)) continue;
        if (event.allDay) {
          _allDayDeviceCalendarEventsPerDay[dayIndex]!.add(event);
        } else {
          _timedDeviceCalendarEventsPerDay[dayIndex]!.add(event);
        }
      }
    }
    for (var dayIndex = 1; dayIndex <= 7; dayIndex++) {
      _allDayDeviceCalendarEventsPerDay[dayIndex]!.sort(
        (a, b) => a.title.compareTo(b.title),
      );
      _timedDeviceCalendarEventsPerDay[dayIndex]!.sort(
        (a, b) => a.start.compareTo(b.start),
      );
    }
  }

  void _updateMonthDeviceCalendarEvents() {
    final grouped = <String, List<DeviceCalendarEvent>>{};
    final df = AppTimeFormats.dateFormatter('yyyy-MM-dd');

    for (final event in _deviceCalendarEvents) {
      final firstDay = CalendarDateMath.dateOnly(event.start);
      final lastDay = CalendarDateMath.dateOnly(event.end);
      final spanDays = CalendarDateMath.daysBetween(firstDay, lastDay);
      if (spanDays < 0 || spanDays > _maxExpandedSpanDays) continue;

      for (var offset = 0; offset <= spanDays; offset++) {
        final day = CalendarDateMath.addDays(firstDay, offset);
        if (!event.overlaps(day, CalendarDateMath.addDays(day, 1))) continue;
        grouped.putIfAbsent(df.format(day), () => []).add(event);
      }
    }

    for (final events in grouped.values) {
      events.sort((a, b) {
        final startOrder = a.start.compareTo(b.start);
        return startOrder != 0 ? startOrder : a.title.compareTo(b.title);
      });
    }
    _monthDeviceCalendarMap = grouped;
  }

  void _checkCoachMarks() async {
    if (!mounted || _showCoachMarks) return;

    final hasShown = await FeatureTipService.hasTipBeenShown(
      'course_screen_guide',
    );
    if (hasShown || !mounted) return;

    setState(() {
      _showCoachMarks = true;
    });

    CoachMarkOverlay.show(
      context: context,
      steps: [
        CoachMarkStep(
          targetKey: _viewModeKey,
          title: '视图切换',
          description: '在这里切换单周、双周和月视图。单双周视图支持自适应折叠空闲时间，月视图方便概览整月安排。',
        ),
        CoachMarkStep(
          targetKey: _filterKey,
          title: '数据筛选',
          description: '可以在这里勾选要在时间轴上显示的数据，比如待办、时间日志、番茄钟、今日规划等。',
        ),
        CoachMarkStep(
          targetKey: _timeLogKey,
          title: '记录日志',
          description: '点击这里可以快速进入时间日志页面，手动记录你花费的时间。',
        ),
        CoachMarkStep(
          targetKey: _allDayKey,
          title: '全天待办',
          description: '全天的待办会在顶部展示。',
        ),
        if (MediaQuery.sizeOf(context).width > 900)
          CoachMarkStep(
            targetKey: _dayHeaderKey,
            title: '单日所有任务',
            description: '宽屏设备下，点击表头上的某一天，还可以在侧边快速查看当天的所有任务！',
          ),
        CoachMarkStep(
          targetKey: _gridKey,
          title: '查看详情',
          description: '在日历网格中，点击任意一块课程、待办或日志，都能查看详细信息并进行编辑操作哦！',
        ),
      ],
      onFinish: () {
        if (mounted) {
          setState(() {
            _showCoachMarks = false;
          });
        }
        FeatureTipService.markTipShown('course_screen_guide');
      },
      onSkip: () {
        if (mounted) {
          setState(() {
            _showCoachMarks = false;
          });
        }
        FeatureTipService.markTipShown('course_screen_guide');
      },
    );
  }

  void _groupDataForMonthView() {
    _monthDataPrepared = true;
    _monthCourseMap = {};
    _monthTodoMap = {};
    _monthCrossDayTodoMap = {};
    _monthLogMap = {};
    _monthPomMap = {};
    _monthPlanMap = {};
    _monthFixedScheduleMap = {};
    _monthDeviceCalendarMap = {};

    final df = AppTimeFormats.dateFormatter('yyyy-MM-dd');

    final semesterMondays = <String, DateTime>{
      for (final semester in _semesters)
        CourseScheduleSemantics.canonicalSemesterId(semester.id):
            CourseScheduleSemantics.mondayOf(semester.startDate),
    };
    if (_semesterMonday != null) {
      semesterMondays.putIfAbsent('default', () => _semesterMonday!);
    }

    // 1. 课程分组
    for (var c in _allCourses) {
      if (c.date.isNotEmpty) {
        _monthCourseMap.putIfAbsent(c.date, () => []).add(c);
      } else if (c.weekIndex > 0) {
        final monday =
            semesterMondays[CourseScheduleSemantics.canonicalSemesterId(
              c.semesterId,
            )];
        if (monday == null) continue;
        final date = CalendarDateMath.addDays(
          monday,
          (c.weekIndex - 1) * 7 + c.weekday - 1,
        );
        _monthCourseMap.putIfAbsent(df.format(date), () => []).add(c);
      }
    }

    // 2. 待办分组 (优化：减少 DateFormat 调用)
    final recurrenceIndex = TodoRecurrenceCalendarIndex(_allTodos);
    for (var t in _allTodos) {
      if (!recurrenceIndex.shouldDisplayPersisted(t)) continue;
      DateTime tStart = DateTime.fromMillisecondsSinceEpoch(
        t.createdDate ?? t.createdAt,
      ).toLocal();
      DateTime tEnd = t.dueDate ?? tStart.add(const Duration(hours: 1));

      bool isAllDay =
          t.dueDate != null &&
          tStart.hour == 0 &&
          tStart.minute == 0 &&
          t.dueDate!.hour == 23 &&
          t.dueDate!.minute == 59;
      bool isAcross = !AppTimeFormats.isSameDay(tStart, tEnd);

      _forEachExpandedDay(
        start: tStart,
        end: tEnd,
        debugLabel: 'todo:${t.id}',
        onDay: (cursor) {
          final dStr = df.format(cursor);
          if (isAllDay || isAcross) {
            _monthCrossDayTodoMap.putIfAbsent(dStr, () => []).add(t);
          } else {
            _monthTodoMap.putIfAbsent(dStr, () => []).add(t);
          }
        },
      );
    }

    // 3. 日志与番茄钟
    for (var l in _allTimeLogs) {
      DateTime lStart = DateTime.fromMillisecondsSinceEpoch(l.startTime)
          .toLocal();
      DateTime lEnd = DateTime.fromMillisecondsSinceEpoch(l.endTime).toLocal();
      _forEachExpandedDay(
        start: lStart,
        end: lEnd,
        debugLabel: 'timeLog:${l.id}',
        onDay: (cursor) {
          _monthLogMap.putIfAbsent(df.format(cursor), () => []).add(l);
        },
      );
    }

    for (var p in _allPomodoroRecords) {
      if (p.startTime <= 0) continue;
      DateTime pStart = DateTime.fromMillisecondsSinceEpoch(p.startTime)
          .toLocal();
      int pEndMs = p.endTime ?? (p.startTime + p.effectiveDuration * 1000);
      DateTime pEnd = DateTime.fromMillisecondsSinceEpoch(pEndMs).toLocal();
      _forEachExpandedDay(
        start: pStart,
        end: pEnd,
        debugLabel: 'pomodoro:${p.uuid}',
        onDay: (cursor) {
          _monthPomMap.putIfAbsent(df.format(cursor), () => []).add(p);
        },
      );
    }

    for (var plan in _allPlanBlocks) {
      if (plan.startTime <= 0 || plan.endTime <= plan.startTime) continue;
      final start = DateTime.fromMillisecondsSinceEpoch(plan.startTime)
          .toLocal();
      final end = DateTime.fromMillisecondsSinceEpoch(plan.endTime).toLocal();
      _forEachExpandedDay(
        start: start,
        end: end,
        debugLabel: 'plan:${plan.uuid}',
        onDay: (cursor) {
          _monthPlanMap.putIfAbsent(df.format(cursor), () => []).add(plan);
        },
      );
    }

    for (final schedule in _allFixedSchedules) {
      final date = _fixedScheduleDate(schedule);
      if (date == null) continue;
      _monthFixedScheduleMap
          .putIfAbsent(df.format(date), () => [])
          .add(schedule);
    }

    _updateMonthDeviceCalendarEvents();
  }

  void _forEachExpandedDay({
    required DateTime start,
    required DateTime end,
    required String debugLabel,
    required void Function(DateTime day) onDay,
  }) {
    final dayStart = CalendarDateMath.dateOnly(start);
    final endDay = CalendarDateMath.dateOnly(end);
    // These records use half-open [start, end) intervals. An end exactly at
    // midnight belongs to the previous day; keep zero-length point records on
    // their start day for date-only todo compatibility.
    final lastDay = end.isAfter(start) && end.isAtSameMomentAs(endDay)
        ? CalendarDateMath.addDays(endDay, -1)
        : endDay;
    final spanDays = CalendarDateMath.daysBetween(dayStart, lastDay);

    if (spanDays < 0) {
      // debugPrint(
      //     '[CourseScreen] Skip invalid span for $debugLabel: start=$start end=$end');
      return;
    }
    if (spanDays > _maxExpandedSpanDays) {
      // debugPrint(
      //     '[CourseScreen] Skip oversized span for $debugLabel: ${spanDays + 1} days');
      return;
    }

    var cursor = dayStart;
    while (!cursor.isAfter(lastDay)) {
      onDay(cursor);
      cursor = CalendarDateMath.addDays(cursor, 1);
    }
  }

  TodoItem _createRecurringOccurrence(TodoItem todo, DateTime targetDay) {
    DateTime origStart = AppTimeFormats.localFromServerTimestamp(
      todo.createdDate ?? todo.createdAt,
    );
    DateTime origEnd = todo.dueDate ?? origStart.add(const Duration(hours: 1));

    DateTime newStart = DateTime(
      targetDay.year,
      targetDay.month,
      targetDay.day,
      origStart.hour,
      origStart.minute,
      origStart.second,
    );
    int startDiffMs = newStart.difference(origStart).inMilliseconds;
    DateTime newEnd = origEnd.add(Duration(milliseconds: startDiffMs));

    return TodoItem(
      id: todo.id,
      title: todo.title,
      isDone: todo.isDone,
      isDeleted: todo.isDeleted,
      version: todo.version,
      createdAt: todo.createdAt,
      createdDate: AppTimeFormats.toServerTimestamp(newStart),
      recurrence: todo.recurrence,
      recurrenceSeriesId: todo.recurrenceSeriesId,
      customIntervalDays: todo.customIntervalDays,
      recurrenceEndDate: todo.recurrenceEndDate,
      dueDate: newEnd,
      remark: todo.remark,
      imagePath: todo.imagePath,
      originalText: todo.originalText,
      groupId: todo.groupId,
      reminderMinutes: todo.reminderMinutes,
      teamUuid: todo.teamUuid,
      creatorId: todo.creatorId,
      creatorName: todo.creatorName,
      teamName: todo.teamName,
      collabType: todo.collabType,
      isAllDay: todo.isAllDay,
      categoryId: todo.categoryId,
    );
  }

  List<TodoItem> _expandRecurringTodo(TodoItem todo, DateTime weekStart) {
    if (todo.recurrence == RecurrenceType.none) return [todo];

    // Use the ORIGINAL createdDate as anchor — do NOT use dueDate here,
    // because _handleRecurrenceLogic rolls dueDate forward daily for
    // daily/customDays recurrence, which would shift the anchor.
    final int startMs = todo.createdDate ?? todo.createdAt;
    final DateTime startDate = AppTimeFormats.localFromServerTimestamp(startMs);
    final DateTime anchorDay = CalendarDateMath.dateOnly(startDate);

    // End boundary: for daily/customDays recurrence, _handleRecurrenceLogic
    // rolls dueDate forward to today, so dueDate cannot serve as end boundary.
    // Only use recurrenceEndDate for these types.
    // For other recurrence types (not rolled), dueDate is a valid end boundary.
    DateTime? endBoundary;
    if (todo.recurrence == RecurrenceType.daily ||
        todo.recurrence == RecurrenceType.customDays) {
      if (todo.recurrenceEndDate != null) {
        endBoundary = DateTime(
          todo.recurrenceEndDate!.year,
          todo.recurrenceEndDate!.month,
          todo.recurrenceEndDate!.day,
        );
      }
    } else {
      if (todo.dueDate != null) {
        endBoundary = DateTime(
          todo.dueDate!.year,
          todo.dueDate!.month,
          todo.dueDate!.day,
        );
      } else if (todo.recurrenceEndDate != null) {
        endBoundary = DateTime(
          todo.recurrenceEndDate!.year,
          todo.recurrenceEndDate!.month,
          todo.recurrenceEndDate!.day,
        );
      }
    }

    List<TodoItem> occurrences = [];

    for (int i = 0; i < 7; i++) {
      DateTime targetDay = CalendarDateMath.addDays(weekStart, i);

      // Skip days before the todo was created
      if (targetDay.isBefore(anchorDay)) continue;
      // Skip days after the end boundary
      if (endBoundary != null && targetDay.isAfter(endBoundary)) continue;

      bool matches = false;

      switch (todo.recurrence) {
        case RecurrenceType.daily:
          matches = true;
          break;
        case RecurrenceType.weekdays:
          matches = targetDay.weekday >= 1 && targetDay.weekday <= 5;
          break;
        case RecurrenceType.weekly:
          matches = targetDay.weekday == anchorDay.weekday;
          break;
        case RecurrenceType.monthly:
          matches = targetDay.day == anchorDay.day;
          break;
        case RecurrenceType.yearly:
          matches =
              targetDay.month == anchorDay.month &&
              targetDay.day == anchorDay.day;
          break;
        case RecurrenceType.customDays:
          if (todo.customIntervalDays != null && todo.customIntervalDays! > 0) {
            int diff = CalendarDateMath.daysBetween(anchorDay, targetDay);
            matches = diff >= 0 && diff % todo.customIntervalDays! == 0;
          }
          break;
        case RecurrenceType.none:
          break;
      }

      if (matches) {
        occurrences.add(_createRecurringOccurrence(todo, targetDay));
      }
    }

    return occurrences;
  }

  void _updateWeekTodos() {
    _allDayTodosPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};
    _intraDayTodosPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};

    if (_semesterMonday == null) return;

    DateTime currentWeekMonday = CalendarDateMath.addDays(
      _semesterMonday!,
      (_currentWeek - 1) * 7,
    );
    DateTime currentWeekMondayStart = CalendarDateMath.dateOnly(
      currentWeekMonday,
    );
    final recurrenceIndex = TodoRecurrenceCalendarIndex(_allTodos);

    for (var todo in _allTodos) {
      if (!recurrenceIndex.shouldDisplayPersisted(todo)) continue;
      bool isRecurring = todo.recurrence != RecurrenceType.none;
      List<TodoItem> todosToPlace;

      if (isRecurring) {
        todosToPlace = _expandRecurringTodo(todo, currentWeekMondayStart).where(
          (occurrence) {
            final start = AppTimeFormats.localFromServerTimestamp(
              occurrence.createdDate ?? occurrence.createdAt,
            );
            return recurrenceIndex.shouldProjectVirtual(todo, start);
          },
        ).toList();
      } else {
        todosToPlace = [todo];
      }

      for (var effectiveTodo in todosToPlace) {
        DateTime start = AppTimeFormats.localFromServerTimestamp(
          effectiveTodo.createdDate ?? effectiveTodo.createdAt,
        );
        DateTime end =
            effectiveTodo.dueDate ?? start.add(const Duration(hours: 1));

        bool isAllDayFlag =
            effectiveTodo.dueDate != null &&
            start.hour == 0 &&
            start.minute == 0 &&
            effectiveTodo.dueDate!.hour == 23 &&
            effectiveTodo.dueDate!.minute == 59;
        bool isCrossDay = !AppTimeFormats.isSameDay(start, end);
        bool treatAsAllDay = isAllDayFlag || isCrossDay;

        if (_activeDataViews.contains('hideCrossDay') && isCrossDay) {
          continue;
        }

        for (int i = 1; i <= 7; i++) {
          DateTime dayStart = CalendarDateMath.addDays(
            currentWeekMondayStart,
            i - 1,
          );
          DateTime dayEndExclusive = CalendarDateMath.addDays(dayStart, 1);

          if (start.isBefore(dayEndExclusive) && end.isAfter(dayStart)) {
            if (treatAsAllDay) {
              _allDayTodosPerDay[i]!.add(effectiveTodo);
            } else {
              _intraDayTodosPerDay[i]!.add(effectiveTodo);
            }
          }
        }
      }
    }

    // 排序：未完成优先
    for (int i = 1; i <= 7; i++) {
      _allDayTodosPerDay[i]!.sort((a, b) {
        if (a.isDone == b.isDone) return 0;
        return a.isDone ? 1 : -1;
      });
      _intraDayTodosPerDay[i]!.sort((a, b) {
        if (a.isDone == b.isDone) return 0;
        return a.isDone ? 1 : -1;
      });
    }
  }

  void _updateWeekTimeLogsPomodorosAndPlans() {
    _invalidatePlanPomodoroProgressIndex();
    _timeLogsPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};
    _pomodorosPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};
    _planBlocksPerDay = {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []};

    if (_semesterMonday == null) return;

    DateTime currentWeekMonday = CalendarDateMath.addDays(
      _semesterMonday!,
      (_currentWeek - 1) * 7,
    );

    final dayStartEpochs = List<int>.filled(7, 0);
    final dayEndEpochs = List<int>.filled(7, 0);
    for (var index = 0; index < 7; index++) {
      final day = CalendarDateMath.addDays(currentWeekMonday, index);
      final dayStart = CalendarDateMath.dateOnly(day);
      dayStartEpochs[index] = dayStart.millisecondsSinceEpoch;
      dayEndEpochs[index] = CalendarDateMath.addDays(
        dayStart,
        1,
      ).millisecondsSinceEpoch;
    }

    void addToOverlappingDays<T>(
      int itemStart,
      int itemEnd,
      T item,
      Map<int, List<T>> days,
    ) {
      var low = 0;
      var high = dayEndEpochs.length;
      while (low < high) {
        final middle = (low + high) ~/ 2;
        if (dayEndEpochs[middle] <= itemStart) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      for (
        var index = low;
        index < dayStartEpochs.length && dayStartEpochs[index] < itemEnd;
        index++
      ) {
        if (itemEnd > dayStartEpochs[index] &&
            itemStart < dayEndEpochs[index]) {
          days[index + 1]!.add(item);
        }
      }
    }

    for (final log in _allTimeLogs) {
      addToOverlappingDays(log.startTime, log.endTime, log, _timeLogsPerDay);
    }

    final associationLookup =
        _allPlanBlocks.length > 1 &&
            _allPlanBlocks.length * _allPomodoroRecords.length > 128
        ? _PomodoroPlanAssociationLookup(_allPlanBlocks)
        : null;
    for (final record in _allPomodoroRecords) {
      final recordEnd =
          record.endTime ?? record.startTime + record.effectiveDuration * 1000;
      if (recordEnd <= dayStartEpochs.first ||
          record.startTime >= dayEndEpochs.last) {
        continue;
      }
      final associated =
          associationLookup?.isAssociated(record, recordEnd) ??
          _isPomodoroAssociatedWithPlan(record);
      if (associated) continue;

      addToOverlappingDays(
        record.startTime,
        recordEnd,
        record,
        _pomodorosPerDay,
      );
    }

    for (final plan in _allPlanBlocks) {
      addToOverlappingDays(
        plan.startTime,
        plan.endTime,
        plan,
        _planBlocksPerDay,
      );
    }
  }
}
