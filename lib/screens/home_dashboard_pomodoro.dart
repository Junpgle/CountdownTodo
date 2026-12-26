part of 'home_dashboard.dart';

// ignore_for_file: annotate_overrides

mixin _HomeDashboardPomodoroMixin on _HomeDashboardStateBase {
  Future<void> _initCrossDevicePomodoro() async {
    _deviceId = await StorageService.getDeviceId();
    final prefs = await SharedPreferences.getInstance();
    final userIdInt = prefs.getInt('current_user_id');
    if (userIdInt == null || _deviceId.isEmpty) return;

    _remotePomodoroSub?.cancel();
    _remotePomodoroSub = _syncService.onStateChanged
        .asyncMap(_handleRemotePomodoroSignal)
        .listen(
          (_) {},
          onError: (Object error) {
            debugPrint('[HomePomodoro] 处理跨端消息失败: $error');
          },
        );

    // 🍅 发起端重连后，服务端回推了历史专注状态
    // 若本地已无对应状态（说明已被用户关闭/完成），则通知云端清除残留
    if (_staleSyncFocusHandler != null) {
      _syncService.unregisterStaleSyncFocusHandler(_staleSyncFocusHandler!);
    }
    _staleSyncFocusHandler = (state) async {
      // debugPrint('[首页] 收到服务端回推的残留状态，校验本地...');
      final saved = await PomodoroService.loadRunState();
      if (saved == null ||
          (saved.phase != PomodoroPhase.focusing &&
              saved.phase != PomodoroPhase.breaking)) {
        // debugPrint('[首页] 本地无运行中的专注状态，发送 CLEAR_FOCUS 清除云端残留');
        _syncService.sendClearFocusSignal(sessionUuid: state.sessionUuid);
      } else {
        // debugPrint('[首页] 本地仍有运行中的专注，保留云端状态');
      }
    };
    _syncService.registerStaleSyncFocusHandler(_staleSyncFocusHandler!);

    // 监听网络重连，主动上报本地专注状态
    _connStateSub?.cancel();
    _connStateSub = _syncService.onConnectionChanged.listen((state) async {
      if (state == SyncConnectionState.connected) {
        final saved = await PomodoroService.loadRunState();
        if (saved == null) {
          _syncService.setLocalFocusing(false);
          return;
        }

        if (saved.phase == PomodoroPhase.focusing ||
            saved.phase == PomodoroPhase.breaking) {
          final isCountUp = saved.mode == TimerMode.countUp;
          final remaining = isCountUp
              ? 1
              : saved.targetEndMs - DateTime.now().millisecondsSinceEpoch;
          if (remaining > 0) {
            _syncService.setLocalFocusing(true);
            // debugPrint("🔗 [首页] WS已连上，主动向云端同步本地运行中的专注状态");

            final realTagNames = List<String>.from(saved.tagNames);
            if (realTagNames.isEmpty && saved.tagUuids.isNotEmpty) {
              final allTags = await PomodoroService.getTags();
              for (String uuid in saved.tagUuids) {
                final tag = allTags.where((t) => t.uuid == uuid).firstOrNull;
                if (tag != null) {
                  realTagNames.add(tag.name);
                }
              }
            }
            final sourceDeviceName =
                await StorageService.getDeviceFriendlyName();

            _syncService.sendReconnectSyncSignal(
              sessionUuid: saved.sessionUuid,
              todoUuid: saved.todoUuid,
              todoTitle: saved.todoTitle,
              planBlockId: saved.planBlockId,
              durationSeconds: saved.phase == PomodoroPhase.focusing
                  ? saved.plannedFocusSeconds
                  : saved.breakSeconds,
              targetEndMs: saved.targetEndMs,
              tagNames: realTagNames,
              sourceDeviceName: sourceDeviceName,
              mode: saved.mode.index,
              currentCycle: saved.currentCycle,
              totalCycles: saved.totalCycles,
              plannedFocusSeconds: saved.plannedFocusSeconds,
              note: saved.note,
              doNotDisturb:
                  saved.phase == PomodoroPhase.focusing &&
                  saved.doNotDisturbDuringFocus &&
                  !saved.strictWaitingForFlip,
              customTimestamp: saved.sessionStartMs, // 🚀 关键：使用真实的起点时间
            );
          } else {
            _syncService.setLocalFocusing(false);
          }
        } else {
          _syncService.setLocalFocusing(false);
        }
      }
    });

    // 🚀 显式获取版本号传给底层服务（双重保险）
    String appVersion = 'unknown';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = info.version;
    } catch (_) {}

    // 🚀 获取 auth token 用于 WebSocket 鉴权
    final authToken = await StorageService.getAuthToken();

    final initialSaved = await PomodoroService.loadRunState();
    final initialActive =
        initialSaved != null &&
        (initialSaved.phase == PomodoroPhase.focusing ||
            initialSaved.phase == PomodoroPhase.breaking) &&
        (initialSaved.mode == TimerMode.countUp ||
            initialSaved.targetEndMs > DateTime.now().millisecondsSinceEpoch);
    _syncService.setLocalFocusing(initialActive);

    await _syncService.ensureConnected(
      userIdInt.toString(),
      'flutter_$_deviceId',
      authToken: authToken,
      appVersion: appVersion,
    );
  }

  // FloatWindow channel is now handled by FloatWindowService

  // 🚀 修改：处理云端发来的 UPDATE_AVAILABLE 信号
  Future<void> _handleRemotePomodoroSignal(
    CrossDevicePomodoroState signal,
  ) async {
    if (!mounted || _deviceId.isEmpty) return;
    if (signal.sourceDevice == _deviceId ||
        signal.sourceDevice == 'flutter_$_deviceId' ||
        _syncService.isFromCurrentDevice(signal.sourceDevice)) {
      return;
    }

    switch (signal.action) {
      // 🚀 新增：拦截云端的更新推送
      case 'UPDATE_AVAILABLE':
        if (!_hasShownUpdate && mounted && signal.manifestData != null) {
          _hasShownUpdate = true;
          final manifest = AppManifest.fromJson(signal.manifestData!);

          PackageInfo packageInfo = await PackageInfo.fromPlatform();
          if (!mounted) return;

          // 复用强大的 UpdateService 弹窗
          UpdateService.showUpdateDialog(
            context,
            manifest,
            packageInfo.version,
            hasUpdate: true,
          );
        }
        break;
      case 'TEAM_REMOVED':
        // debugPrint('🚀 [协同] 收到强制移除信号，立即执行同步与本地清理...');
        await _handleManualSync(silent: true);
        break;

      case 'TEAM_UPDATE':
      case 'SYNC_DATA':
      case 'JOIN_REQUEST_APPROVED':
      case 'TEAM_MEMBER_JOINED':
      case 'NEW_INVITATION':
        // debugPrint('🚀 [协同信号] 收到 ${signal.action}, 触发静默同步');
        _debounceCollaborativeSync();
        break;

      case 'NEW_JOIN_REQUEST':
      case 'PENDING_COUNTS':
        _fetchTeamPendingCount();
        break;

      case 'NOTIFICATION_EVENT':
        _fetchTeamPendingCount();
        final eventId = signal.delta is Map
            ? int.tryParse(signal.delta['id']?.toString() ?? '')
            : null;
        if (eventId != null && eventId > 0) {
          unawaited(
            BackgroundNotificationService.markNotificationEventShown(eventId),
          );
          if (!_handledForegroundNotificationIds.add(eventId)) {
            break;
          }
        }
        final title = signal.delta is Map
            ? signal.delta['title']?.toString()
            : null;
        final body = signal.delta is Map
            ? signal.delta['body']?.toString()
            : null;
        if (title != null && title.isNotEmpty) {
          NotificationService.showGenericNotification(
            title: title,
            body: body ?? '',
          );
        }
        break;

      case 'NEW_ANNOUNCEMENT':
      case 'ANNOUNCEMENT_RECALLED':
        _fetchActiveAnnouncements();
        break;

      case 'START':
      case 'SYNC_FOCUS':
      case 'RECONNECT_SYNC':
        final isCountUp = signal.mode == 1;
        final endMs = signal.targetEndMs;
        if (endMs == null) return;

        int rem = 0;
        if (isCountUp) {
          final timestamp =
              signal.timestamp ?? DateTime.now().millisecondsSinceEpoch;
          rem = ((DateTime.now().millisecondsSinceEpoch - timestamp) / 1000)
              .floor();
        } else {
          rem = ((endMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
          if (rem <= 0) return;
        }

        await _setFocusDoNotDisturb(
          signal.doNotDisturb == true,
          sessionUuid: signal.sessionUuid,
          untilMs: signal.isPaused == true ? null : endMs,
        );
        if (!mounted) return;
        setState(() {
          _remotePomodoro = signal;
          _remotePomodoroRemaining = rem;
        });
        _startRemotePomodoroTicker(endMs, isCountUp);

        if (AppPlatform.isWindows) {
          final prefs = await SharedPreferences.getInstance();
          if (prefs.getBool('float_window_enabled') ?? true) {
            await FloatWindowService.update(
              endMs: isCountUp ? signal.timestamp : endMs,
              title: signal.todoTitle ?? '',
              tags: signal.tags,
              isLocal: false,
              mode: isCountUp ? 1 : 0,
              note: signal.note ?? '',
            );
          }
        }
        break;

      case 'STOP':
      case 'INTERRUPT':
      case 'FINISH':
      case 'SYNC_RESET':
      case 'CLEAR_FOCUS':
      case 'FOCUS_DISCONNECTED':
        if (signal.sessionUuid != null &&
            signal.sessionUuid != _remotePomodoro?.sessionUuid) {
          return;
        }
        if (signal.sessionUuid == null &&
            signal.todoUuid != null &&
            signal.todoUuid != _remotePomodoro?.todoUuid) {
          return;
        }
        final remoteSessionUuid =
            signal.sessionUuid ?? _remotePomodoro?.sessionUuid;
        await _setFocusDoNotDisturb(false, sessionUuid: remoteSessionUuid);
        _stopRemotePomodoroTicker();
        if (!mounted) return;
        setState(() => _remotePomodoro = null);

        // 远端专注结束/断连后，将本地仍为 focusing 状态的规划块重置
        _resetStalePlanBlockFocus();

        if (AppPlatform.isWindows) {
          await FloatWindowService.update(endMs: 0, isLocal: false);
        }
        break;

      case 'SWITCH':
        if (_remotePomodoro == null) return;
        final isCountUp = _remotePomodoro!.mode == 1;
        await _setFocusDoNotDisturb(
          _remotePomodoro!.doNotDisturb == true,
          sessionUuid: signal.sessionUuid ?? _remotePomodoro!.sessionUuid,
          untilMs: isCountUp ? null : _remotePomodoro!.targetEndMs,
        );
        if (!mounted) return;
        setState(() {
          _remotePomodoro = CrossDevicePomodoroState(
            action: _remotePomodoro!.action,
            sessionUuid: signal.sessionUuid ?? _remotePomodoro!.sessionUuid,
            todoUuid: signal.todoUuid ?? _remotePomodoro!.todoUuid,
            todoTitle: signal.todoTitle ?? _remotePomodoro!.todoTitle,
            duration: _remotePomodoro!.duration,
            targetEndMs: _remotePomodoro!.targetEndMs,
            sourceDevice: _remotePomodoro!.sourceDevice,
            timestamp: signal.timestamp ?? _remotePomodoro!.timestamp,
            mode: _remotePomodoro!.mode,
            tags: _remotePomodoro!.tags,
            note: signal.note ?? _remotePomodoro!.note,
            doNotDisturb: _remotePomodoro!.doNotDisturb,
          );
          if (isCountUp) {
            _remotePomodoroRemaining = 0; // 🚀 关键：同步侧归零
          }
        });
        if (isCountUp) {
          _startRemotePomodoroTicker(_remotePomodoro!.targetEndMs ?? 0, true);
        }
        if (AppPlatform.isWindows) {
          await FloatWindowService.update(
            endMs: isCountUp
                ? (_remotePomodoro!.timestamp ??
                      DateTime.now().millisecondsSinceEpoch)
                : (_remotePomodoro!.targetEndMs ?? 0),
            title: _remotePomodoro!.todoTitle ?? '',
            tags: _remotePomodoro!.tags,
            isLocal: false,
            mode: isCountUp ? 1 : 0,
            note: _remotePomodoro!.note ?? '',
          );
        }
        break;

      case 'UPDATE_NOTE':
        if (_remotePomodoro == null) return;
        if (signal.sessionUuid != null &&
            signal.sessionUuid != _remotePomodoro!.sessionUuid) {
          return;
        }
        final isCountUp = _remotePomodoro!.mode == 1;
        setState(() {
          _remotePomodoro = CrossDevicePomodoroState(
            action: _remotePomodoro!.action,
            sessionUuid: _remotePomodoro!.sessionUuid,
            todoUuid: _remotePomodoro!.todoUuid,
            todoTitle: _remotePomodoro!.todoTitle,
            duration: _remotePomodoro!.duration,
            targetEndMs: _remotePomodoro!.targetEndMs,
            sourceDevice: _remotePomodoro!.sourceDevice,
            timestamp: _remotePomodoro!.timestamp,
            mode: _remotePomodoro!.mode,
            tags: _remotePomodoro!.tags,
            note: signal.note ?? '',
            doNotDisturb: _remotePomodoro!.doNotDisturb,
          );
        });
        if (AppPlatform.isWindows) {
          await FloatWindowService.update(
            endMs: isCountUp
                ? (_remotePomodoro!.timestamp ??
                      DateTime.now().millisecondsSinceEpoch)
                : (_remotePomodoro!.targetEndMs ?? 0),
            title: _remotePomodoro!.todoTitle ?? '',
            tags: _remotePomodoro!.tags,
            isLocal: false,
            mode: isCountUp ? 1 : 0,
            note: _remotePomodoro!.note ?? '',
          );
        }
        break;
    }
  }

  void _startRemotePomodoroTicker(int targetEndMs, bool isCountUp) {
    if (!_canRunDashboardPomodoroTickers) {
      _stopRemotePomodoroTicker();
      return;
    }
    _remotePomodoroTicker?.cancel();
    var lastTickMs = DateTime.now().millisecondsSinceEpoch;
    var uncountedElapsedMs = 0;

    void tick() {
      if (!mounted ||
          !_canRunDashboardPomodoroTickers ||
          _remotePomodoro == null) {
        _stopRemotePomodoroTicker();
        return;
      }

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final previousSeconds = _remotePomodoroRemaining;
      var shouldContinue = true;
      if (isCountUp) {
        final startedAt = _remotePomodoro?.timestamp;
        if (startedAt == null) {
          final elapsedMs = uncountedElapsedMs + nowMs - lastTickMs;
          _remotePomodoroRemaining += elapsedMs ~/ 1000;
          uncountedElapsedMs = elapsedMs % 1000;
        } else {
          _remotePomodoroRemaining = ((nowMs - startedAt) / 1000).floor();
        }
        lastTickMs = nowMs;
        if (_didDashboardPomodoroDisplayChange(
          previousSeconds,
          _remotePomodoroRemaining,
          countUp: true,
        )) {
          _pomodoroDisplayTickNotifier.value++;
        }
      } else {
        final rem = ((targetEndMs - nowMs) / 1000).ceil();
        if (rem <= 0) {
          unawaited(
            _setFocusDoNotDisturb(
              false,
              sessionUuid: _remotePomodoro?.sessionUuid,
            ),
          );
          _stopRemotePomodoroTicker();
          shouldContinue = false;
          if (mounted) setState(() => _remotePomodoro = null);
        } else {
          _remotePomodoroRemaining = rem;
          if (_didDashboardPomodoroDisplayChange(
            previousSeconds,
            rem,
            countUp: false,
          )) {
            _pomodoroDisplayTickNotifier.value++;
          }
        }
      }
      if (shouldContinue) {
        final delaySeconds = dashboardPomodoroDisplayTickDelaySeconds(
          _remotePomodoroRemaining,
          countUp: isCountUp,
        );
        _remotePomodoroTicker = Timer(Duration(seconds: delaySeconds), tick);
      }
    }

    // Correct any elapsed time immediately after starting or resuming the ticker.
    tick();
  }

  void _stopRemotePomodoroTicker() {
    _remotePomodoroTicker?.cancel();
    _remotePomodoroTicker = null;
  }

  Future<void> _setFocusDoNotDisturb(
    bool active, {
    String? sessionUuid,
    int? untilMs,
    bool force = false,
  }) async {
    await FocusDoNotDisturbService.setActive(
      active,
      sessionUuid: sessionUuid,
      untilMs: untilMs,
      force: force,
    );
    await NotificationService.reconcileScheduledRemindersForDoNotDisturb();
  }

  /// 🚀 重新实现：监测本地专注状态
  /// 不再使用 1 秒一次的轮询读取 Storage，改为监听 Stream
  void _initLocalPomodoroMonitoring() {
    _localPomodoroSub?.cancel();
    _localPomodoroSub = PomodoroService.onRunStateChanged.listen((saved) {
      if (!mounted) return;
      unawaited(_syncLocalFocusDoNotDisturb(saved));
      if (saved != null &&
          (saved.phase == PomodoroPhase.focusing ||
              saved.phase == PomodoroPhase.breaking)) {
        _syncService.setLocalFocusing(true);
        final now = DateTime.now().millisecondsSinceEpoch;
        final isCountUp = saved.mode == TimerMode.countUp;
        final rem = isCountUp
            ? ((now - saved.sessionStartMs) / 1000).floor()
            : ((saved.targetEndMs - now) / 1000).ceil();

        setState(() {
          _localPomodoro = saved;
          _localPomodoroRemaining = rem;
        });
        _startLocalTicker(isCountUp);
      } else {
        _syncService.setLocalFocusing(false);
        _stopLocalTicker();
        setState(() {
          _localPomodoro = null;
          _localPomodoroRemaining = 0;
        });
      }
    });

    // 初始加载一次
    PomodoroService.loadRunState().then((saved) {
      if (!mounted) return;
      unawaited(_syncLocalFocusDoNotDisturb(saved));
      if (saved == null) {
        _syncService.setLocalFocusing(false);
        return;
      }
      if (saved.phase == PomodoroPhase.focusing ||
          saved.phase == PomodoroPhase.breaking) {
        _syncService.setLocalFocusing(true);
        final now = DateTime.now().millisecondsSinceEpoch;
        final isCountUp = saved.mode == TimerMode.countUp;
        final rem = isCountUp
            ? ((now - saved.sessionStartMs) / 1000).floor()
            : ((saved.targetEndMs - now) / 1000).ceil();

        setState(() {
          _localPomodoro = saved;
          _localPomodoroRemaining = rem;
        });
        _startLocalTicker(isCountUp);
      } else {
        _syncService.setLocalFocusing(false);
      }
    });
  }

  Future<void> _syncLocalFocusDoNotDisturb(PomodoroRunState? saved) {
    final active =
        saved != null &&
        saved.phase == PomodoroPhase.focusing &&
        saved.doNotDisturbDuringFocus &&
        !saved.strictWaitingForFlip;
    return _setFocusDoNotDisturb(
      active,
      sessionUuid: saved?.sessionUuid,
      untilMs:
          saved == null || saved.isPaused || saved.mode == TimerMode.countUp
          ? null
          : saved.targetEndMs,
      force: saved == null,
    );
  }

  void _startLocalTicker(bool isCountUp) {
    if (!_canRunDashboardPomodoroTickers) {
      _stopLocalTicker();
      return;
    }
    _localPomodoroTicker?.cancel();
    void tick() {
      if (!mounted || _localPomodoro == null) {
        _stopLocalTicker();
        return;
      }
      if (!_canRunDashboardPomodoroTickers) {
        _stopLocalTicker();
        return;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final pomMode = _localPomodoro!.mode;
      final isActuallyCountUp = pomMode == TimerMode.countUp;

      final rem = isActuallyCountUp
          ? ((now - _localPomodoro!.sessionStartMs) / 1000).floor()
          : ((_localPomodoro!.targetEndMs - now) / 1000).ceil();

      final previousSeconds = _localPomodoroRemaining;
      _localPomodoroRemaining = rem;
      if (!isActuallyCountUp && _localPomodoroRemaining <= 0) {
        _localPomodoroRemaining = 0;
        _stopLocalTicker();
      }
      final displayChanged = _didDashboardPomodoroDisplayChange(
        previousSeconds,
        _localPomodoroRemaining,
        countUp: isActuallyCountUp,
      );
      final stopControlChanged =
          !isActuallyCountUp &&
          ((previousSeconds > 1800 && _localPomodoroRemaining <= 1800) ||
              (previousSeconds <= 1800 && _localPomodoroRemaining > 1800));
      if (displayChanged || stopControlChanged) {
        _pomodoroDisplayTickNotifier.value++;
      }
      if (_localPomodoro != null &&
          (_localPomodoroRemaining > 0 || isActuallyCountUp)) {
        final delaySeconds = dashboardPomodoroDisplayTickDelaySeconds(
          _localPomodoroRemaining,
          countUp: isActuallyCountUp,
          includeStopControlBoundary: !isActuallyCountUp,
        );
        _localPomodoroTicker = Timer(Duration(seconds: delaySeconds), tick);
      }
    }

    // Refresh the time anchor before scheduling the next visible change.
    assert(
      _localPomodoro == null ||
          (_localPomodoro!.mode == TimerMode.countUp) == isCountUp,
    );
    tick();
  }

  void _stopLocalTicker() {
    _localPomodoroTicker?.cancel();
    _localPomodoroTicker = null;
  }

  /// 待确认事项入口卡片（从图片识别来）

  bool _isPlanBlockStartable(TodoPlanStatus status) {
    return status == TodoPlanStatus.planned ||
        status == TodoPlanStatus.reminded ||
        status == TodoPlanStatus.delayed ||
        status == TodoPlanStatus.focusing;
  }

  /// 远端专注结束/断连后，将 focusing 状态但无对应本地/远端番茄钟的规划块重置为 delayed
  Future<void> _resetStalePlanBlockFocus() async {
    final hasLocal = _localPomodoro != null;
    final hasRemote = _remotePomodoro != null;
    if (hasLocal || hasRemote) return;

    final changed = <TodoPlanBlock>[];
    for (final b in _planBlocks) {
      if (b.isDeleted) continue;
      if (b.status == TodoPlanStatus.focusing) {
        b.status = TodoPlanStatus.delayed;
        b.markAsChanged();
        changed.add(b);
      }
    }
    if (changed.isNotEmpty) {
      await StorageService.savePlanBlocks(widget.username, changed);
      if (mounted) {
        setState(() {});
      }
    }
  }

  String _planBlockStartText(int startTimeMs, int nowMs) {
    final minutes = ((startTimeMs - nowMs) / 60000).ceil();
    return minutes <= 1 ? '马上开始' : '$minutes 分钟后开始';
  }

  Future<void> _startPlanBlockFocus(
    TodoPlanBlock block, {
    GlobalKey? sourceKey,
  }) async {
    try {
      final todos = await StorageService.getTodos(widget.username);
      TodoItem? boundTodo;
      for (final todo in todos) {
        if (todo.id == block.todoId && !todo.isDeleted) {
          boundTodo = todo;
          break;
        }
      }
      boundTodo ??= TodoItem(
        id: block.todoId,
        title: block.titleSnapshot?.isNotEmpty == true
            ? block.titleSnapshot!
            : '规划任务',
      );

      if (!mounted) return;
      await PageTransitions.pushFromRect<void>(
        context: context,
        sourceKey: sourceKey ?? _focusBannerKey,
        placeholderIcon: Icons.timer_outlined,
        page: PomodoroScreen(
          username: widget.username,
          initialEntry: PomodoroEntryIntent.forPlanBlock(
            boundTodo: boundTodo,
            planBlock: block,
          ),
        ),
      );
      if (mounted) {
        _pomodoroRevision.value++;
        _scheduleRevision.value++;
        _timelineRevision.value++;
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackBars.showSnackBar(
        context,
        SnackBar(content: Text('打开番茄钟失败: $e')),
      );
    }
  }

  Future<void> _stopPlanBlockPomodoro() async {
    try {
      await PomodoroControlService.stopCurrentFocus(
        username: widget.username,
        status: PomodoroRecordStatus.interrupted,
      );
      if (mounted) {
        _pomodoroRevision.value++;
        _scheduleRevision.value++;
        _timelineRevision.value++;
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackBars.showSnackBar(context, SnackBar(content: Text('停止专注失败: $e')));
    }
  }
}
