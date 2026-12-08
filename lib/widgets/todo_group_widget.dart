import 'package:flutter/material.dart';

import '../models.dart';
import '../models/todo_display_options.dart';
import '../services/conflict_visibility_service.dart';
import '../services/todo_recurrence_delete_service.dart';
import '../utils/app_dialogs.dart';
import '../utils/calendar_date_math.dart';
import 'ai_water_border.dart';
import 'optional_liquid_glass_surface.dart';
import '../utils/time_utils.dart';

class TodoGroupWidget extends StatefulWidget {
  final TodoGroup group;
  final List<TodoItem> groupTodos;
  final bool isLight;
  final bool onlyShowMostUrgentTodo;
  final Map<String, String> teamRoles;
  final VoidCallback onToggle;
  final Function(TodoItem) onTodoToggle;
  final Function(String todoId) onTodoDropped;
  final Function(String todoId)? onTodoRemoved;
  final VoidCallback onDelete;
  final void Function(TodoItem)? onTodoTap;
  final void Function(TodoItem, BuildContext)? onTodoTapWithContext;
  final Function(TodoItem) onTodoDelete;
  final Function(TodoItem)? onShowIndependentTodoStatus;
  final Widget Function(TodoItem)? recurrenceProgressBuilder;
  final TodoDisplayOptions displayOptions;

  const TodoGroupWidget({
    super.key,
    required this.group,
    required this.groupTodos,
    required this.isLight,
    this.onlyShowMostUrgentTodo = false,
    required this.teamRoles,
    required this.onToggle,
    required this.onTodoToggle,
    required this.onTodoDropped,
    this.onTodoRemoved,
    required this.onDelete,
    this.onTodoTap,
    this.onTodoTapWithContext,
    required this.onTodoDelete,
    this.onShowIndependentTodoStatus,
    this.recurrenceProgressBuilder,
    this.displayOptions = TodoDisplayOptions.standard,
  }) : assert(onTodoTap != null || onTodoTapWithContext != null);

  @override
  State<TodoGroupWidget> createState() => _TodoGroupWidgetState();
}

class _TodoGroupMetrics {
  const _TodoGroupMetrics({
    required this.todos,
    required this.day,
    required this.doneCount,
    required this.hasOverdue,
    required this.nearestDeadline,
    required this.progressIntervals,
  });

  final List<TodoItem> todos;
  final DateTime day;
  final int doneCount;
  final bool hasOverdue;
  final DateTime? nearestDeadline;
  final List<(int, int)> progressIntervals;
}

class _TodoGroupWidgetState extends State<TodoGroupWidget>
    with TickerProviderStateMixin {
  late AnimationController _progressController;
  final Map<String, GlobalKey> _todoCardKeys = <String, GlobalKey>{};
  bool _suppressTodoItemTap = false;
  bool _showAllTodos = false;
  List<TodoItem>? _sortedTodosInput;
  List<TodoItem>? _sortedTodosCache;
  List<TodoItem>? _urgentTodoInput;
  TodoItem? _urgentTodoCache;
  _TodoGroupMetrics? _cachedMetrics;
  _TodoGroupMetrics? _cachedProgressMetrics;
  int? _cachedProgressNextChangeMicros;
  int? _cachedProgressLastNowMicros;
  double _cachedGroupFillProgress = 0;

  GlobalKey _todoCardKeyFor(String todoId) =>
      _todoCardKeys.putIfAbsent(todoId, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward(from: 0.0);
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  List<TodoItem> _sortedTodosFor(List<TodoItem> groupTodos) {
    if (identical(_sortedTodosInput, groupTodos)) return _sortedTodosCache!;

    _sortedTodosInput = groupTodos;
    return _sortedTodosCache = List<TodoItem>.of(groupTodos)
      ..sort(_compareGroupTodos);
  }

  int _compareGroupTodos(TodoItem a, TodoItem b) {
    if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
    if (a.dueDate == null && b.dueDate == null) return 0;
    if (a.dueDate == null) return 1;
    if (b.dueDate == null) return -1;
    return a.dueDate!.compareTo(b.dueDate!);
  }

  TodoItem _mostUrgentTodoFor(List<TodoItem> groupTodos) {
    if (identical(_urgentTodoInput, groupTodos)) return _urgentTodoCache!;

    var mostUrgent = groupTodos.first;
    for (var i = 1; i < groupTodos.length; i++) {
      final candidate = groupTodos[i];
      if (_compareGroupTodos(candidate, mostUrgent) < 0) {
        mostUrgent = candidate;
      }
    }

    _urgentTodoInput = groupTodos;
    return _urgentTodoCache = mostUrgent;
  }

  // TodoSection replaces grouped lists when versioned inputs change. The day
  // key keeps overdue status fresh across midnight while intervals reuse the
  // stable portions of the progress calculation.
  _TodoGroupMetrics _metricsFor(List<TodoItem> groupTodos, DateTime today) {
    final cached = _cachedMetrics;
    if (cached != null &&
        identical(cached.todos, groupTodos) &&
        cached.day == today) {
      return cached;
    }

    var doneCount = 0;
    var hasOverdue = false;
    DateTime? nearestDeadline;
    final progressIntervals = <(int, int)>[];
    for (final todo in groupTodos) {
      if (todo.isDone) {
        doneCount++;
        continue;
      }

      final deadline = todo.dueDate;
      if (deadline != null &&
          (nearestDeadline == null || deadline.isBefore(nearestDeadline))) {
        nearestDeadline = deadline;
      }

      final end = todo.effectiveDueAt;
      if (end == null) continue;

      final isDueDayBeforeToday =
          end.year < today.year ||
          (end.year == today.year &&
              (end.month < today.month ||
                  (end.month == today.month && end.day < today.day)));
      if (isDueDayBeforeToday) hasOverdue = true;

      final startMicros = (todo.createdDate ?? todo.createdAt) * 1000;
      final totalMinutes =
          (end.microsecondsSinceEpoch - startMicros) ~/
          Duration.microsecondsPerMinute;
      if (totalMinutes > 0) {
        progressIntervals.add((startMicros, totalMinutes));
      }
    }

    return _cachedMetrics = _TodoGroupMetrics(
      todos: groupTodos,
      day: today,
      doneCount: doneCount,
      hasOverdue: hasOverdue,
      nearestDeadline: nearestDeadline,
      progressIntervals: progressIntervals,
    );
  }

  double _groupFillProgressFor(_TodoGroupMetrics metrics, int nowMicros) {
    final cachedNextChange = _cachedProgressNextChangeMicros;
    final cachedLastNow = _cachedProgressLastNowMicros;
    if (identical(_cachedProgressMetrics, metrics) &&
        cachedLastNow != null &&
        nowMicros >= cachedLastNow &&
        (cachedNextChange == null || nowMicros < cachedNextChange)) {
      _cachedProgressLastNowMicros = nowMicros;
      return _cachedGroupFillProgress;
    }

    var groupFillProgress = 0.0;
    int? nextChangeMicros;
    for (final interval in metrics.progressIntervals) {
      final startMicros = interval.$1;
      final totalMinutes = interval.$2;
      final elapsedMicros = nowMicros - startMicros;
      final elapsedMinutes = elapsedMicros > 0
          ? elapsedMicros ~/ Duration.microsecondsPerMinute
          : 0;

      if (elapsedMicros > 0) {
        final taskProgress = (elapsedMinutes / totalMinutes).clamp(0.0, 1.0);
        if (taskProgress > groupFillProgress) {
          groupFillProgress = taskProgress;
        }
      }

      if (elapsedMinutes < totalMinutes) {
        final changeMicros =
            startMicros + (elapsedMinutes + 1) * Duration.microsecondsPerMinute;
        if (changeMicros > nowMicros &&
            (nextChangeMicros == null || changeMicros < nextChangeMicros)) {
          nextChangeMicros = changeMicros;
        }
      }
    }

    _cachedProgressMetrics = metrics;
    _cachedProgressNextChangeMicros = nextChangeMicros;
    _cachedProgressLastNowMicros = nowMicros;
    return _cachedGroupFillProgress = groupFillProgress;
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final groupTodos = widget.groupTodos;
    final isExpanded = group.isExpanded;
    final totalCount = groupTodos.length;
    final showOnlyMostUrgentTodo =
        widget.onlyShowMostUrgentTodo && !_showAllTodos && totalCount > 1;
    final sortedTodos = showOnlyMostUrgentTodo
        ? null
        : _sortedTodosFor(groupTodos);
    final urgentTodo = showOnlyMostUrgentTodo
        ? _mostUrgentTodoFor(groupTodos)
        : null;
    final foldedTodoCount = showOnlyMostUrgentTodo ? totalCount - 1 : 0;
    final Iterable<TodoItem> visibleTodos = showOnlyMostUrgentTodo
        ? <TodoItem>[urgentTodo!]
        : sortedTodos!;

    final now = DateTime.now();
    final nowMicros = now.microsecondsSinceEpoch;
    final today = CalendarDateMath.dateOnly(now);
    final metrics = _metricsFor(groupTodos, today);
    final doneCount = metrics.doneCount;
    final hasOverdue = metrics.hasOverdue;
    var groupFillProgress = _groupFillProgressFor(metrics, nowMicros);
    final nearestDeadline = metrics.nearestDeadline;

    final display = widget.displayOptions;
    final colorScheme = Theme.of(context).colorScheme;
    final progress = totalCount == 0 ? 0.0 : doneCount / totalCount;
    final allDone = totalCount > 0 && doneCount == totalCount;
    final urgencyColor = display.useMutedColors
        ? colorScheme.primary
        : (allDone
              ? Colors.green
              : hasOverdue || groupFillProgress >= 1.0
              ? const Color(0xFFE57373)
              : groupFillProgress >= 0.5
              ? const Color(0xFFFFB74D)
              : const Color(0xFF66BB6A));
    if (allDone) groupFillProgress = 1.0;
    final statusColor = display.useMutedColors
        ? colorScheme.primary
        : (allDone ? Colors.green : urgencyColor);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => widget.onTodoDropped(details.data),
      builder: (context, candidateData, rejectedData) {
        final isHovering = candidateData.isNotEmpty;

        return AnimatedSize(
          duration: const Duration(milliseconds: 400),
          curve: Curves.fastOutSlowIn,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              // Collapsed stacked-papers effect stays outside the glass
              // shell — the visible layers distinguish two todos from
              // larger folders.
              if (totalCount > 1 && !isExpanded)
                Column(
                  children: totalCount == 2
                      ? [
                          _buildStackLayerInline(context, 0.97, 0.6),
                          const SizedBox(height: 2),
                        ]
                      : [
                          _buildStackLayerInline(context, 0.94, 0.3),
                          const SizedBox(height: 2),
                          _buildStackLayerInline(context, 0.97, 0.6),
                          const SizedBox(height: 2),
                        ],
                ),
              // One continuous glass surface for the whole folder: the
              // header and the expanded todo list share the same treatment,
              // so expanding never swaps into an opaque panel. High-contrast
              // keeps the dense text legible while staying glassy.
              OptionalLiquidGlassCard(
                clipBehavior: Clip.antiAlias,
                highContrast: true,
                borderRadiusGeometry: isExpanded
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                        bottomLeft: Radius.circular(24),
                        bottomRight: Radius.circular(24),
                      )
                    : BorderRadius.circular(20),
                tint: statusColor.withValues(alpha: 0.16),
                isDark: isDark,
                fallbackDecoration: BoxDecoration(
                  color: isHovering
                      ? statusColor.withValues(alpha: 0.08)
                      : (isDark ? Colors.grey[900] : Colors.white),
                  borderRadius: isExpanded
                      ? const BorderRadius.only(
                          topLeft: Radius.circular(20),
                          topRight: Radius.circular(20),
                          bottomLeft: Radius.circular(24),
                          bottomRight: Radius.circular(24),
                        )
                      : BorderRadius.circular(20),
                  border: Border.all(
                    color: allDone
                        ? (display.useMutedColors
                              ? colorScheme.primary.withValues(
                                  alpha: isDark ? 0.25 : 0.15,
                                )
                              : Colors.green.withValues(
                                  alpha: isDark ? 0.25 : 0.15,
                                ))
                        : isHovering
                        ? statusColor
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.grey.withValues(alpha: 0.12)),
                    width: allDone || isHovering ? 1.2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _buildGroupHeader(
                      context,
                      progress,
                      doneCount,
                      totalCount,
                      nearestDeadline,
                      today,
                      allDone,
                      isHovering,
                      urgencyColor,
                      groupFillProgress,
                      isExpanded,
                    ),
                    if (isExpanded)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 12,
                          right: 12,
                          bottom: 20,
                          top: 8,
                        ),
                        child: Column(
                          children: [
                            ...visibleTodos.map(
                              (todo) => _buildTodoItem(context, todo, now: now),
                            ),
                            if (widget.onlyShowMostUrgentTodo && totalCount > 1)
                              _buildFoldedTodosToggle(context, foldedTodoCount),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGroupHeader(
    BuildContext context,
    double progress,
    int doneCount,
    int totalCount,
    DateTime? nearestDeadline,
    DateTime today,
    bool allDone,
    bool isHovering,
    Color urgencyColor,
    double groupFillProgress,
    bool isExpanded,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final display = widget.displayOptions;
    // Icon and accent color syncs with urgency
    final statusColor = display.useMutedColors
        ? theme.colorScheme.primary
        : (allDone ? Colors.green : urgencyColor);
    // These progress inputs stay fixed while the fill animation ticks.
    final effectiveProgress = groupFillProgress < 0.1 && progress > 0
        ? progress * 0.4
        : groupFillProgress;

    // Main card row; the whole folder shares one glass surface above.
    return GestureDetector(
      onTap: widget.onToggle,
      child: Stack(
        children: [
          // Hover feedback lives inside the glass surface so it stays
          // visible when the shell replaces the solid fallback.
          if (isHovering)
            Positioned.fill(
              child: ColoredBox(color: statusColor.withValues(alpha: 0.08)),
            ),
          // Background progress fill
          if (!allDone && display.showProgressBar)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _progressController,
                builder: (context, child) {
                  final curveValue = Curves.easeOutQuart.transform(
                    _progressController.value,
                  );
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (effectiveProgress * curveValue).clamp(
                      0.0,
                      1.0,
                    ),
                    child: child,
                  );
                },
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        urgencyColor.withValues(
                          alpha: widget.isLight ? 0.32 : 0.18,
                        ),
                        urgencyColor.withValues(
                          alpha: widget.isLight ? 0.15 : 0.07,
                        ),
                      ],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                ),
              ),
            ),
          // All-done gradient overlay
          if (allDone && display.showProgressBar)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _progressController,
                builder: (context, _) {
                  final animValue = Curves.easeOutQuart.transform(
                    _progressController.value,
                  );
                  if (animValue <= 0.001) return const SizedBox.shrink();
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [
                                Colors.green.withValues(
                                  alpha: 0.12 * animValue,
                                ),
                                Colors.green.withValues(
                                  alpha: 0.04 * animValue,
                                ),
                              ]
                            : [
                                Colors.green.withValues(
                                  alpha: 0.06 * animValue,
                                ),
                                Colors.green.withValues(
                                  alpha: 0.01 * animValue,
                                ),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  );
                },
              ),
            ),
          // Actual content
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    allDone
                        ? Icons.task_alt_rounded
                        : (isExpanded
                              ? Icons.folder_open_rounded
                              : Icons.folder_rounded),
                    color: statusColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.group.name,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: allDone
                              ? (display.useMutedColors
                                    ? theme.colorScheme.primary
                                    : (isDark
                                          ? Colors.green.shade200
                                          : Colors.green.shade800))
                              : (isDark ? Colors.white : Colors.black87),
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        allDone ? "全部任务已完成 ✨" : "$doneCount/$totalCount 已完成",
                        style: TextStyle(
                          fontSize: 11,
                          color: allDone
                              ? (display.useMutedColors
                                    ? theme.colorScheme.onSurfaceVariant
                                    : (isDark
                                          ? Colors.green.withValues(alpha: 0.7)
                                          : Colors.green.withValues(
                                              alpha: 0.8,
                                            )))
                              : (isDark ? Colors.white70 : Colors.black54),
                        ),
                      ),
                    ],
                  ),
                ),
                if (nearestDeadline != null &&
                    !isExpanded &&
                    !allDone &&
                    (display.showDueDate || display.showStatusBadge)) ...[
                  _buildDeadlineTag(context, nearestDeadline, today),
                  const SizedBox(width: 8),
                ],
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () => _showGroupMenu(context),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: Colors.grey.withValues(alpha: 0.4),
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStackLayerInline(
    BuildContext context,
    double scale,
    double opacity,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Transform.scale(
      scale: scale,
      child: Container(
        height: 7,
        width: MediaQuery.sizeOf(context).width * 0.88,
        decoration: BoxDecoration(
          color: (isDark ? Colors.grey[800] : Colors.white)!.withValues(
            alpha: opacity,
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
    );
  }

  Widget _buildFoldedTodosToggle(BuildContext context, int foldedTodoCount) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: colorScheme.primary.withValues(
          alpha: widget.isLight ? 0.06 : 0.1,
        ),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _showAllTodos = !_showAllTodos),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _showAllTodos
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.unfold_more_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  _showAllTodos ? '收起其他待办' : '还有 $foldedTodoCount 条已折叠',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeadlineTag(
    BuildContext context,
    DateTime deadline,
    DateTime today,
  ) {
    final target = CalendarDateMath.dateOnly(deadline);
    final diff = CalendarDateMath.daysBetween(today, target);
    final colorScheme = Theme.of(context).colorScheme;
    final useMuted = widget.displayOptions.useMutedColors;

    String label;
    Color color;
    if (diff == 0) {
      label = "今天";
      color = useMuted ? colorScheme.primary : Colors.orange;
    } else if (diff == 1) {
      label = "明天";
      color = useMuted ? colorScheme.onSurfaceVariant : Colors.blue;
    } else if (diff < 0) {
      label = "逾期";
      color = useMuted ? colorScheme.onSurfaceVariant : Colors.red;
    } else {
      label = AppTimeFormats.dateFormatter('MM-dd').format(deadline);
      color = useMuted ? colorScheme.onSurfaceVariant : Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildTodoItem(
    BuildContext context,
    TodoItem todo, {
    required DateTime now,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final start = AppTimeFormats.localFromServerTimestamp(
      todo.createdDate ?? todo.createdAt,
    );
    final timeMode = todo.timeModeForStartTime(start);
    final isDateOnly = timeMode == TodoTimeMode.dateOnly;
    final end = todo.effectiveDueAtForTimeMode(timeMode);
    final dueDate = todo.dueDate;
    final normalizedDueDate = dueDate == null
        ? null
        : CalendarDateMath.dateOnly(dueDate);
    final normalizedToday = normalizedDueDate == null
        ? null
        : CalendarDateMath.dateOnly(now);

    // Build time string: "MM/dd HH:mm → MM/dd HH:mm" or "MM/dd → MM/dd" for all-day
    String timeStr = "";
    if (dueDate != null) {
      if (isDateOnly) {
        timeStr = '${AppTimeFormats.dateFormatter('MM/dd').format(dueDate)}内完成';
      } else {
        timeStr =
            '${AppTimeFormats.dateFormatter('MM/dd HH:mm').format(dueDate)}前完成';
      }
    } else {
      timeStr = '未安排';
    }

    final isPast = end != null && end.isBefore(now);
    final display = widget.displayOptions;
    final showTeamVisual = todo.teamUuid != null && display.showTeamAttribution;

    // ── 徽章计算 (与主列表同步) ──
    String badge = "";
    Color? badgeColor;
    Color? badgeBg;
    final colorScheme = Theme.of(context).colorScheme;

    if (display.showStatusBadge) {
      if (normalizedDueDate != null) {
        final today = normalizedToday!;
        if (isPast) {
          badge = "已逾期";
          badgeColor = display.useMutedColors
              ? colorScheme.onSurfaceVariant
              : Colors.redAccent.shade200;
          badgeBg = display.useMutedColors
              ? colorScheme.onSurface.withValues(alpha: 0.08)
              : Colors.redAccent.withValues(alpha: 0.12);
        } else if (normalizedDueDate.isAtSameMomentAs(today)) {
          badge = "今天截止";
          badgeColor = display.useMutedColors
              ? colorScheme.primary
              : Colors.orange.shade700;
          badgeBg = display.useMutedColors
              ? colorScheme.primary.withValues(alpha: 0.1)
              : Colors.orange.withValues(alpha: 0.12);
        } else {
          int days = CalendarDateMath.daysBetween(today, normalizedDueDate);
          badge = "$days天后";
          badgeColor = display.useMutedColors
              ? colorScheme.onSurfaceVariant
              : colorScheme.secondary;
          badgeBg = display.useMutedColors
              ? colorScheme.onSurface.withValues(alpha: 0.06)
              : colorScheme.secondaryContainer.withValues(alpha: 0.5);
        }
      } else {
        badge = AppTimeFormats.dateFormatter('MM/dd').format(start);
        badgeColor = colorScheme.onSurface.withValues(alpha: 0.45);
        badgeBg = colorScheme.onSurface.withValues(alpha: 0.06);
      }
    }

    // Deadline urgency color
    Color? deadlineColor;
    if (!display.useMutedColors && normalizedDueDate != null && !todo.isDone) {
      final today = normalizedToday!;
      if (normalizedDueDate.isBefore(today)) {
        deadlineColor = Colors.redAccent;
      } else if (normalizedDueDate.isAtSameMomentAs(today)) {
        deadlineColor = Colors.orange;
      }
    }

    // Progress calculation logic (Sync with TodoSectionWidget)
    double progress = 0.0;
    final cDate = start;
    if (!todo.isDone && display.showProgressBar && end != null) {
      final totalMin = end.difference(cDate).inMinutes;
      if (totalMin > 0 && now.isAfter(cDate)) {
        progress = (now.difference(cDate).inMinutes / totalMin).clamp(0.0, 1.0);
      }
    }
    final fillBrush = display.useMutedColors
        ? colorScheme.primary
        : (isPast ? Colors.redAccent : colorScheme.primary);

    return Dismissible(
      key: Key('folder_todo_dismiss_${todo.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.white,
          size: 22,
        ),
      ),
      confirmDismiss: (_) async {
        if (TodoRecurrenceDeleteService.isRecurring(todo)) {
          await widget.onTodoDelete(todo);
          return false;
        }
        return AppDialogs.confirm(
          context,
          title: '确认删除',
          message: '确定要删除「${todo.title}」吗？',
          confirmLabel: '删除',
          destructive: true,
        );
      },
      onDismissed: (_) => widget.onTodoDelete(todo),
      child: InkWell(
        onTap: () {
          if (_suppressTodoItemTap) {
            _suppressTodoItemTap = false;
            return;
          }
          final onTodoTapWithContext = widget.onTodoTapWithContext;
          final cardContext = _todoCardKeyFor(todo.id).currentContext;
          if (onTodoTapWithContext != null && cardContext != null) {
            onTodoTapWithContext(todo, cardContext);
          } else {
            widget.onTodoTap?.call(todo);
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: AiGeneratedTodoWaterBorder(
          enabled: display.showAiHighlight && isAiGeneratedTodo(todo),
          isLight: widget.isLight,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4.0),
            clipBehavior: Clip.antiAlias,
            key: _todoCardKeyFor(todo.id),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              children: [
                // Background progress fill
                if (!todo.isDone && display.showProgressBar)
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      duration: const Duration(milliseconds: 1200),
                      curve: Curves.easeOutQuart,
                      tween: Tween<double>(
                        begin: 0.0,
                        end: progress < 0.08 ? 0.08 : progress,
                      ),
                      builder: (context, value, child) {
                        return FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: value,
                          child: child!,
                        );
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              fillBrush.withValues(
                                alpha: widget.isLight ? 0.2 : 0.1,
                              ),
                              fillBrush.withValues(
                                alpha: widget.isLight ? 0.1 : 0.05,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9.0,
                    horizontal: 8.0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (showTeamVisual)
                        Container(
                          width: 3,
                          height: 24,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Semantics(
                          button: true,
                          toggled: todo.isDone,
                          label: '${todo.isDone ? '已完成' : '待办'} ${todo.title}',
                          excludeSemantics: true,
                          child: GestureDetector(
                            onTap: () => widget.onTodoToggle(todo),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: todo.isDone
                                    ? (display.useMutedColors
                                          ? colorScheme.primary
                                          : Colors.green)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: todo.isDone
                                      ? (display.useMutedColors
                                            ? colorScheme.primary
                                            : Colors.green)
                                      : Colors.grey.withValues(alpha: 0.4),
                                  width: 1.8,
                                ),
                              ),
                              child: todo.isDone
                                  ? const Icon(
                                      Icons.check,
                                      size: 15,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      if (display.showDragHandle) ...[
                        const SizedBox(width: 6),
                        _buildTodoDragHandle(context, todo),
                        const SizedBox(width: 8),
                      ] else
                        const SizedBox(width: 10),
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      todo.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                        decoration: todo.isDone
                                            ? TextDecoration.lineThrough
                                            : null,
                                        height: 1.25,
                                      ),
                                    ),
                                  ),
                                  if (ConflictVisibilityService.isVisibleTodoConflict(
                                    todo,
                                  )) ...[
                                    const SizedBox(width: 4),
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.warning_amber_rounded,
                                        size: 13,
                                        color: Colors.orange.shade400,
                                      ),
                                    ),
                                  ],
                                  if (display.showStatusBadge &&
                                      badge.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: todo.isDone
                                            ? colorScheme.onSurface.withValues(
                                                alpha: 0.06,
                                              )
                                            : badgeBg,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        badge,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: todo.isDone
                                              ? colorScheme.onSurface
                                                    .withValues(alpha: 0.3)
                                              : badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (showTeamVisual) ...[
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.primary.withValues(
                                          alpha: 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: colorScheme.primary.withValues(
                                            alpha: 0.2,
                                          ),
                                          width: 0.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ExcludeSemantics(
                                            child: Icon(
                                              Icons.groups_rounded,
                                              size: 9,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            "${todo.teamName ?? '团队'} · ${todo.creatorName ?? '成员'}",
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (todo.collabType == 1 &&
                                        widget.teamRoles[todo.teamUuid] ==
                                            'admin' &&
                                        widget.onShowIndependentTodoStatus !=
                                            null) ...[
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          _suppressTodoItemTap = true;
                                          widget.onShowIndependentTodoStatus!(
                                            todo,
                                          );
                                          Future.microtask(() {
                                            _suppressTodoItemTap = false;
                                          });
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.green.withValues(
                                              alpha: 0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: Colors.green.withValues(
                                                alpha: 0.35,
                                              ),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: const [
                                              ExcludeSemantics(
                                                child: Icon(
                                                  Icons
                                                      .assignment_turned_in_outlined,
                                                  size: 9,
                                                  color: Colors.green,
                                                ),
                                              ),
                                              SizedBox(width: 3),
                                              Text(
                                                '独立任务进度',
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.green,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                              if (display.showDueDate) ...[
                                const SizedBox(height: 3),
                                // Time row
                                Row(
                                  children: [
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.access_time_rounded,
                                        size: 11,
                                        color:
                                            deadlineColor ?? Colors.grey[500],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        timeStr,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color:
                                              deadlineColor ?? Colors.grey[500],
                                          fontWeight: deadlineColor != null
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              // Remark
                              if (display.showRemark &&
                                  todo.remark != null &&
                                  todo.remark!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: ExcludeSemantics(
                                        child: Icon(
                                          Icons.notes_rounded,
                                          size: 12,
                                          color: Colors.grey[500],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        todo.remark!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey[600],
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (display.showRecurrenceProgress &&
                                  (todo.recurrence != RecurrenceType.none ||
                                      todo.recurrenceSeriesId != null) &&
                                  widget.recurrenceProgressBuilder != null) ...[
                                const SizedBox(height: 6),
                                widget.recurrenceProgressBuilder!(todo),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTodoDragHandle(BuildContext context, TodoItem todo) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    return LongPressDraggable<String>(
      data: todo.id,
      onDragEnd: (details) {
        if (!details.wasAccepted) {
          widget.onTodoRemoved?.call(todo.id);
        }
      },
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.sizeOf(context).width * 0.8,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[900] : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 10, spreadRadius: 1),
            ],
          ),
          child: Text(
            todo.title,
            style: TextStyle(color: isDark ? Colors.white : Colors.black),
          ),
        ),
      ),
      child: Semantics(
        label: '长按拖动 ${todo.title}',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Icon(
            Icons.drag_indicator_rounded,
            size: 16,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  void _showGroupMenu(BuildContext context) {
    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.edit,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text("修改组名"),
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text("解散分组"),
              subtitle: const Text("组内待办将恢复为独立状态"),
              onTap: () {
                Navigator.pop(ctx);
                widget.onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final ctrl = TextEditingController(text: widget.group.name);
    showAppDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("重命名分组"),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: "输入新名称"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("取消"),
          ),
          TextButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                widget.group.name = ctrl.text.trim();
                widget.group.markAsChanged();
                // 触发保存
                widget.onToggle();
                Navigator.pop(ctx);
              }
            },
            child: const Text("确定"),
          ),
        ],
      ),
    );
  }
}
