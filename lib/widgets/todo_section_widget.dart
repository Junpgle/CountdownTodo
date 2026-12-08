// ignore_for_file: unused_element

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../screens/plan_editor_drafts_screen.dart';
import '../screens/plan_cleanup_screen.dart';

import '../utils/app_dialogs.dart';
import 'app_skeleton.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../models/todo_display_options.dart';
import '../models/todo_create_save_result.dart';
import '../models/todo_editor_save_result.dart';
import '../models/chat_message.dart';
import '../services/api_service.dart';
import '../services/todo_display_settings_service.dart';
import '../storage_service.dart';
import '../screens/historical_todos_screen.dart';
import '../services/todo_parser_service.dart';
import '../services/llm_service.dart';
import '../services/ai_recognition_chat_bridge.dart';
import '../services/course_service.dart';
import '../services/ai_todo_action_executor.dart';
import '../services/ai_todo_chat_launcher.dart';
import '../services/pomodoro_service.dart';
import '../services/todo_deadline_fixed_schedule_review_service.dart';
import '../screens/course_screens.dart';
import '../screens/home_settings_screen.dart';
import '../screens/add_todo_screen.dart';
import 'home_sections.dart';
import 'floating_glass_control.dart';
import 'todo_group_widget.dart';
import 'todo_group_picker_sheet.dart';
import 'todo_recurrence_progress.dart';
import 'todo_recurrence_occurrence_picker.dart';
import 'todo_recurrence_completion_overview.dart';
import 'todo_deadline_fixed_schedule_review_dialog.dart';
import '../utils/local_image_provider.dart';
import '../utils/page_transitions.dart';
import '../screens/folder_manage_screen.dart';
import '../services/pomodoro_sync_service.dart';
import '../services/feature_tip_service.dart';
import '../services/item_semantics_service.dart';
import '../services/fixed_schedule_recurrence_service.dart';
import '../services/todo_recurrence_date_service.dart';
import '../services/todo_recurrence_delete_service.dart';
import '../services/todo_recurrence_series_edit_service.dart';
import '../services/conflict_visibility_service.dart';
import '../services/reminder_schedule_service.dart';
import '../services/recognized_todo_adapter.dart';
import '../widgets/coach_mark_overlay.dart';
import 'version_history_sheet.dart';
import 'ai_water_border.dart';
import 'optional_liquid_glass_surface.dart';
import '../screens/todo_plan_screen.dart';
import 'plan_block_editor_sheet.dart';
import '../services/plan_availability_service.dart';
import '../features/habits/repositories/habit_repository.dart';
import 'todo_overdue_triage_banner.dart';
import 'todo_overdue_triage_sheet.dart';
import '../services/todo_completion_celebration_service.dart';
import '../utils/calendar_date_math.dart';
import '../utils/sync_error_formatter.dart';
import 'todo_capture_edit_fields.dart';
import 'todo_completion_celebration.dart';
import 'todo_recurrence_delete_dialog.dart';

part 'todo_section_widget_contract.dart';
part 'todo_section_widget_lifecycle.dart';
part 'todo_section_widget_capture.dart';
part 'todo_section_widget_recurrence.dart';
part 'todo_section_widget_view.dart';
part 'todo_section_widget_view_card.dart';
part 'todo_section_widget_view_model.dart';
part 'todo_section_widget_independent_status.dart';
part 'todo_edit_screen.dart';
part 'todo_edit_screen_actions.dart';
part 'todo_edit_screen_sections.dart';

enum _TodoFolderDisplayMode { inline, separate, urgentFirst, hidden }

enum _RecurrenceOccurrenceAction { toggleCompletion, skip, edit }

enum _OccurrenceSwitchAction { cancel, discard, save }

enum _QuickCaptureTarget { todo, fixedSchedule, cancel }

class TodoSectionWidget extends StatefulWidget {
  final List<TodoItem> todos;

  /// Monotonic revision for parent-owned in-place todo/group mutations.
  /// When omitted, the widget keeps its content-signature fallback.
  final int? dataRevision;
  final String username;
  final bool isLight;
  final Function(List<TodoItem>) onTodosChanged;
  final FutureOr<TodoCreateSaveResult> Function(TodoItem)? onManualTodoSaved;
  final Future<TodoEditorSaveResult> Function(
    List<TodoItem>,
    Map<String, TodoItem>, {
    Map<String, Set<String>>? expectedSeriesMembership,
    Set<String>? expectedFixedScheduleTodoIds,
    List<FixedScheduleItem>? expectedFixedScheduleBaselines,
  })?
  onEditorSave;
  final FutureOr<void> Function(List<TodoGroup>, Map<String, TodoGroup>)?
  onEditorGroupsSave;
  final VoidCallback onRefreshRequested;
  final Set<String> highlightedTodoIds;
  final int remoteUpdateHighlightSignal;
  final List<TodoGroup> todoGroups;
  final List<ConflictInfo> conflicts;
  final Function(List<TodoGroup>) onGroupsChanged;

  /// 大模型识别成功后的回调，用于导航到确认页面
  final Function(
    List<Map<String, dynamic>>,
    String?,
    String?,
    String?,
    String?,
  )?
  onLLMResultsParsed; // 🚀 参数：Results, imagePath, originalText, teamUuid, teamName

  final Function(String?, String?)? onTeamChanged; // 🚀 传参：ID, Name

  final GlobalKey? folderKey;
  final GlobalKey? historyKey;
  final DateTime Function() clock;
  final TodoDisplayOptions? displayOptionsOverride;

  const TodoSectionWidget({
    super.key,
    required this.todos,
    this.dataRevision,
    required this.username,
    required this.isLight,
    required this.onTodosChanged,
    this.onManualTodoSaved,
    this.onEditorSave,
    this.onEditorGroupsSave,
    required this.onRefreshRequested,
    this.highlightedTodoIds = const <String>{},
    this.remoteUpdateHighlightSignal = 0,
    this.todoGroups = const [],
    this.conflicts = const [],
    this.onGroupsChanged = _defaultOnGroupsChanged,
    this.onLLMResultsParsed,
    this.onTeamChanged,
    this.initialSelectedTeamUuid,
    this.folderKey,
    this.historyKey,
    this.clock = DateTime.now,
    this.displayOptionsOverride,
  });

  final String? initialSelectedTeamUuid;

  static void _defaultOnGroupsChanged(List<TodoGroup> _) {}

  @override
  State<TodoSectionWidget> createState() => TodoSectionWidgetState();
}

Map<String, String> _buildRecurrenceSeriesRepresentativeIds(
  Map<String, List<TodoItem>> seriesOccurrences, {
  bool occurrencesSortedByStart = false,
  bool Function(TodoItem)? isHidden,
}) {
  final representativeIds = <String, String>{};
  for (final entry in seriesOccurrences.entries) {
    if (occurrencesSortedByStart) {
      // The main view sorts ascending first, so scan backward and stop after
      // the newest active date; scanning equal-date entries preserves tie order.
      final occurrences = entry.value;
      int? latestStart;
      TodoItem? latest;
      int? latestActiveStart;
      TodoItem? latestActive;
      for (var i = occurrences.length - 1; i >= 0; i--) {
        final occurrence = occurrences[i];
        final start = occurrence.createdDate ?? occurrence.createdAt;
        if (!occurrence.isDeleted) {
          latestStart ??= start;
          if (start == latestStart) latest = occurrence;

          if (occurrence.recurrence != RecurrenceType.none) {
            latestActiveStart ??= start;
            if (start == latestActiveStart) latestActive = occurrence;
          }
        }
        if (latestActiveStart != null && start < latestActiveStart) break;
      }

      TodoItem? representative;
      if (isHidden != null &&
          (latestActive == null || isHidden(latestActive))) {
        for (final occurrence in occurrences) {
          if (!occurrence.isDeleted && !isHidden(occurrence)) {
            representative = occurrence;
            break;
          }
        }
      }
      representative ??= latestActive ?? latest;
      if (representative != null) {
        representativeIds[entry.key] = representative.id;
      }
      continue;
    }

    TodoItem? latest;
    TodoItem? latestActive;
    TodoItem? earliestVisible;
    for (final occurrence in entry.value) {
      if (occurrence.isDeleted) continue;
      final start = occurrence.createdDate ?? occurrence.createdAt;
      if (latest == null || start > (latest.createdDate ?? latest.createdAt)) {
        latest = occurrence;
      }
      if (occurrence.recurrence != RecurrenceType.none &&
          (latestActive == null ||
              start > (latestActive.createdDate ?? latestActive.createdAt))) {
        latestActive = occurrence;
      }
      if (isHidden != null && !isHidden(occurrence)) {
        if (earliestVisible == null ||
            start <
                (earliestVisible.createdDate ?? earliestVisible.createdAt)) {
          earliestVisible = occurrence;
        }
      }
    }
    final representative =
        isHidden != null && (latestActive == null || isHidden(latestActive))
        ? (earliestVisible ?? latestActive ?? latest)
        : (latestActive ?? latest);
    if (representative != null) {
      representativeIds[entry.key] = representative.id;
    }
  }
  return representativeIds;
}

bool _shouldDisplayRecurrenceTodo(
  TodoItem todo,
  Map<String, String> seriesRepresentativeIds,
) {
  final seriesId = todo.recurrenceSeriesId;
  if (seriesId == null || seriesId.isEmpty) return true;
  final representativeId = seriesRepresentativeIds[seriesId];
  return representativeId == null || representativeId == todo.id;
}

List<TodoItem> _filterHabitOnlyRecurringTodos(
  List<TodoItem> todos,
  Set<String> habitOnlySeriesIds,
) {
  if (habitOnlySeriesIds.isEmpty) return todos;
  return todos.where((todo) {
    final seriesId = todo.recurrenceSeriesId;
    return seriesId == null ||
        seriesId.isEmpty ||
        !habitOnlySeriesIds.contains(seriesId);
  }).toList();
}

List<TodoItem> _collapseRecurrenceInstancesForDisplayForTest(
  List<TodoItem> todos, {
  bool Function(TodoItem)? isHidden,
}) {
  final seriesOccurrences = <String, List<TodoItem>>{};
  for (final todo in todos) {
    final seriesId = todo.recurrenceSeriesId;
    if (todo.isDeleted || seriesId == null || seriesId.isEmpty) continue;
    seriesOccurrences.putIfAbsent(seriesId, () => []).add(todo);
  }
  final representativeIds = _buildRecurrenceSeriesRepresentativeIds(
    seriesOccurrences,
    isHidden: isHidden,
  );
  return todos
      .where(
        (todo) =>
            !todo.isDeleted &&
            (isHidden == null || !isHidden(todo)) &&
            _shouldDisplayRecurrenceTodo(todo, representativeIds),
      )
      .toList();
}

({int completedCount, int totalCount, int overdueCount, int skippedCount})
_calculateRecurrenceSummary({
  required List<TodoRecurrenceProgressNode> allNodes,
  required List<TodoRecurrenceProgressNode> historyNodes,
  required bool hasFixedEnd,
}) {
  final summaryNodes = hasFixedEnd ? allNodes : historyNodes;
  var completedCount = 0;
  var overdueCount = 0;
  var skippedCount = 0;
  for (final node in summaryNodes) {
    if (node.state == TodoRecurrenceNodeState.completed) completedCount++;
    if (node.state == TodoRecurrenceNodeState.overdue) overdueCount++;
    if (node.state == TodoRecurrenceNodeState.skipped) skippedCount++;
  }
  return (
    completedCount: completedCount,
    totalCount: summaryNodes.length,
    overdueCount: overdueCount,
    skippedCount: skippedCount,
  );
}

abstract class _TodoSectionStateBase extends State<TodoSectionWidget>
    with TickerProviderStateMixin, _TodoSectionContract {
  static const _kIdleAnimation = AlwaysStoppedAnimation(0.0);
  bool _isWholeListExpanded = true;
  bool _isTodayExpanded = true;
  bool _isTodayManuallyExpanded = false;
  bool _isPastTodosExpanded = false;
  bool _isFutureExpanded = true;
  bool _hasInitializedExpansion = false;
  bool _isDeletingRecurringTodo = false;

  final Map<String, GlobalKey> _todoCardKeys = {};
  final GlobalKey _folderManagementButtonKey = GlobalKey();
  final GlobalKey _historicalTodosButtonKey = GlobalKey();
  final Map<String, Key> _todoDismissKeys = {};
  final Map<String, AnimationController> _completingAnimations = {};
  final Map<String, bool> _isCompleting = {};
  bool _inlineFolders = true;
  _TodoFolderDisplayMode _folderDisplayMode = _TodoFolderDisplayMode.inline;
  _TodoSectionViewModel? _cachedVm;
  int? _cachedVmSignature;
  DateTime? _cachedVmSignatureDate;
  Map<String, String>? _cachedTeamFilterMap;
  int? _cachedTeamFilterSignature;
  Map<String, List<TodoItem>> _recurrenceSeriesOccurrences = const {};
  final Map<String, _TodoRecurrenceDateStructure> _recurrenceDateStructures =
      {};

  void _invalidateTodoViewModel() {
    _cachedVm = null;
    _cachedVmSignature = null;
    _cachedVmSignatureDate = null;
    _cachedTeamFilterMap = null;
    _cachedTeamFilterSignature = null;
    _recurrenceDateStructures.clear();
  }

  String? _selectedSubTeamUuid; // 🚀 内部视口：当前选择的团队 UUID
  final Map<String, String> _teamRoles = {}; // 🚀 缓存团队 ID -> 角色 (admin/member)
  List<Team> _teams = [];
  Set<String> _habitOnlyRecurringSeriesIds = <String>{};
  TodoDisplayOptions _todoDisplayOptions =
      TodoDisplaySettingsService.notifier.value;

  TodoDisplayOptions get _effectiveDisplayOptions =>
      widget.displayOptionsOverride ?? _todoDisplayOptions;

  bool _isAiGeneratedTodo(TodoItem todo) => isAiGeneratedTodo(todo);
}

class TodoSectionWidgetState extends _TodoSectionStateBase
    with
        _TodoSectionLifecycleMixin,
        _TodoSectionCaptureMixin,
        _TodoSectionRecurrenceMixin,
        _TodoSectionViewCardMixin,
        _TodoSectionViewModelMixin,
        _TodoSectionViewMixin {
  @visibleForTesting
  static List<TodoItem> collapseRecurrenceInstancesForDisplayForTest(
    List<TodoItem> todos, {
    bool Function(TodoItem)? isHidden,
  }) =>
      _collapseRecurrenceInstancesForDisplayForTest(todos, isHidden: isHidden);

  @visibleForTesting
  static List<TodoItem> filterHabitOnlyRecurringTodosForTest(
    List<TodoItem> todos,
    Set<String> habitOnlySeriesIds,
  ) => _filterHabitOnlyRecurringTodos(todos, habitOnlySeriesIds);

  @visibleForTesting
  static ({
    int completedCount,
    int totalCount,
    int overdueCount,
    int skippedCount,
  })
  recurrenceSummaryForTest({
    required List<TodoRecurrenceProgressNode> allNodes,
    required List<TodoRecurrenceProgressNode> historyNodes,
    required bool hasFixedEnd,
  }) => _calculateRecurrenceSummary(
    allNodes: allNodes,
    historyNodes: historyNodes,
    hasFixedEnd: hasFixedEnd,
  );
}

class _TodoSectionViewModel {
  final DateTime today;
  final int activeTodoCount;
  final Iterable<TodoGroup> activeGroups;
  final int undoneCount;
  final List<_SortedDisplayItem> pastItems;
  final List<_SortedDisplayItem> todayItems;
  final List<_SortedDisplayItem> futureItems;
  final List<_GroupDisplayData> separateGroupData;
  late final List<TodoItem> overdueTodos =
      <TodoItem>[
            ...pastItems.map((item) => item.todo).whereType<TodoItem>(),
            ...pastItems.expand(
              (item) => item.groupTodos ?? const <TodoItem>[],
            ),
          ]
          .where(
            (todo) =>
                !todo.isDone &&
                !todo.isSkipped &&
                !todo.isDeleted &&
                todo.dueDate != null,
          )
          .toList(growable: false);
  late final int futureUndoneCount = futureItems
      .where((item) => !item.isDone)
      .length;
  late final int todayDoneCount = todayItems
      .where((item) => item.isDone)
      .length;
  late final int todayUndoneCount = todayItems.length - todayDoneCount;
  late final bool allTodayDone = todayItems.isNotEmpty && todayUndoneCount == 0;

  _TodoSectionViewModel({
    required this.today,
    required this.activeTodoCount,
    required this.activeGroups,
    required this.undoneCount,
    required this.pastItems,
    required this.todayItems,
    required this.futureItems,
    required this.separateGroupData,
  });
}

class _GroupDisplayData {
  final TodoGroup group;
  final List<TodoItem> todos;
  final bool isAllDone;
  final DateTime? minDate;
  final double progress;

  _GroupDisplayData({
    required this.group,
    required this.todos,
    required this.isAllDone,
    this.minDate,
    required this.progress,
  });
}

class _SortedDisplayItem {
  final TodoItem? todo;
  final TodoGroup? group;
  final DateTime? date;
  final bool isDone;
  final int startMs;
  final double progress;
  final List<TodoItem>? groupTodos;

  _SortedDisplayItem({
    this.todo,
    this.group,
    this.date,
    required this.isDone,
    this.startMs = 0,
    this.progress = 0.0,
    this.groupTodos,
  });
}
