import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

import 'api_service.dart';
import 'notification_service.dart';
import 'session_revocation_service.dart';
import 'storage/app_settings_storage.dart';
import '../storage_service.dart';
import '../models.dart';
import '../update_service.dart';
import '../utils/app_platform.dart';
import '../utils/navigator_utils.dart';
import '../utils/json_value_parser.dart';

// ============================================================
// 跨端专注感知：连接阿里云 WebSocket 服务器
// ============================================================

/// 从 WebSocket 收到的跨端状态（扩充了版本更新字段）
class CrossDevicePomodoroState {
  final String action; // 'START'|'STOP'|'SWITCH'|'SYNC_FOCUS'|'SYNC_RESET'|'SYNC_TAGS'|'UPDATE_TAGS'|'HEARTBEAT'|'UPDATE_AVAILABLE'|'FOCUS_DISCONNECTED'|'CLEAR_FOCUS'|'CONFLICT_ALERT'|'TEAM_UPDATE'
  final String? sessionUuid;
  final String? todoUuid;
  final String? todoTitle;
  final String? planBlockId;
  final int? duration;
  final int? targetEndMs;
  final String? sourceDevice;
  final String? sourceDeviceName;
  final int? timestamp;
  final List<String> tags;
  final String? note; // 专注备注
  final int? mode; // 🚀 新增：0=countdown, 1=countUp
  final int? currentCycle;
  final int? totalCycles;
  final int? plannedFocusSeconds;

  // 🚀 新增：版本更新专属字段
  final String? latestVersion;
  final String? downloadUrl;
  final String? releaseNotes;

  final Map<String, dynamic>? manifestData;

  // 🚀 新增：暂停状态字段
  final bool? isPaused;
  final int? pausedAtMs;
  final int? accumulatedMs;
  final int? pauseStartMs;
  final int? serverElapsedMs;
  final bool? doNotDisturb;

  // 🚀 团队协作扩展
  final List<ConflictInfo>? conflicts;
  final String? teamUuid;
  final dynamic delta;

  const CrossDevicePomodoroState({
    required this.action,
    this.todoUuid,
    this.sessionUuid,
    this.todoTitle,
    this.planBlockId,
    this.duration,
    this.targetEndMs,
    this.sourceDevice,
    this.sourceDeviceName,
    this.timestamp,
    this.tags = const [],
    this.note,
    this.mode,
    this.currentCycle,
    this.totalCycles,
    this.plannedFocusSeconds,
    this.latestVersion,
    this.downloadUrl,
    this.releaseNotes,
    this.manifestData,
    this.isPaused,
    this.pausedAtMs,
    this.accumulatedMs,
    this.pauseStartMs,
    this.serverElapsedMs,
    this.doNotDisturb,
    this.conflicts,
    this.teamUuid,
    this.delta,
  });

  factory CrossDevicePomodoroState.fromJson(
    Map<String, dynamic> j,
  ) => CrossDevicePomodoroState(
    action: j['action']?.toString().toUpperCase() ?? 'UNKNOWN',
    sessionUuid: j['session_uuid']?.toString() ?? j['sessionUuid']?.toString(),
    todoUuid: j['todo_uuid']?.toString(),
    todoTitle: j['todo_title']?.toString(),
    planBlockId: (j['plan_block_id'] ?? j['planBlockId'])?.toString(),
    duration: _parseInt(j['duration']),
    targetEndMs: _parseInt(j['target_end_ms'] ?? j['targetEndMs']),
    sourceDevice: (j['sourceDevice'] ?? j['source_device'])?.toString(),
    sourceDeviceName:
        (j['sourceDeviceName'] ?? j['source_device_name'] ?? j['device_name'])
            ?.toString(),
    timestamp: _parseInt(j['timestamp']),
    tags: _parseStringList(j['tags']),
    note: (j['note'] ?? j['focus_note'] ?? j['focusNote'])?.toString(),
    mode: _parseInt(j['mode']),
    currentCycle: _parseInt(j['current_cycle'] ?? j['currentCycle']),
    totalCycles: _parseInt(j['total_cycles'] ?? j['totalCycles']),
    plannedFocusSeconds: _parseInt(
      j['planned_focus_seconds'] ?? j['plannedFocusSeconds'],
    ),
    latestVersion: j['latest_version']?.toString(),
    downloadUrl: j['download_url']?.toString(),
    releaseNotes: j['release_notes']?.toString(),
    manifestData: j['manifest'] as Map<String, dynamic>?,
    isPaused: j['isPaused'] as bool?,
    pausedAtMs: _parseInt(j['pausedAtMs']),
    accumulatedMs: _parseInt(j['accumulatedMs']),
    pauseStartMs: _parseInt(j['pauseStartMs']),
    serverElapsedMs: _parseInt(j['server_elapsed_ms'] ?? j['serverElapsedMs']),
    doNotDisturb: _parseBool(
      j['do_not_disturb'] ?? j['doNotDisturb'] ?? j['dnd'],
    ),
    conflicts: j['conflicts'] != null
        ? (j['conflicts'] as List).map((c) => ConflictInfo.fromJson(c)).toList()
        : null,
    teamUuid: j['teamUuid']?.toString() ?? j['team_uuid']?.toString(),
    delta: j['delta'] ?? j['event'],
  );

  static int? _parseInt(dynamic v) {
    return JsonValueParser.toNullableInt(v);
  }

  static bool? _parseBool(dynamic value) =>
      JsonValueParser.toNullableBool(value);

  static List<String> _parseStringList(dynamic v) =>
      JsonValueParser.toStringList(v);

  Map<String, dynamic> toJson() => {
    'action': action,
    if (todoUuid != null) 'todo_uuid': todoUuid,
    if (sessionUuid != null) 'session_uuid': sessionUuid,
    if (todoTitle != null) 'todo_title': todoTitle,
    if (planBlockId != null) 'plan_block_id': planBlockId,
    if (duration != null) 'duration': duration,
    if (targetEndMs != null) 'target_end_ms': targetEndMs,
    if (sourceDeviceName != null) 'source_device_name': sourceDeviceName,
    if (tags.isNotEmpty) 'tags': tags,
    if (note != null) 'note': note,
    if (mode != null) 'mode': mode,
    if (currentCycle != null) 'current_cycle': currentCycle,
    if (totalCycles != null) 'total_cycles': totalCycles,
    if (plannedFocusSeconds != null)
      'planned_focus_seconds': plannedFocusSeconds,
    if (latestVersion != null) 'latest_version': latestVersion,
    if (downloadUrl != null) 'download_url': downloadUrl,
    if (releaseNotes != null) 'release_notes': releaseNotes,
    if (isPaused != null) 'isPaused': isPaused,
    if (pausedAtMs != null) 'pausedAtMs': pausedAtMs,
    if (accumulatedMs != null) 'accumulatedMs': accumulatedMs,
    if (pauseStartMs != null) 'pauseStartMs': pauseStartMs,
    if (doNotDisturb != null) 'do_not_disturb': doNotDisturb,
  };
}

enum SyncConnectionState { disconnected, connecting, connected, error }

class PomodoroSyncService {
  static const Duration _defaultHeartbeatInterval = Duration(seconds: 30);

  // ── 单例 ─────────────────────────────────────────────────
  static final PomodoroSyncService instance = PomodoroSyncService._();
  factory PomodoroSyncService() => instance;
  PomodoroSyncService._()
    : _connectChannel = WebSocketChannel.connect,
      _fetchTeams = ApiService.fetchTeams,
      _heartbeatInterval = _defaultHeartbeatInterval,
      _stopDeliveryGrace = const Duration(seconds: 5);

  @visibleForTesting
  factory PomodoroSyncService.forTesting(
    WebSocketChannel Function(Uri) connectChannel, {
    Duration heartbeatInterval = _defaultHeartbeatInterval,
    Duration stopDeliveryGrace = const Duration(seconds: 5),
  }) => PomodoroSyncService._forTesting(
    connectChannel,
    heartbeatInterval,
    stopDeliveryGrace,
  );

  PomodoroSyncService._forTesting(
    this._connectChannel,
    this._heartbeatInterval,
    this._stopDeliveryGrace,
  ) : _fetchTeams = (() async => <dynamic>[]);

  final Duration _heartbeatInterval;
  final Duration _stopDeliveryGrace;
  final WebSocketChannel Function(Uri) _connectChannel;
  final Future<List<dynamic>> Function() _fetchTeams;

  // ── 连接参数 ──────────────────────────────────────────────
  String? _userId;
  String? _deviceId;
  String? _authToken;
  String? _appVersion;

  // ── 内部状态 ──────────────────────────────────────────────
  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  Future<void>? _transportSuspendFuture;
  bool _connecting = false;
  int _connectGeneration = 0;
  bool _authRevoked = false;
  final Map<String, Map<String, dynamic>> _pendingStops = {};
  final Set<String> _endedSessions = {};
  Timer? _stopDeliveryGraceTimer;
  int _stopSequence = 0;
  bool _supportsFocusEndAck = false;
  String? _focusSourceDevice;
  CrossDevicePomodoroState? _activeRemoteFocus;
  Set<String> _subscribedTeamUuids = <String>{};
  DateTime _lastMessageTime = DateTime.now(); // 记录最后一次收到消息的时间
  bool _isLocalFocusing = false; // 本地是否处于专注/休息计时中
  bool _isInBackground = false;
  bool _keepConnectedInBackground = false;
  int _retryCount = 0; // 🚀 新增：当前重试次数

  // ── 公开广播流 ─────────────────────────────────────────────
  final _stateCtrl = StreamController<CrossDevicePomodoroState>.broadcast();
  final _connStateCtrl = StreamController<SyncConnectionState>.broadcast();

  Stream<CrossDevicePomodoroState> get onStateChanged => _stateCtrl.stream;
  Stream<SyncConnectionState> get onConnectionChanged => _connStateCtrl.stream;

  Function(CrossDevicePomodoroState state)? onStaleSyncFocus;
  final List<Function(CrossDevicePomodoroState state)> _staleSyncFocusHandlers =
      [];

  void registerStaleSyncFocusHandler(
    Function(CrossDevicePomodoroState state) handler,
  ) {
    _staleSyncFocusHandlers.remove(handler);
    _staleSyncFocusHandlers.add(handler);
  }

  void unregisterStaleSyncFocusHandler(
    Function(CrossDevicePomodoroState state) handler,
  ) {
    _staleSyncFocusHandlers.remove(handler);
  }

  void disconnect() {
    _connectGeneration++;
    _stopDeliveryGraceTimer?.cancel();
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _wsSub?.cancel();
    _wsSub = null;
    try {
      _channel?.sink.close(ws_status.normalClosure);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PomodoroSync] close channel on reset failed: $e');
      }
    }
    _channel = null;
    _authToken = null;
    _userId = null;
    _deviceId = null;
    _connecting = false;
    _authRevoked = false;
    _setConnState(SyncConnectionState.disconnected);
  }

  void dispose() {
    _connectGeneration++;
    _stopDeliveryGraceTimer?.cancel();
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _wsSub?.cancel();
    _staleSyncFocusHandlers.clear();
    onStaleSyncFocus = null;
    try {
      _channel?.sink.close(ws_status.normalClosure);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PomodoroSync] close channel on dispose failed: $e');
      }
    }
    if (!_stateCtrl.isClosed) _stateCtrl.close();
    if (!_connStateCtrl.isClosed) _connStateCtrl.close();
  }

  SyncConnectionState _connState = SyncConnectionState.disconnected;
  SyncConnectionState get connectionState => _connState;

  String? get focusSourceDevice => _focusSourceDevice;
  bool get isFocusSource => isFromCurrentDevice(_focusSourceDevice);
  CrossDevicePomodoroState? get activeRemoteFocus => _activeRemoteFocus;
  Set<String> get subscribedTeamUuids => Set.unmodifiable(_subscribedTeamUuids);

  bool isFromCurrentDevice(String? sourceDevice) =>
      deviceIdsMatch(_deviceId, sourceDevice);

  bool get _shouldSuspendTransport =>
      !(_stopDeliveryGraceTimer?.isActive ?? false) &&
      shouldSuspendTransport(
        isInBackground: _isInBackground,
        isLocalFocusing: _isLocalFocusing,
        keepConnectedInBackground: _keepConnectedInBackground,
      );

  @visibleForTesting
  static bool shouldSuspendTransport({
    required bool isInBackground,
    required bool isLocalFocusing,
    bool keepConnectedInBackground = false,
  }) {
    return isInBackground && !isLocalFocusing && !keepConnectedInBackground;
  }

  @visibleForTesting
  static bool deviceIdsMatch(String? currentDevice, String? sourceDevice) {
    if (currentDevice == null || sourceDevice == null) return false;
    String normalize(String value) {
      final trimmed = value.trim();
      return trimmed.startsWith('flutter_')
          ? trimmed.substring('flutter_'.length)
          : trimmed;
    }

    final current = normalize(currentDevice);
    final source = normalize(sourceDevice);
    return current.isNotEmpty && source.isNotEmpty && current == source;
  }

  /// 离线模式开启时主动断开 WebSocket 同步通道。
  Future<void> disconnectForOfflineMode() async {
    _connectGeneration++;
    _connecting = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close(ws_status.normalClosure);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PomodoroSync] close channel on suspend failed: $e');
      }
    }
    _channel = null;
    _connState = SyncConnectionState.disconnected;
    if (!_connStateCtrl.isClosed) {
      _connStateCtrl.add(_connState);
    }
  }

  Future<void> ensureConnected(
    String userId,
    String deviceId, {
    String? authToken,
    String? appVersion,
  }) async {
    if (await AppSettingsStorage.isOfflineModeEnabled()) {
      await disconnectForOfflineMode();
      return;
    }
    _isInBackground = false;
    _authRevoked = false;
    await _transportSuspendFuture;
    if (appVersion != null) _appVersion = appVersion;
    if (authToken != null) _authToken = authToken;

    if (_userId == userId &&
        _deviceId == deviceId &&
        _connState == SyncConnectionState.connected) {
      // debugPrint('[PomodoroSync] 已连接，跳过重连');
      return;
    }
    if (_userId != null && (_userId != userId || _deviceId != deviceId)) {
      _pendingStops.clear();
      _endedSessions.clear();
      _stopDeliveryGraceTimer?.cancel();
    }
    _userId = userId;
    _deviceId = deviceId;
    _focusSourceDevice = null;
    await _doConnect();
  }

  Future<void> forceReconnect(
    String userId,
    String deviceId, {
    String? authToken,
    String? appVersion,
  }) async {
    if (await AppSettingsStorage.isOfflineModeEnabled()) {
      await disconnectForOfflineMode();
      return;
    }
    _isInBackground = false;
    _authRevoked = false;
    await _transportSuspendFuture;
    if (appVersion != null) _appVersion = appVersion;
    if (authToken != null) _authToken = authToken;
    if (_userId != null && (_userId != userId || _deviceId != deviceId)) {
      _pendingStops.clear();
      _endedSessions.clear();
      _stopDeliveryGraceTimer?.cancel();
    }
    _userId = userId;
    _deviceId = deviceId;
    _focusSourceDevice = null;
    await _doConnect(force: true);
  }

  Future<void> reconnectIfNeeded() async {
    if (_userId == null || _deviceId == null) return;
    if (_connState == SyncConnectionState.connected || _connecting) return;
    await _doConnect();
  }

  Future<void> resumeSync() async {
    _isInBackground = false;
    await _transportSuspendFuture;
    if (_userId == null || _deviceId == null) return;
    await _doConnect();
  }

  /// Restores a connection that was intentionally closed while the app was
  /// backgrounded without tearing down a healthy focus-session connection.
  Future<void> resumeFromBackground() async {
    _isInBackground = false;
    await _transportSuspendFuture;
    if (_userId == null || _deviceId == null) return;
    if (_connState == SyncConnectionState.connected || _connecting) return;
    await _doConnect();
  }

  /// Stops heartbeats and reconnect attempts while the app is not visible.
  /// A local focus session keeps the transport alive for cross-device control.
  Future<void> suspendForBackground() async {
    _isInBackground = true;
    await _suspendTransportIfIdle();
  }

  /// Allows persistent desktop surfaces (such as the macOS Dynamic Island)
  /// to keep receiving live focus updates while the main window is hidden.
  void setKeepConnectedInBackground(bool keepConnected) {
    if (_keepConnectedInBackground == keepConnected) return;
    _keepConnectedInBackground = keepConnected;
    if (keepConnected) {
      if (_isInBackground &&
          _userId != null &&
          _deviceId != null &&
          _connState == SyncConnectionState.disconnected &&
          !_connecting) {
        unawaited(_doConnect());
      }
    } else if (_isInBackground) {
      unawaited(_suspendTransportIfIdle());
    }
  }

  /// Reconnects after system wake without altering foreground/background state.
  Future<void> reconnectAfterWake() async {
    if (await AppSettingsStorage.isOfflineModeEnabled()) {
      await disconnectForOfflineMode();
      return;
    }
    await _transportSuspendFuture;
    if (_userId == null || _deviceId == null || _shouldSuspendTransport) {
      return;
    }
    _reconnectTimer?.cancel();
    _retryCount = 0;
    _connecting = false;
    await _doConnect();
  }

  /// Checks connection health during periodic background wakes without
  /// tearing down an already healthy WebSocket connection.
  Future<void> ensureConnectedAfterPeriodicWake() async {
    if (await AppSettingsStorage.isOfflineModeEnabled()) {
      await disconnectForOfflineMode();
      return;
    }
    await _transportSuspendFuture;
    if (_userId == null || _deviceId == null || _shouldSuspendTransport) {
      return;
    }
    if (_connState == SyncConnectionState.connected && !_connecting) {
      final silentDuration = DateTime.now().difference(_lastMessageTime);
      if (silentDuration <= (_heartbeatInterval * 2.5)) {
        _send({'action': 'HEARTBEAT'});
        return;
      }
    }
    _reconnectTimer?.cancel();
    _retryCount = 0;
    _connecting = false;
    await _doConnect();
  }

  /// 🚀 新增：手动强制重连（忽略 _connecting 锁）
  Future<void> manualReconnect() async {
    if (await AppSettingsStorage.isOfflineModeEnabled()) {
      await disconnectForOfflineMode();
      return;
    }
    _isInBackground = false;
    _authRevoked = false;
    await _transportSuspendFuture;
    _reconnectTimer?.cancel(); // 取消正在排队的自动重连
    _retryCount = 0; // 重置指数退避计数

    if (_userId == null || _deviceId == null) {
      // debugPrint(
      //     '[PomodoroSync] ❌ 无法手动重连：UserId($_userId) 或 DeviceId($_deviceId) 为空');
      return;
    }
    // debugPrint('[PomodoroSync] ⚡ 收到手动强制重连请求，正在解锁并重试...');
    await _doConnect(force: true);
  }

  Future<void> _doConnect({bool force = false}) async {
    if (_shouldSuspendTransport || (!force && _connecting)) return;
    _connecting = true;
    final gen = ++_connectGeneration;
    _supportsFocusEndAck = false;

    try {
      if (await AppSettingsStorage.isOfflineModeEnabled()) {
        await disconnectForOfflineMode();
        return;
      }
      if (gen != _connectGeneration ||
          _shouldSuspendTransport ||
          _authRevoked) {
        return;
      }
      if (_userId == null || _deviceId == null) return;

      _reconnectTimer?.cancel();
      _heartbeatTimer?.cancel();
      await _wsSub?.cancel();
      _wsSub = null;
      try {
        // 🚀 增加超时，防止在网络异常时 close 操作卡死
        await _channel?.sink
            .close(ws_status.normalClosure)
            .timeout(const Duration(seconds: 2));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[PomodoroSync] close previous channel failed: $e');
        }
      }
      _channel = null;

      if (gen != _connectGeneration ||
          _shouldSuspendTransport ||
          _authRevoked) {
        return;
      }

      _setConnState(SyncConnectionState.connecting);

      // 🚀 动态补全/刷新凭证：优先跟随 ApiService 最新有效 Token
      final latestToken = ApiService.getToken();
      if (latestToken != null && latestToken.isNotEmpty) {
        _authToken = latestToken;
      }

      final platform = AppPlatform.operatingSystem;
      final versionParam = _appVersion ?? 'unknown';

      // 🚀 核心修复：WebSocket 地址动态跟随 ApiService，消除 8082/8084 端口不匹配
      final apiBase = ApiService.effectiveBaseUrl;
      final wsBase = apiBase
          .replaceFirst('https://', 'wss://')
          .replaceFirst('http://', 'ws://');

      final uri = Uri.parse(
        '$wsBase/?token=${Uri.encodeComponent(_authToken ?? '')}'
        '&deviceId=${Uri.encodeComponent(_deviceId!)}'
        '&platform=${Uri.encodeComponent(platform)}'
        '&version=${Uri.encodeComponent(versionParam)}',
      );

      final channel = _connectChannel(uri);
      _channel = channel;

      await channel.ready.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('WebSocket 握手超时'),
      );

      if (gen != _connectGeneration ||
          _shouldSuspendTransport ||
          _authRevoked) {
        if (identical(_channel, channel)) {
          _channel = null;
        }
        try {
          await channel.sink.close(ws_status.normalClosure);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              '[PomodoroSync] close stale handshake channel failed: $e',
            );
          }
        }
        if (_shouldSuspendTransport) {
          await _suspendTransportIfIdle();
        }
        return;
      }

      _setConnState(SyncConnectionState.connected);
      _retryCount = 0; // 重连成功，重置重试计数
      _lastMessageTime = DateTime.now(); // 重置心跳计时

      _wsSub = channel.stream.listen(
        _onMessage,
        onDone: () {
          if (gen != _connectGeneration || !identical(_channel, channel)) {
            return;
          }
          int? closeCode;
          try {
            closeCode = channel.closeCode;
          } catch (e) {
            if (kDebugMode) {
              debugPrint('[PomodoroSync] read channel closeCode failed: $e');
            }
          }
          if (closeCode == 4001 || closeCode == 4003) {
            _authRevoked = true;
          }
          _onDisconnected();
        },
        onError: (e) {
          if (gen != _connectGeneration || !identical(_channel, channel)) {
            return;
          }
          _onDisconnected();
        },
        cancelOnError: true,
      );

      _flushPendingStops();
      _startHeartbeat();
      unawaited(_subscribeToTeams());

      // 🚀 补擦除逻辑：连接成功后，如果本地不是专注发起者且处于空闲，主动上报一次空闲状态
      // 只有在 _isLocalFocusing 为 false 时才发送，避免干扰当前正在进行的计时
      if (!_isLocalFocusing) {
        _reportIdleStatus();
      }
    } catch (e) {
      // debugPrint('[PomodoroSync] ❌ 连接失败: $e');
      if (gen == _connectGeneration &&
          !_shouldSuspendTransport &&
          !_authRevoked) {
        _setConnState(SyncConnectionState.error);
        _scheduleReconnect();
      }
    } finally {
      if (gen == _connectGeneration) {
        _connecting = false;
      }
    }
  }

  void _onMessage(dynamic raw) {
    try {
      // 🚀 Uni-Sync 4.0: 生产环境静默处理 PONG 信号，减少控制台噪音
      final rawStr = raw.toString();
      if (rawStr.contains('"action":"PONG"')) {
        _lastMessageTime = DateTime.now();
        return;
      }

      // debugPrint('📥 [WS接收] 原始数据: $raw'); // 调试时开启
      final data = jsonDecode(raw.toString()) as Map<String, dynamic>;
      if (data['action'] == 'FORCE_LOGOUT') {
        unawaited(SessionRevocationService.handleSessionRevoked());
        return;
      }
      if (data['action'] == 'FOCUS_SYNC_CAPABILITIES') {
        _supportsFocusEndAck = data['end_ack'] == true;
        _flushPendingStops();
        _lastMessageTime = DateTime.now();
        return;
      }
      if (data['action'] == 'FOCUS_END_ACK') {
        _pendingStops.removeWhere(
          (_, payload) => payload['request_id'] == data['request_id'],
        );
        if (_pendingStops.isEmpty) {
          _stopDeliveryGraceTimer?.cancel();
          unawaited(_suspendTransportIfIdle());
        }
        _lastMessageTime = DateTime.now();
        return;
      }
      final signal = CrossDevicePomodoroState.fromJson(data);

      if (signal.action == 'UPDATE_AVAILABLE') {
        unawaited(_handleUpdateAvailableSignal(signal));
      }

      // 🚀 Uni-Sync 4.0: 团队系统消息处理
      if (signal.action == 'NEW_JOIN_REQUEST') {
        // debugPrint('[PomodoroSync] 🔔 收到新的团队申请信号');
        NotificationService.showGenericNotification(
          title: "新的入队申请",
          body: signal.delta?['message'] ?? "有人申请加入你的团队，请前往管理界面处理",
        );
      }

      if (signal.action == 'TEAM_MEMBER_LEFT') {
        // debugPrint('[PomodoroSync] 👥 成员退出团队信号');
        NotificationService.showGenericNotification(
          title: "团队成员变动",
          body: "有成员退出了你的团队",
        );
      }

      if (signal.action == 'TEAM_REMOVED' && signal.teamUuid != null) {
        // debugPrint('[PomodoroSync] 🧹 收到踢出团队广播，清理本地数据: ${signal.teamUuid}');
        StorageService.clearTeamItems(signal.teamUuid!);
        // 🚀 核心修复：弹出横幅提醒
        NotificationService.showGenericNotification(
          title: "移除团队通知",
          body: "你已被移出团队",
        );
      }

      if (signal.action == 'START' ||
          signal.action == 'SYNC_FOCUS' ||
          signal.action == 'RECONNECT_SYNC' ||
          signal.action == 'SWITCH') {
        if (signal.sourceDevice?.isNotEmpty == true) {
          _focusSourceDevice = signal.sourceDevice;
        }
        if (signal.teamUuid == null) {
          _activeRemoteFocus = signal;
        }
      } else if (signal.teamUuid == null &&
          _activeRemoteFocus != null &&
          (signal.action == 'PAUSE' ||
              signal.action == 'RESUME' ||
              signal.action == 'UPDATE_NOTE' ||
              signal.action == 'UPDATE_TAGS')) {
        _activeRemoteFocus = _mergeRemoteFocus(_activeRemoteFocus!, signal);
      } else if (signal.action == 'SYNC_RESET') {
        _focusSourceDevice = null;
        _activeRemoteFocus = null;
      } else if (signal.action == 'STOP' ||
          signal.action == 'INTERRUPT' ||
          signal.action == 'FINISH' ||
          signal.action == 'FOCUS_DISCONNECTED' ||
          signal.action == 'CLEAR_FOCUS') {
        _focusSourceDevice = null;
        if (signal.teamUuid == null) {
          _activeRemoteFocus = null;
        }
      }

      if (signal.action == 'SYNC_FOCUS' &&
          isFromCurrentDevice(signal.sourceDevice)) {
        final handler = _staleSyncFocusHandlers.isNotEmpty
            ? _staleSyncFocusHandlers.last
            : onStaleSyncFocus;
        if (handler != null) {
          // debugPrint('[PomodoroSync] 🍅 检测到服务端残留状态回推，触发本地状态校验');
          handler(signal);
        }
      }

      _lastMessageTime = DateTime.now(); // 🚀 每次收到有效消息都刷新时间
      if (!_stateCtrl.isClosed) _stateCtrl.add(signal);
    } catch (e) {
      // debugPrint('[PomodoroSync] 消息解析失败: $e');
    }
  }

  static CrossDevicePomodoroState _mergeRemoteFocus(
    CrossDevicePomodoroState base,
    CrossDevicePomodoroState signal,
  ) {
    return CrossDevicePomodoroState(
      action: signal.action,
      sessionUuid: base.sessionUuid,
      todoUuid: base.todoUuid,
      todoTitle: base.todoTitle,
      planBlockId: base.planBlockId,
      duration: base.duration,
      targetEndMs: signal.action == 'RESUME'
          ? (signal.targetEndMs ?? base.targetEndMs)
          : base.targetEndMs,
      sourceDevice: base.sourceDevice,
      sourceDeviceName: base.sourceDeviceName,
      timestamp: base.timestamp,
      tags: signal.action == 'UPDATE_TAGS' ? signal.tags : base.tags,
      note: signal.action == 'UPDATE_NOTE' ? signal.note : base.note,
      mode: base.mode,
      currentCycle: base.currentCycle,
      totalCycles: base.totalCycles,
      plannedFocusSeconds: base.plannedFocusSeconds,
      isPaused: switch (signal.action) {
        'PAUSE' => true,
        'RESUME' => false,
        _ => base.isPaused,
      },
      pausedAtMs: switch (signal.action) {
        'PAUSE' => signal.pausedAtMs ?? base.pausedAtMs,
        'RESUME' => null,
        _ => base.pausedAtMs,
      },
      accumulatedMs: (signal.action == 'PAUSE' || signal.action == 'RESUME')
          ? (signal.accumulatedMs ?? base.accumulatedMs)
          : base.accumulatedMs,
      pauseStartMs: switch (signal.action) {
        'PAUSE' => signal.pauseStartMs ?? base.pauseStartMs,
        'RESUME' => null,
        _ => base.pauseStartMs,
      },
      serverElapsedMs: base.serverElapsedMs,
      doNotDisturb: base.doNotDisturb,
      teamUuid: base.teamUuid,
    );
  }

  void _onDisconnected() {
    _setConnState(SyncConnectionState.disconnected);
    _heartbeatTimer?.cancel();
    _subscribedTeamUuids = <String>{};
    _connecting = false;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_shouldSuspendTransport || _authRevoked) return;

    // 🚀 指数退避 + 抖动：重试延迟随次数增加 5s..60s (+0..2s 抖动)
    _retryCount++;
    int delaySecs = (_retryCount * 5).clamp(5, 60);
    if (_retryCount > 3) delaySecs = 30;
    if (_retryCount > 6) delaySecs = 60;
    delaySecs += Random().nextInt(3);

    // debugPrint('[PomodoroSync] 🔄 将在 $delaySecs 秒后进行第 $_retryCount 次重连尝试...');

    _reconnectTimer = Timer(Duration(seconds: delaySecs), () {
      if (_userId != null && !_shouldSuspendTransport && !_authRevoked) {
        _doConnect();
      }
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (_connState == SyncConnectionState.connected) {
        // 🚀 核心逻辑：如果超过 2 个心跳周期（60s）没收到任何消息，判定为“僵尸活跃”，关闭旧通道并强制重连
        final silentDuration = DateTime.now().difference(_lastMessageTime);
        if (silentDuration > (_heartbeatInterval * 2.5)) {
          // debugPrint(
          //     '[PomodoroSync] ⚠️ 心跳超时 (已静默 ${silentDuration.inSeconds}s)，强制重新连接...');
          final staleChannel = _channel;
          _channel = null;
          unawaited(_wsSub?.cancel());
          _wsSub = null;
          if (staleChannel != null) {
            unawaited(
              staleChannel.sink
                  .close(ws_status.normalClosure)
                  .catchError((_) {}),
            );
          }
          _onDisconnected();
          return;
        }
        _flushPendingStops();
        _send({'action': 'HEARTBEAT'});
      }
    });
  }

  void _setConnState(SyncConnectionState s) {
    if (_connState == s) return;
    _connState = s;
    if (!_connStateCtrl.isClosed) _connStateCtrl.add(s);
  }

  void sendStartSignal({
    required String sessionUuid,
    required String? todoUuid,
    required String? todoTitle,
    String? planBlockId,
    required int durationSeconds,
    required int targetEndMs,
    required int? mode,
    int? currentCycle,
    int? totalCycles,
    int? plannedFocusSeconds,
    List<String> tagNames = const [],
    String? sourceDeviceName,
    String? note,
    bool doNotDisturb = false,
    int? customTimestamp,
  }) {
    // A reconnect callback may finish reading an old run after it has ended.
    if (_endedSessions.contains(sessionUuid)) return;
    _send({
      'action': 'START',
      'session_uuid': sessionUuid,
      'todo_uuid': ?todoUuid,
      'todo_title': ?todoTitle,
      'plan_block_id': ?planBlockId,
      'duration': durationSeconds,
      'target_end_ms': targetEndMs,
      'tags': tagNames,
      'source_device_name': ?sourceDeviceName,
      'note': ?note,
      'do_not_disturb': doNotDisturb,
      'mode': ?mode,
      'current_cycle': ?currentCycle,
      'total_cycles': ?totalCycles,
      'planned_focus_seconds': ?plannedFocusSeconds,
      'timestamp': customTimestamp ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  void sendReconnectSyncSignal({
    required String sessionUuid,
    required String? todoUuid,
    required String? todoTitle,
    String? planBlockId,
    required int durationSeconds,
    required int targetEndMs,
    required int? mode,
    int? currentCycle,
    int? totalCycles,
    int? plannedFocusSeconds,
    List<String> tagNames = const [],
    String? sourceDeviceName,
    String? note,
    bool doNotDisturb = false,
    int? customTimestamp,
  }) {
    // A reconnect callback may finish reading an old run after it has ended.
    if (_endedSessions.contains(sessionUuid)) return;
    _send({
      'action': 'RECONNECT_SYNC',
      'session_uuid': sessionUuid,
      'todo_uuid': ?todoUuid,
      'todo_title': ?todoTitle,
      'plan_block_id': ?planBlockId,
      'duration': durationSeconds,
      'target_end_ms': targetEndMs,
      'tags': tagNames,
      'source_device_name': ?sourceDeviceName,
      'note': ?note,
      'do_not_disturb': doNotDisturb,
      'mode': ?mode,
      'current_cycle': ?currentCycle,
      'total_cycles': ?totalCycles,
      'planned_focus_seconds': ?plannedFocusSeconds,
      'timestamp': customTimestamp ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  void sendStopSignal({String? todoUuid, String? sessionUuid}) {
    _sendFocusEnd({
      'action': 'STOP',
      'todo_uuid': ?todoUuid,
      'session_uuid': ?sessionUuid,
    });
  }

  void _sendFocusEnd(Map<String, dynamic> payload) {
    final session = payload['session_uuid'] as String?;
    // Only session-scoped messages are safe to replay after a new focus starts.
    if (session == null || session.isEmpty) {
      _send(payload);
      return;
    }
    _endedSessions.add(session);
    if (_endedSessions.length > 128) {
      _endedSessions.remove(_endedSessions.first);
    }
    _pendingStops[session] = {
      ...payload,
      'request_id':
          '${DateTime.now().microsecondsSinceEpoch}_${_stopSequence++}',
    };
    if (_pendingStops.length > 128) {
      _pendingStops.remove(_pendingStops.keys.first);
    }
    _stopDeliveryGraceTimer?.cancel();
    // Give background completion a short delivery window; older servers do not
    // ACK, so lack of an ACK must not keep an idle app connected indefinitely.
    _stopDeliveryGraceTimer = Timer(_stopDeliveryGrace, () {
      _stopDeliveryGraceTimer = null;
      unawaited(_suspendTransportIfIdle());
    });
    _send(_pendingStops[session]!);
    unawaited(reconnectIfNeeded());
  }

  void _flushPendingStops() {
    // Old servers clear focus without checking session IDs, so replay only
    // after the server explicitly advertises safe end-message support.
    if (!_supportsFocusEndAck) return;
    for (final payload in _pendingStops.values) {
      _send(payload);
    }
  }

  /// 🚀 新增：上报本地空闲状态（用于重连后的补擦除）
  void _reportIdleStatus() {
    _send({'action': 'IDLE_REPORT'});
  }

  /// 🚀 新增：设置本地专注状态标签，由 WorkbenchView 维护
  void setLocalFocusing(bool focusing) {
    _isLocalFocusing = focusing;
    if (!focusing && _isInBackground) {
      unawaited(_suspendTransportIfIdle());
    }
    // debugPrint('[PomodoroSync] 更新本地专注状态标签: $focusing');
  }

  Future<void> _suspendTransportIfIdle() async {
    if (!_shouldSuspendTransport) return;

    final pending = _transportSuspendFuture;
    if (pending != null) {
      await pending;
      return;
    }

    final future = _performTransportSuspend();
    _transportSuspendFuture = future;
    try {
      await future;
    } finally {
      if (identical(_transportSuspendFuture, future)) {
        _transportSuspendFuture = null;
      }
    }
  }

  Future<void> _performTransportSuspend() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _wsSub?.cancel();
    _wsSub = null;
    final channel = _channel;
    _channel = null;
    try {
      await channel?.sink
          .close(ws_status.normalClosure)
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PomodoroSync] disconnect channel failed: $e');
      }
    }
    _connecting = false;
    _setConnState(SyncConnectionState.disconnected);
  }

  void sendSwitchSignal({
    required String? todoUuid,
    required String? todoTitle,
    required String sessionUuid,
    String? note,
  }) {
    _send({
      'action': 'SWITCH',
      'session_uuid': sessionUuid,
      'todo_uuid': ?todoUuid,
      'todo_title': ?todoTitle,
      'note': ?note,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void sendUpdateTagsSignal(List<String> tagNames) {
    _send({'action': 'UPDATE_TAGS', 'tags': tagNames});
  }

  void sendUpdateNoteSignal({required String sessionUuid, String? note}) {
    _send({
      'action': 'UPDATE_NOTE',
      'session_uuid': sessionUuid,
      'note': note ?? '',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void sendPauseSignal({
    required String sessionUuid,
    required int pausedAtMs,
    required int accumulatedMs,
    required int pauseStartMs,
    bool? doNotDisturb,
  }) {
    _send({
      'action': 'PAUSE',
      'session_uuid': sessionUuid,
      'pausedAtMs': pausedAtMs,
      'accumulatedMs': accumulatedMs,
      'pauseStartMs': pauseStartMs,
      'do_not_disturb': ?doNotDisturb,
    });
  }

  void sendResumeSignal({
    required String sessionUuid,
    int? pausedAtMs,
    int? accumulatedMs,
    int? pauseStartMs,
    int? targetEndMs,
    int? mode,
    String? todoUuid,
    String? todoTitle,
    String? note,
    bool? doNotDisturb,
  }) {
    _send({
      'action': 'RESUME',
      'session_uuid': sessionUuid,
      'pausedAtMs': ?pausedAtMs,
      'accumulatedMs': ?accumulatedMs,
      'pauseStartMs': ?pauseStartMs,
      'target_end_ms': ?targetEndMs,
      'mode': ?mode,
      'todo_uuid': ?todoUuid,
      'todo_title': ?todoTitle,
      'note': ?note,
      'do_not_disturb': ?doNotDisturb,
    });
  }

  void sendClearFocusSignal({String? sessionUuid}) {
    _sendFocusEnd({'action': 'CLEAR_FOCUS', 'session_uuid': ?sessionUuid});
  }

  void sendTeamUpdateSignal(String? teamUuid) {
    _send({
      'action': 'TEAM_UPDATE',
      'team_uuid': teamUuid,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _subscribeToTeams() async {
    if (_connState != SyncConnectionState.connected) return;
    try {
      final teamsData = await _fetchTeams();
      if (_connState != SyncConnectionState.connected) return;
      final teamUuids = teamsData
          .map((t) => t['uuid']?.toString() ?? '')
          .where((uuid) => uuid.isNotEmpty)
          .toSet();
      _subscribedTeamUuids = teamUuids;
      if (teamUuids.isNotEmpty) {
        _send({'type': 'subscribe', 'teamUuids': teamUuids.toList()});
      }
    } catch (e) {
      // debugPrint('[PomodoroSync] 团队订阅失败: $e');
    }
  }

  void _send(Map<String, dynamic> payload) {
    if (_connState != SyncConnectionState.connected || _channel == null) return;
    try {
      _channel!.sink.add(jsonEncode(payload));
    } catch (e) {
      // debugPrint('[PomodoroSync] ❌ WS发送失败: $e');
      _onDisconnected(); // 发送失败直接触发重连
    }
  }

  Future<void> forceDisconnect() async {
    _connectGeneration++;
    _connecting = false;
    _authRevoked = false;
    _stopDeliveryGraceTimer?.cancel();
    _pendingStops.clear();
    _endedSessions.clear();
    _isInBackground = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close(ws_status.normalClosure);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PomodoroSync] close channel on logout failed: $e');
      }
    }
    _channel = null;
    _userId = null;
    _deviceId = null;
    _subscribedTeamUuids = <String>{};
    _connecting = false;
    _setConnState(SyncConnectionState.disconnected);
  }

  Future<void> _handleUpdateAvailableSignal(
    CrossDevicePomodoroState signal,
  ) async {
    final manifest = signal.manifestData;
    final latestVersion =
        signal.latestVersion ?? manifest?['version_name']?.toString();

    String? downloadUrl = signal.downloadUrl;
    String? releaseNotes = signal.releaseNotes;

    if (manifest != null && manifest['update_info'] != null) {
      final info = manifest['update_info'] as Map<String, dynamic>;
      if (AppPlatform.isMacOS) {
        final macArchPackages = info['mac_arch_packages'];
        if (downloadUrl == null && macArchPackages is Map) {
          final arch = await UpdateService.getDeviceArchitecture();
          final archUrl = macArchPackages[arch]?.toString();
          if (archUrl != null && archUrl.isNotEmpty) {
            downloadUrl = archUrl;
          }
        }
        downloadUrl ??=
            info['mac_package_url']?.toString() ??
            info['PC_package_url']?.toString() ??
            info['full_package_url']?.toString();
      } else if (AppPlatform.isWindows) {
        downloadUrl ??=
            info['PC_package_url']?.toString() ??
            info['full_package_url']?.toString();
      } else {
        downloadUrl ??=
            info['full_package_url']?.toString() ??
            info['PC_package_url']?.toString();
      }
      releaseNotes ??= info['description']?.toString();
    }

    final context = appNavigatorKey.currentContext;
    if (context != null &&
        context.mounted &&
        latestVersion != null &&
        downloadUrl != null) {
      UpdateService.triggerWebSocketUpdate(
        context,
        latestVersion: latestVersion,
        releaseNotes: releaseNotes ?? "发现紧急更新，建议立即升级",
        downloadUrl: downloadUrl,
      );
    }
  }
}
