import 'package:flutter/material.dart';

import 'dart:async';

import '../services/api_service.dart';
import '../services/pomodoro_sync_service.dart';
import '../services/power_save_mode_service.dart';
import '../services/storage/app_settings_storage.dart';
import '../utils/android_energy_policy.dart';
import '../utils/app_image_filters.dart';
import 'platform_backdrop_filter.dart';
import 'app_motion.dart';
import '../utils/app_dialogs.dart';

enum SyncPathStatus { online, connecting, offline, serverError, success }

class SyncStatusBanner extends StatefulWidget {
  final VoidCallback? onDiagnosticRequested;

  const SyncStatusBanner({super.key, this.onDiagnosticRequested});

  @override
  State<SyncStatusBanner> createState() => _SyncStatusBannerState();
}

class _SyncStatusBannerState extends State<SyncStatusBanner>
    with WidgetsBindingObserver {
  SyncPathStatus _status = SyncPathStatus.online;
  SyncPathStatus _pendingStatus = SyncPathStatus.connecting;
  String _detailMessage = "正在确认同步链路...";
  String _pendingMessage = "正在确认同步链路...";
  bool _isExpanded = false;
  bool _isWaitingToShow = false;
  Timer? _heartbeatTimer;
  Timer? _autoHideTimer;
  Timer? _showDelayTimer;
  bool _isForeground = true;
  bool _tickerModeEnabled = true;
  bool _hasReadTickerMode = false;
  bool _statusCheckInFlight = false;

  bool get _canProbeStatus => _isForeground && _tickerModeEnabled;

  // 连接中断后延迟显示 banner 的时间（秒）
  static const int _showDelaySeconds = 5;

  // 监听 WS 连接状态变化
  StreamSubscription? _wsConnSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _isForeground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    // 订阅 WS 状态变化流，实时响应断线/重连
    _wsConnSub = PomodoroSyncService.instance.onConnectionChanged.listen(
      _onWsStateChanged,
    );
    PowerSaveModeService.enabledListenable.addListener(_onPowerSaveModeChanged);
    AppSettingsStorage.offlineModeNotifier.addListener(_onOfflineModeChanged);
    unawaited(AppSettingsStorage.isOfflineModeEnabled());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    _autoHideTimer?.cancel();
    _showDelayTimer?.cancel();
    _wsConnSub?.cancel();
    PowerSaveModeService.enabledListenable.removeListener(
      _onPowerSaveModeChanged,
    );
    AppSettingsStorage.offlineModeNotifier.removeListener(
      _onOfflineModeChanged,
    );
    super.dispose();
  }

  /// WS 状态变化时立即触发一次综合检查
  void _onWsStateChanged(dynamic wsState) {
    if (!mounted) return;
    // WS 状态一变化就立即重新评估，不等下次 heartbeat
    _evaluateStatus(wsState);
    if (wsState is SyncConnectionState) {
      _updateStatusProbe(wsState);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (!_canProbeStatus) {
      _stopHeartbeat();
      return;
    }

    final connectionState = PomodoroSyncService.instance.connectionState;
    _evaluateStatus(connectionState);
    _updateStatusProbe(connectionState);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerModeEnabled = TickerMode.valuesOf(context).enabled;
    if (_hasReadTickerMode && _tickerModeEnabled == tickerModeEnabled) return;

    // Hidden routes keep their sync stream but do not poll HTTP for banner UI.
    _hasReadTickerMode = true;
    _tickerModeEnabled = tickerModeEnabled;
    if (!_canProbeStatus) {
      _stopHeartbeat();
      return;
    }

    final connectionState = PomodoroSyncService.instance.connectionState;
    _evaluateStatus(connectionState);
    _updateStatusProbe(connectionState);
  }

  void _suppressBannerForOfflineMode() {
    _stopHeartbeat();
    _showDelayTimer?.cancel();
    _autoHideTimer?.cancel();
    _isWaitingToShow = false;
    if (_status != SyncPathStatus.online || _isExpanded) {
      setState(() {
        _status = SyncPathStatus.online;
        _isExpanded = false;
      });
    }
  }

  void _onOfflineModeChanged() {
    if (!mounted) return;
    if (AppSettingsStorage.offlineModeNotifier.value) {
      _suppressBannerForOfflineMode();
      return;
    }
    final connectionState = PomodoroSyncService.instance.connectionState;
    _evaluateStatus(connectionState);
    _updateStatusProbe(connectionState);
  }

  void _updateStatusProbe(SyncConnectionState state) {
    if (!_canProbeStatus ||
        AppSettingsStorage.offlineModeNotifier.value ||
        state == SyncConnectionState.connected) {
      _stopHeartbeat();
      return;
    }
    _startHeartbeat();
  }

  void _startHeartbeat({bool checkImmediately = true}) {
    if (!_canProbeStatus ||
        AppSettingsStorage.offlineModeNotifier.value ||
        _heartbeatTimer?.isActive == true) {
      return;
    }
    if (checkImmediately) unawaited(_checkRealStatus());
    // WebSocket 健康时不再额外轮询 HTTP；仅在断线期间低频区分
    // “无网络”和“服务异常”。
    _heartbeatTimer = Timer.periodic(
      AndroidEnergyPolicy.disconnectedSyncProbeInterval,
      (_) => unawaited(_checkRealStatus()),
    );
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _onPowerSaveModeChanged() {
    if (!mounted) return;
    _stopHeartbeat();
    final connectionState = PomodoroSyncService.instance.connectionState;
    if (_canProbeStatus &&
        !AppSettingsStorage.offlineModeNotifier.value &&
        connectionState != SyncConnectionState.connected) {
      _startHeartbeat(checkImmediately: false);
    }
  }

  Future<void> _checkRealStatus() async {
    if (!_canProbeStatus ||
        AppSettingsStorage.offlineModeNotifier.value ||
        _statusCheckInFlight) {
      return;
    }
    // 先取当前 WS 状态（同步读取，无需 await）
    final wsState = PomodoroSyncService.instance.connectionState;
    if (wsState == SyncConnectionState.connected) {
      _evaluateStatus(wsState);
      _stopHeartbeat();
      return;
    }

    _statusCheckInFlight = true;
    try {
      // 🚀 核心逻辑：发起一个轻量级的健康检查
      final isAlive = await ApiService.ping();
      if (!mounted ||
          !_canProbeStatus ||
          AppSettingsStorage.offlineModeNotifier.value) {
        return;
      }
      final latestState = PomodoroSyncService.instance.connectionState;
      if (latestState == SyncConnectionState.connected) {
        _evaluateStatus(latestState);
        _stopHeartbeat();
        return;
      }
      if (isAlive) {
        // HTTP 通了再看 WS 是否也连上了
        _evaluateStatus(latestState);
      } else {
        updateStatus(SyncPathStatus.serverError, message: "同步服务器响应异常");
      }
    } catch (e) {
      if (!mounted ||
          !_canProbeStatus ||
          AppSettingsStorage.offlineModeNotifier.value) {
        return;
      }
      updateStatus(SyncPathStatus.offline, message: "网络连接已断开，进入离线模式");
    } finally {
      _statusCheckInFlight = false;
    }
  }

  /// 🚀 双维度评估：HTTP 可达 + WS 连接状态
  void _evaluateStatus(dynamic wsState) {
    if (AppSettingsStorage.offlineModeNotifier.value) {
      _suppressBannerForOfflineMode();
      return;
    }
    switch (wsState) {
      case SyncConnectionState.connected:
        updateStatus(SyncPathStatus.online, message: "数据已实时同步");
        break;
      case SyncConnectionState.connecting:
        updateStatus(SyncPathStatus.connecting, message: "正在建立实时同步通道...");
        break;
      case SyncConnectionState.disconnected:
        updateStatus(SyncPathStatus.connecting, message: "实时通道已断开，正在重连...");
        break;
      case SyncConnectionState.error:
        updateStatus(SyncPathStatus.serverError, message: "实时同步通道连接失败");
        break;
    }
  }

  // 🚀 供外部手动触发快速更新
  void updateStatus(SyncPathStatus status, {String? message}) {
    if (!mounted) return;

    // 🚀 核心逻辑：如果从"非在线"切换到"在线"，先进入 success 状态展示 2 秒再消失
    if (status == SyncPathStatus.online &&
        _status != SyncPathStatus.online &&
        _status != SyncPathStatus.success) {
      // 取消延迟显示计时器（如果正在等待）
      _showDelayTimer?.cancel();
      _isWaitingToShow = false;

      setState(() {
        _status = SyncPathStatus.success;
        _detailMessage = "同步连接已恢复";
      });

      _autoHideTimer?.cancel();
      _autoHideTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _status = SyncPathStatus.online;
          });
        }
      });
      return;
    }

    // 如果是其它状态，取消自动隐藏计时器
    if (status != SyncPathStatus.online && status != SyncPathStatus.success) {
      _autoHideTimer?.cancel();
    }

    // 🚀 新增：连接中断时延迟显示 banner
    if (status == SyncPathStatus.offline ||
        status == SyncPathStatus.serverError ||
        status == SyncPathStatus.connecting) {
      // 保存待显示状态
      _pendingStatus = status;
      _pendingMessage = message ?? _detailMessage;

      // 如果已经显示了非在线状态，直接更新
      if (_status != SyncPathStatus.online &&
          _status != SyncPathStatus.success) {
        if (_status != status ||
            (message != null && _detailMessage != message)) {
          setState(() {
            _status = status;
            if (message != null) _detailMessage = message;
          });
        }
      } else if (!_isWaitingToShow) {
        // 首次断线，启动延迟计时器
        _isWaitingToShow = true;
        _showDelayTimer?.cancel();
        _showDelayTimer = Timer(const Duration(seconds: _showDelaySeconds), () {
          if (mounted) {
            setState(() {
              _status = _pendingStatus;
              _detailMessage = _pendingMessage;
              _isWaitingToShow = false;
            });
          }
        });
      }
      return;
    }

    // 其他状态直接更新
    _showDelayTimer?.cancel();
    _isWaitingToShow = false;

    if (_status != status || (message != null && _detailMessage != message)) {
      setState(() {
        _status = status;
        if (message != null) _detailMessage = message;
      });
    }
  }

  Color _getStatusColor() {
    switch (_status) {
      case SyncPathStatus.online:
        return Colors.green[400]!;
      case SyncPathStatus.success:
        return Colors.teal[400]!;
      case SyncPathStatus.connecting:
        return Colors.orange[400]!;
      case SyncPathStatus.offline:
        return Colors.red[400]!;
      case SyncPathStatus.serverError:
        return Colors.purple[400]!;
    }
  }

  IconData _getStatusIcon() {
    switch (_status) {
      case SyncPathStatus.online:
      case SyncPathStatus.success:
        return Icons.cloud_done_rounded;
      case SyncPathStatus.connecting:
        return Icons.sync_rounded;
      case SyncPathStatus.offline:
        return Icons.cloud_off_rounded;
      case SyncPathStatus.serverError:
        return Icons.dns_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    // 🚀 核心改动：仅在非在线状态（即：连接中、断线、错误、或正在展示成功的 success 状态）时显示横幅
    bool shouldShow = _status != SyncPathStatus.online;
    bool isUrgent =
        _status == SyncPathStatus.offline ||
        _status == SyncPathStatus.serverError;
    bool isSuccess = _status == SyncPathStatus.success;

    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      key: ValueKey(reduced),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 400),
      layoutBuilder: appSwitcherLayout,
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        alignment: AlignmentDirectional.topStart,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: !shouldShow
          ? const SizedBox.shrink()
          : RepaintBoundary(
              key: ValueKey(
                _status == SyncPathStatus.success ? 'success' : _status,
              ),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipRRect(
                  child: PlatformBackdropFilter(
                    filter: AppImageFilters.blur12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _getStatusColor().withValues(alpha: 0.85),
                        border: Border(
                          bottom: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                            width: 0.5,
                          ),
                        ),
                      ),
                      child: InkWell(
                        onTap: () => setState(() => _isExpanded = !_isExpanded),
                        child: AnimatedSize(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _getStatusIcon(),
                                    size: 16,
                                    color: Colors.white.withValues(alpha: 0.95),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _detailMessage +
                                          (ApiService.isTestServer
                                              ? ' 🚀[TEST]'
                                              : ''),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                  if (!isSuccess &&
                                      (isUrgent ||
                                          _status == SyncPathStatus.connecting))
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextButton(
                                          onPressed: () {
                                            PomodoroSyncService.instance
                                                .manualReconnect();
                                            updateStatus(
                                              SyncPathStatus.connecting,
                                              message: "正在尝试手动重连...",
                                            );
                                            AppSnackBars.showSnackBar(
                                              context,
                                              const SnackBar(
                                                content: Text('已触发手动同步重连...'),
                                                duration: Duration(seconds: 1),
                                              ),
                                            );
                                          },
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            minimumSize: const Size(50, 24),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          child: Text(
                                            "立即重连",
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white.withValues(
                                                alpha: 0.95,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        TextButton(
                                          onPressed:
                                              widget.onDiagnosticRequested,
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(50, 24),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          child: Text(
                                            "链路诊断",
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white.withValues(
                                                alpha: 0.7,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              if (_isExpanded &&
                                  (isUrgent ||
                                      _status == SyncPathStatus.connecting))
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 8,
                                    bottom: 4,
                                  ),
                                  child: Text(
                                    "Uni-Sync 正在检测您的实时同步通道。若长时间处于连接中，请尝试切换网络或检查服务器防火墙设置。",
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.white.withValues(
                                        alpha: 0.75,
                                      ),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
