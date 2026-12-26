import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../storage_service.dart';
import '../utils/calendar_date_math.dart';
import 'ongoing_activity_service.dart';
import 'pomodoro_service.dart';
import 'pomodoro_sync_service.dart';
import 'scheduled_reminder_registry.dart';

/// macOS 状态栏番茄钟操作事件
enum MacPomodoroAction { togglePause, stopFocus }

enum MacIslandReminderActionType { acknowledged, snoozed }

enum MacIslandCommandType { openEntity, startFocus, completeTodo, aiRecognize }

class MacIslandCommand {
  const MacIslandCommand({
    required this.type,
    required this.entityKind,
    required this.entityId,
  });

  final MacIslandCommandType type;
  final String entityKind;
  final String entityId;
}

class MacIslandReminderAction {
  const MacIslandReminderAction({
    required this.type,
    required this.reminder,
    this.snoozeMinutes = 10,
  });

  final MacIslandReminderActionType type;
  final Map<String, dynamic> reminder;
  final int snoozeMinutes;
}

class MacPomodoroStatusBarService {
  static const MethodChannel _channel = MethodChannel(
    'countdown_todo/macos_status_bar',
  );

  static StreamSubscription<PomodoroRunState?>? _localSub;
  static StreamSubscription<CrossDevicePomodoroState>? _remoteSub;
  static bool _initialized = false;
  static PomodoroRunState? _lastLocalActiveState;
  static Map<String, dynamic>? _lastRemotePayload;
  static final Map<int, Timer> _reminderTimers = {};
  static Timer? _activityTimer;
  static bool _activitySyncInProgress = false;
  static bool _activitySyncPending = false;
  static int _activitySyncGeneration = 0;
  static bool _activityRestoreDeferred = false;
  static Timer? _activityRestoreFallbackTimer;
  static Timer? _activityDataRefreshFallbackTimer;
  static Timer? _overviewSyncTimer;
  static bool _overviewWasRequested = false;
  static Future<void> _pomodoroStatusTail = Future<void>.value();
  static int _pomodoroStatusGeneration = 0;
  static Future<void> _remoteEventTail = Future<void>.value();
  static int _statusLifecycleGeneration = 0;
  static const Duration _restoreGracePeriod = Duration(minutes: 2);
  static const Duration _activityRestoreFallbackDelay = Duration(seconds: 12);
  static const Duration _activityDataRefreshFallbackDelay = Duration(
    seconds: 6,
  );

  /// Native status updates must be delivered in the same order as the
  /// corresponding local/remote events. MethodChannel calls are asynchronous;
  /// without a queue, an older update can finish after a newer clear/update.
  static Future<void> _enqueuePomodoroStatus(
    Future<void> Function(int generation) operation,
  ) async {
    final generation = ++_pomodoroStatusGeneration;
    final next = _pomodoroStatusTail.then((_) => operation(generation));
    _pomodoroStatusTail = _swallowPomodoroStatusError(next);
    try {
      await next;
    } catch (error, stackTrace) {
      debugPrint(
        '[MacPomodoroStatusBar] native status update failed: '
        '$error\n$stackTrace',
      );
    }
  }

  static Future<void> _swallowPomodoroStatusError(Future<void> future) async {
    try {
      await future;
    } catch (_) {
      // The foreground operation logs the error; keep the queue usable.
    }
  }

  static bool _isPomodoroStatusCurrent(int generation) =>
      generation == _pomodoroStatusGeneration;

  /// 状态栏操作事件流（暂停/继续/结束）
  static final StreamController<MacPomodoroAction> _actionController =
      StreamController<MacPomodoroAction>.broadcast();
  static Stream<MacPomodoroAction> get onAction => _actionController.stream;

  static final StreamController<MacIslandReminderAction>
  _reminderActionController =
      StreamController<MacIslandReminderAction>.broadcast();
  static Stream<MacIslandReminderAction> get onReminderAction =>
      _reminderActionController.stream;

  static final StreamController<MacIslandCommand> _commandController =
      StreamController<MacIslandCommand>.broadcast();
  static Stream<MacIslandCommand> get onCommand => _commandController.stream;

  static const String _macLiveActivitiesPrefKey =
      'macos_live_activities_enabled';
  static const String _macLiveActivitiesAutoSwitchPrefKey =
      'macos_live_activities_auto_switch_with_island';

  @visibleForTesting
  static bool isAnyLiveSurfaceEnabled(SharedPreferences prefs) {
    final islandEnabled =
        prefs.getBool('macos_island_enabled') ??
        prefs.getBool('macos_status_bar_enabled') ??
        true;
    final liveActivitiesEnabled =
        prefs.getBool(_macLiveActivitiesPrefKey) ?? false;
    final autoSwitchWithIsland =
        prefs.getBool(_macLiveActivitiesAutoSwitchPrefKey) ?? false;
    return islandEnabled || liveActivitiesEnabled || autoSwitchWithIsland;
  }

  static Future<void> init({bool deferOngoingActivityRestore = false}) async {
    if (!Platform.isMacOS) return;
    if (_initialized) return;
    _initialized = true;
    final initGeneration = ++_activitySyncGeneration;
    ++_statusLifecycleGeneration;
    _activityRestoreDeferred = deferOngoingActivityRestore;
    if (deferOngoingActivityRestore) {
      _scheduleActivityRestoreFallback();
    }
    debugPrint('[MacPomodoroStatusBar] init() called');

    // 设置 MethodCallHandler 接收 Swift 端消息
    _channel.setMethodCallHandler(_handleMethodCall);

    // 监听本地专注状态
    try {
      final prefs = await SharedPreferences.getInstance();
      final anyLiveSurfaceEnabled = isAnyLiveSurfaceEnabled(prefs);
      if (_isActivitySyncCurrent(initGeneration)) {
        PomodoroSyncService.instance.setKeepConnectedInBackground(
          anyLiveSurfaceEnabled,
        );
      }
    } catch (e) {
      debugPrint('[MacPomodoroStatusBar] keep-alive config error: $e');
    }

    try {
      final runState = await PomodoroService.loadRunState();
      debugPrint('[MacPomodoroStatusBar] loadRunState: ${runState?.phase}');
      if (_isActiveLocalState(runState)) {
        _lastLocalActiveState = runState;
        unawaited(_sendLocalState(runState!));
      }
    } catch (e) {
      debugPrint('[MacPomodoroStatusBar] init error: $e');
    }

    // init() is asynchronous and the owning page can be disposed while the
    // persisted run state is loading. Do not attach subscriptions after that
    // disposal (or after a newer init cycle has started).
    if (!_isActivitySyncCurrent(initGeneration)) return;

    _localSub = PomodoroService.onRunStateChanged.listen((state) {
      debugPrint('[MacPomodoroStatusBar] onRunStateChanged: ${state?.phase}');
      if (state == null) {
        _lastLocalActiveState = null;
        _clearNative();
      } else if (_isActiveLocalState(state)) {
        _lastLocalActiveState = state;
        unawaited(_sendLocalState(state));
      } else {
        _lastLocalActiveState = null;
        _clearNative();
      }
    });

    // 监听远端专注状态
    _remoteSub = PomodoroSyncService.instance.onStateChanged.listen(
      _queueRemoteEvent,
    );

    StorageService.scopedDataRefreshNotifier.addListener(_handleDataRefresh);
    if (!deferOngoingActivityRestore &&
        _isActivitySyncCurrent(initGeneration)) {
      await syncOngoingActivity();
    }
  }

  /// 处理 Swift 端发来的消息
  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'togglePomodoroPause':
        _actionController.add(MacPomodoroAction.togglePause);
      case 'stopPomodoroFocus':
        _actionController.add(MacPomodoroAction.stopFocus);
      case 'acknowledgeIslandReminder':
        final reminder = _methodArguments(call.arguments);
        _reminderActionController.add(
          MacIslandReminderAction(
            type: MacIslandReminderActionType.acknowledged,
            reminder: reminder,
          ),
        );
      case 'snoozeIslandReminder':
        final args = _methodArguments(call.arguments);
        final reminder = args['reminder'] is Map
            ? Map<String, dynamic>.from(args['reminder'] as Map)
            : args;
        final minutes = (args['minutes'] as num?)?.toInt() ?? 10;
        _reminderActionController.add(
          MacIslandReminderAction(
            type: MacIslandReminderActionType.snoozed,
            reminder: reminder,
            snoozeMinutes: minutes,
          ),
        );
      case 'openIslandEntity':
        _emitCommand(MacIslandCommandType.openEntity, call.arguments);
      case 'startIslandActivityFocus':
        _emitCommand(MacIslandCommandType.startFocus, call.arguments);
      case 'completeIslandTodo':
        _emitCommand(MacIslandCommandType.completeTodo, call.arguments);
      case 'startIslandAiRecognition':
        final command = await buildAiRecognitionCommand(call.arguments);
        if (command != null) {
          _commandController.add(command);
        }
      case 'requestIslandOverview':
        unawaited(syncIslandOverview());
      case 'syncFocusAfterWake':
        unawaited(PomodoroSyncService.instance.reconnectAfterWake());
        unawaited(syncCurrentStatus());
      case 'syncFocusPeriodically':
        unawaited(
          PomodoroSyncService.instance.ensureConnectedAfterPeriodicWake(),
        );
    }
  }

  /// Parses Swift-side `startIslandAiRecognition` arguments and loads plain text
  /// file contents when a non-image document path is supplied.
  @visibleForTesting
  static Future<MacIslandCommand?> buildAiRecognitionCommand(
    dynamic arguments,
  ) async {
    final args = _methodArguments(arguments);
    final path = (args['path']?.toString() ?? '').trim();
    final text = (args['text']?.toString() ?? '').trim();
    final isImage = args['isImage'] == true;

    if (isImage) {
      if (path.isEmpty) return null;
      return MacIslandCommand(
        type: MacIslandCommandType.aiRecognize,
        entityKind: 'image',
        entityId: path,
      );
    }

    if (text.isNotEmpty) {
      return MacIslandCommand(
        type: MacIslandCommandType.aiRecognize,
        entityKind: 'text',
        entityId: text,
      );
    }

    if (path.isEmpty) return null;

    final dot = path.lastIndexOf('.');
    final ext = dot == -1 ? '' : path.substring(dot + 1).toLowerCase();
    const imageExtensions = {
      'png',
      'jpg',
      'jpeg',
      'webp',
      'gif',
      'heic',
      'tiff',
      'bmp',
      'svg',
      'ico',
    };
    if (imageExtensions.contains(ext)) {
      return MacIslandCommand(
        type: MacIslandCommandType.aiRecognize,
        entityKind: 'image',
        entityId: path,
      );
    }

    const plainTextExtensions = {
      'txt',
      'md',
      'markdown',
      'csv',
      'json',
      'log',
      'yaml',
      'yml',
      'xml',
      'html',
      'htm',
    };
    if (plainTextExtensions.contains(ext)) {
      try {
        final raw = await File(path).readAsString();
        final trimmed = raw.trim();
        if (trimmed.isNotEmpty) {
          final clamped = trimmed.length > 15000
              ? trimmed.substring(0, 15000)
              : trimmed;
          return MacIslandCommand(
            type: MacIslandCommandType.aiRecognize,
            entityKind: 'text',
            entityId: clamped,
          );
        }
      } catch (_) {}
    }

    return MacIslandCommand(
      type: MacIslandCommandType.aiRecognize,
      entityKind: 'file',
      entityId: path,
    );
  }

  static void _emitCommand(MacIslandCommandType type, dynamic arguments) {
    final args = _methodArguments(arguments);
    final entityKind = args['kind']?.toString() ?? '';
    final entityId = args['id']?.toString() ?? '';
    if (entityKind.isEmpty || entityId.isEmpty) return;
    _commandController.add(
      MacIslandCommand(type: type, entityKind: entityKind, entityId: entityId),
    );
  }

  static Map<String, dynamic> _methodArguments(dynamic arguments) {
    if (arguments is Map) {
      return Map<String, dynamic>.from(arguments);
    }
    return <String, dynamic>{};
  }

  /// 用户首次展开灵动岛后按需读取今日统计，避免把额外查询放入冷启动路径。
  static Future<void> syncIslandOverview() async {
    if (!Platform.isMacOS || !_initialized) return;
    _overviewWasRequested = true;
    var countdowns = <CountdownItem>[];
    var todayRecords = <PomodoroRecord>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      final username = prefs.getString(StorageService.keyCurrentUser) ?? '';
      if (username.trim().isNotEmpty) {
        countdowns = await StorageService.getCountdowns(username);
      }
    } catch (e) {
      debugPrint('[MacIsland] countdown overview load failed: $e');
    }
    try {
      todayRecords = await PomodoroService.getTodayRecords();
    } catch (e) {
      debugPrint('[MacIsland] focus overview load failed: $e');
    }
    final payload = buildIslandOverviewPayload(
      countdowns: countdowns,
      todayRecords: todayRecords,
      localState: _lastLocalActiveState,
      remotePayload: _lastRemotePayload,
    );
    try {
      await _channel.invokeMethod('updateIslandOverview', payload);
    } catch (e) {
      debugPrint('[MacIsland] overview native update failed: $e');
    }
  }

  static void _scheduleIslandOverviewSync() {
    // 用户尚未展开过概览时保持懒加载，避免恢复冷启动额外查询。
    if (!_overviewWasRequested) return;
    _overviewSyncTimer?.cancel();
    _overviewSyncTimer = Timer(
      const Duration(milliseconds: 800),
      () => unawaited(syncIslandOverview()),
    );
  }

  @visibleForTesting
  static Map<String, dynamic> buildIslandOverviewPayload({
    required List<CountdownItem> countdowns,
    required List<PomodoroRecord> todayRecords,
    PomodoroRunState? localState,
    Map<String, dynamic>? remotePayload,
    DateTime? now,
  }) {
    final localNow = (now ?? DateTime.now()).toLocal();
    final today = CalendarDateMath.dateOnly(localNow);
    final activeCountdowns = countdowns.where((countdown) {
      if (countdown.isDeleted || countdown.isCompleted) return false;
      final target = countdown.targetDate.toLocal();
      final targetDay = CalendarDateMath.dateOnly(target);
      return !targetDay.isBefore(today);
    }).toList()..sort((a, b) => a.targetDate.compareTo(b.targetDate));

    final records = todayRecords.where((record) => !record.isDeleted).toList();
    final recordedSessionIds = records.map((record) => record.uuid).toSet();
    final totalSeconds = records.fold<int>(
      0,
      (total, record) => total + record.effectiveDuration,
    );

    var activePhase = '';
    var activeSessionId = '';
    var activeStartMs = 0;
    if (localState != null) {
      activePhase = localState.phase.name;
      activeSessionId = localState.sessionUuid;
      activeStartMs = localState.sessionStartMs;
    } else if (remotePayload != null) {
      activePhase = remotePayload['phase']?.toString() ?? '';
      activeSessionId = remotePayload['sessionUuid']?.toString() ?? '';
      activeStartMs = (remotePayload['sessionStartMs'] as num?)?.toInt() ?? 0;
    }
    final activeStart = activeStartMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(activeStartMs).toLocal()
        : null;
    final includeCurrentFocus =
        activePhase == PomodoroPhase.focusing.name &&
        activeStart != null &&
        AppTimeFormats.isSameDay(activeStart, localNow) &&
        !recordedSessionIds.contains(activeSessionId);

    final nearest = activeCountdowns.isEmpty ? null : activeCountdowns.first;
    final nearestTarget = nearest?.targetDate.toLocal();
    final nearestDay = nearestTarget == null
        ? null
        : CalendarDateMath.dateOnly(nearestTarget);
    return <String, dynamic>{
      'todayFocusBaseSeconds': totalSeconds,
      'todayFocusBaseCount': records.length,
      'includeCurrentFocus': includeCurrentFocus,
      'countdownId': nearest?.id ?? '',
      'countdownTitle': nearest?.title ?? '',
      'countdownTargetMs': nearest?.targetDate.millisecondsSinceEpoch ?? 0,
      'countdownDays': nearestDay == null
          ? -1
          : CalendarDateMath.daysBetween(today, nearestDay),
    };
  }

  /// 为应用运行期间注册灵动岛提醒；系统通知仍由 NotificationService 负责。
  static Future<void> scheduleIslandReminders(
    List<Map<String, dynamic>> reminders, {
    bool clearFirst = true,
    bool restoring = false,
  }) async {
    if (!Platform.isMacOS) return;
    final prefs = await SharedPreferences.getInstance();
    final islandEnabled =
        prefs.getBool('macos_island_enabled') ??
        prefs.getBool('macos_status_bar_enabled') ??
        true;
    final remindersEnabled =
        prefs.getBool('macos_island_reminders_enabled') ?? true;
    final liveActivitiesEnabled =
        prefs.getBool(_macLiveActivitiesPrefKey) ?? false;
    final autoSwitchWithIsland =
        prefs.getBool(_macLiveActivitiesAutoSwitchPrefKey) ?? false;
    if (!((islandEnabled && remindersEnabled) ||
        liveActivitiesEnabled ||
        autoSwitchWithIsland)) {
      if (clearFirst) clearIslandReminders();
      return;
    }

    if (clearFirst) {
      for (final timer in _reminderTimers.values) {
        timer.cancel();
      }
      _reminderTimers.clear();
      // 重建未来定时器时保留已经展开或已确认的提醒，避免数据刷新造成重复弹出。
      if (reminders.isEmpty) {
        await _channel.invokeMethod('clearIslandReminders');
      }
    }

    final now = DateTime.now();
    for (final source in reminders) {
      final reminder = Map<String, dynamic>.from(source);
      final notifId = ScheduledReminderRegistry.notifIdOf(reminder);
      final triggerAtMs = ScheduledReminderRegistry.timestampMilliseconds(
        reminder['triggerAtMs'],
      );
      if (notifId == null || triggerAtMs == null) continue;

      _reminderTimers.remove(notifId)?.cancel();
      final triggerAt = DateTime.fromMillisecondsSinceEpoch(triggerAtMs);
      final delay = triggerAt.difference(now);
      if (delay.isNegative) {
        if (!_shouldDeliverLateReminder(
          reminder,
          now: now,
          triggerAt: triggerAt,
          restoring: restoring,
        )) {
          continue;
        }
        await _showIslandReminder(reminder);
        continue;
      }

      _reminderTimers[notifId] = Timer(delay, () {
        _reminderTimers.remove(notifId);
        final firedAt = DateTime.now();
        if (!_shouldDeliverLateReminder(
          reminder,
          now: firedAt,
          triggerAt: triggerAt,
          restoring: true,
        )) {
          return;
        }
        _showIslandReminder(reminder);
      });
    }
  }

  static bool _shouldDeliverLateReminder(
    Map<String, dynamic> reminder, {
    required DateTime now,
    required DateTime triggerAt,
    required bool restoring,
  }) {
    final startAtMs =
        (reminder['startAtMs'] as num?)?.toInt() ??
        (reminder['courseStartMs'] as num?)?.toInt();
    if (startAtMs != null) {
      final startAt = DateTime.fromMillisecondsSinceEpoch(startAtMs);
      return now.isBefore(startAt);
    }
    return restoring && now.difference(triggerAt) <= _restoreGracePeriod;
  }

  static Future<void> showIslandReminder(Map<String, dynamic> reminder) =>
      _showIslandReminder(reminder);

  static Future<void> _showIslandReminder(Map<String, dynamic> reminder) async {
    try {
      await _channel.invokeMethod('showIslandReminder', reminder);
    } catch (e) {
      debugPrint('[MacIsland] show reminder failed: $e');
    }
  }

  static void clearIslandReminders() {
    for (final timer in _reminderTimers.values) {
      timer.cancel();
    }
    _reminderTimers.clear();
    _channel.invokeMethod('clearIslandReminders');
  }

  static Future<void> showTestReminder() async {
    if (!Platform.isMacOS) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _showIslandReminder({
      'notifId': 39999,
      'triggerAtMs': now,
      'title': '灵动岛提醒测试',
      'text': '位置和内容显示正常，点击“好的”即可关闭',
      'type': 'upcoming_todo',
    });
  }

  static Future<void> _sendLocalState(PomodoroRunState state) {
    _lastRemotePayload = null;
    final payload = <String, dynamic>{
      'phase': state.phase.name,
      'targetEndMs': state.targetEndMs,
      'sessionStartMs': state.sessionStartMs,
      'mode': state.mode.name,
      'isPaused': state.isPaused,
      'pausedAtMs': state.pausedAtMs,
      'accumulatedMs': state.accumulatedMs,
      'pauseStartMs': state.pauseStartMs,
      'currentCycle': state.currentCycle,
      'totalCycles': state.totalCycles,
      'plannedFocusSeconds': state.phase == PomodoroPhase.breaking
          ? state.breakSeconds
          : state.plannedFocusSeconds,
      'tagNames': state.tagNames,
      'note': state.note ?? '',
      'todoId': state.todoUuid ?? '',
      'planBlockId': state.planBlockId ?? '',
      'sourceDeviceName': '本机',
      'todoTitle': state.todoTitle ?? '',
      'isRemote': false,
    };
    return _enqueuePomodoroStatus((generation) async {
      final prefs = await SharedPreferences.getInstance();
      final enabled = isAnyLiveSurfaceEnabled(prefs);
      if (!enabled || !_isPomodoroStatusCurrent(generation)) return;
      debugPrint(
        '[MacPomodoroStatusBar] _sendLocalState: phase=${state.phase}, targetEndMs=${state.targetEndMs}',
      );
      await _channel.invokeMethod('updatePomodoroStatus', payload);
      if (_isPomodoroStatusCurrent(generation)) {
        _scheduleIslandOverviewSync();
      }
    });
  }

  static bool _isActiveLocalState(PomodoroRunState? state) {
    return isUsableLocalState(state);
  }

  @visibleForTesting
  static bool isUsableLocalState(PomodoroRunState? state, {int? nowMs}) {
    if (state == null ||
        (state.phase != PomodoroPhase.focusing &&
            state.phase != PomodoroPhase.breaking)) {
      return false;
    }
    if (state.isPaused || state.mode == TimerMode.countUp) return true;
    return state.targetEndMs > (nowMs ?? DateTime.now().millisecondsSinceEpoch);
  }

  /// 本机专注优先于 WebSocket 状态，且忽略服务端回推的本机专注事件。
  static Future<void> _handleRemoteActiveState(
    CrossDevicePomodoroState remote, {
    required int lifecycleGeneration,
  }) async {
    if (!_isStatusLifecycleCurrent(lifecycleGeneration)) return;
    final cached = _lastLocalActiveState;
    if (_isActiveLocalState(cached)) {
      debugPrint(
        '[MacIsland] keep local focus over ${remote.action}: ${cached!.sessionUuid}',
      );
      await _sendLocalState(cached);
      return;
    }

    final local = await PomodoroService.loadRunState();
    if (!_isStatusLifecycleCurrent(lifecycleGeneration)) return;
    if (_isActiveLocalState(local)) {
      _lastLocalActiveState = local;
      debugPrint(
        '[MacIsland] restore local focus over ${remote.action}: ${local!.sessionUuid}',
      );
      await _sendLocalState(local);
      return;
    }

    if (PomodoroSyncService.instance.isFromCurrentDevice(remote.sourceDevice)) {
      debugPrint(
        '[MacIsland] ignore local WebSocket echo: ${remote.action}, source=${remote.sourceDevice}',
      );
      return;
    }

    _sendRemoteState(remote);
  }

  static void _queueRemoteEvent(CrossDevicePomodoroState remote) {
    final lifecycleGeneration = _statusLifecycleGeneration;
    final next = _remoteEventTail.then(
      (_) => _processRemoteEvent(remote, lifecycleGeneration),
    );
    _remoteEventTail = _swallowRemoteEventError(next);
    unawaited(next);
  }

  static Future<void> _processRemoteEvent(
    CrossDevicePomodoroState remote,
    int lifecycleGeneration,
  ) async {
    if (!_isStatusLifecycleCurrent(lifecycleGeneration)) return;
    switch (remote.action) {
      case 'START':
      case 'SYNC_FOCUS':
      case 'RECONNECT_SYNC':
      case 'SWITCH':
      case 'PAUSE':
      case 'RESUME':
        await _handleRemoteActiveState(
          remote,
          lifecycleGeneration: lifecycleGeneration,
        );
      case 'STOP':
      case 'INTERRUPT':
      case 'FINISH':
      case 'SYNC_RESET':
      case 'CLEAR_FOCUS':
      case 'FOCUS_DISCONNECTED':
        _checkAndClearIfNoLocal();
    }
  }

  static Future<void> _swallowRemoteEventError(Future<void> future) async {
    try {
      await future;
    } catch (error, stackTrace) {
      debugPrint(
        '[MacPomodoroStatusBar] remote event failed: '
        '$error\n$stackTrace',
      );
    }
  }

  static bool _isStatusLifecycleCurrent(int generation) =>
      _initialized && generation == _statusLifecycleGeneration;

  static void _sendRemoteState(CrossDevicePomodoroState remote) {
    final payload = mergeRemotePayload(remote, _lastRemotePayload);
    if (payload == null) return;
    _lastRemotePayload = payload;
    unawaited(_sendRemotePayload(payload));
  }

  static Future<void> _sendRemotePayload(Map<String, dynamic> payload) {
    final snapshot = Map<String, dynamic>.from(payload);
    return _enqueuePomodoroStatus((generation) async {
      final prefs = await SharedPreferences.getInstance();
      final enabled = isAnyLiveSurfaceEnabled(prefs);
      if (!enabled || !_isPomodoroStatusCurrent(generation)) return;
      await _channel.invokeMethod('updatePomodoroStatus', snapshot);
      if (_isPomodoroStatusCurrent(generation)) {
        _scheduleIslandOverviewSync();
      }
    });
  }

  @visibleForTesting
  static Map<String, dynamic>? mergeRemotePayload(
    CrossDevicePomodoroState remote,
    Map<String, dynamic>? previous, {
    int? nowMs,
  }) {
    final isIncremental =
        remote.action == 'SWITCH' ||
        remote.action == 'PAUSE' ||
        remote.action == 'RESUME';
    if (isIncremental && previous == null) return null;
    final previousSession = previous?['sessionUuid']?.toString();
    final requiresSameSession =
        remote.action == 'PAUSE' || remote.action == 'RESUME';
    if (requiresSameSession &&
        remote.sessionUuid != null &&
        previousSession != null &&
        remote.sessionUuid != previousSession) {
      return null;
    }

    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final remoteMode = remote.mode;
    final previousMode = previous?['mode']?.toString();
    final mode = remoteMode == null
        ? (previousMode ?? 'countdown')
        : (remoteMode == 1 ? 'countUp' : 'countdown');
    final isPaused = switch (remote.action) {
      'PAUSE' => true,
      'RESUME' => false,
      _ => remote.isPaused ?? (previous?['isPaused'] as bool?) ?? false,
    };
    return <String, dynamic>{
      'phase': 'focusing',
      'sessionUuid': remote.sessionUuid ?? previous?['sessionUuid'] ?? '',
      'targetEndMs': remote.targetEndMs ?? previous?['targetEndMs'] ?? 0,
      'sessionStartMs': remote.timestamp ?? previous?['sessionStartMs'] ?? now,
      'mode': mode,
      'isPaused': isPaused,
      'pausedAtMs': remote.pausedAtMs ?? previous?['pausedAtMs'] ?? 0,
      'accumulatedMs': remote.accumulatedMs ?? previous?['accumulatedMs'] ?? 0,
      'pauseStartMs': remote.pauseStartMs ?? previous?['pauseStartMs'] ?? 0,
      'currentCycle': remote.currentCycle ?? previous?['currentCycle'] ?? 1,
      'totalCycles': remote.totalCycles ?? previous?['totalCycles'] ?? 1,
      'plannedFocusSeconds':
          remote.plannedFocusSeconds ??
          remote.duration ??
          previous?['plannedFocusSeconds'] ??
          0,
      'tagNames': remote.tags.isNotEmpty
          ? remote.tags
          : previous?['tagNames'] ?? const <String>[],
      'note': remote.note ?? previous?['note'] ?? '',
      'todoId': remote.todoUuid ?? previous?['todoId'] ?? '',
      'planBlockId': remote.planBlockId ?? previous?['planBlockId'] ?? '',
      'sourceDeviceName': _remoteDeviceLabel(remote, previous),
      'todoTitle': remote.todoTitle ?? previous?['todoTitle'] ?? '',
      'isRemote': true,
    };
  }

  static String _remoteDeviceLabel(
    CrossDevicePomodoroState remote,
    Map<String, dynamic>? previous,
  ) {
    final explicit = remote.sourceDeviceName?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final previousLabel = previous?['sourceDeviceName']?.toString().trim();
    if (previousLabel != null && previousLabel.isNotEmpty) return previousLabel;
    final deviceId = remote.sourceDevice?.replaceFirst('flutter_', '') ?? '';
    if (deviceId.isEmpty) return '其他设备';
    final suffix = deviceId.length <= 6
        ? deviceId
        : deviceId.substring(deviceId.length - 6);
    return '设备 · $suffix';
  }

  static void _checkAndClearIfNoLocal() {
    final cached = _lastLocalActiveState;
    if (_isActiveLocalState(cached)) {
      debugPrint(
        '[MacPomodoroStatusBar] skip remote clear, cached local active: ${cached!.phase}',
      );
      unawaited(_sendLocalState(cached));
      return;
    }

    unawaited(
      _enqueuePomodoroStatus((generation) async {
        // 延迟一点检查本地状态，避免竞态。新的状态请求会使本次清理失效。
        await Future.delayed(const Duration(milliseconds: 500));
        if (!_isPomodoroStatusCurrent(generation)) return;

        final local = await PomodoroService.loadRunState();
        if (!_isPomodoroStatusCurrent(generation)) return;
        if (_isActiveLocalState(local)) {
          _lastLocalActiveState = local;
          debugPrint(
            '[MacPomodoroStatusBar] skip remote clear, loaded local active: ${local!.phase}',
          );
          unawaited(_sendLocalState(local));
          return;
        }

        _lastRemotePayload = null;
        debugPrint('[MacPomodoroStatusBar] _clearNative called');
        await _channel.invokeMethod('clearPomodoroStatus');
        if (_isPomodoroStatusCurrent(generation)) {
          // 专注结束后的记录通常紧接着写入，稍作防抖后刷新概览。
          _scheduleIslandOverviewSync();
        }
      }),
    );
  }

  static void _clearNative() {
    debugPrint('[MacPomodoroStatusBar] _clearNative called');
    _lastRemotePayload = null;
    unawaited(
      _enqueuePomodoroStatus((generation) async {
        await _channel.invokeMethod('clearPomodoroStatus');
        if (_isPomodoroStatusCurrent(generation)) {
          // 专注结束后的记录通常紧接着写入，稍作防抖后刷新概览。
          _scheduleIslandOverviewSync();
        }
      }),
    );
  }

  static void _handleDataRefresh() {
    final signal = StorageService.scopedDataRefreshNotifier.value;
    const relevantDomains = {
      DataRefreshDomain.todos,
      DataRefreshDomain.todoGroups,
      DataRefreshDomain.countdowns,
      DataRefreshDomain.courses,
      DataRefreshDomain.planBlocks,
      DataRefreshDomain.fixedSchedules,
      DataRefreshDomain.pomodoro,
    };
    if (!signal.domains.contains(DataRefreshDomain.all) &&
        signal.domains.intersection(relevantDomains).isEmpty) {
      return;
    }
    // 倒数日、专注记录等数据变化后刷新已经启用过的概览。
    _scheduleIslandOverviewSync();
    // 首页冷启动期间会主动提供同一批已加载数据。此时不要抢先再扫一遍
    // SQLite；如果首页没有成功提供，兜底定时器会恢复数据库读取。
    if (_activityRestoreDeferred) return;
    _activityDataRefreshFallbackTimer?.cancel();
    _activityDataRefreshFallbackTimer = Timer(
      _activityDataRefreshFallbackDelay,
      () => unawaited(syncOngoingActivity()),
    );
  }

  /// 使用首页已经加载完成的数据刷新灵动岛，避免冷启动时重复扫描 SQLite。
  static Future<void> syncOngoingActivityFromData({
    required List<TodoItem> todos,
    required List<TodoGroup> todoGroups,
    required List<TodoPlanBlock> planBlocks,
    required List<CourseItem> courses,
    required List<FixedScheduleItem> fixedSchedules,
  }) async {
    if (!Platform.isMacOS || !_initialized) return;

    _activityRestoreDeferred = false;
    _activityRestoreFallbackTimer?.cancel();
    _activityRestoreFallbackTimer = null;
    _activityDataRefreshFallbackTimer?.cancel();
    _activityDataRefreshFallbackTimer = null;
    _activityTimer?.cancel();
    _activitySyncPending = false;

    // 使可能已经开始的数据库兜底失效，避免它稍后覆盖较新的首页快照。
    _activitySyncGeneration++;
    final generation = _activitySyncGeneration;
    try {
      final resolution = OngoingActivityService.resolve(
        todos: todos,
        todoGroups: todoGroups,
        planBlocks: planBlocks,
        courses: courses,
        fixedSchedules: fixedSchedules,
      );
      if (!_isActivitySyncCurrent(generation)) return;
      await _publishActivityResolution(resolution, generation: generation);
    } catch (e) {
      if (_isActivitySyncCurrent(generation)) {
        debugPrint('[MacIsland] dashboard activity sync failed: $e');
        _scheduleActivitySync(const Duration(minutes: 2));
      }
    }
  }

  /// 同步当前日程、课程、计划块或待办，并在下一处时间边界自动重算。
  static Future<void> syncOngoingActivity() async {
    if (!Platform.isMacOS || !_initialized) return;
    _activityRestoreDeferred = false;
    _activityRestoreFallbackTimer?.cancel();
    _activityRestoreFallbackTimer = null;
    _activityDataRefreshFallbackTimer?.cancel();
    _activityDataRefreshFallbackTimer = null;
    if (_activitySyncInProgress) {
      _activitySyncPending = true;
      return;
    }
    _activitySyncInProgress = true;
    _activitySyncPending = false;
    final generation = _activitySyncGeneration;
    _activityTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_isActivitySyncCurrent(generation)) return;
      final enabled = isAnyLiveSurfaceEnabled(prefs);
      if (!enabled) {
        await _channel.invokeMethod('clearOngoingActivity');
        return;
      }

      final username = prefs.getString(StorageService.keyCurrentUser) ?? '';
      if (username.trim().isEmpty) {
        await _channel.invokeMethod('clearOngoingActivity');
        if (_isActivitySyncCurrent(generation)) {
          _scheduleActivitySync(const Duration(minutes: 2));
        }
        return;
      }
      final resolution = await OngoingActivityService.resolveFromStorage(
        username,
      );
      if (!_isActivitySyncCurrent(generation)) return;
      await _publishActivityResolution(resolution, generation: generation);
    } catch (e) {
      if (_isActivitySyncCurrent(generation)) {
        debugPrint('[MacIsland] ongoing activity sync failed: $e');
        _scheduleActivitySync(const Duration(minutes: 2));
      }
    } finally {
      _activitySyncInProgress = false;
      if (_activitySyncPending && _initialized) {
        _activitySyncPending = false;
        unawaited(syncOngoingActivity());
      }
    }
  }

  static bool _isActivitySyncCurrent(int generation) =>
      _initialized && generation == _activitySyncGeneration;

  static Future<void> _publishActivityResolution(
    OngoingActivityResolution resolution, {
    required int generation,
  }) async {
    final activity = resolution.activity;
    final nextActivity = resolution.nextActivity;
    final todayTodos = resolution.todayTodos;
    if (activity == null && nextActivity == null && todayTodos.isEmpty) {
      await _channel.invokeMethod('clearOngoingActivity');
    } else {
      final payload = activity?.toMap() ?? <String, dynamic>{};
      if (nextActivity != null) {
        payload['nextActivity'] = nextActivity.toMap();
      }
      payload['todayTodos'] = todayTodos.map((todo) => todo.toMap()).toList();
      await _channel.invokeMethod('updateOngoingActivity', payload);
    }

    if (!_isActivitySyncCurrent(generation)) return;
    final now = DateTime.now();
    final boundaryDelay = resolution.nextBoundary?.difference(now);
    final delay = boundaryDelay != null && !boundaryDelay.isNegative
        ? boundaryDelay + const Duration(milliseconds: 250)
        : const Duration(minutes: 15);
    _scheduleActivitySync(
      delay > const Duration(minutes: 15) ? const Duration(minutes: 15) : delay,
    );
  }

  static void _scheduleActivityRestoreFallback() {
    _activityRestoreFallbackTimer?.cancel();
    _activityRestoreFallbackTimer = Timer(_activityRestoreFallbackDelay, () {
      if (!_initialized || !_activityRestoreDeferred) return;
      _activityRestoreDeferred = false;
      unawaited(syncOngoingActivity());
    });
  }

  static void _scheduleActivitySync(Duration delay) {
    _activityTimer?.cancel();
    _activityTimer = Timer(delay, () => unawaited(syncOngoingActivity()));
  }

  /// 供外部（设置页）主动清除状态栏显示
  static void clearNative() {
    _clearNative();
  }

  /// 设置变更后立即把当前专注状态同步到灵动岛。
  static Future<void> syncCurrentStatus() async {
    if (!Platform.isMacOS) return;
    final state = await PomodoroService.loadRunState();
    if (_isActiveLocalState(state)) {
      _lastLocalActiveState = state;
      await _sendLocalState(state!);
    } else if (_lastRemotePayload != null) {
      await _sendRemotePayload(_lastRemotePayload!);
    } else {
      _clearNative();
    }
    await syncOngoingActivity();
  }

  static void dispose() {
    _initialized = false;
    PomodoroSyncService.instance.setKeepConnectedInBackground(false);
    _activitySyncGeneration++;
    _pomodoroStatusGeneration++;
    _statusLifecycleGeneration++;
    _remoteEventTail = Future<void>.value();
    _channel.setMethodCallHandler(null);
    _activitySyncPending = false;
    _activityRestoreDeferred = false;
    _localSub?.cancel();
    _localSub = null;
    _remoteSub?.cancel();
    _remoteSub = null;
    StorageService.scopedDataRefreshNotifier.removeListener(_handleDataRefresh);
    _activityRestoreFallbackTimer?.cancel();
    _activityRestoreFallbackTimer = null;
    _activityDataRefreshFallbackTimer?.cancel();
    _activityDataRefreshFallbackTimer = null;
    _overviewSyncTimer?.cancel();
    _overviewSyncTimer = null;
    _overviewWasRequested = false;
    _activityTimer?.cancel();
    _activityTimer = null;
    _lastLocalActiveState = null;
    _lastRemotePayload = null;
  }
}
