import 'package:flutter/material.dart';

import '../../storage_service.dart';
import '../../models.dart';
import '../../features/habits/services/habit_reminder_service.dart';
import '../../services/course_service.dart';
import '../../services/reminder_schedule_service.dart';
import '../../services/notification_service.dart';
import '../../services/scheduled_reminder_registry.dart';
import '../../services/storage/app_settings_storage.dart';
import '../../features/finance/services/finance_automation_service.dart';
import '../../utils/app_dialogs.dart';
import '../../utils/app_platform.dart';
import '../../utils/time_utils.dart';
import '../../widgets/app_sheet_widgets.dart';
import '../../widgets/app_state_views.dart';
import '../../widgets/settings_toggle_card.dart';
import '../../widgets/floating_glass_control.dart';
import '../../widgets/optional_liquid_glass_surface.dart';

class NotificationSettingsPage extends StatefulWidget {
  final bool isEmbedded;
  const NotificationSettingsPage({super.key, this.isEmbedded = false});

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  bool _liveActivityEnabled = true;
  bool _normalEnabled = true;

  bool _courseEnabled = true;
  bool _quizEnabled = true;
  bool _todoSummaryEnabled = true;
  bool _specialTodoEnabled = true;
  bool _pomodoroEnabled = true;
  bool _todoRecognizeEnabled = true;
  bool _todoLiveEnabled = true;
  bool _countdownEnabled = true;

  bool _pomodoroEndEnabled = true;
  bool _reminderEnabled = true;
  bool _financeBudgetEnabled = true;
  bool _financeRecurringEnabled = true;

  int _courseReminderMinutes = 15;
  List<TodoGroup> _todoGroups = [];
  Map<String, int> _categoryReminderMinutes = {};
  String? _username;
  String _webPermission = 'default';
  bool _webPermissionLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    if (!mounted) return;
    final liveEnabled =
        await AppSettingsStorage.isLiveActivityNotificationEnabled();
    final normalEnabled =
        await AppSettingsStorage.isNormalNotificationEnabled();
    final courseEnabled =
        await AppSettingsStorage.isCourseNotificationEnabled();
    final quizEnabled = await AppSettingsStorage.isQuizNotificationEnabled();
    final todoSummaryEnabled =
        await AppSettingsStorage.isTodoSummaryNotificationEnabled();
    final specialTodoEnabled =
        await AppSettingsStorage.isSpecialTodoNotificationEnabled();
    final pomodoroEnabled =
        await AppSettingsStorage.isPomodoroNotificationEnabled();
    final todoRecognizeEnabled =
        await AppSettingsStorage.isTodoRecognizeNotificationEnabled();
    final todoLiveEnabled =
        await AppSettingsStorage.isTodoLiveNotificationEnabled();
    final countdownEnabled =
        await AppSettingsStorage.isCountdownNotificationEnabled();
    final pomodoroEndEnabled =
        await AppSettingsStorage.isPomodoroEndNotificationEnabled();
    final reminderEnabled =
        await AppSettingsStorage.isReminderNotificationEnabled();
    final financeBudgetEnabled =
        await AppSettingsStorage.isFinanceBudgetAlertEnabled();
    final financeRecurringEnabled =
        await AppSettingsStorage.isFinanceRecurringReminderEnabled();
    final reminderMinutes = await AppSettingsStorage.getCourseReminderMinutes();

    if (!mounted) return;
    setState(() {
      _liveActivityEnabled = liveEnabled;
      _normalEnabled = normalEnabled;
      _courseEnabled = courseEnabled;
      _quizEnabled = quizEnabled;
      _todoSummaryEnabled = todoSummaryEnabled;
      _specialTodoEnabled = specialTodoEnabled;
      _pomodoroEnabled = pomodoroEnabled;
      _todoRecognizeEnabled = todoRecognizeEnabled;
      _todoLiveEnabled = todoLiveEnabled;
      _countdownEnabled = countdownEnabled;
      _pomodoroEndEnabled = pomodoroEndEnabled;
      _reminderEnabled = reminderEnabled;
      _financeBudgetEnabled = financeBudgetEnabled;
      _financeRecurringEnabled = financeRecurringEnabled;
      _courseReminderMinutes = reminderMinutes;
    });

    if (!mounted) return;
    final username = await StorageService.getLoginSession();
    if (username != null) {
      final groups = await StorageService.getTodoGroups(username);
      final catReminders = await AppSettingsStorage.getCategoryReminderMinutes(
        username,
      );
      if (!mounted) return;
      setState(() {
        _username = username;
        _todoGroups = groups.where((g) => !g.isDeleted).toList();
        _categoryReminderMinutes = catReminders;
      });
    }

    if (mounted && AppPlatform.isWeb) {
      await _refreshWebPermission();
    }
  }

  Future<void> _refreshWebPermission() async {
    final permission =
        await NotificationService.getBrowserNotificationPermission();
    if (!mounted) return;
    setState(() {
      _webPermission = permission;
    });
  }

  Future<bool> _requestWebPermission() async {
    if (!AppPlatform.isWeb) return true;
    setState(() => _webPermissionLoading = true);
    final granted =
        await NotificationService.requestBrowserNotificationPermission();
    final permission =
        await NotificationService.getBrowserNotificationPermission();
    if (!mounted) return granted;
    setState(() {
      _webPermission = permission;
      _webPermissionLoading = false;
    });
    if (granted) {
      AppSnackBars.success(context, '浏览器通知已开启');
    } else if (permission == 'blocked_insecure') {
      AppSnackBars.warning(context, '浏览器通知需要 HTTPS 或 localhost 环境');
    } else if (permission == 'denied') {
      AppSnackBars.warning(context, '通知权限已被浏览器拒绝，请在地址栏权限设置中重新允许');
    }
    return granted;
  }

  Future<void> _toggleLiveActivityMaster(bool? value) async {
    final enabled = value ?? false;
    await AppSettingsStorage.setLiveActivityNotificationEnabled(enabled);
    if (mounted) {
      setState(() {
        _liveActivityEnabled = enabled;
        if (!enabled) {
          _courseEnabled = false;
          _quizEnabled = false;
          _todoSummaryEnabled = false;
          _specialTodoEnabled = false;
          _pomodoroEnabled = false;
          _todoRecognizeEnabled = false;
          _todoLiveEnabled = false;
        }
      });
    }
    if (enabled) {
      await AppSettingsStorage.setCourseNotificationEnabled(true);
      await AppSettingsStorage.setQuizNotificationEnabled(true);
      await AppSettingsStorage.setTodoSummaryNotificationEnabled(true);
      await AppSettingsStorage.setSpecialTodoNotificationEnabled(true);
      await AppSettingsStorage.setPomodoroNotificationEnabled(true);
      await AppSettingsStorage.setTodoRecognizeNotificationEnabled(true);
      await AppSettingsStorage.setTodoLiveNotificationEnabled(true);
    } else {
      await AppSettingsStorage.setCourseNotificationEnabled(false);
      await AppSettingsStorage.setQuizNotificationEnabled(false);
      await AppSettingsStorage.setTodoSummaryNotificationEnabled(false);
      await AppSettingsStorage.setSpecialTodoNotificationEnabled(false);
      await AppSettingsStorage.setPomodoroNotificationEnabled(false);
      await AppSettingsStorage.setTodoRecognizeNotificationEnabled(false);
      await AppSettingsStorage.setTodoLiveNotificationEnabled(false);
    }
    if (!enabled) {
      await NotificationService.cancelNotification();
      await NotificationService.cancelQuizNotification();
      await NotificationService.cancelTodoRecognizeNotification();
    }
    await _triggerReschedule();
  }

  Future<void> _toggleNormalMaster(bool? value) async {
    final enabled = value ?? false;
    if (AppPlatform.isWeb && enabled) {
      final granted = await _requestWebPermission();
      if (!granted) {
        await AppSettingsStorage.setNormalNotificationEnabled(false);
        await _clearScheduledSource(ScheduledReminderSources.reminderSchedule);
        await _clearScheduledSource(ScheduledReminderSources.pomodoro);
        await _clearScheduledSource(ScheduledReminderSources.habit);
        if (!mounted) return;
        setState(() => _normalEnabled = false);
        return;
      }
    }

    await AppSettingsStorage.setNormalNotificationEnabled(enabled);
    if (mounted) {
      setState(() {
        _normalEnabled = enabled;
        if (!enabled) {
          _pomodoroEndEnabled = false;
          _reminderEnabled = false;
          _financeBudgetEnabled = false;
          _financeRecurringEnabled = false;
        }
      });
    }
    if (enabled) {
      await AppSettingsStorage.setPomodoroEndNotificationEnabled(true);
      await AppSettingsStorage.setReminderNotificationEnabled(true);
      await FinanceAutomationService.setBudgetAlertsEnabled(true);
      await AppSettingsStorage.setFinanceRecurringReminderEnabled(true);
      await _triggerReschedule();
    } else {
      await AppSettingsStorage.setPomodoroEndNotificationEnabled(false);
      await AppSettingsStorage.setReminderNotificationEnabled(false);
      await FinanceAutomationService.setBudgetAlertsEnabled(false);
      await AppSettingsStorage.setFinanceRecurringReminderEnabled(false);
      await _clearScheduledSource(ScheduledReminderSources.reminderSchedule);
      await _clearScheduledSource(ScheduledReminderSources.pomodoro);
      await _clearScheduledSource(ScheduledReminderSources.habit);
    }
  }

  Future<void> _toggleSubNotification(
    String key,
    bool value,
    Function(bool) setStateCallback,
    Function(bool) storageCallback,
  ) async {
    if (key == 'finance_budget') {
      await FinanceAutomationService.setBudgetAlertsEnabled(value);
    } else {
      await storageCallback(value);
    }
    if (mounted) setState(() => setStateCallback(value));
    const schedulingKeys = {
      'course',
      'special_todo',
      'todo_live',
      'reminder',
      'finance_recurring',
    };
    if (schedulingKeys.contains(key)) {
      await _triggerReschedule();
    } else if (key == 'pomodoro_end' && !value) {
      await _clearScheduledSource(ScheduledReminderSources.pomodoro);
    }
  }

  Future<void> _clearScheduledSource(String source) {
    return NotificationService.scheduleReminders(
      const [],
      clearFirst: false,
      replaceSource: source,
    );
  }

  Future<void> _triggerReschedule() async {
    final username = await StorageService.getLoginSession();
    if (username == null) return;
    final todos = await StorageService.getTodos(username);
    await ReminderScheduleService.scheduleAll(
      todos: todos,
      courses: const <CourseItem>[],
      loadCourses: (from, to) =>
          CourseService.getCoursesForDateRange(username, from: from, to: to),
      expectedUsername: username,
      force: true,
    );
    await HabitReminderService.rescheduleAll();
  }

  @override
  Widget build(BuildContext context) {
    if (AppPlatform.isWeb) {
      return _buildWebSettingsScaffold();
    }

    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: !widget.isEmbedded,
      appBar: widget.isEmbedded
          ? null
          : FloatingGlassAppBar(
              flexibleSpace: const FloatingGlassTopBarBackground(),
              title: Text(
                '通知与提醒设置',
                style: TextStyle(color: colorScheme.onSurface),
              ),
              centerTitle: true,
            ),
      body: floatingGlassSettingsBody(
        context,
        standalone: !widget.isEmbedded,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 800;
            final horizontalPadding = isDesktop ? 24.0 : 16.0;
            final topPadding = widget.isEmbedded
                ? (isDesktop ? 20.0 : 16.0)
                : floatingGlassSettingsContentTopInset(context);
            final bottomPadding = isDesktop ? 32.0 : 16.0;
            final hasCategoryReminders =
                _reminderEnabled && _todoGroups.isNotEmpty;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    topPadding,
                    horizontalPadding,
                    hasCategoryReminders ? 0 : bottomPadding,
                  ),
                  sliver: SliverList.list(
                    children: [
                      _buildMasterSwitch(
                        title: '实时活动通知',
                        subtitle: '在状态栏实时更新进度（课程、测验、待办、番茄钟等）',
                        icon: Icons.notifications_active,
                        color: colorScheme.primary,
                        value: _liveActivityEnabled,
                        onChanged: _toggleLiveActivityMaster,
                        isDesktop: isDesktop,
                      ),
                      const SizedBox(height: 8),
                      _buildSubSection(
                        enabled: _liveActivityEnabled,
                        isDesktop: isDesktop,
                        children: [
                          _buildSwitchTile(
                            title: '课程实时通知',
                            subtitle: '显示课程名称、教室、时间等信息',
                            icon: Icons.school,
                            value: _courseEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'course',
                              v,
                              (val) => _courseEnabled = val,
                              AppSettingsStorage.setCourseNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '测验进度通知',
                            subtitle: '答题过程中显示当前进度和分数',
                            icon: Icons.quiz,
                            value: _quizEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'quiz',
                              v,
                              (val) => _quizEnabled = val,
                              AppSettingsStorage.setQuizNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '待办汇总通知',
                            subtitle: '显示今日待办完成进度',
                            icon: Icons.checklist,
                            value: _todoSummaryEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'todo_summary',
                              v,
                              (val) => _todoSummaryEnabled = val,
                              AppSettingsStorage
                                  .setTodoSummaryNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '特殊待办通知',
                            subtitle: '快递、奶茶、餐饮等类型待办提醒',
                            icon: Icons.local_shipping,
                            value: _specialTodoEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'special_todo',
                              v,
                              (val) => _specialTodoEnabled = val,
                              AppSettingsStorage
                                  .setSpecialTodoNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '番茄钟倒计时通知',
                            subtitle: '专注/休息倒计时进度显示',
                            icon: Icons.timer,
                            value: _pomodoroEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'pomodoro',
                              v,
                              (val) => _pomodoroEnabled = val,
                              AppSettingsStorage.setPomodoroNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '图片识别通知',
                            subtitle: '图片识别事项的进度、成功、失败通知',
                            icon: Icons.image_search,
                            value: _todoRecognizeEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'todo_recognize',
                              v,
                              (val) => _todoRecognizeEnabled = val,
                              AppSettingsStorage
                                  .setTodoRecognizeNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '待办实时通知',
                            subtitle: '由闹钟触发，实时显示即将开始的待办进度',
                            icon: Icons.event_available,
                            value: _todoLiveEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'todo_live',
                              v,
                              (val) => _todoLiveEnabled = val,
                              AppSettingsStorage.setTodoLiveNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '倒计时到达通知',
                            subtitle: '倒数日当天 08:00 触发，按内容识别专属图标',
                            icon: Icons.hourglass_bottom,
                            value: _countdownEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'countdown',
                              v,
                              (val) => _countdownEnabled = val,
                              AppSettingsStorage
                                  .setCountdownNotificationEnabled,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildMasterSwitch(
                        title: '普通通知',
                        subtitle: '一次性触发的提醒通知（番茄钟结束、定时闹钟等）',
                        icon: Icons.notifications,
                        color: colorScheme.secondary,
                        value: _normalEnabled,
                        onChanged: _toggleNormalMaster,
                        isDesktop: isDesktop,
                      ),
                      const SizedBox(height: 8),
                      _buildSubSection(
                        enabled: _normalEnabled,
                        isDesktop: isDesktop,
                        children: [
                          _buildSwitchTile(
                            title: '番茄钟结束提醒',
                            subtitle: '专注或休息阶段结束时提醒',
                            icon: Icons.event_note,
                            value: _pomodoroEndEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'pomodoro_end',
                              v,
                              (val) => _pomodoroEndEnabled = val,
                              AppSettingsStorage
                                  .setPomodoroEndNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '定时闹钟提醒',
                            subtitle: '课程/待办的定时闹钟提醒',
                            icon: Icons.alarm,
                            value: _reminderEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'reminder',
                              v,
                              (val) => _reminderEnabled = val,
                              AppSettingsStorage.setReminderNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '预算提醒',
                            subtitle: '预算达到 80% 或超支时提醒',
                            icon: Icons.track_changes_outlined,
                            value: _financeBudgetEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'finance_budget',
                              v,
                              (val) => _financeBudgetEnabled = val,
                              AppSettingsStorage.setFinanceBudgetAlertEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '周期账单提醒',
                            subtitle: '在周期账单到期前提醒',
                            icon: Icons.event_repeat_outlined,
                            value: _financeRecurringEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'finance_recurring',
                              v,
                              (val) => _financeRecurringEnabled = val,
                              AppSettingsStorage
                                  .setFinanceRecurringReminderEnabled,
                            ),
                          ),
                          if (_reminderEnabled) ...[_buildCourseReminderTile()],
                        ],
                      ),
                      const SizedBox(height: 24),
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, color: Colors.grey[600]),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '关闭总开关将同时关闭该类别下所有子通知。单独开启某个子通知不会自动开启总开关。',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      OptionalLiquidGlassCard(
                        borderRadius: 16,
                        margin: EdgeInsets.zero,
                        fallbackDecoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.grey.shade900
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.fromBorderSide(
                            const BorderSide(
                              color: Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: _showScheduledReminders,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16.0,
                              vertical: 16.0,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.manage_search,
                                    color: Colors.teal,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '定时闹钟管理',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '查看当前已注册到系统的精确闹钟提醒',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Icon(
                                  Icons.chevron_right,
                                  color: Colors.grey,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (hasCategoryReminders) const SizedBox(height: 16),
                    ],
                  ),
                ),
                if (hasCategoryReminders)
                  ..._buildCategoryRemindersSlivers(
                    horizontalPadding: horizontalPadding,
                    bottomPadding: bottomPadding,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildWebSettingsScaffold() {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: !widget.isEmbedded,
      appBar: widget.isEmbedded
          ? null
          : FloatingGlassAppBar(
              flexibleSpace: const FloatingGlassTopBarBackground(),
              title: Text(
                '浏览器通知设置',
                style: TextStyle(color: colorScheme.onSurface),
              ),
              centerTitle: true,
            ),
      body: floatingGlassSettingsBody(
        context,
        standalone: !widget.isEmbedded,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 800;
            final horizontalPadding = isDesktop ? 24.0 : 16.0;
            final topPadding = widget.isEmbedded
                ? (isDesktop ? 20.0 : 16.0)
                : floatingGlassSettingsContentTopInset(context);
            final bottomPadding = isDesktop ? 32.0 : 16.0;
            final hasCategoryReminders =
                _reminderEnabled && _todoGroups.isNotEmpty;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    topPadding,
                    horizontalPadding,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: [
                      _buildWebPermissionCard(),
                      const SizedBox(height: 16),
                      _buildMasterSwitch(
                        title: '浏览器通知',
                        subtitle: '授权后弹出番茄钟、待办、课程和同步提醒',
                        icon: Icons.notifications_active_outlined,
                        color: colorScheme.primary,
                        value: _normalEnabled,
                        onChanged: _toggleNormalMaster,
                        isDesktop: isDesktop,
                      ),
                      const SizedBox(height: 8),
                      _buildSubSection(
                        enabled: _normalEnabled,
                        isDesktop: isDesktop,
                        children: [
                          _buildSwitchTile(
                            title: '番茄钟结束提醒',
                            subtitle: '专注或休息阶段结束时弹出浏览器通知',
                            icon: Icons.event_note_outlined,
                            value: _pomodoroEndEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'pomodoro_end',
                              v,
                              (val) => _pomodoroEndEnabled = val,
                              AppSettingsStorage
                                  .setPomodoroEndNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '待办/课程提醒',
                            subtitle: '页面或 PWA 运行期间预约未来 7 天的提醒',
                            icon: Icons.alarm_outlined,
                            value: _reminderEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'reminder',
                              v,
                              (val) => _reminderEnabled = val,
                              AppSettingsStorage.setReminderNotificationEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '预算提醒',
                            subtitle: '预算达到 80% 或超支时弹出浏览器通知',
                            icon: Icons.track_changes_outlined,
                            value: _financeBudgetEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'finance_budget',
                              v,
                              (val) => _financeBudgetEnabled = val,
                              AppSettingsStorage.setFinanceBudgetAlertEnabled,
                            ),
                          ),
                          _buildSwitchTile(
                            title: '周期账单提醒',
                            subtitle: '在周期账单到期前弹出浏览器通知',
                            icon: Icons.event_repeat_outlined,
                            value: _financeRecurringEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'finance_recurring',
                              v,
                              (val) => _financeRecurringEnabled = val,
                              AppSettingsStorage
                                  .setFinanceRecurringReminderEnabled,
                            ),
                          ),
                          if (_reminderEnabled) _buildCourseReminderTile(),
                          _buildSwitchTile(
                            title: '图片识别结果',
                            subtitle: '识别完成、失败或重试状态通过浏览器通知提示',
                            icon: Icons.image_search_outlined,
                            value: _todoRecognizeEnabled,
                            isDesktop: isDesktop,
                            onChanged: (v) => _toggleSubNotification(
                              'todo_recognize',
                              v,
                              (val) => _todoRecognizeEnabled = val,
                              AppSettingsStorage
                                  .setTodoRecognizeNotificationEnabled,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildWebReminderManagerCard(),
                      if (hasCategoryReminders) const SizedBox(height: 16),
                    ],
                  ),
                ),
                if (hasCategoryReminders)
                  ..._buildCategoryRemindersSlivers(
                    horizontalPadding: horizontalPadding,
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    bottomPadding,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _buildWebNotificationLimitCard(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildWebPermissionCard() {
    final colorScheme = Theme.of(context).colorScheme;
    final granted = _webPermission == 'granted';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                  child: Icon(_webPermissionIcon()),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '浏览器通知权限',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_webPermissionLabel()} · ${_webPermissionDescription()}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '重新检查',
                  onPressed: _webPermissionLoading
                      ? null
                      : _refreshWebPermission,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _webPermissionLoading
                      ? null
                      : granted
                      ? _sendWebTestNotification
                      : _requestWebPermission,
                  icon: _webPermissionLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          granted
                              ? Icons.notifications_active_outlined
                              : Icons.notification_add_outlined,
                        ),
                  label: Text(granted ? '发送测试通知' : '允许通知'),
                ),
                if (!granted)
                  OutlinedButton.icon(
                    onPressed: _webPermissionLoading
                        ? null
                        : _refreshWebPermission,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('检查状态'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebReminderManagerCard() {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _showScheduledReminders,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
                child: const Icon(Icons.manage_search_outlined),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '浏览器预约提醒',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '查看当前页面/PWA 运行期间已预约的提醒',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWebNotificationLimitCard() {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: Icon(Icons.info_outline_rounded, color: colorScheme.primary),
        title: const Text('浏览器通知限制'),
        subtitle: const Text(
          '通知需要 HTTPS 且用户授权。页面或 PWA 关闭后，浏览器不能保证像原生 App 一样精确触发后台提醒；长期课程/日程提醒可在数据与互联中导出 ICS 日历文件。',
        ),
      ),
    );
  }

  Future<void> _sendWebTestNotification() async {
    await NotificationService.showGenericNotification(
      title: 'CountDownTodo 通知已开启',
      body: '之后的番茄钟、待办和课程提醒会通过浏览器通知提示。',
    );
    if (!mounted) return;
    AppSnackBars.success(context, '测试通知已发送');
  }

  IconData _webPermissionIcon() {
    return switch (_webPermission) {
      'granted' => Icons.notifications_active_outlined,
      'denied' => Icons.notifications_off_outlined,
      'blocked_insecure' => Icons.lock_outline,
      'unsupported' => Icons.browser_not_supported_outlined,
      _ => Icons.notification_add_outlined,
    };
  }

  String _webPermissionLabel() {
    return switch (_webPermission) {
      'granted' => '已允许',
      'denied' => '已拒绝',
      'blocked_insecure' => '需要安全连接',
      'unsupported' => '浏览器不支持',
      'default' => '未授权',
      _ => '状态未知',
    };
  }

  String _webPermissionDescription() {
    return switch (_webPermission) {
      'granted' => '可以发送浏览器系统通知',
      'denied' => '需要在地址栏权限设置中重新允许',
      'blocked_insecure' => '请使用 HTTPS 域名或 localhost',
      'unsupported' => '当前浏览器没有 Notification API',
      'default' => '点击允许后才会弹出通知',
      _ => '点击重新检查刷新状态',
    };
  }

  Widget _buildMasterSwitch({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool value,
    required ValueChanged<bool?> onChanged,
    bool isDesktop = false,
  }) {
    return _buildToggleCard(
      isDesktop: isDesktop,
      title: title,
      subtitle: subtitle,
      icon: icon,
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _buildSubSection({
    required bool enabled,
    required bool isDesktop,
    required List<Widget> children,
  }) {
    return AnimatedCrossFade(
      firstChild: const SizedBox(width: double.infinity, height: 0),
      secondChild: Padding(
        padding: const EdgeInsets.only(top: 4.0, bottom: 4.0),
        child: GridView.count(
          padding: EdgeInsets.zero,
          primary: false,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: isDesktop ? 3 : 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: isDesktop ? 2.45 : 1.3,
          children: children,
        ),
      ),
      crossFadeState: enabled
          ? CrossFadeState.showSecond
          : CrossFadeState.showFirst,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool isDesktop = false,
  }) {
    return _buildToggleCard(
      isDesktop: isDesktop,
      title: title,
      subtitle: subtitle,
      icon: icon,
      value: value,
      onChanged: (v) => onChanged(v ?? false),
    );
  }

  Widget _buildToggleCard({
    required bool isDesktop,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return SettingsToggleCard(
      isDesktop: isDesktop,
      title: title,
      subtitle: subtitle,
      icon: icon,
      value: value,
      onChanged: (value) => onChanged(value),
      unselectedTitleColor: Theme.of(context).colorScheme.onSurface,
      mobileTopSpacing: 10,
    );
  }

  Widget _buildCourseReminderTile() {
    return OptionalLiquidGlassCard(
      borderRadius: 16,
      margin: EdgeInsets.zero,
      fallbackDecoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.grey.shade900
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
        border: Border.fromBorderSide(
          const BorderSide(color: Colors.transparent, width: 1.5),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _showReminderTimePicker,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.timer,
                      color: Colors.blue,
                      size: 24,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$_courseReminderMinutes 分钟',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '课程提醒时间',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                '距上课提前 $_courseReminderMinutes 分钟提醒',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.2,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReminderTimePicker() {
    final options = [0, 5, 10, 15, 20, 30, 45, 60];
    AppDialogs.showAppBottomSheet<void>(
      context: context,
      isScrollControlled: false,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSheetDragHandle(),
              const AppSheetHeader(
                icon: Icons.timer_outlined,
                title: '选择课程提醒时间',
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemExtent: 52.0,
                  itemCount: options.length,
                  itemBuilder: (listContext, index) {
                    final mins = options[index];
                    return ListTile(
                      title: Text(mins == 0 ? '准时提醒' : '提前 $mins 分钟'),
                      trailing: _courseReminderMinutes == mins
                          ? Icon(Icons.check, color: colorScheme.primary)
                          : null,
                      onTap: () async {
                        await AppSettingsStorage.setCourseReminderMinutes(mins);
                        if (!mounted) return;
                        setState(() {
                          _courseReminderMinutes = mins;
                        });
                        _triggerReschedule();
                        if (sheetContext.mounted) {
                          Navigator.pop(sheetContext);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showScheduledReminders() async {
    final reminders = await NotificationService.getScheduledReminders();

    if (!mounted) return;

    AppDialogs.showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (sheetContext, scrollController) {
            return Column(
              children: [
                const AppSheetDragHandle(),
                AppSheetHeader(
                  icon: Icons.alarm_outlined,
                  title: AppPlatform.isWeb ? '已预约的浏览器提醒' : '已注册的提醒',
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  trailing: TextButton.icon(
                    onPressed: () async {
                      await NotificationService.scheduleReminders(
                        [],
                        clearFirst: true,
                      );
                      if (!mounted) return;
                      if (sheetContext.mounted) {
                        Navigator.pop(sheetContext);
                      }
                      if (mounted) {
                        AppSnackBars.success(
                          context,
                          AppPlatform.isWeb ? '已清除浏览器预约提醒' : '已清除所有系统闹钟',
                        );
                      }
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_sweep),
                    label: const Text('清除全部'),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: reminders.isEmpty
                      ? const AppEmptyState(
                          icon: Icons.alarm_off,
                          title: '暂无预约的提醒',
                        )
                      : ListView.separated(
                          controller: scrollController,
                          findItemIndexCallback: (Key key) {
                            if (key is ValueKey<dynamic>) {
                              final notifId = key.value;
                              final idx = reminders.indexWhere(
                                (r) => r['notifId'] == notifId,
                              );
                              return idx != -1 ? idx : null;
                            }
                            return null;
                          },
                          itemCount: reminders.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1, indent: 72),
                          itemBuilder: (context, index) {
                            final r = reminders[index];
                            final triggerAt =
                                DateTime.fromMillisecondsSinceEpoch(
                                  r['triggerAtMs'],
                                );
                            final isPast = triggerAt.isBefore(DateTime.now());

                            return RepaintBoundary(
                              key: ValueKey<dynamic>(r['notifId']),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isPast
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.primaryContainer.withValues(
                                          alpha: 0.7,
                                        ),
                                  child: Icon(
                                    isPast ? Icons.history : Icons.alarm,
                                    color: isPast
                                        ? colorScheme.onSurfaceVariant
                                        : colorScheme.primary,
                                  ),
                                ),
                                title: Text(r['title'] ?? '未命名提醒'),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r['text'] ?? ''),
                                    Text(
                                      AppTimeFormats.compactDateTime(triggerAt),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isPast
                                            ? colorScheme.error
                                            : colorScheme.onSurfaceVariant,
                                        fontWeight: isPast
                                            ? FontWeight.bold
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close, size: 20),
                                  onPressed: () async {
                                    await NotificationService.cancelReminder(
                                      r['notifId'],
                                    );
                                    if (!mounted) return;
                                    if (sheetContext.mounted) {
                                      Navigator.pop(sheetContext);
                                    }
                                    _showScheduledReminders();
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<Widget> _buildCategoryRemindersSlivers({
    required double horizontalPadding,
    double bottomPadding = 0,
  }) {
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding + 4.0,
          8.0,
          horizontalPadding,
          8.0,
        ),
        sliver: const SliverToBoxAdapter(
          child: Text(
            '分类默认提醒时间',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          bottomPadding,
        ),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.3,
          ),
          itemCount: _todoGroups.length,
          findChildIndexCallback: (Key key) {
            if (key is ValueKey<String>) {
              final idx = _todoGroups.indexWhere((g) => g.id == key.value);
              return idx != -1 ? idx : null;
            }
            return null;
          },
          itemBuilder: (context, index) {
            final group = _todoGroups[index];
            final mins = _categoryReminderMinutes[group.id] ?? 5;
            return RepaintBoundary(
              key: ValueKey<String>(group.id),
              child: Card(
                elevation: 0,
                margin: EdgeInsets.zero,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey.shade900
                    : Colors.grey.shade100,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Colors.transparent, width: 1.5),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _showCategoryReminderPicker(group),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.teal.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.folder,
                                color: Colors.teal,
                                size: 24,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                mins == 0 ? '准时' : '提前 $mins分',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          group.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '点击设置该分类下的待办默认提前提醒时间',
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            height: 1.2,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  void _showCategoryReminderPicker(TodoGroup group) {
    final options = [0, 5, 10, 15, 20, 30, 45, 60, 120, 1440];
    AppDialogs.showAppBottomSheet<void>(
      context: context,
      isScrollControlled: false,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSheetDragHandle(),
              AppSheetHeader(
                icon: Icons.folder_outlined,
                title: '设置默认提醒',
                subtitle: group.name,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemExtent: 52.0,
                  itemCount: options.length,
                  itemBuilder: (listContext, index) {
                    final mins = options[index];
                    final currentMins = _categoryReminderMinutes[group.id] ?? 5;
                    return ListTile(
                      title: Text(
                        mins == 0
                            ? '准时提醒'
                            : mins >= 60
                            ? (mins >= 1440 ? '提前 1 天' : '提前 ${mins ~/ 60} 小时')
                            : '提前 $mins 分钟',
                      ),
                      trailing: currentMins == mins
                          ? Icon(Icons.check, color: colorScheme.primary)
                          : null,
                      onTap: () async {
                        if (_username != null) {
                          final newData = Map<String, int>.from(
                            _categoryReminderMinutes,
                          );
                          newData[group.id] = mins;
                          await AppSettingsStorage.saveCategoryReminderMinutes(
                            _username!,
                            newData,
                          );
                          if (!mounted) return;
                          setState(() {
                            _categoryReminderMinutes = newData;
                          });
                        }
                        if (!mounted) return;
                        if (sheetContext.mounted) {
                          Navigator.pop(sheetContext);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
