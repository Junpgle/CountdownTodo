import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';
import '../storage_service.dart';
import 'storage/app_settings_storage.dart';
import 'macos_pomodoro_status_bar_service.dart';
import 'todo_notification_policy.dart';
import 'item_semantics_service.dart';
import 'scheduled_reminder_registry.dart';
import 'countdown_reminder_helper.dart';
import 'notification_service_shared.dart';
import 'focus_do_not_disturb_service.dart';
import '../utils/time_utils.dart';
import '../utils/json_value_parser.dart';
import '../utils/text_utils.dart';

class NotificationService {
  static const int financeBudgetAlertNotificationBaseId = 61000;
  static const int financeBudgetAlertNotificationRange = 9000;
  static const int countdownLiveNotificationBaseId =
      CountdownReminderHelper.liveNotificationBaseId;
  static const int countdownLiveNotificationRange =
      CountdownReminderHelper.liveNotificationRange;

  static int countdownLiveNotifId(String countdownId) =>
      CountdownReminderHelper.liveNotificationId(countdownId);

  static const MethodChannel _channel = MethodChannel(
    'com.math_quiz.junpgle.com.math_quiz_app/notifications',
  );

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void>? _initializationFuture;
  static Future<void> _scheduleQueue = Future<void>.value();
  static bool _initialized = false;

  static final Map<String, DateTime> _recentGenericNotifications = {};
  static final Set<String> _sentPomodoroEndAlertKeys = {};
  static final Set<String> _shownUpdateNotificationKeys = {};
  static final Set<String> _windowsCountdownNotificationKeys = {};
  static String? _lastTodoSummaryNotificationKey;
  static StreamSubscription<MacIslandReminderAction>?
  _macReminderActionSubscription;

  // 集中式事件分发：所有原生 MethodChannel 调用统一由此广播
  static final StreamController<MethodCall> _eventCtrl =
      StreamController<MethodCall>.broadcast();
  static bool _channelBound = false;

  // 通用 pending 队列：仅在某 method 无 listener 时入队。
  static final Map<String, List<MethodCall>> _pendingEvents = {};
  // method 级 listener 计数
  static final Map<String, int> _listenerCounts = {};

  /// 尽早绑定原生 MethodChannel handler，应在 main() 中调用。
  /// 绑定完成后通知 native 侧可以开始发送 pending 事件。
  static Future<void> bindNativeChannel() async {
    _ensureChannelBound();
    try {
      await _channel.invokeMethod('notificationDartReady');
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  /// 订阅指定 method 的通知事件。返回 StreamSubscription，dispose 时 cancel 即可。
  /// 注册时自动 replay 该 method 的 pending 事件。
  /// cancel 时自动递减 listener 计数，无需手动调用 unlisten。
  static StreamSubscription<MethodCall> listen(
    String method,
    void Function(MethodCall call) handler,
  ) {
    _ensureChannelBound();
    _listenerCounts[method] = (_listenerCounts[method] ?? 0) + 1;
    // replay 该 method 的 pending 事件
    final pending = _pendingEvents.remove(method);
    if (pending != null) {
      for (final call in pending) {
        handler(call);
      }
    }
    final inner = _eventCtrl.stream
        .where((call) => call.method == method)
        .listen(handler);
    return _TrackedSubscription(inner, method);
  }

  static void _ensureChannelBound() {
    if (_channelBound) return;
    _channelBound = true;
    _channel.setMethodCallHandler((call) async {
      // 仅在无 listener 时入队，避免已处理事件被重复 replay
      if ((_listenerCounts[call.method] ?? 0) == 0) {
        _pendingEvents.putIfAbsent(call.method, () => []).add(call);
      }
      _eventCtrl.add(call);
    });
  }

  // Dedupe keys for Windows all-day todo notifications: "todoId@yyyy-MM-dd"
  static final Set<String> _windowsTodoNotificationKeys = <String>{};

  static const NotificationDetails _localPluginNotificationDetails =
      NotificationDetails(
        windows: WindowsNotificationDetails(),
        macOS: DarwinNotificationDetails(),
        iOS: DarwinNotificationDetails(),
      );

  static const int _iosMaxPendingNotifications = 60;

  static bool get _isDesktopSupported => Platform.isWindows || Platform.isMacOS;

  static bool get _usesLocalPluginNotifications =>
      _isDesktopSupported || Platform.isIOS;

  static Future<void> init() async {
    await ensureInitialized();
  }

  static Future<void> ensureInitialized() async {
    if (!Platform.isAndroid &&
        !Platform.isIOS &&
        !Platform.isWindows &&
        !Platform.isMacOS) {
      return;
    }
    if (_initialized) return;
    final existing = _initializationFuture;
    if (existing != null) return existing;

    final future = _initialize();
    _initializationFuture = future;
    return future;
  }

  static Future<String> getBrowserNotificationPermission() async => 'granted';

  static Future<bool> requestBrowserNotificationPermission() async => true;

  static Future<void> _initialize() async {
    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const WindowsInitializationSettings initializationSettingsWindows =
        WindowsInitializationSettings(
          appName: 'MathQuizApp',
          appUserModelId: 'com.math_quiz.junpgle.com.math_quiz_app',
          guid: 'a1b2c3d4-e5f6-7a8b-9c0d-e1f2a3b4c5d6',
        );

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );

    const InitializationSettings initializationSettings =
        InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsDarwin,
          windows: initializationSettingsWindows,
          macOS: initializationSettingsDarwin,
        );

    try {
      await _plugin.initialize(settings: initializationSettings);
      _initialized = true;
      if (Platform.isMacOS) {
        await MacPomodoroStatusBarService.init();
        _macReminderActionSubscription ??= MacPomodoroStatusBarService
            .onReminderAction
            .listen(_handleMacIslandReminderAction);
        final stored = await StorageService.getWindowsScheduledReminders();
        await MacPomodoroStatusBarService.scheduleIslandReminders(
          stored,
          clearFirst: true,
          restoring: true,
        );
      }
    } finally {
      if (!_initialized) {
        _initializationFuture = null;
      }
    }
  }

  static Future<void> _handleMacIslandReminderAction(
    MacIslandReminderAction event,
  ) async {
    final notifId = (event.reminder['notifId'] as num?)?.toInt();
    if (notifId == null) return;

    await cancelReminder(notifId);
    if (event.type == MacIslandReminderActionType.acknowledged &&
        event.reminder['type'] == 'countdown') {
      final countdownId = event.reminder['countdownId']?.toString().trim();
      final dateStr =
          event.reminder['countdownDateStr']?.toString().trim() ?? '';
      if (countdownId != null && countdownId.isNotEmpty) {
        await CountdownReminderPrefs.markDismissed(
          countdownId,
          dateStr.isNotEmpty ? dateStr : AppTimeFormats.date(DateTime.now()),
        );
      }
    }
    if (event.type == MacIslandReminderActionType.snoozed) {
      final snoozed = Map<String, dynamic>.from(event.reminder)
        ..['triggerAtMs'] = DateTime.now()
            .add(Duration(minutes: event.snoozeMinutes))
            .millisecondsSinceEpoch;
      await scheduleReminders([snoozed], clearFirst: false);
    }
  }

  static Future<void> showCourseLiveActivity({
    required String courseName,
    required String room,
    required String timeStr,
    required String teacher,
  }) async {
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isCourseNotificationEnabled()) return;
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) return;
    await ensureInitialized();

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: 12347,
        title: '📚 上课提醒: $courseName',
        body: '$timeStr | 教室: $room | $teacher',
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'course',
        'courseName': courseName,
        'room': room,
        'timeStr': timeStr,
        'teacher': teacher,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<void> updateQuizNotification({
    required int currentIndex,
    required int totalCount,
    required String questionText,
    required bool isOver,
    int score = 0,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;

    if (isOver) {
      await cancelQuizNotification();
      return;
    }
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isQuizNotificationEnabled()) return;

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'quiz',
        'currentIndex': currentIndex,
        'totalCount': totalCount,
        'questionText': questionText,
        'isOver': false,
        'score': score,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  /// 🚀 Uni-Sync: 显示通用系统通知 (用于团队变动等重要事件)
  static Future<void> showGenericNotification({
    required String title,
    required String body,
  }) async {
    if (FocusDoNotDisturbService.isActive) return;
    final now = DateTime.now();
    final dedupeKey = '$title\u0000$body';
    final lastShown = _recentGenericNotifications[dedupeKey];
    if (lastShown != null &&
        now.difference(lastShown) < const Duration(minutes: 1)) {
      return;
    }
    _recentGenericNotifications.removeWhere(
      (_, shownAt) => now.difference(shownAt) > const Duration(minutes: 10),
    );
    _recentGenericNotifications[dedupeKey] = now;

    await ensureInitialized();
    const androidDetails = AndroidNotificationDetails(
      'system_channel',
      '系统通知',
      channelDescription: '显示团队变动、状态提醒等重要信息',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    );
    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
      windows: WindowsNotificationDetails(),
    );
    // 🚀 修复编译错误：恢复为具名参数形式，并确保 ID 唯一性
    final int notifId = DateTime.now().millisecondsSinceEpoch.hashCode;
    await _plugin.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: notificationDetails,
    );
  }

  static Future<bool> showFinanceBudgetAlert({
    required String title,
    required String body,
    required String alertKey,
  }) async {
    if (FocusDoNotDisturbService.isActive) return false;
    if (!await AppSettingsStorage.isFinanceBudgetAlertEnabled()) return false;
    if (!await AppSettingsStorage.isNormalNotificationEnabled()) return false;
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) {
      return false;
    }
    await ensureInitialized();
    if (!await _hasFinanceBudgetAlertPermission()) return false;
    final id = _stableNotificationId(
      alertKey,
      base: financeBudgetAlertNotificationBaseId,
      range: financeBudgetAlertNotificationRange,
    );

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _localPluginNotificationDetails,
      );
      return true;
    }

    if (Platform.isAndroid) {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'finance_channel',
          '记账提醒',
          channelDescription: '预算进度和周期账单提醒',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
      return true;
    } else if (Platform.isIOS) {
      const details = NotificationDetails(iOS: DarwinNotificationDetails());
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
      return true;
    }
    return false;
  }

  static Future<bool> _hasFinanceBudgetAlertPermission() async {
    if (Platform.isAndroid) {
      final platformPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await platformPlugin?.areNotificationsEnabled() ?? false;
    }
    if (Platform.isIOS) {
      final platformPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final permissions = await platformPlugin?.checkPermissions();
      return permissions?.isEnabled == true ||
          permissions?.isProvisionalEnabled == true;
    }
    if (Platform.isMacOS) {
      final platformPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >();
      final permissions = await platformPlugin?.checkPermissions();
      return permissions?.isEnabled == true ||
          permissions?.isProvisionalEnabled == true;
    }
    return true;
  }

  static int _stableNotificationId(
    String value, {
    required int base,
    required int range,
  }) {
    var hash = 0;
    for (final codeUnit in value.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    return base + hash % range;
  }

  static Future<void> updateTodoNotification(List<TodoItem> todos) async {
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isTodoSummaryNotificationEnabled()) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await ensureInitialized();

    final DateTime now = DateTime.now();
    var totalCount = 0;
    var completedCount = 0;
    final pendingItems = <TodoItem>[];
    for (final todo in todos) {
      final dueDate = todo.dueDate;
      if (dueDate == null) continue;
      final localDueDate = dueDate.toLocal();
      if (!AppTimeFormats.isSameDay(localDueDate, now)) continue;
      final todoType = ItemSemanticsService.specialTodoTypeForTitle(todo.title);
      if (todoType != 'default') continue;
      final startDate = AppTimeFormats.localFromServerTimestamp(
        todo.createdDate ?? todo.createdAt,
      );
      if (startDate.hour != 0 ||
          startDate.minute != 0 ||
          localDueDate.hour != 23 ||
          localDueDate.minute != 59) {
        continue;
      }

      totalCount++;
      if (todo.isDone) {
        completedCount++;
      } else if (pendingItems.length < 5) {
        pendingItems.add(todo);
      }
    }

    if (totalCount == 0 || totalCount == completedCount) {
      if (_lastTodoSummaryNotificationKey != 'cancelled') {
        await cancelSpecialTodoNotification(12345);
        _lastTodoSummaryNotificationKey = 'cancelled';
      }
      return;
    }

    final int pendingCount = totalCount - completedCount;
    final pendingTitles = pendingItems.map((t) => t.title).toList();
    final pendingRemarks = pendingItems
        .map((t) => t.remark?.trim() ?? '')
        .toList();
    final summaryKey =
        '$totalCount|$completedCount|${pendingTitles.join('\u0000')}|${pendingRemarks.join('\u0000')}';
    if (_lastTodoSummaryNotificationKey == summaryKey) return;

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'todo_summary',
        'totalCount': totalCount,
        'completedCount': completedCount,
        'pendingCount': pendingCount,
        'pendingTitles': pendingTitles,
        'pendingRemarks': pendingRemarks,
      });
      _lastTodoSummaryNotificationKey = summaryKey;
    } catch (e) {
      //       debugPrint("更新今日待办通知失败: $e");
    }
  }

  static bool _isAllDayTodo(TodoItem todo) {
    return todo.isDateOnly;
  }

  static String _windowsTodoNotificationKey(
    TodoItem todo, {
    required bool isSpecialTodo,
  }) {
    if (isSpecialTodo) return '${todo.id}@pickup-v${todo.version}';
    final dayStr = AppTimeFormats.dateFormatter('yyyy-MM-dd')
        .format(todo.dueDate!.toLocal());
    return '${todo.id}@$dayStr';
  }

  static Future<bool> showUpcomingTodoNotification(TodoItem todo) async {
    if (FocusDoNotDisturbService.isActive) return false;
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) {
      return false;
    }
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) {
      return false;
    }

    final todoType = ItemSemanticsService.specialTodoTypeForTitle(todo.title);
    final isSpecialTodo =
        todoType != 'default' ||
        ItemSemanticsService.domainKindForTodo(todo) == TodoDomainKind.pickup;
    final displayTitle = isSpecialTodo
        ? ItemSemanticsService.maskPickupSensitiveText(
            todo.title,
            forcePickupContext: true,
          )
        : todo.title;
    final displayRemark = isSpecialTodo
        ? ItemSemanticsService.maskPickupSensitiveText(
            todo.remark ?? '',
            forcePickupContext: true,
          )
        : todo.remark ?? '';
    if (todo.dueDate == null && !isSpecialTodo) return false;
    if (todo.dueDate != null &&
        !AppTimeFormats.isSameDay(todo.dueDate!.toLocal(), DateTime.now())) {
      return false;
    }
    final isAllDayTodo = _isAllDayTodo(todo);

    // Keep the safety check at the notification boundary as well as in the
    // dashboard. This prevents future callers from showing an evening task
    // hours early merely because its due date is today.
    if (!isSpecialTodo &&
        !isAllDayTodo &&
        !TodoNotificationPolicy.isInsideLiveWindow(todo, DateTime.now())) {
      return false;
    }

    if (isSpecialTodo) {
      if (!await AppSettingsStorage.isSpecialTodoNotificationEnabled()) {
        return false;
      }
    } else {
      if (!await AppSettingsStorage.isTodoLiveNotificationEnabled()) {
        return false;
      }
    }

    final dueDate = todo.dueDate?.toLocal();
    final String timeStr;
    if (isSpecialTodo && dueDate == null) {
      timeStr = '待领取';
    } else if (isAllDayTodo) {
      timeStr = '当天内完成';
    } else {
      timeStr = '${AppTimeFormats.dateFormatter('HH:mm').format(dueDate!)}前完成';
    }
    final notifId = todo.id.hashCode;

    //     debugPrint(
    //         "🔔 showUpcomingTodoNotification: title=${todo.title}, todoId=${todo.id}, hashCode=${todo.id.hashCode}, todoType=$todoType, isSpecialTodo=$isSpecialTodo, notifId=$notifId");

    if (_usesLocalPluginNotifications) {
      if (isAllDayTodo) {
        final todaySuffix =
            '@${AppTimeFormats.dateFormatter('yyyy-MM-dd').format(DateTime.now())}';
        _windowsTodoNotificationKeys.removeWhere(
          (key) => !key.contains('@pickup-v') && !key.endsWith(todaySuffix),
        );
      }

      if (isAllDayTodo || isSpecialTodo) {
        final dedupeKey = _windowsTodoNotificationKey(
          todo,
          isSpecialTodo: isSpecialTodo,
        );
        if (_windowsTodoNotificationKeys.contains(dedupeKey)) {
          //           debugPrint('⏭️ 跳过重复的桌面端全天待办通知: $dedupeKey');
          return true;
        }
        _windowsTodoNotificationKeys.add(dedupeKey);
      }

      await _plugin.show(
        id: todo.id.hashCode,
        title: '🔔 待办提醒: $displayTitle',
        body: '$timeStr\n$displayRemark',
        notificationDetails: _localPluginNotificationDetails,
      );
      return true;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': isSpecialTodo ? 'special_todo' : 'upcoming_todo',
        'todoTitle': displayTitle,
        'todoRemark': displayRemark,
        'timeStr': timeStr,
        'todoType': todoType,
        'notificationId': notifId,
        if (isSpecialTodo) 'bandTodoTitle': todo.title,
        if (isSpecialTodo) 'bandTodoRemark': todo.remark ?? '',
        // Android needs the originals for the expanded special-todo card:
        // HyperOS may render it from the notification's standard text fields
        // instead of the custom miui.focus payload.
        if (isSpecialTodo) 'islandTitle': todo.title,
        if (isSpecialTodo && todo.remark?.trim().isNotEmpty == true)
          'islandContent': todo.remark!.trim(),
        // Special todos can also originate from image analysis. Keep the
        // source data so Android can expose the corresponding actions.
        'imagePath': todo.imagePath,
        'originalText': todo.originalText,
      });
      return true;
      //       debugPrint(
      //           "✅ 通知发送成功: type=${isSpecialTodo ? 'special_todo' : 'upcoming_todo'}, title=${todo.title}, notifId=$notifId");
    } catch (e) {
      //       debugPrint("更新即将开始的待办通知失败: $e");
      return false;
    }
  }

  /// 倒数日当天 08:00 起触发实时活动通知（Android 静态图标 / macOS 灵动岛动画图标 / Windows 桌面通知）。
  static Future<bool> showCountdownLiveActivity(
    CountdownItem countdown, {
    DateTime? now,
  }) async {
    if (FocusDoNotDisturbService.isActive) return false;
    if (countdown.isDeleted || countdown.isCompleted) return false;
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) {
      return false;
    }
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) {
      return false;
    }
    if (!await AppSettingsStorage.isCountdownNotificationEnabled()) {
      return false;
    }

    final current = now ?? DateTime.now();
    final targetLocal = countdown.targetDate.toLocal();
    if (!AppTimeFormats.isSameDay(targetLocal, current)) {
      return false;
    }
    final eightAm = DateTime(current.year, current.month, current.day, 8, 0);
    if (current.isBefore(eightAm)) {
      return false;
    }

    final category = ItemSemanticsService.countdownCategoryForTitle(
      countdown.title,
    );
    final emoji = ItemSemanticsService.countdownCategoryEmoji(category);
    final label = ItemSemanticsService.countdownCategoryLabel(category);
    final dateStr = AppTimeFormats.date(targetLocal);
    if (await CountdownReminderPrefs.isDismissed(countdown.id, dateStr)) {
      return false;
    }
    final notifId = countdownLiveNotifId(countdown.id);

    if (_usesLocalPluginNotifications) {
      final todayKey = '${countdown.id}@$dateStr';
      final isFirstToday = _windowsCountdownNotificationKeys.add(todayKey);
      if (isFirstToday) {
        await _plugin.show(
          id: notifId,
          title: '$emoji $label · ${countdown.title}',
          body: '就在今天 · $dateStr',
          notificationDetails: _localPluginNotificationDetails,
        );
      }
      if (Platform.isMacOS) {
        final endOfDay = DateTime(
          current.year,
          current.month,
          current.day,
          23,
          59,
        );
        await MacPomodoroStatusBarService.showIslandReminder({
          'notifId': notifId,
          'triggerAtMs': current.millisecondsSinceEpoch,
          'startAtMs': AppTimeFormats.toServerTimestamp(endOfDay),
          'title': '$emoji ${countdown.title}',
          'text': '$label就在今天 · $dateStr',
          'type': 'countdown',
          'countdownCategory': category,
          'countdownId': countdown.id,
          'countdownTitle': countdown.title,
          'countdownDateStr': dateStr,
          'timeStr': '就在今天',
        });
      }
      return true;
    }

    try {
      final shown = await _channel.invokeMethod<bool>(
        'showOngoingNotification',
        {
          'type': 'countdown',
          'countdownTitle': countdown.title,
          'countdownCategory': category,
          'countdownDateStr': dateStr,
          'countdownId': countdown.id,
          'timeStr': '就在今天',
          'notificationId': notifId,
        },
      );
      if (shown == false) {
        await CountdownReminderPrefs.markDismissed(countdown.id, dateStr);
        return false;
      }
      return shown == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> updatePomodoroNotification({
    required int remainingSeconds,
    required String phase,
    String? todoTitle,
    int currentCycle = 1,
    int totalCycles = 4,
    List<String> tagNames = const [],
    String alertKey = '',
    String timerMode = 'countdown',
    int? timerAnchorMs,
    bool isPaused = false,
  }) async {
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isPomodoroNotificationEnabled()) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;

    final String countdownStr;
    if (remainingSeconds > 60) {
      countdownStr = '${(remainingSeconds / 60).ceil()} 分钟';
    } else {
      countdownStr = formatTimerMMSS(remainingSeconds);
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'pomodoro',
        'phase': phase,
        'countdown': countdownStr,
        'todoTitle': todoTitle ?? '',
        'currentCycle': currentCycle,
        'totalCycles': totalCycles,
        'tagNames': tagNames,
        'alertKey': alertKey,
        'timerMode': timerMode,
        'timerAnchorMs': timerAnchorMs ?? 0,
        'isPaused': isPaused,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<void> sendPomodoroEndAlert({
    required String alertKey,
    String? todoTitle,
    bool isBreak = false,
  }) async {
    if (!await AppSettingsStorage.isNormalNotificationEnabled()) return;
    if (!await AppSettingsStorage.isPomodoroEndNotificationEnabled()) return;
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) return;
    if (!_sentPomodoroEndAlertKeys.add(alertKey)) return;
    if (_sentPomodoroEndAlertKeys.length > 100) {
      _sentPomodoroEndAlertKeys.remove(_sentPomodoroEndAlertKeys.first);
    }
    await ensureInitialized();

    if (_usesLocalPluginNotifications) {
      final title = isBreak ? '☕ 休息结束' : '🍅 专注完成';
      final body = todoTitle?.isNotEmpty == true
          ? '任务 "$todoTitle" 阶段已结束'
          : (isBreak ? '准备开始下一轮专注' : '请休息一下吧');

      await _plugin.show(
        id: alertKey.hashCode,
        title: title,
        body: body,
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'pomodoro_end',
        'alertKey': alertKey,
        'todoTitle': todoTitle ?? '',
        'isBreak': isBreak,
      });
    } catch (e) {
      //       debugPrint('番茄钟结束提醒失败: $e');
    }
  }

  static Future<void> cancelNotification() async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      for (final id in const [12345, 12346, 12347, 12352, 12354, 12355]) {
        await _plugin.cancel(id: id);
      }
      return;
    }
    try {
      await _channel.invokeMethod('cancelNotification');
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  /// 取消特定 ID 的特殊待办通知
  /// [notifId] 是通知的 ID
  static Future<void> cancelSpecialTodoNotification(int notifId) async {
    if (notifId == 12345) {
      _lastTodoSummaryNotificationKey = 'cancelled';
    }
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      await _plugin.cancel(id: notifId);
      return;
    }
    try {
      await _channel.invokeMethod('cancelSpecialTodoNotification', {
        'notificationId': notifId,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<void> removePlanReminders(
    Set<String> ids, {
    required Future<void> Function() ensureCurrent,
  }) {
    final operation = _scheduleQueue.then<void>((_) async {
      await ensureCurrent();
      final existing = await getScheduledReminders(strict: true);
      final remaining =
          ScheduledReminderRegistry.withoutPlanBlocks(existing, ids)
              .where(
                (r) =>
                    ScheduledReminderRegistry.sourceOf(r) ==
                    ScheduledReminderSources.reminderSchedule,
              )
              .toList();
      await ensureCurrent();
      await _scheduleReminders(
        remaining,
        clearFirst: false,
        forceReschedule: true,
        replaceSource: ScheduledReminderSources.reminderSchedule,
        strictErrors: true,
        ensureCurrent: ensureCurrent,
      );
      await ensureCurrent();
    });
    _scheduleQueue = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }

  static Future<void> scheduleReminders(
    List<Map<String, dynamic>> reminders, {
    bool clearFirst = true,
    bool forceReschedule = false,
    String? replaceSource,
  }) {
    final operation = _scheduleQueue.then<void>(
      (_) => _scheduleReminders(
        reminders,
        clearFirst: clearFirst,
        forceReschedule: forceReschedule,
        replaceSource: replaceSource,
      ),
    );
    _scheduleQueue = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }

  static Future<void> _scheduleReminders(
    List<Map<String, dynamic>> reminders, {
    required bool clearFirst,
    required bool forceReschedule,
    required String? replaceSource,
    bool strictErrors = false,
    Future<void> Function()? ensureCurrent,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS && !_isDesktopSupported) {
      if (strictErrors) throw StateError('当前平台不支持系统提醒更新');
      return;
    }
    if (reminders.isEmpty && !clearFirst && replaceSource == null) return;
    await ensureInitialized();

    final existing = ScheduledReminderRegistry.retainActive(
      await getScheduledReminders(strict: strictErrors),
    );
    final normalEnabled =
        await AppSettingsStorage.isNormalNotificationEnabled();
    final incoming = normalEnabled
        ? await _filterScheduledReminders(reminders)
        : <Map<String, dynamic>>[];
    final activeIncoming = ScheduledReminderRegistry.retainActive(incoming);
    final merged = ScheduledReminderRegistry.merge(
      existing: existing,
      incoming: activeIncoming,
      replaceSource: replaceSource,
      replaceAll: clearFirst && replaceSource == null,
    );
    await ensureCurrent?.call();

    if (_usesLocalPluginNotifications) {
      final now = DateTime.now();
      final scheduledList = selectRemindersForLocalSchedule(
        merged
            .where(
              (reminder) =>
                  !FocusDoNotDisturbService.isActive ||
                  _isPomodoroReminder(reminder),
            )
            .toList(growable: false),
        now: now,
        maxCount: Platform.isIOS ? _iosMaxPendingNotifications : null,
      );
      final finalIds = scheduledList
          .map(ScheduledReminderRegistry.notifIdOf)
          .whereType<int>()
          .toSet();
      final oldIds = (await StorageService.getWindowsScheduledReminders())
          .map(ScheduledReminderRegistry.notifIdOf)
          .whereType<int>()
          .toSet();
      for (final id in oldIds.difference(finalIds)) {
        try {
          await ensureCurrent?.call();
          await _plugin.cancel(id: id);
        } catch (_) {
          if (strictErrors) rethrow;
          // Local plugin notification cancellation is best-effort.
        }
      }

      for (final reminder in scheduledList) {
        await ensureCurrent?.call();
        await _scheduleDesktopReminder(reminder, now: now);
      }

      await ensureCurrent?.call();
      await StorageService.saveWindowsScheduledReminders(merged);
      if (Platform.isMacOS) {
        await MacPomodoroStatusBarService.scheduleIslandReminders(
          scheduledList,
          clearFirst: true,
        );
      }
      return;
    }

    try {
      final payload = merged.map((r) {
        final imagePath = r['analysisImagePath']?.toString();
        return {
          'triggerAtMs': r['triggerAtMs'],
          if (r['startAtMs'] != null) 'startAtMs': r['startAtMs'],
          'title': r['title'] ?? '',
          'text': r['text'] ?? '',
          'notifId': r['notifId'],
          if (r['source'] != null) 'source': r['source'],
          if (r['type'] != null) 'type': r['type'],
          if (r['sessionUuid'] != null) 'sessionUuid': r['sessionUuid'],
          if (r['todoType'] != null) 'todoType': r['todoType'],
          if (r['courseName'] != null) 'courseName': r['courseName'],
          if (r['courseId'] != null) 'courseId': r['courseId'],
          if (r['courseStartMs'] != null) 'courseStartMs': r['courseStartMs'],
          if (r['courseEndMs'] != null) 'courseEndMs': r['courseEndMs'],
          if (r['room'] != null) 'room': r['room'],
          if (r['timeStr'] != null) 'timeStr': r['timeStr'],
          if (r['teacher'] != null) 'teacher': r['teacher'],
          if (r['originalText'] != null) 'originalText': r['originalText'],
          if (r['planBlockId'] != null) 'planBlockId': r['planBlockId'],
          if (r['fixedScheduleId'] != null)
            'fixedScheduleId': r['fixedScheduleId'],
          if (r['todoId'] != null) 'todoId': r['todoId'],
          if (r['countdownCategory'] != null)
            'countdownCategory': r['countdownCategory'],
          if (r['countdownId'] != null) 'countdownId': r['countdownId'],
          if (r['countdownTitle'] != null)
            'countdownTitle': r['countdownTitle'],
          if (r['countdownDateStr'] != null)
            'countdownDateStr': r['countdownDateStr'],
          if (r['habitGoalId'] != null) 'habitGoalId': r['habitGoalId'],
          if (r['financeRuleUuid'] != null)
            'financeRuleUuid': r['financeRuleUuid'],
          if (r['financePeriodKey'] != null)
            'financePeriodKey': r['financePeriodKey'],
          if (r['financeAutoGenerate'] != null)
            'financeAutoGenerate': r['financeAutoGenerate'],
          if (r['financeDueAtMs'] != null)
            'financeDueAtMs': r['financeDueAtMs'],
          if (imagePath != null && imagePath.isNotEmpty)
            'analysisImagePath': imagePath,
        };
      }).toList();

      await ensureCurrent?.call();
      await _channel.invokeMethod('scheduleReminders', {
        'remindersJson': jsonEncode(payload),
        // Native receives the complete aggregate, so it can rebuild only the
        // final registry state and cannot accidentally retain removed alarms.
        'clearFirst': true,
        'forceReschedule': forceReschedule,
      });
    } catch (_) {
      if (strictErrors) rethrow;
      // Native notification calls are best-effort.
    }
  }

  static Future<List<Map<String, dynamic>>> _filterScheduledReminders(
    Iterable<Map<String, dynamic>> reminders,
  ) => NotificationServiceShared.filterScheduledReminders(reminders);

  static bool _isPomodoroReminder(Map<String, dynamic> reminder) =>
      NotificationServiceShared.isPomodoroReminder(reminder);

  /// Local-plugin notifications (Windows, macOS, and iOS) are scheduled
  /// directly with the OS, so cancel non-Pomodoro alarms while DND is active
  /// and restore them afterwards. Android's alarm receiver applies the same
  /// check at fire time.
  static Future<void> reconcileScheduledRemindersForDoNotDisturb() async {
    if (!_usesLocalPluginNotifications) return;
    await ensureInitialized();

    final now = DateTime.now();
    final stored = ScheduledReminderRegistry.retainActive(
      await StorageService.getWindowsScheduledReminders(),
    );
    final visible = selectRemindersForLocalSchedule(
      FocusDoNotDisturbService.isActive
          ? stored.where(_isPomodoroReminder).toList(growable: false)
          : stored,
      now: now,
      maxCount: Platform.isIOS ? _iosMaxPendingNotifications : null,
    );
    final visibleIds = visible
        .map(ScheduledReminderRegistry.notifIdOf)
        .whereType<int>()
        .toSet();
    final storedIds = stored
        .map(ScheduledReminderRegistry.notifIdOf)
        .whereType<int>()
        .toSet();

    for (final id in storedIds.difference(visibleIds)) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }
    for (final reminder in visible) {
      await _scheduleDesktopReminder(reminder, now: now);
    }
    if (Platform.isMacOS) {
      await MacPomodoroStatusBarService.scheduleIslandReminders(
        visible,
        clearFirst: true,
      );
    }
  }

  /// Selects future reminders sorted ascending by `triggerAtMs` and optionally
  /// caps the total count (used on iOS to stay below the 64-pending limit).
  @visibleForTesting
  static List<Map<String, dynamic>> selectRemindersForLocalSchedule(
    List<Map<String, dynamic>> reminders, {
    required DateTime now,
    int? maxCount,
  }) {
    final nowMs = now.millisecondsSinceEpoch;
    final future = reminders
        .where((reminder) {
          final triggerAtMs = _readInt(reminder['triggerAtMs']);
          return triggerAtMs != null && triggerAtMs > nowMs;
        })
        .toList(growable: false);
    future.sort((a, b) {
      final aMs = _readInt(a['triggerAtMs']) ?? 0;
      final bMs = _readInt(b['triggerAtMs']) ?? 0;
      return aMs.compareTo(bMs);
    });
    if (maxCount == null) return future;
    if (maxCount <= 0) return const <Map<String, dynamic>>[];
    if (future.length <= maxCount) return future;
    return future.sublist(0, maxCount);
  }

  static Future<void> _scheduleDesktopReminder(
    Map<String, dynamic> reminder, {
    required DateTime now,
  }) async {
    final triggerAtMs = _readInt(reminder['triggerAtMs']);
    if (triggerAtMs == null) return;
    final triggerAt = DateTime.fromMillisecondsSinceEpoch(triggerAtMs);
    if (!triggerAt.isAfter(now)) return;

    try {
      await _plugin.zonedSchedule(
        id:
            ScheduledReminderRegistry.notifIdOf(reminder) ??
            triggerAtMs.hashCode,
        scheduledDate: tz.TZDateTime.from(triggerAt, tz.local),
        notificationDetails: _localPluginNotificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: reminder['title']?.toString() ?? '',
        body: reminder['text']?.toString() ?? '',
      );
    } catch (_) {
      // Local plugin notification scheduling is best-effort.
    }
  }

  static int? _readInt(dynamic value) => JsonValueParser.toNullableInt(value);

  static Future<List<Map<String, dynamic>>> getScheduledReminders({
    bool strict = false,
  }) async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) {
      return [];
    }

    if (_usesLocalPluginNotifications) {
      return await StorageService.getWindowsScheduledReminders();
    }

    try {
      final jsonStr = await _channel.invokeMethod<String>(
        'getScheduledReminders',
      );
      if (jsonStr == null || jsonStr.isEmpty) return [];

      final List<dynamic> list = jsonDecode(jsonStr);
      return list.map((item) => Map<String, dynamic>.from(item)).toList();
    } catch (e) {
      if (strict) rethrow;
      //       debugPrint('Error getting scheduled reminders: $e');
      return [];
    }
  }

  static Future<void> cancelReminder(int notifId) async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;

    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      await _plugin.cancel(id: notifId);
      final current = await StorageService.getWindowsScheduledReminders();
      current.removeWhere((r) => r['notifId'] == notifId);
      await StorageService.saveWindowsScheduledReminders(current);
      return;
    }

    try {
      await _channel.invokeMethod('cancelReminder', {'notifId': notifId});
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<List<String>> getPendingCompletedCountdowns() async {
    if (!Platform.isAndroid) return const <String>[];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getPendingCompletedCountdowns',
      );
      if (raw == null || raw.isEmpty) return const <String>[];
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <String>[];
    }
  }

  static Future<void> acknowledgeCompletedCountdowns(List<String> ids) async {
    if (ids.isEmpty || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('acknowledgeCompletedCountdowns', {
        'ids': ids,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<void> markCountdownDismissed({
    required String countdownId,
    required String dateStr,
    int? notifId,
  }) async {
    await CountdownReminderPrefs.markDismissed(countdownId, dateStr);
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    final resolvedNotifId = notifId ?? countdownLiveNotifId(countdownId);
    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      await _plugin.cancel(id: resolvedNotifId);
      return;
    }
    try {
      await _channel.invokeMethod('markCountdownDismissed', {
        'countdownId': countdownId,
        'dateStr': dateStr,
        'notificationId': resolvedNotifId,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<void> clearCountdownReminderState(
    String countdownId, {
    int? notifId,
  }) async {
    await CountdownReminderPrefs.clearForCountdown(countdownId);
    final prefix = '${countdownId.trim()}@';
    _windowsCountdownNotificationKeys.removeWhere((k) => k.startsWith(prefix));
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    final resolvedNotifId = notifId ?? countdownLiveNotifId(countdownId);
    await cancelSpecialTodoNotification(resolvedNotifId);
    if (_usesLocalPluginNotifications) return;
    try {
      await _channel.invokeMethod('clearCountdownReminderState', {
        'countdownId': countdownId,
        'notificationId': resolvedNotifId,
      });
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  static Future<bool> checkExactAlarmPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('checkExactAlarmPermission') ??
          true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openExactAlarmSettings');
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  // ==========================================
  // 📸 图片识别事项通知
  // ==========================================

  // ignore: constant_identifier_names
  static const int NOTIF_ID_TODO_RECOGNIZE = 9001;

  /// 显示图片识别进度通知（实时通知）
  /// [currentAttempt] 当前尝试次数（从1开始）
  /// [maxAttempts] 最大尝试次数
  /// [status] 当前状态描述
  static Future<void> showTodoRecognizeProgress({
    required int currentAttempt,
    required int maxAttempts,
    required String status,
  }) async {
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isTodoRecognizeNotificationEnabled()) return;
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    await ensureInitialized();

    final title = '🔍 图片识别事项中...';
    final body = '第$currentAttempt/$maxAttempts次尝试 | $status';

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: NOTIF_ID_TODO_RECOGNIZE,
        title: title,
        body: body,
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      final progress = maxAttempts > 0
          ? (currentAttempt * 100) ~/ maxAttempts
          : 0;
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'todo_recognize_progress',
        'currentAttempt': currentAttempt,
        'maxAttempts': maxAttempts,
        'status': status,
        'notificationId': NOTIF_ID_TODO_RECOGNIZE,
        'progress': progress,
      });
    } catch (e) {
      //       debugPrint("更新图片识别进度通知失败: $e");
    }
  }

  /// 显示图片识别成功通知（实时通知，点击进入确认页面）
  /// [todoCount] 识别到的事项数量（参数名为旧接口兼容保留）
  static Future<void> showTodoRecognizeSuccess({required int todoCount}) async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    // 先撤掉 ongoing 进度通知，再发送可点击的普通结果通知；否则系统/小岛
    // 会继续把上一条“识别中”当作活动任务保留在顶部。
    await cancelTodoRecognizeNotification();
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isTodoRecognizeNotificationEnabled()) return;
    await ensureInitialized();

    final title = '✅ 图片识别完成';
    final body = '发现$todoCount个事项，点击确认类型和详情';

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: NOTIF_ID_TODO_RECOGNIZE,
        title: title,
        body: body,
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'todo_recognize_success',
        'todoCount': todoCount,
        'notificationId': NOTIF_ID_TODO_RECOGNIZE,
      });
    } catch (e) {
      //       debugPrint("发送图片识别成功通知失败: $e");
    }
  }

  /// 显示图片识别失败通知（实时通知）
  /// [errorMsg] 错误信息
  static Future<void> showTodoRecognizeFailed({
    required String errorMsg,
  }) async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    await cancelTodoRecognizeNotification();
    if (FocusDoNotDisturbService.isActive) return;
    if (!await AppSettingsStorage.isLiveActivityNotificationEnabled()) return;
    if (!await AppSettingsStorage.isTodoRecognizeNotificationEnabled()) return;
    await ensureInitialized();

    final title = '❌ 图片识别失败';
    final body = AppTextUtils.truncate(errorMsg, 50, ellipsis: '...');

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: NOTIF_ID_TODO_RECOGNIZE,
        title: title,
        body: body,
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'todo_recognize_failed',
        'errorMsg': errorMsg,
        'notificationId': NOTIF_ID_TODO_RECOGNIZE,
      });
    } catch (e) {
      //       debugPrint("发送图片识别失败通知失败: $e");
    }
  }

  /// 取消图片识别相关通知
  static Future<void> cancelTodoRecognizeNotification() async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;

    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      await _plugin.cancel(id: NOTIF_ID_TODO_RECOGNIZE);
      return;
    }

    try {
      await _channel.invokeMethod('cancelTodoRecognizeNotification');
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  /// 🚀 显示版本更新实时通知
  static Future<void> showUpdateNotification({
    required String versionName,
    required String updateTitle,
    required String updateContent,
  }) async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;
    if (FocusDoNotDisturbService.isActive) return;
    // GitHub、服务器和 WebSocket 可能用不同标题/文案报告同一版本；
    // 以版本号去重，避免同一个更新连续弹出多条通知。
    final notificationKey = versionName;
    if (!_shownUpdateNotificationKeys.add(notificationKey)) return;
    await ensureInitialized();

    if (_usesLocalPluginNotifications) {
      await _plugin.show(
        id: 12354,
        title: '🚀 $updateTitle',
        body: '$versionName: $updateContent',
        notificationDetails: _localPluginNotificationDetails,
      );
      return;
    }

    try {
      await _channel.invokeMethod('showOngoingNotification', {
        'type': 'update_found',
        'versionName': versionName,
        'title': updateTitle,
        'content': updateContent,
      });
    } catch (e) {
      //       debugPrint("发送版本更新通知失败: $e");
    }
  }

  /// 取消版本更新通知
  static Future<void> cancelUpdateNotification() async {
    if (!Platform.isAndroid && !_usesLocalPluginNotifications) return;

    if (_usesLocalPluginNotifications) {
      await ensureInitialized();
      await _plugin.cancel(id: 12354);
      return;
    }

    try {
      await _channel.invokeMethod(
        'cancelNotification',
      ); // cancelNotification 会清除 UPDATE_NOTIFICATION_ID
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }

  /// 取消测验进度通知
  static Future<void> cancelQuizNotification() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await cancelSpecialTodoNotification(12355);
    } catch (_) {
      // Native notification calls are best-effort.
    }
  }
}

/// 包装 StreamSubscription，cancel 时自动递减 NotificationService 的 listener 计数。
class _TrackedSubscription<T> implements StreamSubscription<T> {
  final StreamSubscription<T> _inner;
  final String _method;

  _TrackedSubscription(this._inner, this._method);

  @override
  Future<void> cancel() {
    NotificationService._listenerCounts[_method] =
        (NotificationService._listenerCounts[_method] ?? 1) - 1;
    if ((NotificationService._listenerCounts[_method] ?? 0) <= 0) {
      NotificationService._listenerCounts.remove(_method);
    }
    return _inner.cancel();
  }

  @override
  bool get isPaused => _inner.isPaused;

  @override
  void pause([Future<void>? resumeSignal]) => _inner.pause(resumeSignal);

  @override
  void resume() => _inner.resume();

  @override
  Future<E> asFuture<E>([E? futureValue]) => _inner.asFuture(futureValue);

  @override
  void onDone(void Function()? handleDone) => _inner.onDone(handleDone);

  @override
  void onError(Function? handleError) => _inner.onError(handleError);

  @override
  void onData(void Function(T data)? handleData) => _inner.onData(handleData);
}
