import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course_import/course_schedule_semantics.dart';
import '../services/course_service.dart';
import '../services/pomodoro_service.dart';
import '../services/power_save_mode_service.dart';
import '../models.dart';
import '../models/todo_create_save_result.dart';
import '../storage_service.dart';
import '../utils/app_color_utils.dart';
import '../utils/app_dialogs.dart';
import '../utils/android_energy_policy.dart';
import '../utils/calendar_date_math.dart';
import '../utils/local_image_provider.dart';
import '../utils/page_transitions.dart';
import 'time_log_screen.dart';
import 'course_month_view.dart';
import 'fixed_schedule_detail_screen.dart';
import '../widgets/app_detail_widgets.dart';
import '../widgets/app_motion.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/todo_related_fixed_schedules_section.dart';
import '../utils/theme_color_tokens.dart';
import '../utils/todo_recurrence_calendar_index.dart';
import '../services/feature_tip_service.dart';
import '../services/device_calendar_read_service.dart';
import '../widgets/coach_mark_overlay.dart';
import '../widgets/app_sheet_widgets.dart';
import '../widgets/floating_glass_control.dart';
import '../utils/text_utils.dart';

// --- 二级界面：按周查看课表 (全屏自适应压缩视图) ---

part 'course_screens_contract.dart';
part 'course_screens_lifecycle.dart';
part 'course_screens_navigation.dart';
part 'course_screens_grid.dart';
part 'course_screens_grid_indexes.dart';
part 'course_screens_grid_header.dart';
part 'course_screens_grid_layers_foreground.dart';
part 'course_screens_grid_layers_background.dart';
part 'course_screens_view.dart';
part 'course_detail_screens.dart';

class WeeklyCourseScreen extends StatefulWidget {
  final String username;
  final FixedScheduleTodoLinkSaver? onCreateRelatedTodo;
  const WeeklyCourseScreen({
    super.key,
    required this.username,
    this.onCreateRelatedTodo,
  });

  @override
  State<WeeklyCourseScreen> createState() => _WeeklyCourseScreenState();
}

class _HiddenTimeRange {
  const _HiddenTimeRange(this.startMinute, this.endMinute);

  final double startMinute;
  final double endMinute;

  double get duration => endMinute - startMinute;

  bool contains(double minute) => minute > startMinute && minute < endMinute;

  double hiddenBefore(double minute) {
    if (minute <= startMinute) return 0.0;
    if (minute >= endMinute) return duration;
    return minute - startMinute;
  }
}

class _TimelineEvent {
  final double top;
  final double bottom;

  /// The actual time boundary used for column allocation. [bottom] may be
  /// extended for a readable minimum card height without making adjacent
  /// records look like overlapping events.
  final double collisionBottom;
  final Widget Function(double left, double width) builder;

  /// Underlying model item (e.g. [TodoItem], [PomodoroRecord], [TimeLogItem],
  /// [CourseItem], [FixedScheduleItem], [TodoPlanBlock], [DeviceCalendarEvent])
  /// used when multiple narrow cards are aggregated into a single stack sheet.
  final Object? sourceItem;

  /// Primary title for stack card preview when aggregated.
  final String title;

  /// Optional subtitle (e.g. room, location, remark) for stack card preview.
  final String? subtitle;

  /// Primary background color for stack card preview when aggregated.
  final Color color;

  int columnIndex = 0;
  int maxColumns = 1;
  int colSpan = 1;

  _TimelineEvent({
    required this.top,
    required this.bottom,
    double? collisionBottom,
    required this.builder,
    this.sourceItem,
    this.title = '',
    this.subtitle,
    this.color = Colors.transparent,
  }) : collisionBottom = collisionBottom ?? bottom;
}

class _WeeklyCourseScreenState extends _WeeklyCourseScreenStateBase
    with
        _WeeklyCourseLifecycle,
        _WeeklyCourseNavigation,
        _WeeklyCourseGridHeader,
        _WeeklyCourseGridForegroundLayers,
        _WeeklyCourseGridBackgroundLayers,
        _WeeklyCourseGrid,
        _WeeklyCourseView {}
