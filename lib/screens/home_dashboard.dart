import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_zoom_drawer/flutter_zoom_drawer.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'dart:async';

import '../widgets/home_dashboard_banner_layout.dart';
import '../widgets/home_drawer_menu.dart';
import '../widgets/ai_water_border.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/manual_sync_dialog.dart';

import 'dart:math';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:palette_generator_plus/palette_generator_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/search_service.dart';
import '../utils/page_transitions.dart';
import '../utils/pomodoro_display_tick_schedule.dart';
import '../utils/app_scroll_behavior.dart';
import '../utils/text_utils.dart';

// 引入服务和模型
import '../models.dart';
import '../models/home_section_display_options.dart';
import '../models/todo_editor_save_result.dart';
import '../models/todo_create_save_result.dart';
import '../models/chat_message.dart';
import '../storage_service.dart';
import '../update_service.dart';
import '../services/api_service.dart';
import '../services/app_memory_monitor.dart';
import '../services/home_display_settings_service.dart';
import '../services/lan_sync_service.dart';
import '../services/github_resource_service.dart';
import '../services/background_notification_service.dart';
import '../services/countdown_reminder_helper.dart';
import '../services/notification_service.dart';
import '../services/todo_notification_policy.dart';
import '../services/todo_editor_save_service.dart';
import '../services/todo_lww_service.dart';
import '../services/widget_service.dart';
import '../services/screen_time_service.dart';
import '../services/permission_request_coordinator.dart';
import '../services/macos_pomodoro_status_bar_service.dart';
import '../services/course_service.dart';
import '../services/course_calendar_adjustment_service.dart';
import '../utils/semester_week_context.dart';
import '../services/external_share_handler.dart';
import '../services/browser_file_service.dart';
import '../services/island_todo_snapshot.dart';
import '../services/wallpaper_cache_service.dart';
import '../services/wallpaper_url_selector.dart';
import '../services/pomodoro_service.dart';
import '../services/pomodoro_control_service.dart';
import '../services/pomodoro_sync_service.dart';
import '../services/focus_do_not_disturb_service.dart';
import '../services/reminder_schedule_service.dart';
import '../services/float_window_service.dart';
import '../services/item_semantics_service.dart';
import '../services/storage/app_settings_storage.dart';
import '../services/conflict_visibility_service.dart';
import '../services/ai_todo_action_executor.dart';
import '../services/ai_todo_chat_launcher.dart';
import '../services/llm_service.dart';
import '../services/mimo_asr_service.dart';
import '../services/minor_mode_service.dart';
import '../widgets/quick_voice_chat_sheet.dart';
import '../widgets/quick_voice_chat_guide.dart';
import '../widgets/quick_voice_gesture.dart';
import 'settings/llm_config_page.dart';
import 'settings/pages/ai_assistant_settings_page.dart';
import '../services/ai_recognition_chat_bridge.dart';
import '../services/chat_storage_service.dart';
import '../services/daily_ai_suggestion_service.dart';
import '../services/liquid_glass_effect_service.dart';
import '../widgets/daily_ai_suggestion_card.dart';
import '../services/recognized_todo_adapter.dart';
import '../utils/app_platform.dart';
import '../utils/json_value_parser.dart';
import '../utils/local_image_provider.dart';
import '../utils/system_ui_style.dart';
import '../utils/sync_error_formatter.dart';

// 引入其他页面
import 'screen_time_detail_screen.dart';
import 'math_menu_screen.dart';
import 'home_settings_screen.dart';
import 'feature_guide_screen.dart';
import 'settings/device_calendar_read_page.dart';
import 'todo_confirm_screen.dart';
import 'add_todo_screen.dart';
import 'fixed_schedule_editor_screen.dart';
import 'course_screens.dart';
import 'course_calendar_adjustment_screen.dart';
import 'time_log_screen.dart';
import 'band_sync_screen.dart';
import 'conflict_inbox_screen.dart';
import 'team_management_screen.dart';
import 'personal_timeline_screen.dart';
import '../features/journal/screens/journal_home_screen.dart';
import '../features/journal/screens/journal_editor_screen.dart';
// 引入拆分后的组件
import '../widgets/home_sections.dart';
import '../widgets/home_app_bar.dart';
import '../widgets/home_dashboard_scroll_section.dart';
import '../widgets/windows_dashboard_scroll_coordinator.dart';
import '../widgets/stable_image_decode_size.dart';
import '../widgets/countdown_section_widget.dart';
import '../widgets/todo_section_widget.dart';
import '../widgets/pomodoro_today_section.dart';
import '../widgets/plan_block_today_section.dart';
import '../widgets/plan_block_editor_sheet.dart';
import '../services/plan_review_repository.dart';
import '../services/home_agenda_repository.dart';
import '../features/habits/screens/habit_center_screen.dart';
import '../features/habits/screens/habit_edit_screen.dart';
import '../features/finance/screens/finance_home_screen.dart';
import '../features/finance/screens/finance_entry_screen.dart';
import '../features/finance/models/finance_models.dart';
import '../features/finance/services/finance_automation_service.dart';
import '../features/finance/widgets/finance_today_section.dart';
import '../features/habits/services/habit_reminder_service.dart';
import '../features/habits/widgets/habit_today_section.dart';
import '../features/health/huawei/huawei_health_sync_service.dart';
import '../features/health/huawei/huawei_login_screen.dart';
import '../features/health/models/wearbar_health_status.dart';
import '../features/health/screens/health_dashboard_screen.dart';
import '../features/health/services/wearbar_health_service.dart';
import '../features/health/widgets/health_today_section.dart';
import '../features/thirty_day_challenge/repositories/thirty_day_challenge_repository.dart';
import '../features/thirty_day_challenge/models/thirty_day_challenge.dart';
import '../features/thirty_day_challenge/screens/challenge_center_screen.dart';
import '../features/thirty_day_challenge/screens/new_challenge_screen.dart';
import '../features/thirty_day_challenge/services/clipboard_share_detector.dart';
import '../widgets/conflict_alert_dialog.dart';
import '../widgets/sync_status_banner.dart'; // 🚀 引入
import '../widgets/sticky_announcement_banner.dart'; // 🚀 引入
import 'pomodoro_screen.dart';
import 'pomodoro/pomodoro_entry_intent.dart';
import 'todo_plan_screen.dart';
// 🚀 引入
// 🚀 引入
import '../widgets/global_search_overlay.dart';
import '../widgets/personal_timeline_section.dart';
import '../widgets/coach_mark_overlay.dart';
import '../widgets/home_bottom_navigation_content.dart';
import '../widgets/app_status_toast.dart';
import '../services/feature_tip_service.dart';
import '../services/onboarding_checklist_service.dart';
import '../services/device_calendar_read_service.dart';
import '../services/home_layout_service.dart';
import '../widgets/floating_bottom_bar.dart';
import '../widgets/onboarding_checklist_card.dart';
import '../widgets/optional_liquid_glass_surface.dart';
import '../utils/app_dialogs.dart';
import 'help/feature_explorer_screen.dart';
import '../utils/calendar_date_math.dart';

part 'home_dashboard_ai.dart';
part 'home_dashboard_contract.dart';
part 'home_dashboard_lifecycle.dart';
part 'home_dashboard_navigation.dart';
part 'home_dashboard_pomodoro.dart';
part 'home_dashboard_banner.dart';
part 'home_dashboard_data.dart';
part 'home_dashboard_persistence.dart';
part 'home_dashboard_wallpaper.dart';
part 'home_dashboard_view.dart';
part 'home_dashboard_view_actions.dart';
part 'home_dashboard_view_widgets.dart';

const _homeFocusTabIndex = 4;
const String _defaultWallpaperAsset = 'assets/images/default_wallpaper.webp';

class HomeDashboard extends StatefulWidget {
  final String username;
  final PlanReviewRepository? planReviewRepository;
  final HomeAgendaRepository? agendaRepository;
  const HomeDashboard({
    super.key,
    required this.username,
    this.planReviewRepository,
    this.agendaRepository,
  });

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

abstract class _HomeDashboardStateBase extends State<HomeDashboard>
    with WidgetsBindingObserver, _HomeDashboardContract {
  late final PermissionRequestCoordinator _permissionCoordinator;
  final GitHubResourceService _githubResourceService = GitHubResourceService();
  // === 状态变量 ===
  List<CountdownItem> _countdowns = [];
  int _countdownsDataRevision = 0;
  List<TodoItem> _todos = [];
  List<TodoGroup> _todoGroups = [];
  List<ConflictInfo> _latestSyncConflicts = [];
  Map<String, dynamic> _mathStats = {};
  List<dynamic> _screenTimeStats = [];
  Map<String, dynamic> _dashboardCourseData = {
    'title': '课程提醒',
    'courses': <CourseItem>[],
  };
  int _dashboardCourseDataRefreshRevision = 0;

  bool _hasUsagePermission = true;
  final ValueNotifier<bool> _isSyncingNotifier = ValueNotifier<bool>(false);
  bool get _isSyncing => _isSyncingNotifier.value;
  String? _wallpaperUrl = _defaultWallpaperAsset;
  Color? _wallpaperDominantColor;
  String? _extractedWallpaperUrl;
  String? _wallpaperCopyright;
  bool _wallpaperShow = true;
  bool _isLoadingScreenTime = true;
  bool _isThirtyDayChallengeActive = false;
  int _screenTimeLoadGeneration = 0;
  int _thirtyDayChallengeCompletedCount = 0;
  int _thirtyDayChallengeTaskCount = 30;
  String _thirtyDayChallengeTitle = ThirtyDayChallengeState.defaultTitle;
  DateTime? _lastScreenTimeSync;
  String _currentGreeting = "";
  bool _semesterEnabled = false;
  DateTime? _semesterStart;
  DateTime? _semesterEnd;
  int? _currentSemesterWeek;
  Map<String, dynamic> _homeTextConfig = {};

  List<String> _leftSections = HomeLayoutService.defaultOrder(
    HomeLayoutTarget.wideLeft,
  );
  List<String> _rightSections = HomeLayoutService.defaultOrder(
    HomeLayoutTarget.wideRight,
  );
  List<String> _mobileHomeSections = HomeLayoutService.defaultOrder(
    HomeLayoutTarget.mobileHome,
  );
  List<String> _mobileFocusSections = HomeLayoutService.defaultOrder(
    HomeLayoutTarget.mobileFocus,
  );
  int _habitDisplayLimit = HomeLayoutService.defaultHabitDisplayLimit;

  Map<String, bool> _sectionVisibility = {
    'agenda': true,
    'agendaSchedules': true,
    'agendaPlans': true,
    'countdowns': true,
    'todos': true,
    'screenTime': true,
    'math': true,
    'pomodoro': true,
    'timeline': true,
    'habits': true,
    'health': true,
    'finance': true,
  };
  Timer? _dashboardMinuteTimer;
  final Set<String> _coursesWithScheduledAlarms = {};
  final Set<String> _todosWithScheduledAlarms = {};
  String? _activeCourseNotificationKey;
  final Set<int> _activeTodoNotifIds = {};
  bool _isCheckingUpcomingEvents = false;
  bool _upcomingEventsCheckPending = false;
  Timer? _todoPersistDebounce;
  Completer<void>? _todoPersistDebounceCompleter;
  Future<void> _todoPersistChain = Future.value();
  List<TodoItem>? _pendingTodosToPersist;
  List<TodoItem>? _persistingTodosSnapshot;
  final GlobalKey<TodoSectionWidgetState> _todoSectionKey = GlobalKey();
  final GlobalKey _settingsButtonKey = GlobalKey();
  final GlobalKey _syncButtonKey = GlobalKey();
  final GlobalKey _pomodoroCardKey = GlobalKey(); // 恢复：用于卡片动画源
  final GlobalKey _addCountdownKey = GlobalKey(); // 🚀 新增：倒数日添加按钮
  final GlobalKey _timelineCardKey = GlobalKey(); // 🚀 新增：专注Tab时间轴
  final GlobalKey _mathCardKey = GlobalKey();
  final GlobalKey _screenTimeCardKey = GlobalKey();
  final GlobalKey _habitsCardKey = GlobalKey();
  final GlobalKey _healthCardKey = GlobalKey();
  final GlobalKey _focusBannerKey = GlobalKey();
  final GlobalKey _homePomodoroActionKey = GlobalKey();
  final GlobalKey _financeCardKey = GlobalKey();
  final GlobalKey _homeAddActionKey = GlobalKey();
  StreamSubscription<LanSyncResult>? _lanSyncCompletedSub;
  bool _suppressNextLanToast = false;
  final GlobalKey _courseButtonKey = GlobalKey();

  // 🚀 新增：首页引导用的新增 Keys
  final GlobalKey _todoFolderKey = GlobalKey();
  final GlobalKey _todoHistoryKey = GlobalKey();
  final GlobalKey _countdownHistoryKey = GlobalKey();
  final GlobalKey _todayPlanChartKey = GlobalKey();
  final GlobalKey _dashboardBackdropViewportKey = GlobalKey();
  final PreblurredWallpaperController _preblurredWallpaperController =
      PreblurredWallpaperController();
  ImageProvider<Object>? _lastPreblurredProvider;
  String? _lastPreblurredUrl;
  Size _lastPreblurredViewportSize = Size.zero;
  bool _lastPreblurredShowWallpaper = false;
  bool _preblurredSyncScheduled = false;
  // 独立刷新信号，避免单一计数器同时触发多个重型模块
  final ValueNotifier<int> _scheduleRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _timelineRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _pomodoroRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _habitsRevision = ValueNotifier<int>(0);
  final ValueNotifier<DailyAiSuggestionSnapshot> _dailyAiSuggestionNotifier =
      ValueNotifier<DailyAiSuggestionSnapshot>(
        const DailyAiSuggestionSnapshot(),
      );
  final ValueNotifier<WearBarHealthStatus?> _wearBarHealthNotifier =
      ValueNotifier<WearBarHealthStatus?>(null);
  final ValueNotifier<bool> _huaweiNeedsLoginNotifier = ValueNotifier<bool>(
    false,
  );
  int _todoDataRevision = 0;

  Future<void> _extractColorFromProvider(
    ImageProvider provider,
    String url,
  ) async {
    if (_extractedWallpaperUrl == url || _wallpaperUrl != url) return;
    _extractedWallpaperUrl = url;
    try {
      // 缩小图片尺寸可大幅提升解析速度，防止卡顿和 OOM 取色失败
      final resizedProvider = ResizeImage(provider, width: 256);
      final palette = await PaletteGenerator.fromImageProvider(
        resizedProvider,
        maximumColorCount: 16,
        // 保持与原版 palette_generator 一致的取色结果。
        quantizer: const LegacyQuantizer(),
      );
      if (!mounted || _wallpaperUrl != url) {
        if (mounted && _extractedWallpaperUrl == url) {
          _extractedWallpaperUrl = null;
        }
        return;
      }
      if (mounted) {
        setState(() {
          // 增加多级降级策略，确保一定能取到颜色
          _wallpaperDominantColor =
              palette.dominantColor?.color ??
              palette.vibrantColor?.color ??
              palette.mutedColor?.color ??
              palette.lightVibrantColor?.color ??
              palette.darkVibrantColor?.color ??
              (palette.colors.isNotEmpty ? palette.colors.first : null);

          StorageService.setAppWallpaperColor(_wallpaperDominantColor);
        });
      }
    } catch (e) {
      // debugPrint("Failed to extract color: $e");
    }
  }

  ImageProvider<Object>? _localWallpaperProviderFor(String url);

  void _scheduleWallpaperColorExtraction(ImageProvider provider, String url);

  final ValueNotifier<int> _selectedTabIndexNotifier = ValueNotifier<int>(0);
  int get _selectedTabIndex => _selectedTabIndexNotifier.value;
  bool _focusTabVisited = false;
  final ValueNotifier<double> _homeHeaderExtentNotifier = ValueNotifier<double>(
    122.0,
  );
  final ValueNotifier<double> _focusHeaderExtentNotifier =
      ValueNotifier<double>(0.0);
  Widget? _cachedDrawerMenu;
  String? _cachedDrawerUsername;
  String? _cachedDrawerTimeSalutation;
  int? _cachedDrawerTeamPendingCount;
  bool? _cachedDrawerHasTeamConflictDot;

  // 待确认的事项数据（从图片识别来）
  Map<String, dynamic>? _pendingTodoConfirm;
  // 图片识别完成后，聊天桥接刷新和外部分享回调可能同时请求打开
  // 同一批记账草案；所有入口必须共用这把导航锁。
  bool _isOpeningFinanceDrafts = false;

  // ── 跨端专注感知 ──
  CrossDevicePomodoroState? _remotePomodoro; // 其他设备正在进行的专注
  Timer? _remotePomodoroTicker;
  bool _isDashboardInForeground = true;
  bool get _canRunDashboardPomodoroTickers;
  int _remotePomodoroRemaining = 0;
  StreamSubscription? _remotePomodoroSub;
  StreamSubscription? _connStateSub; // 🚀 兼容性修复：改为通配订阅类型
  final _syncService = PomodoroSyncService();
  void Function(CrossDevicePomodoroState)? _staleSyncFocusHandler;
  String _deviceId = '';
  bool _hasShownUpdate = false;
  bool _hasCheckedHolidayPreset = false;
  bool _showCoachMarks = false;
  Future<void>? _startupPromptsFuture;
  bool _startupPromptsCompleted = false;
  TeamAnnouncement? _activeAnnouncement; // 🚀 新增：当前置顶公告

  // ── 本地专注状态 ──
  PomodoroRunState? _localPomodoro;
  List<TodoPlanBlock> _planBlocks = [];
  List<FixedScheduleItem> _fixedSchedules = [];
  final Set<DataRefreshDomain> _pendingReloadDomains = <DataRefreshDomain>{};
  Timer? _dashboardLoadRetryTimer;
  int _dashboardLoadRetryAttempt = 0;

  final List<StreamSubscription<MethodCall>> _notifSubs = [];
  bool _navigatingToPomodoro = false;
  Route<dynamic>? _pomodoroRoute;
  int _lastPomodoroNavigateMs = 0;
  final Set<String> _updatedByOthersTodoIds = <String>{};
  int _remoteTodoHighlightSignal = 0;
  Timer? _remoteTodoHighlightTimer;
  int _teamPendingCount = 0; // 🚀 Uni-Sync 4.0: 团队待处理消息数
  bool _hasTeamConflictDot = false;
  String? _currentSelectedTeamUuid; // 🚀 选中的团队 ID
  String? _currentSelectedTeamName; // 🚀 选中的团队名称
  final Set<int> _handledForegroundNotificationIds = <int>{};
  Timer? _localPomodoroTicker;
  int _localPomodoroRemaining = 0;
  StreamSubscription<PomodoroRunState?>? _localPomodoroSub; // 🚀 新增：本地专注状态订阅
  StreamSubscription<MacIslandCommand>? _macIslandCommandSub;
  StreamSubscription<MacPomodoroAction>? _macIslandActionSub;
  Timer? _collaborativeSyncDebouncer; // 🚀 协同同步防抖器
  Timer? _syncWatchdogTimer;
  int _syncAttemptGeneration = 0;
  Timer? _todoNotificationDebouncer;
  Timer? _teamPendingDebouncer;
  Timer? _announcementDebouncer;
  Timer? _todoWidgetDebouncer;
  Timer? _reminderScheduleDebouncer;
  final ValueNotifier<int> _pomodoroTickNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _pomodoroDisplayTickNotifier = ValueNotifier<int>(0);

  // 🚀 Granular Refresh Notifiers
  late final ValueNotifier<List<TodoItem>> _todosNotifier;
  late final ValueNotifier<List<TodoGroup>> _groupsNotifier;
  late final ValueNotifier<Map<String, dynamic>> _courseDataNotifier;
  late final ValueNotifier<List<CountdownItem>> _countdownsNotifier;
  late final ValueNotifier<Map<String, dynamic>> _mathStatsNotifier;

  final ValueNotifier<bool> _isGlobalLoadingNotifier = ValueNotifier<bool>(
    false,
  );
  bool _isDashboardLoadInProgress = false;

  // 🚀 GlobalKeys for Zoom Animations
  final GlobalKey _searchButtonKey = GlobalKey();
  final GlobalKey _teamsButtonKey = GlobalKey();
  final GlobalKey _aiButtonKey = GlobalKey();
  final GlobalKey _courseCenterKey = GlobalKey();
  final GlobalKey _menuKey = GlobalKey(); // 🚀 新增：侧边栏菜单按钮

  // 壁纸与搜索状态属于页面基础状态，避免散落在视图分片中。
  int _wallpaperRetryCount = 0;
  List<String> _randomWallpaperUrls = [];
  bool _isWallpaperLoadingError = false;
  VoidCallback? _wallpaperShowListener;
  VoidCallback? _wallpaperUrlListener;
  bool _isSearchOpen = false;
  bool _isCheckingClipboardShare = false;
  bool _isClipboardShareDialogVisible = false;
  String? _lastClipboardShareSignature;
}

class _HomeDashboardState extends _HomeDashboardStateBase
    with
        _HomeDashboardAiMixin,
        _HomeDashboardLifecycleMixin,
        _HomeDashboardNavigationMixin,
        _HomeDashboardPomodoroMixin,
        _HomeDashboardBannerMixin,
        _HomeDashboardDataMixin,
        _HomeDashboardPersistenceMixin,
        _HomeDashboardWallpaperMixin,
        _HomeDashboardViewActionsMixin,
        _HomeDashboardViewMixin {}

/// 🚀 首页 Banner 事件模型
class HomeBannerEvent {
  final String
  type; // 'pomodoro', 'course', 'todo', 'special_todo', 'plan_block'
  final String title;
  final String? subtitle; // 地点或备注
  final String label; // e.g. "正在进行的课程"
  final String timeInfo; // 时间段或倒计时
  final Color baseColor;
  final String icon;
  final VoidCallback onTap;
  final int priority;
  final bool isTeam;
  final String? actionLabel; // 右侧操作按钮文字
  final IconData? actionIcon; // 右侧操作按钮图标
  final VoidCallback? onAction; // 右侧操作按钮回调

  HomeBannerEvent({
    required this.type,
    required this.title,
    this.subtitle,
    required this.label,
    required this.timeInfo,
    required this.baseColor,
    required this.icon,
    required this.onTap,
    required this.priority,
    this.isTeam = false,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });
}

class _WallpaperNetworkImage extends StatefulWidget {
  final String url;
  final VoidCallback onSuccess;
  final VoidCallback onError;
  final void Function(ImageProvider)? onImageProvider;

  const _WallpaperNetworkImage({
    required this.url,
    required this.onSuccess,
    required this.onError,
    this.onImageProvider,
  });

  @override
  State<_WallpaperNetworkImage> createState() => _WallpaperNetworkImageState();
}

class _WallpaperNetworkImageState extends State<_WallpaperNetworkImage> {
  bool _reported = false;

  @override
  void didUpdateWidget(covariant _WallpaperNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _reported = false;
    }
  }

  void _reportSuccess(ImageProvider provider) {
    if (_reported) return;
    _reported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onSuccess();
      widget.onImageProvider?.call(provider);
    });
  }

  void _reportFailure() {
    if (_reported) return;
    _reported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onError();
      widget.onImageProvider?.call(const AssetImage(_defaultWallpaperAsset));
    });
  }

  @override
  Widget build(BuildContext context) {
    if (AppPlatform.isWindows) {
      return StableImageDecodeSize(
        builder: (_, width, height) => _buildImage(width, height),
      );
    }
    final media = MediaQuery.sizeOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (media.width * pixelRatio)
        .round()
        .clamp(1, 4096)
        .toInt();
    final cacheHeight = (media.height * pixelRatio)
        .round()
        .clamp(1, 4096)
        .toInt();
    return _buildImage(cacheWidth, cacheHeight);
  }

  Widget _buildImage(int cacheWidth, int cacheHeight) {
    return CachedNetworkImage(
      imageUrl: widget.url,
      cacheManager: WallpaperCacheService.cacheManager,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      fadeInDuration: const Duration(milliseconds: 350),
      useOldImageOnUrlChange: true,
      httpHeaders: const {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36',
      },
      imageBuilder: (context, provider) {
        _reportSuccess(provider);
        return Image(
          image: provider,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          color: const Color(0x66000000),
          colorBlendMode: BlendMode.srcOver,
        );
      },
      placeholder: (context, url) => Image.asset(
        _defaultWallpaperAsset,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        color: const Color(0x66000000),
        colorBlendMode: BlendMode.srcOver,
      ),
      errorWidget: (context, url, error) {
        _reportFailure();
        return Image.asset(
          _defaultWallpaperAsset,
          fit: BoxFit.cover,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          color: const Color(0x66000000),
          colorBlendMode: BlendMode.srcOver,
        );
      },
    );
  }
}
