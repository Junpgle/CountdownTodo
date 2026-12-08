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

part 'page_transitions/page_layer_transition.dart';
part 'page_transitions/container_and_slide_routes.dart';
part 'page_transitions/dialog_morph_and_reveal.dart';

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
