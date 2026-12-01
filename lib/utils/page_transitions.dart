import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/feature_tip_service.dart';
import 'app_dialogs.dart';
import 'app_image_filters.dart';
import 'app_performance_monitor.dart';

const _pageLayerCurve = Cubic(0.4, 0.65, 0.25, 1.0);
// The route animation runs from 1.0 to 0.0 while a container transform
// closes. An ease-in curve in route coordinates therefore makes the visible
// collapse start decisively and settle into the source container.
const _containerTransformReverseCurve = Cubic(0.5, 0.0, 0.75, 0.0);
const _defaultPageLayerBackgroundMask = 0.24;
const _defaultPageLayerMaxBlur = 12.0;
const _defaultContainerContentStart = 0.28;
const _epsilon = 0.001;
// Limit the maximum interactive progress for the predictive back gesture.
// 0.15 means the route progress drops from 1.0 to 0.85 (shrinks to 85%).
const _predictiveBackMaxInteractiveProgress = 0.50;

BorderRadius _screenCornerRadiiForContext(BuildContext context) {
  final mediaQuery = MediaQuery.maybeOf(context);
  final reportedRadii = mediaQuery?.displayCornerRadii;
  if (reportedRadii != null) {
    return reportedRadii;
  }

  // displayCornerRadii is currently unavailable on iOS, desktop and Android
  // versions before API 31. Keep the old heuristic as a fallback, but use
  // logical pixels here; FlutterView.padding is in physical pixels.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final topPadding =
      mediaQuery?.padding.top ?? view.padding.top / view.devicePixelRatio;
  final fallbackRadius = topPadding > 30
      ? 24.0
      : topPadding > 20
      ? 16.0
      : 12.0;
  return BorderRadius.circular(fallbackRadius);
}

bool _hasVisibleCornerRadius(BorderRadius radius) {
  return radius.topLeft.x > 0.5 ||
      radius.topRight.x > 0.5 ||
      radius.bottomRight.x > 0.5 ||
      radius.bottomLeft.x > 0.5;
}

/// Raw progress of the predictive back gesture currently driving the
/// top-most route (0.0–1.0, 0.0 when idle). Only one gesture runs at a time,
/// so this is shared across all route transitions.
///
/// Two reasons this cannot be derived inside the transition itself:
/// 1. Flutter drives predictive back by assigning `_controller.value`
///    directly, so [AnimationStatus] stays completed during the drag and only
///    flips to reverse once the pop starts.
/// 2. The route curve eases out near 1.0, swallowing the small progress
///    deltas of a drag — corners must follow the raw gesture progress.
final ValueNotifier<double> _predictiveBackGestureProgress =
    ValueNotifier<double>(0.0);

class _AnimSettings {
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static bool enabled = true;
  static bool systemPowerSaveMode = false;
  static bool lazyLoad = true;
  static bool screenRadius = true;
  static bool layerBlur = false;
  static bool motionBlur = false;
  static bool predictiveBack = true;
  static int duration = 500;
  static int pageLayerDepth = 60;
  static int containerContentStart = 28;
  static bool _loaded = false;

  static Future<void> ensureLoaded() => _loaded ? Future<void>.value() : load();

  static Future<void> load() async {
    try {
      final prefs = await _prefs();
      final isAndroid =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      enabled = prefs.getBool('enable_animations') ?? true;
      lazyLoad = prefs.getBool('enable_lazy_load') ?? true;
      PageTransitions.skeletonScreenEnabledNotifier.value =
          prefs.getBool('enable_skeleton_screen') ?? true;
      screenRadius = prefs.getBool('enable_screen_radius') ?? true;
      layerBlur = prefs.getBool('enable_layer_blur') ?? false;
      motionBlur = prefs.getBool('enable_motion_blur') ?? false;
      predictiveBack = prefs.getBool('enable_predictive_back') ?? true;
      // Android defaults to the performance-first profile. It keeps short,
      // useful transitions but avoids spending the first frames on expensive
      // layer composition on lower-end devices.
      duration = prefs.getInt('animation_duration') ?? 500;
      pageLayerDepth =
          prefs.getInt('page_layer_depth') ?? (isAndroid ? 18 : 60);
      containerContentStart =
          prefs.getInt('container_content_start') ?? (isAndroid ? 12 : 28);
      _loaded = true;
      revision.value = revision.value + 1;
    } catch (_) {}
  }

  static Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  static bool get animationsEnabled => enabled && !systemPowerSaveMode;

  static bool get usePredictiveBack =>
      animationsEnabled &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      predictiveBack;

  static double get depthFactor => (pageLayerDepth / 100).clamp(0.0, 1.0);

  static double get backgroundMask =>
      _defaultPageLayerBackgroundMask * depthFactor;

  static double get backgroundBlur => layerBlur && !systemPowerSaveMode
      ? _defaultPageLayerMaxBlur * depthFactor
      : 0.0;

  static double motionBlurFor(double progress) {
    if (!motionBlur || systemPowerSaveMode) return 0.0;
    final clamped = progress.clamp(0.0, 1.0);
    final peak = 1.0 - ((clamped - 0.5).abs() * 2.0).clamp(0.0, 1.0);
    return 7.0 * peak;
  }

  static double get contentStart {
    final value = containerContentStart / 100;
    return value.clamp(0.0, 0.6);
  }
}

class PageTransitions {
  static final ValueNotifier<bool> skeletonScreenEnabledNotifier =
      ValueNotifier<bool>(true);

  /// Overlay transitions share the same motion policy as page transitions.
  static Duration containerDuration({bool reverse = false}) =>
      _AnimSettings.animationsEnabled
      ? Duration(
          milliseconds: (_AnimSettings.duration * (reverse ? 0.75 : 1)).round(),
        )
      : Duration.zero;

  static Curve get containerCurve => _pageLayerCurve;
  static Curve get containerReverseCurve => _containerTransformReverseCurve;
  static Future<void> init() => _AnimSettings.load();

  /// Applies Android's transient system Battery Saver state without changing
  /// the user's persisted animation preferences.
  static void setPowerSaveMode(bool enabled) {
    final changed = _AnimSettings.systemPowerSaveMode != enabled;
    _AnimSettings.systemPowerSaveMode = enabled;
    if (enabled) _predictiveBackGestureProgress.value = 0.0;
    if (changed) {
      _AnimSettings.revision.value = _AnimSettings.revision.value + 1;
    }
  }

  static bool get isPowerSaveMode => _AnimSettings.systemPowerSaveMode;

  static bool get animationsEnabled => _AnimSettings.animationsEnabled;

  /// 原始目标页面类型名（子串匹配）到遮罩图标的映射。
  ///
  /// 越具体的条目放越前面；未命中的页面回退到通用玻璃图标。
  static const List<(String, IconData)> _placeholderIcons = [
    // ── 课程 / 日历 ──
    ('WeeklyCourseScreen', Icons.calendar_month_rounded),
    ('CourseScreensGrid', Icons.calendar_month_rounded),
    ('CourseDetailScreen', Icons.calendar_month_rounded),
    ('DeviceCalendarEventDetailScreen', Icons.phone_android_rounded),
    ('CourseSettingsPage', Icons.calendar_month_rounded),
    ('FixedScheduleEditorScreen', Icons.calendar_month_rounded),
    ('FixedScheduleDetailScreen', Icons.event_available_rounded),
    ('FixedScheduleRelatedTodoPickerScreen', Icons.link_rounded),
    // ── 待办 ──
    ('AddTodoScreen', Icons.add_task_rounded),
    ('TodoConfirmScreen', Icons.add_task_rounded),
    ('TodoEditScreen', Icons.edit_note_rounded),
    ('TodoDetailScreen', Icons.task_alt_rounded),
    ('RecurrenceSeriesMergePage', Icons.event_repeat_rounded),
    ('TodoPlanScreen', Icons.event_note_rounded),
    ('HistoricalTodosScreen', Icons.history_rounded),
    ('FolderManageScreen', Icons.folder_open_rounded),
    // ── 番茄钟 ──
    ('PomodoroTagDetailScreen', Icons.label_rounded),
    ('PomodoroDetailScreen', Icons.timer_outlined),
    ('PomodoroScreen', Icons.timer_outlined),
    ('PlanBlockStatsScreen', Icons.donut_large_rounded),
    ('MathMenuScreen', Icons.functions),
    // ── 习惯 ──
    ('HabitCenterScreen', Icons.repeat_rounded),
    ('HabitEditScreen', Icons.edit_calendar_rounded),
    ('HabitDetailScreen', Icons.replay_circle_filled_rounded),
    // ── 团队 ──
    ('TeamManagementScreen', Icons.groups_rounded),
    ('TeamMessageCenterScreen', Icons.forum_rounded),
    ('TeamAnnouncementScreen', Icons.campaign_rounded),
    ('TeamInvitationScreen', Icons.person_add_alt_1_rounded),
    // ── 时间线 / 看板 ──
    ('PersonalTimelineScreen', Icons.timeline_rounded),
    ('UnifiedWaterfallScreen', Icons.space_dashboard_outlined),
    ('TimeLogDetailScreen', Icons.receipt_long_rounded),
    ('TimeLogScreen', Icons.receipt_long_rounded),
    ('AppBoardScreen', Icons.grid_view_outlined),
    // ── 成就 / 挑战 ──
    ('MedalWallPage', Icons.military_tech_rounded),
    ('MedalRecommendationCard', Icons.military_tech_rounded),
    ('ChallengeCenterScreen', Icons.auto_awesome_rounded),
    ('ThirtyDayChallengeScreen', Icons.local_fire_department_rounded),
    // ── 数据 / 同步 ──
    ('ConflictInboxScreen', Icons.rule_rounded),
    ('DataExportPage', Icons.ios_share_rounded),
    ('DataImportPage', Icons.download_for_offline_rounded),
    ('AutoBackupPage', Icons.backup_outlined),
    ('BandSyncScreen', Icons.watch_rounded),
    ('ServerChoicePage', Icons.dns_rounded),
    ('DeviceVersionDetailPage', Icons.smartphone_rounded),
    ('ScreenTimeDetailScreen', Icons.hourglass_top_rounded),
    ('GlobalSearchOverlay', Icons.search_rounded),
    // ── 设置族（具体页在前，通用 SettingsPage 在后）──
    ('AnimationSettingsPage', Icons.animation_rounded),
    ('NotificationSettingsPage', Icons.notifications_active_rounded),
    ('PreferenceSettingsPage', Icons.tune_rounded),
    ('HomeTextConfigPage', Icons.text_fields_rounded),
    ('HomeLayoutSettingsPage', Icons.dashboard_customize_rounded),
    ('SidebarMenuSettingsPage', Icons.menu_rounded),
    ('WallpaperSettingsPage', Icons.wallpaper_rounded),
    ('LlmConfigPage', Icons.smart_toy_outlined),
    ('McpIntroductionPage', Icons.cable_rounded),
    ('PrivacyPolicyPage', Icons.privacy_tip_outlined),
    ('AboutScreen', Icons.info_outline_rounded),
    ('HelpCenterScreen', Icons.help_center_rounded),
    ('FeatureGuideScreen', Icons.menu_book_rounded),
    ('AiAssistantTutorialScreen', Icons.auto_awesome_outlined),
    ('TodoChatScreen', Icons.chat_bubble_outline_rounded),
    ('LoginScreen', Icons.person_outline_rounded),
    ('ShareViewScreen', Icons.share_outlined),
    ('SettingsScreen', Icons.settings_outlined),
    ('SettingsPage', Icons.settings_outlined),
    ('PreferenceSettingsPage', Icons.settings_outlined),
  ];

  /// 按原始目标页面类型返回懒加载占位遮罩的语义图标；未登记页面回退
  /// 到通用图标。不要把 PageRoute.buildTransitions 收到的 child 传进来，
  /// 因为 Flutter 会先用路由内部组件包装它。
  static IconData placeholderIconFor(Widget widget) {
    final typeName = widget.runtimeType.toString();
    for (final (needle, icon) in _placeholderIcons) {
      if (typeName.contains(needle)) return icon;
    }
    return Icons.blur_on_rounded;
  }

  static const PageTransitionsTheme theme = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: _PageLayerMaterialPageTransitionsBuilder(),
      TargetPlatform.iOS: _PageLayerMaterialPageTransitionsBuilder(),
      TargetPlatform.macOS: _PageLayerMaterialPageTransitionsBuilder(),
      TargetPlatform.windows: _PageLayerMaterialPageTransitionsBuilder(),
      TargetPlatform.linux: _PageLayerMaterialPageTransitionsBuilder(),
      TargetPlatform.fuchsia: _PageLayerMaterialPageTransitionsBuilder(),
    },
  );

  static Future<T?> pushFromRect<T>({
    required BuildContext context,
    required Widget page,
    required GlobalKey sourceKey,
    RouteSettings? settings,
    Rect? targetRect,
    BorderRadius? targetBorderRadius,
    Color? sourceColor,
    IconData? placeholderIcon,
    WidgetBuilder? placeholderBuilder,
    BorderRadius sourceBorderRadius = const BorderRadius.all(
      Radius.circular(16),
    ),
  }) async {
    AppPerformanceMonitor.setCurrentScreen(
      AppPerformanceMonitor.screenNameForWidget(page),
    );
    unawaited(FeatureTipService.recordWidgetOpened(page));
    await _AnimSettings.ensureLoaded();
    if (!context.mounted) {
      return null;
    }
    if (!_AnimSettings.animationsEnabled) {
      return Navigator.push<T>(
        context,
        material<T>(builder: (_) => page, settings: settings),
      );
    }

    var renderBox = sourceKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize || renderBox.size.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 16));
      if (!context.mounted) {
        return null;
      }
      renderBox = sourceKey.currentContext?.findRenderObject() as RenderBox?;
    }

    if (renderBox == null || !renderBox.hasSize || renderBox.size.isEmpty) {
      return Navigator.push<T>(
        context,
        material<T>(builder: (_) => page, settings: settings),
      );
    }

    final position = renderBox.localToGlobal(Offset.zero);
    final rect = position & renderBox.size;
    final theme = Theme.of(context);
    final rawColor = sourceColor ?? theme.colorScheme.surface;
    final color = rawColor.a < 1.0
        ? Color.alphaBlend(rawColor, theme.colorScheme.surface)
        : rawColor;

    return Navigator.push<T>(
      context,
      ContainerTransformRoute<T>(
        page: page,
        settings: settings,
        sourceRect: rect,
        targetRect: targetRect,
        targetBorderRadius: targetBorderRadius,
        sourceColor: color,
        placeholderIcon: placeholderIcon,
        sourceBorderRadius: sourceBorderRadius,
        placeholderBuilder: placeholderBuilder,
      ),
    );
  }

  /// Pushes a container transform using geometry captured before its source
  /// route was dismissed (for example, a button inside a modal sheet).
  static Future<T?> pushFromRectSnapshot<T>({
    required NavigatorState navigator,
    required Widget page,
    required Rect sourceRect,
    required Color sourceColor,
    RouteSettings? settings,
    Rect? targetRect,
    BorderRadius? targetBorderRadius,
    IconData? placeholderIcon,
    WidgetBuilder? placeholderBuilder,
    BorderRadius sourceBorderRadius = const BorderRadius.all(
      Radius.circular(16),
    ),
  }) async {
    AppPerformanceMonitor.setCurrentScreen(
      AppPerformanceMonitor.screenNameForWidget(page),
    );
    unawaited(FeatureTipService.recordWidgetOpened(page));
    await _AnimSettings.ensureLoaded();
    if (!_AnimSettings.animationsEnabled || sourceRect.isEmpty) {
      return navigator.push<T>(
        material<T>(builder: (_) => page, settings: settings),
      );
    }

    final effectiveSourceColor = sourceColor.a < 1.0
        ? Color.alphaBlend(sourceColor, Colors.white)
        : sourceColor;

    return navigator.push<T>(
      ContainerTransformRoute<T>(
        page: page,
        settings: settings,
        sourceRect: sourceRect,
        targetRect: targetRect,
        targetBorderRadius: targetBorderRadius,
        sourceColor: effectiveSourceColor,
        placeholderIcon: placeholderIcon,
        placeholderBuilder: placeholderBuilder,
        sourceBorderRadius: sourceBorderRadius,
      ),
    );
  }

  static Rect? rectForKey(GlobalKey sourceKey) {
    final renderBox =
        sourceKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || renderBox.size.isEmpty) return null;
    return renderBox.localToGlobal(Offset.zero) & renderBox.size;
  }

  /// Presents a floating dialog whose container morphs out from [sourceKey]
  /// and collapses back into it when dismissed.
  static Future<T?> showDialogFromRect<T extends Object?>({
    required BuildContext context,
    required WidgetBuilder builder,
    required GlobalKey sourceKey,
    Color? sourceColor,
    IconData? placeholderIcon,
    BorderRadius sourceBorderRadius = const BorderRadius.all(
      Radius.circular(20),
    ),
    BorderRadius targetBorderRadius = const BorderRadius.all(
      Radius.circular(28),
    ),
    EdgeInsets insetPadding = const EdgeInsets.symmetric(
      horizontal: 24,
      vertical: 24,
    ),
    bool barrierDismissible = true,
    Color barrierColor = const Color(0x80000000),
    bool useRootNavigator = true,
    bool useSafeArea = true,
  }) async {
    await _AnimSettings.ensureLoaded();
    if (!context.mounted) return null;

    var renderBox = sourceKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize || renderBox.size.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 16));
      if (!context.mounted) return null;
      renderBox = sourceKey.currentContext?.findRenderObject() as RenderBox?;
    }

    if (!_AnimSettings.animationsEnabled ||
        renderBox == null ||
        !renderBox.hasSize ||
        renderBox.size.isEmpty) {
      return showAppDialog<T>(
        context: context,
        barrierDismissible: barrierDismissible,
        barrierColor: barrierColor,
        useRootNavigator: useRootNavigator,
        useSafeArea: useSafeArea,
        builder: (dialogContext) => Dialog(
          insetPadding: insetPadding,
          shape: RoundedRectangleBorder(borderRadius: targetBorderRadius),
          child: builder(dialogContext),
        ),
      );
    }

    final sourceRect = renderBox.localToGlobal(Offset.zero) & renderBox.size;
    final theme = Theme.of(context);
    final rawColor = sourceColor ?? theme.colorScheme.surfaceContainerHigh;
    final effectiveSourceColor = rawColor.a < 1.0
        ? Color.alphaBlend(rawColor, theme.colorScheme.surface)
        : rawColor;

    return showAppGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: barrierColor,
      transitionDuration: Duration(milliseconds: _AnimSettings.duration),
      useRootNavigator: useRootNavigator,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final dialogTheme = Theme.of(dialogContext);
        final cardColor =
            dialogTheme.dialogTheme.backgroundColor ??
            dialogTheme.colorScheme.surfaceContainerHigh;
        return Material(
          color: cardColor,
          surfaceTintColor: Colors.transparent,
          elevation: 6,
          shape: RoundedRectangleBorder(borderRadius: targetBorderRadius),
          clipBehavior: Clip.antiAlias,
          child: builder(dialogContext),
        );
      },
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final mediaPadding = useSafeArea
            ? MediaQuery.paddingOf(dialogContext)
            : EdgeInsets.zero;
        final viewInsets = MediaQuery.viewInsetsOf(dialogContext);
        final availablePadding = EdgeInsets.only(
          left: mediaPadding.left + insetPadding.left,
          top: mediaPadding.top + insetPadding.top,
          right: mediaPadding.right + insetPadding.right,
          bottom: mediaPadding.bottom + viewInsets.bottom + insetPadding.bottom,
        );
        return _DialogContainerTransform(
          animation: animation,
          sourceRect: sourceRect,
          sourceColor: effectiveSourceColor,
          sourceBorderRadius: sourceBorderRadius,
          targetBorderRadius: targetBorderRadius,
          availablePadding: availablePadding,
          placeholderIcon: placeholderIcon,
          child: child,
        );
      },
    );
  }

  static MaterialPageRoute<T> material<T>({
    required WidgetBuilder builder,
    RouteSettings? settings,
    bool maintainState = true,
    bool fullscreenDialog = false,
    bool allowSnapshotting = true,
  }) {
    return _ConfiguredMaterialPageRoute<T>(
      builder: (context) {
        final page = builder(context);
        AppPerformanceMonitor.setCurrentScreen(
          AppPerformanceMonitor.screenNameForWidget(page),
        );
        unawaited(FeatureTipService.recordWidgetOpened(page));
        return page;
      },
      settings: settings,
      maintainState: maintainState,
      fullscreenDialog: fullscreenDialog,
      allowSnapshotting: allowSnapshotting,
    );
  }

  static Route<T> slideHorizontal<T>(Widget page, {RouteSettings? settings}) {
    AppPerformanceMonitor.setCurrentScreen(
      AppPerformanceMonitor.screenNameForWidget(page),
    );
    unawaited(FeatureTipService.recordWidgetOpened(page));
    return _SlideRoute<T>(
      page: page,
      mode: _PageLayerRouteMode.slideEnd,
      settings: settings,
    );
  }

  static Route<T> slideUp<T>(Widget page, {RouteSettings? settings}) {
    AppPerformanceMonitor.setCurrentScreen(
      AppPerformanceMonitor.screenNameForWidget(page),
    );
    unawaited(FeatureTipService.recordWidgetOpened(page));
    return _SlideRoute<T>(
      page: page,
      mode: _PageLayerRouteMode.slideBottom,
      settings: settings,
    );
  }

  static Route<T> fadeThrough<T>(Widget page, {RouteSettings? settings}) {
    AppPerformanceMonitor.setCurrentScreen(
      AppPerformanceMonitor.screenNameForWidget(page),
    );
    unawaited(FeatureTipService.recordWidgetOpened(page));
    return _FadeRoute<T>(page: page, settings: settings);
  }
}

class _ConfiguredMaterialPageRoute<T> extends MaterialPageRoute<T> {
  _ConfiguredMaterialPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
    super.allowSnapshotting,
  });

  @override
  Duration get transitionDuration => _AnimSettings.animationsEnabled
      ? Duration(milliseconds: _AnimSettings.duration)
      : Duration.zero;

  @override
  Duration get reverseTransitionDuration => _AnimSettings.animationsEnabled
      ? Duration(milliseconds: (_AnimSettings.duration * 0.75).round())
      : Duration.zero;
}

enum _PageLayerRouteMode { scale, slideEnd, slideBottom, fade }

class _PageLayerMaterialPageTransitionsBuilder extends PageTransitionsBuilder {
  const _PageLayerMaterialPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _PageLayerTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      mode: _PageLayerRouteMode.scale,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: route, child: transition);
  }
}

class _PredictiveBackGestureBridge<T> extends StatefulWidget {
  final PageRoute<T> route;
  final Widget child;

  const _PredictiveBackGestureBridge({
    required this.route,
    required this.child,
  });

  @override
  State<_PredictiveBackGestureBridge<T>> createState() =>
      _PredictiveBackGestureBridgeState<T>();
}

class _PredictiveBackGestureBridgeState<T>
    extends State<_PredictiveBackGestureBridge<T>>
    with WidgetsBindingObserver {
  bool get _canHandle =>
      _AnimSettings.usePredictiveBack &&
      widget.route.isCurrent &&
      widget.route.popGestureEnabled;

  /// Whether this bridge started the current gesture. The raw progress stays
  /// above zero through the committed pop so the exit transition keeps its
  /// rounded corners, and is reset when this route's subtree is disposed.
  bool _ownsGesture = false;

  double _routeProgressForBackGesture(PredictiveBackEvent backEvent) {
    final gestureProgress = backEvent.progress.clamp(0.0, 1.0);
    final visualPopProgress =
        gestureProgress * _predictiveBackMaxInteractiveProgress;
    return 1.0 - visualPopProgress;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    if (_ownsGesture) {
      _ownsGesture = false;
      // Unmount runs while the widget tree is locked — notifying listeners
      // (live transitions below this route) here would throw. Defer the
      // reset to the end of the frame.
      final ValueNotifier<double> progress = _predictiveBackGestureProgress;
      if (progress.value > 0.0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          progress.value = 0.0;
        });
      }
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _setGestureProgress(PredictiveBackEvent backEvent) {
    _predictiveBackGestureProgress.value = backEvent.progress.clamp(0.0, 1.0);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (!_canHandle) {
      return false;
    }
    _ownsGesture = true;
    _setGestureProgress(backEvent);
    widget.route.handleStartBackGesture(
      progress: _routeProgressForBackGesture(backEvent),
    );
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!widget.route.isCurrent) {
      return;
    }
    if (_ownsGesture) {
      _setGestureProgress(backEvent);
    }
    widget.route.handleUpdateBackGestureProgress(
      progress: _routeProgressForBackGesture(backEvent),
    );
  }

  @override
  void handleCancelBackGesture() {
    if (_ownsGesture) {
      _predictiveBackGestureProgress.value = 0.0;
      _ownsGesture = false;
    }
    if (!widget.route.isCurrent) {
      return;
    }
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    if (!widget.route.isCurrent) {
      return;
    }
    final navigator = widget.route.navigator;
    if (navigator == null) {
      return;
    }

    // Flutter's default TransitionRoute implementation reverses from the
    // controller upper bound on commit. For this route, the predictive gesture
    // has already driven the controller to the correct progress, so popping
    // directly avoids a visible jump back to the fully-open page state.
    navigator.pop();
    navigator.didStopUserGesture();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PageLayerTransition extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final _PageLayerRouteMode mode;
  final Widget child;

  const _PageLayerTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.mode,
    required this.child,
  });

  @override
  State<_PageLayerTransition> createState() => _PageLayerTransitionState();
}

class _PageLayerTransitionState extends State<_PageLayerTransition>
    with WidgetsBindingObserver {
  late CurvedAnimation _routeCurve;
  late CurvedAnimation _backgroundCurve;
  late Listenable _mergedAnimation;

  // Cached MediaQuery values — avoid calling MediaQuery.of(context) every frame.
  BorderRadius _cachedScreenCornerRadii = BorderRadius.circular(12.0);

  // Cached _AnimSettings values.
  late double _bgBlur;
  late double _bgMask;
  late bool _useScreenRadius;
  late bool _useMotionBlur;

  // Frame-skip cache.
  double _lastRoute = -1;
  double _lastBg = -1;
  double _lastGestureProgress = -1;
  Widget? _cachedFrame;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _cacheSettings();
    _AnimSettings.revision.addListener(_handleSettingsChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  void _handleSettingsChanged() {
    _cacheSettings();
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cacheMediaQuery();
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
  }

  void _cacheSettings() {
    _bgBlur = _AnimSettings.backgroundBlur;
    _bgMask = _AnimSettings.backgroundMask;
    _useScreenRadius = _AnimSettings.screenRadius;
    _useMotionBlur = _AnimSettings.motionBlur;
  }

  @override
  void didChangeMetrics() {
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
  }

  void _cacheMediaQuery() {
    _cachedScreenCornerRadii = _screenCornerRadiiForContext(context);
  }

  @override
  void didUpdateWidget(covariant _PageLayerTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _disposeAnimations();
      _initAnimations();
      _lastRoute = -1;
      _lastBg = -1;
      _lastGestureProgress = -1;
      _cachedFrame = null;
    } else if (oldWidget.child != widget.child ||
        oldWidget.mode != widget.mode) {
      _lastRoute = -1;
      _lastBg = -1;
      _lastGestureProgress = -1;
      _cachedFrame = null;
    }
  }

  void _initAnimations() {
    _routeCurve = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _pageLayerCurve,
    );
    _backgroundCurve = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: _pageLayerCurve,
      reverseCurve: _pageLayerCurve,
    );
    _mergedAnimation = Listenable.merge(<Listenable>[
      _routeCurve,
      _backgroundCurve,
      // Rebuild when a predictive back gesture starts, moves or ends — the
      // raw progress drives clipping independently of the eased route value.
      _predictiveBackGestureProgress,
    ]);
  }

  void _disposeAnimations() {
    _routeCurve.dispose();
    _backgroundCurve.dispose();
  }

  @override
  void dispose() {
    _AnimSettings.revision.removeListener(_handleSettingsChanged);
    WidgetsBinding.instance.removeObserver(this);
    _disposeAnimations();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _buildRevealedBody();
  }

  Widget _buildRevealedBody() {
    // Wrap child ONCE outside builder — Flutter caches this as the
    // AnimatedBuilder.child parameter across frames.
    final wrappedChild = RepaintBoundary(child: widget.child);

    return AnimatedBuilder(
      animation: _mergedAnimation,
      child: wrappedChild,
      builder: (context, child) {
        final routeVal = _routeCurve.value;
        final bgVal = _backgroundCurve.value;
        final gestureProgress = _predictiveBackGestureProgress.value;

        // Frame-skip — return cached widget when animation is idle.
        if (routeVal == _lastRoute &&
            bgVal == _lastBg &&
            gestureProgress == _lastGestureProgress &&
            _cachedFrame != null) {
          return _cachedFrame!;
        }
        _lastRoute = routeVal;
        _lastBg = bgVal;
        _lastGestureProgress = gestureProgress;

        final backgroundProgress = bgVal.clamp(0.0, 1.0);
        final foregroundProgress = routeVal.clamp(0.0, 1.0);
        final isBackground = backgroundProgress > 0.0;

        Widget current = child ?? const SizedBox.shrink();

        if (isBackground) {
          final isReverse = widget.animation.status == AnimationStatus.reverse;
          current = _buildBackgroundPage(
            current,
            backgroundProgress,
            isReverse: isReverse,
          );
        }

        if (foregroundProgress < 1.0 ||
            widget.animation.status == AnimationStatus.reverse ||
            gestureProgress > 0.0) {
          current = _buildForegroundPage(
            current,
            foregroundProgress,
            gestureProgress: gestureProgress,
          );
        }

        _cachedFrame = current;
        return current;
      },
    );
  }

  Widget _buildBackgroundPage(
    Widget child,
    double progress, {
    required bool isReverse,
  }) {
    // Direct arithmetic with cached settings — avoids per-frame getter calls.
    final maskOpacity = _bgMask * progress;

    // Avoid per-frame Transform.scale on live background text trees, which
    // invalidates Impeller's glyph atlas every frame; use translation parallax.
    Widget current = progress > _epsilon
        ? FractionalTranslation(
            translation: widget.mode == _PageLayerRouteMode.slideEnd
                ? Offset(-0.08 * progress, 0.0)
                : Offset(0.0, -0.025 * progress),
            child: child,
          )
        : child;

    // Skip expensive ClipRRect + blur during reverse (pop) animation.
    if (!isReverse) {
      final clip = BorderRadius.lerp(
        BorderRadius.zero,
        _cachedScreenCornerRadii,
        progress,
      )!;
      if (_useScreenRadius && _hasVisibleCornerRadius(clip)) {
        current = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: clip,
          child: current,
        );
      }
      final blur = _bgBlur * progress;
      if (blur > 0.01) {
        current = ImageFiltered(
          imageFilter: AppImageFilters.quantizedBlur(blur),
          child: current,
        );
      }
    }

    if (maskOpacity <= _epsilon) return current;

    return Stack(
      fit: StackFit.expand,
      children: [
        current,
        IgnorePointer(
          child: ColoredBox(color: Color.fromRGBO(0, 0, 0, maskOpacity)),
        ),
      ],
    );
  }

  Widget _buildForegroundPage(
    Widget child,
    double progress, {
    required double gestureProgress,
  }) {
    final eased = progress;
    Widget current = child;

    // Rounded corners follow the "screen radius" animation setting
    // (_AnimSettings.screenRadius). During a predictive back gesture the page
    // shrinks into a floating layer, so keep the clip through both the drag
    // and the committed pop — [AnimationStatus.reverse] alone cannot be used,
    // because Flutter drives the drag by setting the controller value while
    // the status stays completed.
    final isReverse = widget.animation.status == AnimationStatus.reverse;
    if (_useScreenRadius && (!isReverse || gestureProgress > 0.0)) {
      final double cornerFactor;
      if (gestureProgress > 0.0) {
        // Follow the RAW gesture progress (not the eased route value, which
        // the curve flattens near 1.0): full screen radius at half drag,
        // held constant while the committed pop finishes.
        cornerFactor = (gestureProgress * 2.0).clamp(0.0, 1.0);
      } else {
        cornerFactor = (1.0 - eased).clamp(0.0, 1.0);
      }
      final corner = BorderRadius.lerp(
        BorderRadius.zero,
        _cachedScreenCornerRadii,
        cornerFactor,
      )!;
      if (_hasVisibleCornerRadius(corner)) {
        current = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: corner,
          child: current,
        );
      }
    }

    switch (widget.mode) {
      case _PageLayerRouteMode.scale:
        // Use translation + fade without per-frame scale on live text so
        // Impeller keeps its glyph atlas warm across transition frames.
        final d = (1.0 - eased) * 0.045;
        final opacity = 0.75 + 0.25 * eased;
        if (d > _epsilon) {
          current = FractionalTranslation(
            translation: Offset(0.0, d),
            child: current,
          );
        }
        current = opacity < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(opacity),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
      case _PageLayerRouteMode.slideEnd:
      case _PageLayerRouteMode.slideBottom:
        final isEnd = widget.mode == _PageLayerRouteMode.slideEnd;
        // Direct arithmetic: offset component = 1.0 - eased
        final d = 1.0 - eased;
        if (d > _epsilon) {
          current = FractionalTranslation(
            translation: isEnd ? Offset(d, 0.0) : Offset(0.0, d),
            child: current,
          );
        }
        final opacity = 0.9 + 0.1 * eased;
        current = opacity < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(opacity),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
      case _PageLayerRouteMode.fade:
        current = eased < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(eased),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
    }
  }

  Widget _withMotionBlur(Widget child, double progress) {
    if (!_useMotionBlur) return child;
    final sigma = _AnimSettings.motionBlurFor(progress);
    if (sigma <= 0.01) return child;
    return ImageFiltered(
      imageFilter: AppImageFilters.quantizedBlur(sigma),
      child: child,
    );
  }
}

class ContainerTransformRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final IconData? placeholderIcon;
  final WidgetBuilder? placeholderBuilder;
  final Rect sourceRect;
  final Rect? targetRect;
  final BorderRadius? targetBorderRadius;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;

  ContainerTransformRoute({
    required this.page,
    super.settings,
    this.placeholderIcon,
    this.placeholderBuilder,
    required this.sourceRect,
    required this.sourceColor,
    this.targetRect,
    this.targetBorderRadius,
    this.sourceBorderRadius = const BorderRadius.all(Radius.circular(16)),
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) => page,
         transitionDuration: _AnimSettings.animationsEnabled
             ? Duration(milliseconds: _AnimSettings.duration)
             : Duration.zero,
         reverseTransitionDuration: _AnimSettings.animationsEnabled
             ? Duration(milliseconds: (_AnimSettings.duration * 0.75).round())
             : Duration.zero,
       );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _ContainerTransformWidget(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      sourceRect: sourceRect,
      targetRect: targetRect,
      targetBorderRadius: targetBorderRadius,
      sourceColor: sourceColor,
      sourceBorderRadius: sourceBorderRadius,
      placeholderIcon:
          placeholderIcon ?? PageTransitions.placeholderIconFor(page),
      placeholderBuilder: placeholderBuilder,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}

class _ContainerTransformWidget extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final IconData placeholderIcon;
  final WidgetBuilder? placeholderBuilder;
  final Rect sourceRect;
  final Rect? targetRect;
  final BorderRadius? targetBorderRadius;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final Widget child;

  const _ContainerTransformWidget({
    required this.animation,
    required this.secondaryAnimation,
    required this.placeholderIcon,
    this.placeholderBuilder,
    required this.sourceRect,
    this.targetRect,
    this.targetBorderRadius,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.child,
  });

  @override
  State<_ContainerTransformWidget> createState() =>
      _ContainerTransformWidgetState();
}

class _ContainerTransformWidgetState extends State<_ContainerTransformWidget> {
  bool _contentVisible = false;
  bool _entranceCompleted = false;
  BorderRadius _screenCornerRadii = BorderRadius.zero;
  late final CurvedAnimation _forwardCurve;
  late final CurvedAnimation _backgroundCurve;
  late final Listenable _mergedAnimation;
  late final SnapshotController _contentSnapshot;
  final GlobalKey _contentBoundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _forwardCurve = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _backgroundCurve = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _mergedAnimation = Listenable.merge(<Listenable>[
      _forwardCurve,
      _backgroundCurve,
    ]);
    _contentSnapshot = SnapshotController();
    widget.animation.addStatusListener(_handleAnimationStatus);
    _predictiveBackGestureProgress.addListener(
      _handlePredictiveBackGestureProgress,
    );
    if (_AnimSettings.lazyLoad) {
      // 懒加载：容器变换动画期间只显示来源色遮罩盒（类似启动遮罩），
      // 入场动画完成后一次性揭示页面内容。
      _contentVisible = false;
      widget.animation.addStatusListener(_revealOnEntranceCompleted);
      widget.animation.addStatusListener(_handleLazyLoadAnimationStatus);
    } else {
      _contentVisible = true;
      _entranceCompleted = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenCornerRadii = _AnimSettings.screenRadius
        ? _screenCornerRadiiForContext(context)
        : BorderRadius.zero;
  }

  void _revealOnEntranceCompleted(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _entranceCompleted = true;
    widget.animation.removeStatusListener(_revealOnEntranceCompleted);
    _setContentVisible(true);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      _contentSnapshot.allowSnapshotting = true;
    } else if (status == AnimationStatus.forward) {
      _contentSnapshot.allowSnapshotting = false;
    }
  }

  void _setContentVisible(bool visible) {
    if (!mounted || _contentVisible == visible) return;
    setState(() => _contentVisible = visible);
  }

  void _handleLazyLoadAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      if (_entranceCompleted) {
        _setContentVisible(false);
        _contentSnapshot.allowSnapshotting = false;
      }
    } else if (status == AnimationStatus.forward) {
      if (_entranceCompleted) {
        _setContentVisible(true);
      }
    } else if (status == AnimationStatus.completed) {
      _entranceCompleted = true;
    }
  }

  void _handlePredictiveBackGestureProgress() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (_predictiveBackGestureProgress.value > 0.0) {
      // Keep the page mounted throughout an interactive back gesture. The
      // lazy-load mask is only shown after the gesture commits and the route
      // animation enters [AnimationStatus.reverse]; unmounting here would
      // rebuild the page when the gesture is cancelled.
      if (_entranceCompleted) {
        _contentSnapshot.allowSnapshotting = true;
      }
    } else if (widget.animation.status != AnimationStatus.reverse) {
      _contentSnapshot.allowSnapshotting = false;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_revealOnEntranceCompleted);
    widget.animation.removeStatusListener(_handleAnimationStatus);
    widget.animation.removeStatusListener(_handleLazyLoadAnimationStatus);
    _predictiveBackGestureProgress.removeListener(
      _handlePredictiveBackGestureProgress,
    );
    _contentSnapshot.dispose();
    _forwardCurve.dispose();
    _backgroundCurve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final begin = widget.sourceRect;
    final end =
        widget.targetRect ??
        Rect.fromLTWH(0, 0, screenSize.width, screenSize.height);
    final dLeft = end.left - begin.left;
    final dTop = end.top - begin.top;
    final dWidth = end.width - begin.width;
    final dHeight = end.height - begin.height;

    final beginR = widget.sourceBorderRadius;
    final endR =
        widget.targetBorderRadius ??
        (widget.targetRect == null ? _screenCornerRadii : BorderRadius.zero);
    final dRTLX = endR.topLeft.x - beginR.topLeft.x;
    final dRTLY = endR.topLeft.y - beginR.topLeft.y;
    final dRTRX = endR.topRight.x - beginR.topRight.x;
    final dRTRY = endR.topRight.y - beginR.topRight.y;
    final dRBLX = endR.bottomLeft.x - beginR.bottomLeft.x;
    final dRBLY = endR.bottomLeft.y - beginR.bottomLeft.y;
    final dRBRX = endR.bottomRight.x - beginR.bottomRight.x;
    final dRBRY = endR.bottomRight.y - beginR.bottomRight.y;

    final useLazyLoad = _AnimSettings.lazyLoad;
    final contentStart = useLazyLoad
        ? _AnimSettings.contentStart
        : _defaultContainerContentStart;
    final inverseContentRange = 1.0 / (1.0 - contentStart);
    final backgroundMask = _AnimSettings.backgroundMask;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;

    // Keep the page at a stable full-screen size while the outer container
    // changes dimensions. This prevents the page from being laid out again
    // for every reverse-animation frame.
    final cachedContent = OverflowBox(
      alignment: Alignment.topLeft,
      maxWidth: screenWidth,
      maxHeight: screenHeight,
      child: SizedBox(
        width: screenWidth,
        height: screenHeight,
        child: SnapshotWidget(
          controller: _contentSnapshot,
          mode: SnapshotMode.permissive,
          child: RepaintBoundary(key: _contentBoundaryKey, child: widget.child),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _mergedAnimation,
      child: cachedContent,
      builder: (context, child) {
        final t = _forwardCurve.value.clamp(0.0, 1.0);
        final backgroundProgress = _backgroundCurve.value.clamp(0.0, 1.0);

        final left = begin.left + dLeft * t;
        final top = begin.top + dTop * t;
        final width = begin.width + dWidth * t;
        final height = begin.height + dHeight * t;

        final borderRadius = BorderRadius.only(
          topLeft: Radius.elliptical(
            beginR.topLeft.x + dRTLX * t,
            beginR.topLeft.y + dRTLY * t,
          ),
          topRight: Radius.elliptical(
            beginR.topRight.x + dRTRX * t,
            beginR.topRight.y + dRTRY * t,
          ),
          bottomLeft: Radius.elliptical(
            beginR.bottomLeft.x + dRBLX * t,
            beginR.bottomLeft.y + dRBLY * t,
          ),
          bottomRight: Radius.elliptical(
            beginR.bottomRight.x + dRBRX * t,
            beginR.bottomRight.y + dRBRY * t,
          ),
        );

        final contentProgress = ((t - contentStart) * inverseContentRange)
            .clamp(0.0, 1.0);
        final fadeIn = useLazyLoad ? contentProgress : 1.0;
        final maskOpacity = backgroundMask * backgroundProgress;

        Widget content = child ?? const SizedBox.shrink();

        // Morph into the button's shape when closing (using the rasterized
        // SnapshotWidget bitmap). Skip scaling live un-snapshotted subtrees on
        // forward so Impeller does not re-rasterize glyphs every frame.
        if (_contentSnapshot.allowSnapshotting) {
          final scaleX = width / screenWidth;
          if ((scaleX - 1.0).abs() > _epsilon) {
            content = Transform.scale(
              scale: scaleX,
              alignment: Alignment.topCenter,
              child: content,
            );
          }
        }

        if (fadeIn <= _epsilon) {
          content = const SizedBox.shrink();
        } else if (fadeIn < 1.0 - _epsilon) {
          content = FadeTransition(
            opacity: AlwaysStoppedAnimation(fadeIn),
            child: content,
          );
        }

        final surfaceColor = Theme.of(context).colorScheme.surface;
        final effectiveSourceColor = widget.sourceColor.a < 1.0
            ? Color.alphaBlend(widget.sourceColor, surfaceColor)
            : widget.sourceColor;
        final motionBlurSigma = _AnimSettings.motionBlurFor(t);
        Widget containerBox = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: borderRadius,
          child: ColoredBox(
            color: effectiveSourceColor,
            // 懒加载遮罩阶段：中央显示目标页面语义图标。
            child: !_contentVisible
                ? Center(child: _buildPlaceholder(context))
                : IgnorePointer(
                    // A completed animation can round to 0.9999999999999999.
                    ignoring: fadeIn < 1.0 - _epsilon,
                    child: content,
                  ),
          ),
        );
        if (motionBlurSigma > 0.01) {
          containerBox = ImageFiltered(
            imageFilter: AppImageFilters.quantizedBlur(motionBlurSigma),
            child: containerBox,
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            if (maskOpacity > _epsilon)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: maskOpacity),
                ),
              ),
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: containerBox,
            ),
          ],
        );
      },
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return widget.placeholderBuilder?.call(context) ??
        Icon(
          widget.placeholderIcon,
          size: 30,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.45),
        );
  }
}

class _SlideRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final _PageLayerRouteMode mode;

  // ignore: use_super_parameters
  _SlideRoute({required this.page, required this.mode, RouteSettings? settings})
    : super(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
        reverseTransitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: (_AnimSettings.duration * 0.75).round())
            : Duration.zero,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _SlideWidget(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      mode: mode,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}

class _SlideWidget extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final _PageLayerRouteMode mode;
  final Widget child;

  const _SlideWidget({
    required this.animation,
    required this.secondaryAnimation,
    required this.mode,
    required this.child,
  });

  @override
  State<_SlideWidget> createState() => _SlideWidgetState();
}

class _SlideWidgetState extends State<_SlideWidget> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    // 懒加载的占位与揭示由 _PageLayerTransition 统一处理。
    return _PageLayerTransition(
      animation: widget.animation,
      secondaryAnimation: widget.secondaryAnimation,
      mode: widget.mode,
      child: widget.child,
    );
  }
}

class _FadeRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  // ignore: use_super_parameters
  _FadeRoute({required this.page, RouteSettings? settings})
    : super(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
        reverseTransitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _PageLayerTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      mode: _PageLayerRouteMode.fade,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}

/// 懒加载揭示门控：入场动画进行期间显示占位遮罩层（类似原生启动页的
/// 图标遮罩），目标页面在遮罩下完成构建与首帧挂载；入场动画结束后
/// 内容从中心缩放展开，遮罩同步淡出。
///
/// 揭示一旦发生不再回退——预测返回手势会让动画短暂回到 forward 状态，
/// 不能因此重新遮住已可见的页面。兜底定时器保证遮罩最多持续一个
/// 转场时长，绝不卡在遮罩上。
class LazyPageReveal extends StatefulWidget {
  const LazyPageReveal({
    super.key,
    required this.animation,
    required this.child,
    this.icon = Icons.blur_on_rounded,
  });

  final Animation<double> animation;
  final Widget child;

  /// 占位遮罩中央展示的语义图标（通常为目标页面的代表性图标）。
  final IconData icon;

  @override
  State<LazyPageReveal> createState() => _LazyPageRevealState();
}

class _LazyPageRevealState extends State<LazyPageReveal> {
  bool _revealed = false;
  Timer? _fallbackTimer;

  bool get _isEntranceComplete =>
      widget.animation.value >= 1.0 - _epsilon ||
      widget.animation.status == AnimationStatus.completed;

  @override
  void initState() {
    super.initState();
    // 挂载时入场动画已经结束（例如页面子树晚一帧才挂载、或从后台恢复），
    // 直接显示内容；只有"转场确实在进行中"才需要占位遮罩。
    if (!_AnimSettings.lazyLoad || _isEntranceComplete) {
      _revealed = true;
    } else {
      // 入场动画自然完成时提前揭示。
      widget.animation.addStatusListener(_revealOnCompleted);
      // 兜底：无论如何，占位遮罩最多持续一个转场时长。
      _fallbackTimer = Timer(
        Duration(milliseconds: _AnimSettings.duration),
        () {
          if (mounted) _reveal();
        },
      );
    }
  }

  void _revealOnCompleted(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _reveal();
  }

  void _reveal() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    widget.animation.removeStatusListener(_revealOnCompleted);
    if (mounted && !_revealed) setState(() => _revealed = true);
  }

  @override
  void didUpdateWidget(covariant LazyPageReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animation != oldWidget.animation && !_revealed) {
      oldWidget.animation.removeStatusListener(_revealOnCompleted);
      widget.animation.addStatusListener(_revealOnCompleted);
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    widget.animation.removeStatusListener(_revealOnCompleted);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_revealed) return widget.child;
    // 动画已推进到结尾但状态回调尚未触发时，直接揭示，避免卡在遮罩上。
    // 揭示本身推迟到帧末执行，避免在构建期调用 setState。
    if (_isEntranceComplete) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
      return widget.child;
    }
    return _buildPlaceholder(context);
  }

  /// 占位遮罩层：主题化底色 + 居中语义图标，呼应全局液态玻璃品牌。
  Widget _buildPlaceholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      key: const ValueKey('page-lazy-placeholder'),
      color: scheme.surface,
      child: Center(
        child: SizedBox(
          width: 64,
          height: 64,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
            ),
            child: Icon(
              widget.icon,
              size: 30,
              color: scheme.primary.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogContainerTransform extends StatefulWidget {
  const _DialogContainerTransform({
    required this.animation,
    required this.sourceRect,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.targetBorderRadius,
    required this.availablePadding,
    this.placeholderIcon,
    required this.child,
  });

  final Animation<double> animation;
  final Rect sourceRect;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final BorderRadius targetBorderRadius;
  final EdgeInsets availablePadding;
  final IconData? placeholderIcon;
  final Widget child;

  @override
  State<_DialogContainerTransform> createState() =>
      _DialogContainerTransformState();
}

class _DialogContainerTransformState extends State<_DialogContainerTransform> {
  late final CurvedAnimation _curvedAnimation;
  late final SnapshotController _contentSnapshot;

  @override
  void initState() {
    super.initState();
    _curvedAnimation = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _contentSnapshot = SnapshotController(allowSnapshotting: true);
    widget.animation.addStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _contentSnapshot.allowSnapshotting = false;
    } else if (status == AnimationStatus.reverse ||
        status == AnimationStatus.forward) {
      _contentSnapshot.allowSnapshotting = true;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_handleAnimationStatus);
    _contentSnapshot.dispose();
    _curvedAnimation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshottedChild = SnapshotWidget(
      controller: _contentSnapshot,
      mode: SnapshotMode.permissive,
      child: RepaintBoundary(child: widget.child),
    );
    return AnimatedBuilder(
      animation: _curvedAnimation,
      child: snapshottedChild,
      builder: (context, child) {
        return _DialogMorphLayout(
          progress: _curvedAnimation.value,
          sourceRect: widget.sourceRect,
          sourceColor: widget.sourceColor,
          sourceBorderRadius: widget.sourceBorderRadius,
          targetBorderRadius: widget.targetBorderRadius,
          availablePadding: widget.availablePadding,
          child: child,
        );
      },
    );
  }
}

class _DialogMorphLayout extends SingleChildRenderObjectWidget {
  const _DialogMorphLayout({
    required this.progress,
    required this.sourceRect,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.targetBorderRadius,
    required this.availablePadding,
    super.child,
  });

  final double progress;
  final Rect sourceRect;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final BorderRadius targetBorderRadius;
  final EdgeInsets availablePadding;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDialogMorphLayout(
      progress,
      sourceRect,
      sourceColor,
      sourceBorderRadius,
      targetBorderRadius,
      availablePadding,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderDialogMorphLayout renderObject,
  ) {
    renderObject
      ..progress = progress
      ..sourceRect = sourceRect
      ..sourceColor = sourceColor
      ..sourceBorderRadius = sourceBorderRadius
      ..targetBorderRadius = targetBorderRadius
      ..availablePadding = availablePadding;
  }
}

class _RenderDialogMorphLayout extends RenderShiftedBox {
  _RenderDialogMorphLayout(
    this._progress,
    this._sourceRect,
    this._sourceColor,
    this._sourceBorderRadius,
    this._targetBorderRadius,
    this._availablePadding,
  ) : super(null);

  double _progress;
  double get progress => _progress;
  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsPaint();
  }

  Rect _sourceRect;
  Rect get sourceRect => _sourceRect;
  set sourceRect(Rect value) {
    if (_sourceRect == value) return;
    _sourceRect = value;
    markNeedsPaint();
  }

  Color _sourceColor;
  Color get sourceColor => _sourceColor;
  set sourceColor(Color value) {
    if (_sourceColor == value) return;
    _sourceColor = value;
    markNeedsPaint();
  }

  BorderRadius _sourceBorderRadius;
  BorderRadius get sourceBorderRadius => _sourceBorderRadius;
  set sourceBorderRadius(BorderRadius value) {
    if (_sourceBorderRadius == value) return;
    _sourceBorderRadius = value;
    markNeedsPaint();
  }

  BorderRadius _targetBorderRadius;
  BorderRadius get targetBorderRadius => _targetBorderRadius;
  set targetBorderRadius(BorderRadius value) {
    if (_targetBorderRadius == value) return;
    _targetBorderRadius = value;
    markNeedsPaint();
  }

  EdgeInsets _availablePadding;
  EdgeInsets get availablePadding => _availablePadding;
  set availablePadding(EdgeInsets value) {
    if (_availablePadding == value) return;
    _availablePadding = value;
    markNeedsLayout();
  }

  Rect _targetRect = Rect.zero;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) {
      _targetRect = Rect.zero;
      return;
    }

    final availableRect = _availablePadding.deflateRect(Offset.zero & size);
    final childConstraints = BoxConstraints(
      maxWidth: availableRect.width.clamp(0.0, double.infinity),
      maxHeight: availableRect.height.clamp(0.0, double.infinity),
    );
    child.layout(childConstraints, parentUsesSize: true);
    _targetRect = Alignment.center.inscribe(child.size, availableRect);
    (child.parentData as BoxParentData).offset = _targetRect.topLeft;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_progress < 0.9) return false;
    return super.hitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _targetRect.width <= 0 || _targetRect.height <= 0) {
      return;
    }

    final t = _progress.clamp(0.0, 1.0);
    if (t >= 1.0 - _epsilon) {
      context.paintChild(child, offset + _targetRect.topLeft);
      return;
    }
    if (t <= _epsilon) {
      return;
    }

    final currentRect = Rect.lerp(_sourceRect, _targetRect, t)!;
    final currentRadius = BorderRadius.lerp(
      _sourceBorderRadius,
      _targetBorderRadius,
      t,
    )!;
    final shiftedRect = currentRect.shift(offset);
    final clipRRect = currentRadius.toRRect(shiftedRect);
    final contentProgress = ((t - 0.12) / 0.34).clamp(0.0, 1.0);
    final contentAlpha = (contentProgress * 255).round().clamp(0, 255);

    context.pushClipRRect(
      needsCompositing,
      offset,
      currentRect,
      clipRRect,
      clipBehavior: Clip.hardEdge,
      (context, innerOffset) {
        final paintRect = currentRect.shift(innerOffset);
        context.canvas.drawRect(paintRect, Paint()..color = _sourceColor);

        if (contentAlpha <= 0) return;

        final scale = currentRect.width / _targetRect.width;
        final transform = Matrix4.identity()
          ..translateByDouble(paintRect.left, paintRect.top, 0.0, 1.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0);

        context.pushTransform(needsCompositing, Offset.zero, transform, (
          context,
          childOffset,
        ) {
          if (contentAlpha >= 255) {
            context.paintChild(child, childOffset);
          } else {
            context.pushOpacity(
              childOffset,
              contentAlpha,
              (context, opacityOffset) =>
                  context.paintChild(child, opacityOffset),
            );
          }
        });
      },
    );
  }
}
