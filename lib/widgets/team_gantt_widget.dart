import 'package:flutter/material.dart';

import '../models.dart';
import '../utils/calendar_date_math.dart';
import '../utils/time_utils.dart';
import 'app_motion.dart';

final _invalidUtf16SurrogatePattern = RegExp(
  r'[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(^|[^\uD800-\uDBFF])[\uDC00-\uDFFF]',
);

class TeamGanttWidget extends StatefulWidget {
  final List<TodoItem> todos;
  final int viewDays;
  final Function(TodoItem)? onTodoTap;
  final DateTime? now;

  const TeamGanttWidget({
    super.key,
    required this.todos,
    this.viewDays = 30,
    this.onTodoTap,
    this.now,
  });

  @override
  State<TeamGanttWidget> createState() => _TeamGanttWidgetState();
}

class _TeamGanttWidgetState extends State<TeamGanttWidget> {
  List<TodoItem>? _todoProjectionSource;
  List<TodoItem> _datedTodos = const [];
  int _activeDatedTodoCount = 0;

  void _prepareTodoProjection(List<TodoItem> todos) {
    if (identical(_todoProjectionSource, todos)) return;

    const maxDisplayedTodos = 6;
    final datedTodos = <TodoItem>[];
    var activeDatedTodoCount = 0;
    for (final todo in todos) {
      final dueDate = todo.dueDate;
      if (dueDate == null || todo.isDone || todo.isDeleted) continue;

      activeDatedTodoCount++;
      var insertAt = 0;
      while (insertAt < datedTodos.length &&
          datedTodos[insertAt].dueDate!.compareTo(dueDate) <= 0) {
        insertAt++;
      }
      if (insertAt >= maxDisplayedTodos) continue;

      datedTodos.insert(insertAt, todo);
      if (datedTodos.length > maxDisplayedTodos) datedTodos.removeLast();
    }

    _todoProjectionSource = todos;
    _datedTodos = datedTodos;
    _activeDatedTodoCount = activeDatedTodoCount;
  }

  @override
  Widget build(BuildContext context) {
    final todos = widget.todos;
    final viewDays = widget.viewDays;
    final onTodoTap = widget.onTodoTap;
    _prepareTodoProjection(todos);
    final datedTodos = _datedTodos;
    final activeDatedTodoCount = _activeDatedTodoCount;

    if (datedTodos.isEmpty) {
      return const Center(
        child: Text(
          "暂无带排期的活跃任务",
          style: TextStyle(fontSize: 10, color: Colors.grey),
        ),
      );
    }

    // 确定时间跨度
    final now = widget.now ?? DateTime.now();
    final timelineStart = CalendarDateMath.addDays(
      CalendarDateMath.dateOnly(now),
      -2,
    );
    final timelineEnd = CalendarDateMath.addDays(timelineStart, viewDays);
    final totalDays = CalendarDateMath.daysBetween(timelineStart, timelineEnd);
    const timelineWidth = 800.0;
    const horizontalPadding = 16.0;
    final dayLabelFormat = AppTimeFormats.dateFormatter('dd');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "任务线性排期 (${viewDays == 30
                    ? '月视图'
                    : viewDays == 14
                    ? '双周'
                    : '周视图'})",
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              AppMetricText(
                "$activeDatedTodoCount 活跃",
                style: const TextStyle(fontSize: 9, color: Colors.grey),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
            width: timelineWidth + horizontalPadding * 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. 时间轴刻度
                Row(
                  children: List.generate(totalDays, (i) {
                    final date = CalendarDateMath.addDays(timelineStart, i);
                    final isToday = AppTimeFormats.isSameDay(date, now);
                    return Container(
                      width: timelineWidth / totalDays,
                      alignment: Alignment.center,
                      child: Text(
                        isToday ? "今天" : dayLabelFormat.format(date),
                        style: TextStyle(
                          fontSize: 9,
                          color: isToday
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey[400],
                          fontWeight: isToday ? FontWeight.bold : null,
                        ),
                      ),
                    );
                  }),
                ),
                const Divider(height: 12),
                // 2. 任务条
                ...datedTodos.map((todo) {
                  final start = DateTime.fromMillisecondsSinceEpoch(
                    todo.createdDate ?? todo.createdAt,
                  ).toLocal();
                  final end = todo.dueDate!;

                  // 分别裁剪两端，避免把窗口之前的工期算入可见长度。
                  const minWidth = 0.05;
                  final startPos =
                      (CalendarDateMath.dayOffset(timelineStart, start) /
                              totalDays)
                          .clamp(0.0, 1.0 - minWidth);
                  final endPos =
                      (CalendarDateMath.dayOffset(timelineStart, end) /
                              totalDays)
                          .clamp(0.0, 1.0);
                  final duration = (endPos - startPos).clamp(minWidth, 1.0);

                  final color = todo.teamUuid != null
                      ? Theme.of(context).colorScheme.secondary
                      : Colors.orangeAccent;

                  return Container(
                    key: ValueKey(todo.id),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Stack(
                      children: [
                        Container(
                          height: 14,
                          width: timelineWidth,
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        Positioned(
                          left: timelineWidth * startPos,
                          width: timelineWidth * duration,
                          child: GestureDetector(
                            key: ValueKey('team-gantt-bar-${todo.id}'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onTodoTap?.call(todo),
                            child: AppTrendReveal(
                              trigger: Object.hash(
                                timelineStart,
                                viewDays,
                                startPos,
                                duration,
                              ),
                              child: RepaintBoundary(
                                child: Container(
                                  height: 14,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        color.withValues(alpha: 0.8),
                                        color,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: [
                                      BoxShadow(
                                        color: color.withValues(alpha: 0.3),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Text(
                                    _safeStr(todo.title),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _safeStr(String? s) {
    if (s == null) return '';
    return s.replaceAll(_invalidUtf16SurrogatePattern, '');
  }
}
