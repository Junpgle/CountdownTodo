part of 'home_dashboard.dart';

// ignore_for_file: annotate_overrides

mixin _HomeDashboardLifecycleMixin on _HomeDashboardStateBase {
  bool _didEnterBackground = false;
  bool _dashboardTickerModeEnabled = true;
  final Set<String> _completingNotificationKeys = <String>{};
  bool _isReconcilingCompletedCountdowns = false;
  DateTime? _semesterWeekLoadedDate;
  bool _semesterWeekRefreshPending = false;

  @override
  bool get _canRunDashboardPomodoroTickers =>
      _isDashboardInForeground && _dashboardTickerModeEnabled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerModeEnabled = TickerMode.valuesOf(context).enabled;
    if (_dashboardTickerModeEnabled == tickerModeEnabled) return;

    _dashboardTickerModeEnabled = tickerModeEnabled;
    if (!_canRunDashboardPomodoroTickers) {
      _stopLocalTicker();
      _stopRemotePomodoroTicker();
      return;
    }

    final localPomodoro = _localPomodoro;
    if (localPomodoro != null) {
      _startLocalTicker(localPomodoro.mode == TimerMode.countUp);
    }
    final remotePomodoro = _remotePomodoro;
    if (remotePomodoro != null) {
      _startRemotePomodoroTicker(
        remotePomodoro.targetEndMs ?? 0,
        remotePomodoro.mode == 1,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _permissionCoordinator = PermissionRequestCoordinator(context: context);
    WidgetsBinding.instance.addObserver(this);
    // 冷启动清理残留通知
    NotificationService.cancelSpecialTodoNotification(12351); // 番茄钟结束提醒
    NotificationService.cancelTodoRecognizeNotification(); // 图片识别通知
    // MediaQuery 需要在 initState 完成后才能安全读取。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadSectionPreferences();
    });
    _loadSemesterSettings();
    _loadHomeTextConfig();
    ThirtyDayChallengeRepository.activityRevision.addListener(
      _onThirtyDayChallengeActivityChanged,
    );
    unawaited(_loadThirtyDayChallengeStatus());
    _generateGreeting();
    _initManifestWallpaper();
    WidgetService.init();
    // 首页首轮加载完成后会把同一批数据直接交给灵动岛，避免冷启动时
    // 灵动岛与首页并发执行两套完整的 SQLite 查询。
    MacPomodoroStatusBarService.init(deferOngoingActivityRestore: true);
    _macIslandCommandSub = MacPomodoroStatusBarService.onCommand.listen(
      _handleMacIslandCommand,
    );
    if (AppPlatform.isMacOS) {
      _macIslandActionSub = MacPomodoroStatusBarService.onAction.listen(
        _handleMacIslandAction,
      );
    }
    _configureBackgroundNotificationPoll();
    _initCrossDevicePomodoro(); // 首页也连接 WS
    _initLocalPomodoroMonitoring(); // 🚀 修改：使用 Stream 监测本地专注状态
    // 🚀 Granular Refresh Initialization
    _todosNotifier = ValueNotifier<List<TodoItem>>(_todos);
    _groupsNotifier = ValueNotifier<List<TodoGroup>>(_todoGroups);
    _courseDataNotifier = ValueNotifier<Map<String, dynamic>>(
      _dashboardCourseData,
    );
    _countdownsNotifier = ValueNotifier<List<CountdownItem>>(_countdowns);
    _mathStatsNotifier = ValueNotifier<Map<String, dynamic>>(_mathStats);

    // 🚀 核心修复：监听全局数据刷新信号，实现背景同步后的 UI 自动响应
    StorageService.scopedDataRefreshNotifier.addListener(_onScopedDataRefresh);
    StorageService.wallpaperRefreshNotifier.addListener(_onWallpaperRefresh);
    ScreenTimeService.dataRefreshNotifier.addListener(_onScreenTimeDataRefresh);
    AiRecognitionChatBridge.changes.addListener(_onAiRecognitionChatChanged);
    LiquidGlassEffectService.configurationListenable.addListener(
      _onLiquidGlassConfigurationChanged,
    );
    _lanSyncCompletedSub = LanSyncService.instance.onSyncCompleted.listen((
      result,
    ) {
      if (!mounted || !result.success) return;
      unawaited(_loadAllData());
      if (_suppressNextLanToast) {
        _suppressNextLanToast = false;
        return;
      }
      final toastText = result.message.isNotEmpty ? result.message : '局域网同步成功';
      if (_syncButtonKey.currentContext != null) {
        AppStatusToast.show(
          context: context,
          anchorKey: _syncButtonKey,
          message: toastText,
        );
      } else {
        AppSnackBars.showSnackBar(
          context,
          SnackBar(content: Text(toastText), backgroundColor: Colors.green),
        );
      }
    });
    DailyAiSuggestionService.revision.addListener(
      _onDailyAiSuggestionRevisionChanged,
    );
    // 在细粒度通知器和刷新监听都就绪后再启动首轮数据读取。
    unawaited(_loadAllData());

    // 🚀 使用集中式事件分发，避免多个页面覆盖同一个 MethodChannel handler
    if (AppPlatform.isAndroid || AppPlatform.isIOS) {
      _notifSubs.add(
        NotificationService.listen('markCurrentTodoDone', (call) {
          final args = call.arguments;
          int? notifId;
          String? countdownId;
          if (args is Map) {
            notifId = JsonValueParser.toNullableInt(args['notificationId']);
            final rawCountdownId = args['countdownId']?.toString().trim();
            if (rawCountdownId != null && rawCountdownId.isNotEmpty) {
              countdownId = rawCountdownId;
            }
          }
          _markCurrentTodoDone(notifId: notifId, countdownId: countdownId);
        }),
      );
      _notifSubs.add(
        NotificationService.listen('countdownReminderDismissed', (call) {
          final args = call.arguments;
          if (args is! Map) return;
          final notifId = JsonValueParser.toNullableInt(args['notificationId']);
          if (notifId != null) {
            _activeTodoNotifIds.remove(notifId);
          }
          final countdownId = args['countdownId']?.toString().trim();
          final dateStr = args['dateStr']?.toString().trim();
          if (countdownId != null &&
              countdownId.isNotEmpty &&
              dateStr != null &&
              dateStr.isNotEmpty) {
            unawaited(
              CountdownReminderPrefs.markDismissed(countdownId, dateStr),
            );
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('openTodoConfirm', (call) {
          _checkPendingTodoConfirm();
        }),
      );
      _notifSubs.add(
        NotificationService.listen('openShortcut', (call) {
          final shortcutType = call.arguments as String?;
          // debugPrint("⚡ 收到 openShortcut 调用: $shortcutType");
          if (shortcutType != null) {
            _handleShortcut(shortcutType);
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('viewAnalysisImage', (call) {
          final imagePath = call.arguments as String?;
          if (imagePath != null && mounted) {
            _showAnalysisImage(imagePath);
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('viewOriginalText', (call) {
          final text = call.arguments as String?;
          if (text != null && mounted) {
            _showOriginalText(text);
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('openPlanBlock', (call) {
          // debugPrint("📅 收到 openPlanBlock 调用: arguments=${call.arguments}");
          if (mounted) {
            _handleOpenPlanBlock(call.arguments);
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('openPomodoro', (call) {
          // debugPrint("🍅 收到 openPomodoro 调用");
          _navigateToPomodoro();
        }),
      );
      _notifSubs.add(
        NotificationService.listen('openTodoList', (call) {
          // debugPrint("📋 收到 openTodoList 调用");
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        }),
      );
      _notifSubs.add(
        NotificationService.listen('windowConfigurationChanged', (call) {
          if (!mounted) return;

          // HyperOS 迷你窗在失去焦点后可能停在仅绘制壁纸的中间帧。
          // 原生窗口与 Surface 尺寸稳定后，显式重建首页并刷新各卡片层。
          setState(() {});
          _scheduleRevision.value++;
          _timelineRevision.value++;
          _pomodoroRevision.value++;
          _habitsRevision.value++;
          WidgetsBinding.instance.scheduleFrame();
        }),
      );
      // 习惯目标提醒：点击打开习惯中心。
      _notifSubs.add(
        NotificationService.listen('openHabitCenter', (call) {
          if (!mounted) return;
          Navigator.of(context).popUntil((route) => route.isFirst);
          PageTransitions.pushFromRect(
            context: context,
            page: HabitCenterScreen(username: widget.username),
            sourceKey: GlobalKey(),
          );
          _habitsRevision.value++;
        }),
      );
      // 通知按钮事件：如果不在番茄钟页，先导航过去，
      // 并把动作随路由传给工作台，避免动作在导航期间丢失。
      for (final action in ['pomodoroFinishEarly', 'pomodoroAbandon']) {
        _notifSubs.add(
          NotificationService.listen(action, (call) {
            // debugPrint("🍅 收到 $action");
            _navigateToPomodoro(notificationAction: action);
          }),
        );
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 首次进入首页的交互按固定顺序串行，避免公告、操作指引和
      // 系统权限弹窗同时出现。
      unawaited(_runStartupPrompts());
      unawaited(_checkClipboardShareAfterStartup());
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (mounted) {
          _initScreenTime();
          unawaited(_loadWearBarHealth());
        }
      });
      // 灵动岛启动时自动显示 idle 状态
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          StorageService.syncAppMappings();
          _initIslandOnStartup();
          _checkOfficialHolidayPreset();
        }
      });

      ExternalShareHandler.init(
        context,
        () {
          _loadAllData();
        },
        onTodoRecognized: (results, imagePath) {
          // 刷新待确认数据（从 StorageService 获取最新状态）
          _checkPendingTodoConfirm().then((_) {
            // 如果识别成功且有结果，自动打开确认页面
            if (results.isNotEmpty && mounted) {
              _navigateToTodoConfirm(results, imagePath, null);
            }
          });
        },
        onFinanceRecognized: (drafts, imagePath) async {
          await _openRecognizedFinanceDrafts(drafts);
        },
      );

      // 检查是否有待确认的事项数据（从通知点击进入）
      _checkPendingTodoConfirm();

      _checkAutoSync();

      _startDashboardTimers();

      // 立即执行一次
      Future.delayed(Duration(milliseconds: 500), () {
        if (mounted) {
          _checkUpcomingEvents();
          setState(() {});
        }
      });
      _checkAndNavigateToPomodoro();
      // 🚀 预热搜索索引，确保首次点击秒开
      SearchService.instance.warmup();
      // 🚀 清理 7 天前的过期图片
      TodoItem.cleanupAnalysisImages();
    });
  }

  void _startDashboardTimers() {
    if (!mounted) return;
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState != null && lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    unawaited(FinanceAutomationService.resumeAutoGenerationSchedule());
    _scheduleDashboardMinuteTick();
  }

  void _scheduleDashboardMinuteTick() {
    if (!mounted || _dashboardMinuteTimer != null) return;
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState != null && lifecycleState != AppLifecycleState.resumed) {
      return;
    }

    final now = DateTime.now();
    final currentMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    final delay = currentMinute.add(const Duration(minutes: 1)).difference(now);
    _dashboardMinuteTimer = Timer(delay, () {
      _dashboardMinuteTimer = null;
      if (!mounted || !_isDashboardInForeground) return;
      _refreshSemesterWeekIfDateChanged();
      unawaited(_checkUpcomingEvents());
      _pomodoroTickNotifier.value++;
      _scheduleDashboardMinuteTick();
    });
  }

  void _refreshSemesterWeekIfDateChanged() {
    final now = DateTime.now();
    final today = CalendarDateMath.dateOnly(now);
    if (_semesterWeekLoadedDate == today || _semesterWeekRefreshPending) return;

    _semesterWeekRefreshPending = true;
    unawaited(
      _loadSemesterSettings()
          .catchError((Object _) {})
          .whenComplete(() => _semesterWeekRefreshPending = false),
    );
  }

  void _stopDashboardTimers() {
    _dashboardMinuteTimer?.cancel();
    _dashboardMinuteTimer = null;
  }

  Future<void> _configureBackgroundNotificationPoll() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('current_user_id');
    final token = await StorageService.getAuthToken();
    if (userId == null || token == null || token.isEmpty) return;
    await BackgroundNotificationService.configureNotificationPoll(
      userId: userId,
      token: token,
      apiBaseUrl: ApiService.effectiveBaseUrl,
    );
  }

  @override
  void dispose() {
    _cancelQuickVoiceGesture();
    FinanceAutomationService.cancelScheduledAutoGeneration();
    _permissionCoordinator.dispose();
    for (final sub in _notifSubs) {
      sub.cancel();
    }
    unawaited(_lanSyncCompletedSub?.cancel());
    StorageService.scopedDataRefreshNotifier.removeListener(
      _onScopedDataRefresh,
    );
    StorageService.wallpaperRefreshNotifier.removeListener(_onWallpaperRefresh);
    ScreenTimeService.dataRefreshNotifier.removeListener(
      _onScreenTimeDataRefresh,
    );
    AiRecognitionChatBridge.changes.removeListener(_onAiRecognitionChatChanged);
    LiquidGlassEffectService.configurationListenable.removeListener(
      _onLiquidGlassConfigurationChanged,
    );
    _preblurredWallpaperController.dispose();
    DailyAiSuggestionService.revision.removeListener(
      _onDailyAiSuggestionRevisionChanged,
    );
    ThirtyDayChallengeRepository.activityRevision.removeListener(
      _onThirtyDayChallengeActivityChanged,
    );
    _todosNotifier.dispose();
    _groupsNotifier.dispose();
    _courseDataNotifier.dispose();
    _countdownsNotifier.dispose();
    _mathStatsNotifier.dispose();
    _dailyAiSuggestionNotifier.dispose();
    _disposeWallpaperListeners();
    _connStateSub?.cancel();
    _remotePomodoroSub?.cancel();
    if (_staleSyncFocusHandler != null) {
      _syncService.unregisterStaleSyncFocusHandler(_staleSyncFocusHandler!);
      _staleSyncFocusHandler = null;
    }
    _localPomodoroSub?.cancel();
    _macIslandCommandSub?.cancel();
    _macIslandActionSub?.cancel();
    _remotePomodoroTicker?.cancel();
    _localPomodoroTicker?.cancel();
    ExternalShareHandler.dispose();
    _stopDashboardTimers();
    _todoPersistDebounce?.cancel();
    final pendingTodos = _pendingTodosToPersist;
    _pendingTodosToPersist = null;
    if (pendingTodos != null) {
      unawaited(
        _todoPersistChain
            .catchError((Object _) {})
            .then(
              (_) => StorageService.saveTodos(
                widget.username,
                pendingTodos,
                sync: false,
              ),
            ),
      );
    }
    if (_todoPersistDebounceCompleter?.isCompleted == false) {
      _todoPersistDebounceCompleter!.complete();
    }
    _collaborativeSyncDebouncer?.cancel();
    _syncWatchdogTimer?.cancel();
    _remoteTodoHighlightTimer?.cancel();
    _dashboardLoadRetryTimer?.cancel();
    _todoNotificationDebouncer?.cancel();
    _teamPendingDebouncer?.cancel();
    _announcementDebouncer?.cancel();
    _todoWidgetDebouncer?.cancel();
    _reminderScheduleDebouncer?.cancel();
    _scheduleRevision.dispose();
    _timelineRevision.dispose();
    _pomodoroRevision.dispose();
    _habitsRevision.dispose();
    _wearBarHealthNotifier.dispose();
    _huaweiNeedsLoginNotifier.dispose();
    _isGlobalLoadingNotifier.dispose();
    _selectedTabIndexNotifier.dispose();
    _isSyncingNotifier.dispose();
    _homeHeaderExtentNotifier.dispose();
    _focusHeaderExtentNotifier.dispose();
    _pomodoroTickNotifier.dispose();
    _pomodoroDisplayTickNotifier.dispose();
    _githubResourceService.dispose();
    MacPomodoroStatusBarService.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 专注工作台未挂载时，灵动岛按钮动作不能只依赖工作台自身的订阅。
  /// 复用通知动作的导航通道，把动作安全地交给新建的工作台执行。
  void _handleMacIslandAction(MacPomodoroAction action) {
    if (!mounted || FloatWindowService.isWorkbenchMounted) return;
    final routeAction = switch (action) {
      MacPomodoroAction.togglePause => 'macTogglePause',
      MacPomodoroAction.stopFocus => 'macStopFocus',
    };
    _navigateToPomodoro(notificationAction: routeAction);
  }

  void _onAiRecognitionChatChanged() {
    if (!mounted) return;
    // 外部分享会先创建聊天事件，再持久化首页待确认记录；延迟一次刷新，
    // 确保首页能看到刚启动的 processing 状态。
    unawaited(_checkPendingTodoConfirm());
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) unawaited(_checkPendingTodoConfirm());
    });
  }

  @override
  Future<void> _loadThirtyDayChallengeStatus() async {
    try {
      final hasStarted = await ThirtyDayChallengeRepository.hasStarted();
      final isActive =
          hasStarted && !await ThirtyDayChallengeRepository.isPaused();
      var completedCount = 0;
      var taskCount = 30;
      var challengeTitle = ThirtyDayChallengeState.defaultTitle;
      if (isActive) {
        final state = await ThirtyDayChallengeRepository.load();
        completedCount = state.completedCount;
        taskCount = state.tasks.length;
        challengeTitle = state.challengeTitle;
      }
      if (!mounted ||
          (isActive == _isThirtyDayChallengeActive &&
              completedCount == _thirtyDayChallengeCompletedCount &&
              taskCount == _thirtyDayChallengeTaskCount &&
              challengeTitle == _thirtyDayChallengeTitle)) {
        return;
      }
      setState(() {
        _isThirtyDayChallengeActive = isActive;
        _thirtyDayChallengeCompletedCount = completedCount;
        _thirtyDayChallengeTaskCount = taskCount;
        _thirtyDayChallengeTitle = challengeTitle;
      });
    } catch (_) {
      // 首页 Banner 不应影响首页主体加载。
    }
  }

  @override
  void _onThirtyDayChallengeActivityChanged() {
    unawaited(_loadThirtyDayChallengeStatus());
  }

  /// 检查 Android 12+ 精确闹钟权限，未授权时弹一次引导 SnackBar

  Future<void> _checkUpdatesSilently() async {
    if (!mounted) return;
    await UpdateService.checkUpdateAndPrompt(context, isManual: false);
  }

  Future<void> _runStartupPrompts() {
    return _startupPromptsFuture ??= _runStartupPromptsInOrder();
  }

  Future<void> _runStartupPromptsInOrder() async {
    try {
      // checkUpdateAndPrompt 会等到公告（以及紧随其后的更新提示）关闭。
      try {
        await _checkUpdatesSilently();
      } catch (_) {
        // 公告检查失败不应阻断本地引导和权限流程。
      }
      if (!mounted) return;

      try {
        await _checkCoachMarks();
      } catch (_) {
        // 引导状态读取失败时仍继续进行必要的权限初始化。
      }
      if (!mounted) return;

      await _initNotifications();
      if (!mounted) return;

      // 精确闹钟的授权提示也放到队列末尾，不覆盖前面的引导。
      await _checkExactAlarmPermission();
    } finally {
      _startupPromptsCompleted = true;
    }
  }

  Future<void> _checkClipboardShareAfterStartup() async {
    try {
      await _runStartupPrompts();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) await _checkClipboardShare();
    } catch (_) {
      // 剪贴板识别不能阻断首页启动。
    }
  }

  Future<void> _checkClipboardShareAfterResume() async {
    try {
      if (!_startupPromptsCompleted) await _runStartupPrompts();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) await _checkClipboardShare();
    } catch (_) {
      // 剪贴板识别不能影响从后台恢复。
    }
  }

  Future<void> _checkClipboardShare() async {
    if (!mounted ||
        _isCheckingClipboardShare ||
        _isClipboardShareDialogVisible) {
      return;
    }
    _isCheckingClipboardShare = true;

    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text == null || text.isEmpty) return;

      final payload = ClipboardSharePayload.tryDecode(text);
      if (payload == null) return;

      final signature = ClipboardSharePayload.signature(text);
      final prefs = await SharedPreferences.getInstance();
      final handledKey =
          'home_clipboard_share_handled_v1_${widget.username.trim()}';
      if (prefs.getString(ClipboardSharePayload.locallyGeneratedSignatureKey) ==
          signature) {
        await prefs.setString(handledKey, signature);
        return;
      }
      if (_lastClipboardShareSignature == signature ||
          prefs.getString(handledKey) == signature) {
        return;
      }
      _lastClipboardShareSignature = signature;
      await prefs.setString(handledKey, signature);

      // 已识别的邀请/挑战由应用消费，避免团队页或下一次恢复时重复弹出。
      try {
        await Clipboard.setData(const ClipboardData(text: ''));
      } catch (_) {}
      if (!mounted) return;

      _isClipboardShareDialogVisible = true;
      try {
        if (payload.kind == ClipboardShareKind.challenge) {
          final draft = payload.challenge;
          if (draft != null) await _showClipboardChallengeDialog(draft);
        } else {
          final inviteCode = payload.inviteCode;
          if (inviteCode != null) {
            await _showClipboardTeamInviteDialog(
              inviteCode,
              teamName: payload.teamName,
            );
          }
        }
      } finally {
        _isClipboardShareDialogVisible = false;
      }
    } catch (_) {
      // 平台可能限制后台读取剪贴板，静默忽略即可。
    } finally {
      _isCheckingClipboardShare = false;
    }
  }

  Future<void> _showClipboardChallengeDialog(ChallengeDraft draft) async {
    final shouldImport = await AppDialogs.confirm(
      context,
      icon: Icon(
        Icons.auto_awesome_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: '发现挑战分享',
      message:
          '检测到挑战「${draft.title}」的分享内容，共 ${draft.taskTitles.length} 项任务。是否导入并查看？',
      cancelLabel: '暂不导入',
      confirmLabel: '导入挑战',
    );
    if (!shouldImport || !mounted) return;

    final editedDraft = await Navigator.of(context).push<ChallengeDraft>(
      MaterialPageRoute(
        builder: (_) => NewChallengeScreen(initialDraft: draft),
      ),
    );
    if (editedDraft != null && mounted) {
      await _startImportedChallenge(editedDraft);
    }
  }

  Future<void> _startImportedChallenge(ChallengeDraft draft) async {
    if (_isThirtyDayChallengeActive && mounted) {
      final shouldReplace = await AppDialogs.confirm(
        context,
        title: '开启导入的挑战？',
        message: '当前正在进行「$_thirtyDayChallengeTitle」。开始新挑战后，当前挑战会被替换。',
        cancelLabel: '继续当前挑战',
        confirmLabel: '开启新挑战',
      );
      if (!shouldReplace || !mounted) return;
    }

    try {
      await ThirtyDayChallengeRepository.startNewChallenge(
        title: draft.title,
        taskTitles: draft.taskTitles,
      );
      await _loadThirtyDayChallengeStatus();
      if (!mounted) return;
      AppSnackBars.showSnackBar(
        context,
        SnackBar(content: Text('已开启「${draft.title}」')),
      );
    } catch (_) {
      if (!mounted) return;
      AppSnackBars.showSnackBar(
        context,
        const SnackBar(content: Text('挑战导入失败，请稍后再试')),
      );
    }
  }

  Future<void> _showClipboardTeamInviteDialog(
    String inviteCode, {
    String? teamName,
  }) async {
    final shouldJoin = await AppDialogs.confirm(
      context,
      icon: const Icon(Icons.groups_rounded),
      title: '发现团队邀请',
      message: teamName == null
          ? '检测到一个团队邀请码，是否申请加入？'
          : '检测到来自「$teamName」的团队邀请，是否申请加入？',
      cancelLabel: '暂不加入',
      confirmLabel: '加入团队',
    );
    if (!shouldJoin || !mounted) return;

    final result = await ApiService.requestJoinTeam(inviteCode);
    if (!mounted) return;
    if (result['success'] == true) {
      _debouncedFetchTeamPending();
      AppSnackBars.showSnackBar(
        context,
        const SnackBar(content: Text('加入申请已提交，请等待管理员审核')),
      );
    } else {
      AppSnackBars.showSnackBar(
        context,
        SnackBar(
          content: Text(result['error'] ?? result['message'] ?? '加入团队失败'),
        ),
      );
    }
  }

  Future<void> _loadSemesterSettings() async {
    bool enabled = await StorageService.getSemesterEnabled();
    DateTime? start = await StorageService.getSemesterStart();
    DateTime? end = await StorageService.getSemesterEnd();
    final now = DateTime.now();
    final semesterWeekContext = await SemesterWeekContext.loadForToday();
    final currentSemesterWeek = semesterWeekContext?.weekForDate(now);
    if (mounted) {
      setState(() {
        _semesterEnabled = enabled;
        _semesterStart = start;
        _semesterEnd = end;
        _currentSemesterWeek = currentSemesterWeek;
      });
      _semesterWeekLoadedDate = CalendarDateMath.dateOnly(now);
    }
  }

  double _calculateSemesterProgress() {
    if (_semesterStart == null || _semesterEnd == null) return 0.0;
    DateTime now = DateTime.now();
    if (now.isBefore(_semesterStart!)) return 0.0;
    if (now.isAfter(_semesterEnd!)) return 1.0;

    int totalMinutes = _semesterEnd!.difference(_semesterStart!).inMinutes;
    int passedMinutes = now.difference(_semesterStart!).inMinutes;
    if (totalMinutes <= 0) return 0.0;
    return (passedMinutes / totalMinutes).clamp(0.0, 1.0);
  }

  Future<void> _loadSectionPreferences() async {
    final isWide = MediaQuery.sizeOf(context).width >= 768;

    final mobileLayoutFuture = HomeLayoutService.loadPair(
      HomeLayoutTarget.mobileHome,
      HomeLayoutTarget.mobileFocus,
    );
    final wideLayoutFuture = HomeLayoutService.loadPair(
      HomeLayoutTarget.wideLeft,
      HomeLayoutTarget.wideRight,
    );
    final mobileVisibilityFuture = HomeLayoutService.loadVisibility(
      HomeLayoutTarget.mobileHome,
      HomeLayoutTarget.mobileFocus,
    );
    final wideVisibilityFuture = HomeLayoutService.loadVisibility(
      HomeLayoutTarget.wideLeft,
      HomeLayoutTarget.wideRight,
    );

    final layouts = await Future.wait<HomeLayoutPair>([
      mobileLayoutFuture,
      wideLayoutFuture,
    ]);
    final mobileVisibility = await mobileVisibilityFuture;
    final wideVisibility = await wideVisibilityFuture;
    final habitDisplayLimit = await HomeLayoutService.loadHabitDisplayLimit();
    await HomeDisplaySettingsService.loadAll(username: widget.username);
    final selectedVisibility = isWide ? wideVisibility : mobileVisibility;
    final normalizedVisibility = HomeLayoutService.normalizeVisibility(
      firstTarget: isWide
          ? HomeLayoutTarget.wideLeft
          : HomeLayoutTarget.mobileHome,
      secondTarget: isWide
          ? HomeLayoutTarget.wideRight
          : HomeLayoutTarget.mobileFocus,
      raw: Map<String, dynamic>.from(selectedVisibility),
    );

    if (mounted) {
      setState(() {
        _sectionVisibility = normalizedVisibility;
        _mobileHomeSections = layouts[0].first;
        _mobileFocusSections = layouts[0].second;
        _habitDisplayLimit = habitDisplayLimit;
        _leftSections = layouts[1].first;
        _rightSections = layouts[1].second;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final shouldRunFullRefresh = _didEnterBackground;
      _didEnterBackground = false;
      _isDashboardInForeground = true;
      _startDashboardTimers();
      final localPomodoro = _localPomodoro;
      if (localPomodoro != null) {
        _startLocalTicker(localPomodoro.mode == TimerMode.countUp);
      }
      final remotePomodoro = _remotePomodoro;
      if (remotePomodoro != null) {
        _startRemotePomodoroTicker(
          remotePomodoro.targetEndMs ?? 0,
          remotePomodoro.mode == 1,
        );
      }
      unawaited(_syncService.resumeFromBackground());
      if (shouldRunFullRefresh) {
        // 尊重用户配置的自动同步间隔。通知栏、权限弹窗等短暂失焦
        // 不再触发网络同步、更新检查和四组首页数据重建。
        _checkAutoSync();
        _loadSectionPreferences();
        _loadSemesterSettings();
        if (_startupPromptsCompleted) {
          _checkUpdatesSilently();
        }
        _wallpaperRetryCount = 0;
        if (mounted) {
          _scheduleRevision.value++;
          _timelineRevision.value++;
          _pomodoroRevision.value++;
          _habitsRevision.value++;
        }
        unawaited(_checkClipboardShareAfterResume());
        unawaited(_syncDailyAiSuggestion());
        unawaited(_reconcilePendingCompletedCountdowns());
        NotificationService.cancelSpecialTodoNotification(12351);
        NotificationService.cancelTodoRecognizeNotification();
      }
    } else {
      _isDashboardInForeground = false;
      _stopDashboardTimers();
      _stopLocalTicker();
      _stopRemotePomodoroTicker();
      if (state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused ||
          state == AppLifecycleState.detached) {
        _didEnterBackground = true;
        unawaited(_syncService.suspendForBackground());
      }
    }
  }

  /// 启动时检测是否有正在进行的番茄钟，有则跳转至计时界面
  Future<void> _checkAndNavigateToPomodoro() async {
    // 稍微延迟，让首页先完成渲染
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    // 🚀 有待确认事项时不劫持导航，优先让用户处理识别结果
    if (_pendingTodoConfirm != null) return;
    final saved = await PomodoroService.loadRunState();
    if (saved == null) return;
    if (saved.phase != PomodoroPhase.focusing &&
        saved.phase != PomodoroPhase.breaking) {
      return;
    }
    // 确认倒计时还没结束
    final remaining = saved.targetEndMs - DateTime.now().millisecondsSinceEpoch;
    if (saved.mode == TimerMode.countdown && remaining <= 0) return;

    if (AppPlatform.isWindows) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('float_window_enabled') ?? true) {
        final allTags = await PomodoroService.getTags();
        final tagNames = saved.tagUuids
            .map(
              (uuid) =>
                  allTags.where((t) => t.uuid == uuid).firstOrNull?.name ?? '',
            )
            .where((n) => n.isNotEmpty)
            .toList();
        final isCountUp = saved.mode == TimerMode.countUp;
        await FloatWindowService.update(
          endMs: isCountUp ? saved.sessionStartMs : saved.targetEndMs,
          title: saved.todoTitle ?? '',
          tags: tagNames,
          isLocal: true,
          mode: isCountUp ? 1 : 0,
        );
      }
    }

    if (!mounted) return;
    await PageTransitions.pushFromRect(
      context: context,
      page: PomodoroScreen(username: widget.username),
      // The dashboard card can be hidden or not built by its lazy list when
      // startup resumes an active timer. The bottom-bar action is always built.
      sourceKey: _homePomodoroActionKey,
      placeholderIcon: Icons.timer_outlined,
    );
    if (mounted) {
      _pomodoroRevision.value++;
      _timelineRevision.value++;
    }
  }

  /// 启动时自动初始化灵动岛（如果用户已开启）
  Future<void> _initIslandOnStartup() async {
    if (!AppPlatform.isWindows) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final style = prefs.getInt('float_window_style') ?? 0;
      if (style != 1) return;

      // 检查是否有正在进行的番茄钟，如果有，_checkAndNavigateToPomodoro 已处理
      final saved = await PomodoroService.loadRunState();
      if (saved != null &&
          (saved.phase == PomodoroPhase.focusing ||
              saved.phase == PomodoroPhase.breaking)) {
        final remaining =
            saved.targetEndMs - DateTime.now().millisecondsSinceEpoch;
        if (saved.mode == TimerMode.countdown && remaining <= 0) return;
        // 番茄钟场景已由 _checkAndNavigateToPomodoro 处理
        return;
      }

      // 无番茄钟时，显示 idle 状态的灵动岛
      // debugPrint('[HomeDashboard] Initializing island on startup (idle state)');
      await FloatWindowService.update(forceReset: true);
    } catch (e) {
      // debugPrint('[HomeDashboard] Island startup init failed: $e');
    }
  }

  /// 🚀 Uni-Sync 4.0: 获取所有团队待处理申请总数
  /// 🚀 Uni-Sync 4.0: 获取当前置顶公告
  Future<void> _fetchActiveAnnouncements() async {
    try {
      final list = await ApiService.fetchUnreadPriorityAnnouncements();
      if (list.isNotEmpty && mounted) {
        setState(() {
          _activeAnnouncement = TeamAnnouncement.fromJson(list.first);
        });
      } else if (mounted) {
        setState(() => _activeAnnouncement = null);
      }
    } catch (e) {
      // debugPrint('❌ [首页] 获取置顶公告失败: $e');
    }
  }

  Future<void> _fetchTeamPendingCount() async {
    try {
      final rawTeams = await ApiService.fetchTeams();
      int totalPending = 0;

      // 并发获取各团队待处理数
      await Future.wait(
        rawTeams.map((t) async {
          if (t['role'] == 0) {
            // 如果是管理员
            final reqs = await ApiService.fetchPendingRequests(t['uuid']);
            totalPending += reqs.length;
          }
        }),
      );

      if (mounted) {
        final backgroundUnread =
            await BackgroundNotificationService.getUnreadBackgroundNotifications();
        if (!mounted) return;
        setState(
          () => _teamPendingCount = totalPending + backgroundUnread.length,
        );
      }
    } catch (e) {
      // debugPrint('❌ [首页] 获取团队消息计数失败: $e');
    }
  }

  Future<void> _checkAutoSync({bool force = false}) async {
    // 🛡️ 安全检查：升级引导未完成时禁止任何自动同步
    // 防止用户跳过引导进入主页后，空的本地数据被推送并覆盖云端数据
    final guideNeeded = await FeatureGuideScreen.shouldShow();
    if (guideNeeded) return;

    int interval = await StorageService.getSyncInterval();
    DateTime? lastSync = await StorageService.getLastAutoSyncTime(
      widget.username,
    );
    DateTime now = DateTime.now();

    if (force || interval == 0) {
      _handleManualSync(silent: true);
    } else {
      if (lastSync == null || now.difference(lastSync).inMinutes >= interval) {
        _handleManualSync(silent: true);
      }
    }
  }

  void _onLiquidGlassConfigurationChanged() {
    if (!mounted) return;
    final config = LiquidGlassEffectService.configuration;
    _preblurredWallpaperController.updateBlurSigma(
      config.blurSigma,
      active: _lastPreblurredShowWallpaper && config.enabled,
    );
  }

  @override
  Future<void> _reconcilePendingCompletedCountdowns() async {
    if (_isReconcilingCompletedCountdowns || !mounted) return;
    _isReconcilingCompletedCountdowns = true;
    try {
      final pendingIds =
          await NotificationService.getPendingCompletedCountdowns();
      if (pendingIds.isEmpty || !mounted) return;

      final allCountdowns = await StorageService.getCountdowns(
        widget.username,
        includeDeleted: true,
      );
      if (!mounted) return;

      final byId = <String, CountdownItem>{
        for (final item in allCountdowns) item.id: item,
      };
      final changed = <CountdownItem>[];
      final acknowledged = <String>[];

      for (final rawId in pendingIds) {
        final id = rawId.trim();
        if (id.isEmpty) continue;
        final item = byId[id];
        if (item == null) continue;
        if (!item.isDeleted && !item.isCompleted) {
          item.isCompleted = true;
          item.markAsChanged();
          changed.add(item);
        }
        acknowledged.add(id);
      }

      if (changed.isNotEmpty) {
        await StorageService.saveCountdowns(
          widget.username,
          changed,
          sync: true,
        );
        if (mounted) {
          final updatedById = {for (final item in changed) item.id: item};
          setState(() {
            for (var i = 0; i < _countdowns.length; i++) {
              final replacement = updatedById[_countdowns[i].id];
              if (replacement != null) {
                _countdowns[i] = replacement;
              }
            }
            _countdownsDataRevision++;
          });
          _countdownsNotifier.value = List<CountdownItem>.from(_countdowns);
          _timelineRevision.value++;
        }
        unawaited(_rescheduleAlarms());
        await WidgetService.updateTodoWidget(_todos);
      }

      if (acknowledged.isNotEmpty) {
        await NotificationService.acknowledgeCompletedCountdowns(acknowledged);
      }
    } catch (_) {
      // Pending countdown completion reconciliation is best-effort.
    } finally {
      _isReconcilingCompletedCountdowns = false;
    }
  }

  Future<bool> _completeCountdownFromNotification({
    int? notifId,
    String? countdownId,
  }) async {
    final now = DateTime.now();
    List<Map<String, dynamic>>? scheduledReminders;
    if (countdownId == null &&
        CountdownReminderHelper.isScheduledAlarmId(notifId)) {
      scheduledReminders = await NotificationService.getScheduledReminders();
    }

    CountdownItem? findIn(
      List<CountdownItem> items, {
      required bool includeCompleted,
    }) => CountdownReminderHelper.findCountdownToComplete(
      countdowns: items,
      countdownId: countdownId,
      notifId: notifId,
      scheduledReminders: scheduledReminders ?? const <Map<String, dynamic>>[],
      now: now,
      includeCompleted: includeCompleted,
    );

    var target = findIn(_countdowns, includeCompleted: false);
    if (target == null) {
      final stored = await StorageService.getCountdowns(widget.username);
      if (!mounted) return false;
      target =
          findIn(stored, includeCompleted: false) ??
          findIn(_countdowns, includeCompleted: true) ??
          findIn(stored, includeCompleted: true);
    }

    if (target == null) {
      if (countdownId != null) {
        final liveNotifId = CountdownReminderHelper.liveNotificationId(
          countdownId,
        );
        _activeTodoNotifIds.remove(liveNotifId);
        if (notifId != null) _activeTodoNotifIds.remove(notifId);
        await NotificationService.cancelSpecialTodoNotification(liveNotifId);
        if (notifId != null && notifId != liveNotifId) {
          await NotificationService.cancelSpecialTodoNotification(notifId);
        }
        return true;
      }
      return false;
    }

    final completedItem = target;
    final wasAlreadyCompleted = completedItem.isCompleted;
    final dateStr = AppTimeFormats.date(completedItem.targetDate.toLocal());
    final liveNotifId = CountdownReminderHelper.liveNotificationId(
      completedItem.id,
    );

    if (!wasAlreadyCompleted) {
      completedItem.isCompleted = true;
      completedItem.markAsChanged();
      if (mounted) {
        setState(() {
          final existingIndex = _countdowns.indexWhere(
            (c) => c.id == completedItem.id,
          );
          if (existingIndex != -1) {
            _countdowns[existingIndex] = completedItem;
          } else {
            _countdowns.add(completedItem);
          }
          _countdownsDataRevision++;
        });
        _countdownsNotifier.value = List<CountdownItem>.from(_countdowns);
        _timelineRevision.value++;
      }
      await StorageService.saveCountdowns(widget.username, [
        completedItem,
      ], sync: true);
    }

    _activeTodoNotifIds.remove(liveNotifId);
    if (notifId != null) _activeTodoNotifIds.remove(notifId);

    await NotificationService.markCountdownDismissed(
      countdownId: completedItem.id,
      dateStr: dateStr,
      notifId: liveNotifId,
    );
    if (notifId != null && notifId != liveNotifId) {
      await NotificationService.cancelSpecialTodoNotification(notifId);
    }
    scheduledReminders ??= await NotificationService.getScheduledReminders();
    for (final scheduledId
        in CountdownReminderHelper.scheduledNotifIdsForCountdown(
          completedItem.id,
          scheduledReminders,
        )) {
      await NotificationService.cancelReminder(scheduledId);
    }
    await NotificationService.acknowledgeCompletedCountdowns([
      completedItem.id,
    ]);

    if (!wasAlreadyCompleted && mounted) {
      FloatWindowService.triggerReminderCheck();
      FloatWindowService.invalidateSlotCache();
      unawaited(_rescheduleAlarms());
      await WidgetService.updateTodoWidget(_todos);
      if (mounted) {
        AppSnackBars.showSnackBar(
          context,
          SnackBar(
            content: Text('已完成: ${completedItem.title}'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }
    return true;
  }

  Future<void> _markCurrentTodoDone({int? notifId, String? countdownId}) async {
    // debugPrint(
    //     "📱 _markCurrentTodoDone 被调用: notifId=$notifId, countdownId=$countdownId, todos数量=${_todos.length}");
    if (!mounted) return;
    final completionKey = countdownId != null && countdownId.isNotEmpty
        ? 'countdown:$countdownId'
        : 'notif:${notifId ?? 'default'}';
    if (!_completingNotificationKeys.add(completionKey)) return;

    try {
      if (countdownId != null ||
          CountdownReminderHelper.isCountdownNotificationId(notifId)) {
        final handled = await _completeCountdownFromNotification(
          notifId: notifId,
          countdownId: countdownId,
        );
        if (handled || countdownId != null) return;
      }

      DateTime now = DateTime.now();
      DateTime today = CalendarDateMath.dateOnly(now);

      List<TodoItem> activeTodos = _todos.where((t) {
        if (t.dueDate == null) return true;
        DateTime d = DateTime(
          t.dueDate!.year,
          t.dueDate!.month,
          t.dueDate!.day,
        );
        return !d.isAfter(today);
      }).toList();

      // debugPrint("📱 activeTodos数量=${activeTodos.length}");

      // 普通待办通知的 ID 是 12345，特殊待办通知的 ID 是 todo.id.hashCode
      const int normalTodoNotifId = 12345;

      // 检测是否为特殊待办
      bool isSpecialTodo(String title) =>
          ItemSemanticsService.specialTodoTypeForTitle(title) != 'default';

      TodoItem? currentTodo;

      if (notifId == null || notifId == normalTodoNotifId) {
        // 普通待办通知：完成第一个未完成的**普通**待办（跳过特殊待办）
        for (var t in activeTodos) {
          if (!t.isDone && !t.isSkipped && !isSpecialTodo(t.title)) {
            currentTodo = t;
            break;
          }
        }
        // debugPrint("📱 普通待办通知，完成第一个未完成的普通待办: ${currentTodo?.title}");
      } else {
        // 特殊待办通知：通过 notifId 找到对应的待办
        currentTodo = activeTodos
            .where((t) => t.id.hashCode == notifId && !t.isDone && !t.isSkipped)
            .firstOrNull;
        // debugPrint("📱 特殊待办通知，找到待办: ${currentTodo?.title}");
      }

      // 找不到待办，不执行任何操作
      final todoToComplete = currentTodo;
      if (todoToComplete == null) {
        // debugPrint("找不到对应的待办: notifId=$notifId");
        return;
      }

      // debugPrint("📱 准备完成待办: ${todoToComplete.title}");

      // 取消特殊待办的通知
      await NotificationService.cancelSpecialTodoNotification(
        todoToComplete.id.hashCode,
      );

      todoToComplete.isDone = true;
      todoToComplete.markAsChanged();
      if (mounted) {
        setState(() {
          _todos.sort((a, b) => a.isDone == b.isDone ? 0 : (a.isDone ? 1 : -1));
          _todoDataRevision++;
        });
      }

      // 🚀 跨端联动：完成待办的同时，告知云端停止对应的番茄钟（如果有设备在观察的话）
      PomodoroSyncService().sendStopSignal(
        todoUuid: todoToComplete.id,
        sessionUuid: _localPomodoro?.sessionUuid,
      );

      // 🚀 Uni-Sync 4.0 优化：改用单条原子化更新，性能提升显著
      await StorageService.updateSingleTodo(widget.username, todoToComplete);

      // 注意：共享文件的更新逻辑可保持异步，不阻塞主线程交互
      unawaited(() async {
        final allTodos = await StorageService.getTodos(widget.username);
        await _saveTodosToSharedFile(allTodos);
      }());

      if (!mounted) return;

      // 通知 Island 检查提醒并刷新槽位缓存
      FloatWindowService.triggerReminderCheck();
      FloatWindowService.invalidateSlotCache();

      _syncTodoNotification();
      await WidgetService.updateTodoWidget(_todos);

      if (mounted) {
        AppSnackBars.showSnackBar(
          context,
          SnackBar(
            content: Text('已完成: ${todoToComplete.title}'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } finally {
      _completingNotificationKeys.remove(completionKey);
    }
  }
}
