import 'package:flutter/material.dart';

import '../../../models/home_section_display_options.dart';
import '../../../utils/page_transitions.dart';
import '../../../services/home_dashboard_section_data_cache.dart';
import '../../../services/home_display_settings_service.dart';
import '../../../widgets/app_skeleton.dart';
import '../../../widgets/optional_liquid_glass_surface.dart';
import '../models/habit_goal.dart';
import '../models/habit_progress.dart';
import '../screens/habit_detail_screen.dart';
import '../services/habit_day_loader.dart';
import '../services/habit_sleep_duration_service.dart';
import '../services/habit_focus_launcher.dart';
import 'habit_card.dart';

/// 首页「今日习惯」卡片。
///
/// 展示当天各习惯进度与快捷操作；[refreshTrigger] 自增时重新加载。
class HabitTodaySection extends StatefulWidget {
  final String username;
  final bool isLight;

  /// 首页使用紧凑布局，其他场景可保留完整卡片尺寸。
  final bool compact;

  /// 首页展示的习惯数量，超出后通过「查看全部」进入习惯中心。
  final int displayLimit;

  /// 每次自增时触发重新加载（由首页 resumed 回调驱动）。
  final int refreshTrigger;

  /// 点击标题区域（跳转习惯中心）。
  final VoidCallback? onTap;

  /// 时长型习惯「开始专注」回调；为空时使用内置实现。
  final Future<void> Function(HabitGoal goal)? onStartFocus;

  /// 时长型习惯「查看记录」回调；为空时使用内置实现（跳转详情页）。
  final VoidCallback? onViewRecords;
  final HabitDisplayOptions? displayOptionsOverride;

  const HabitTodaySection({
    super.key,
    required this.username,
    this.isLight = false,
    this.compact = false,
    this.displayLimit = 3,
    this.refreshTrigger = 0,
    this.onTap,
    this.onStartFocus,
    this.onViewRecords,
    this.displayOptionsOverride,
  });

  @override
  State<HabitTodaySection> createState() => _HabitTodaySectionState();
}

class _HabitTodaySectionState extends State<HabitTodaySection> {
  HabitDaySnapshot? _snapshot;
  final Map<String, GlobalKey> _cardKeys = {};
  bool _loading = true;
  int _loadGeneration = 0;
  int _localCacheRevision = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(HabitTodaySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _loadData();
    }
  }

  String get _snapshotCacheKey {
    final today = DateUtils.dateOnly(DateTime.now());
    return 'habit/${widget.username}/${today.year}-${today.month}-${today.day}'
        '/${widget.refreshTrigger}/$_localCacheRevision';
  }

  void _refreshData() {
    _localCacheRevision++;
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    final loadGeneration = ++_loadGeneration;
    final key = _snapshotCacheKey;
    final cached = HomeDashboardSectionDataCache.get<HabitDaySnapshot>(key);
    if (cached != null) {
      setState(() {
        _snapshot = cached;
        _loading = false;
      });
      return;
    }
    // Keep the last successful snapshot visible while a background refresh is
    // running.  The first load still shows the skeleton; subsequent refreshes
    // must not flash the whole section back to a spinner.
    if (_snapshot == null) {
      setState(() => _loading = true);
    }
    HabitDaySnapshot snapshot;
    try {
      snapshot = await HomeDashboardSectionDataCache.load(
        key,
        () => HabitDayLoader.loadForDate(
          DateTime.now(),
          username: widget.username,
        ),
      );
    } catch (error) {
      debugPrint('今日习惯加载失败: $error');
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _loading = false);
      }
      return;
    }
    if (mounted && loadGeneration == _loadGeneration) {
      setState(() {
        _snapshot = snapshot;
        _loading = false;
      });
    }
  }

  Future<void> _startFocus(HabitGoal goal) => HabitFocusLauncher.open(
    context: context,
    username: widget.username,
    goal: goal,
    sourceKey: _cardKeyFor(goal),
    onReturned: () {
      _refreshData();
    },
  );

  GlobalKey _cardKeyFor(HabitGoal goal) {
    return _cardKeys.putIfAbsent(goal.uuid, GlobalKey.new);
  }

  Future<void> _viewRecords(HabitGoal goal) async {
    await PageTransitions.pushFromRect(
      context: context,
      page: HabitDetailScreen(username: widget.username, goal: goal),
      sourceKey: _cardKeyFor(goal),
      placeholderBuilder: (_) => Text(
        goal.icon.isNotEmpty ? goal.icon : '🎯',
        style: const TextStyle(fontSize: 30),
      ),
      sourceBorderRadius: BorderRadius.circular(24),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayLimit = widget.displayLimit.clamp(1, 5).toInt();
    final isDark = colorScheme.brightness == Brightness.dark;
    final useLightHeader = widget.isLight || isDark;
    final textColor = useLightHeader ? Colors.white : null;
    final subColor = useLightHeader
        ? Colors.white.withValues(alpha: 0.7)
        : colorScheme.onSurfaceVariant;

    return ValueListenableBuilder<HomeSectionDisplayOptions>(
      valueListenable: HomeDisplaySettingsService.notifier,
      builder: (context, sectionOptions, _) {
        final display = widget.displayOptionsOverride ?? sectionOptions.habits;
        final headerIconColor = useLightHeader
            ? Colors.white
            : (display.useMutedColors
                  ? colorScheme.primary
                  : colorScheme.tertiary);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 标题行 ──
            InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(8),
              child: MergeSemantics(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: widget.compact ? 4 : 8,
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          padding: EdgeInsets.all(widget.compact ? 5 : 6),
                          decoration: BoxDecoration(
                            color: widget.isLight
                                ? Colors.white.withValues(alpha: 0.15)
                                : (display.useMutedColors
                                      ? colorScheme.primary.withValues(
                                          alpha: 0.10,
                                        )
                                      : colorScheme.tertiary.withValues(
                                          alpha: 0.15,
                                        )),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.repeat_rounded,
                            size: widget.compact ? 18 : 20,
                            color: headerIconColor,
                          ),
                        ),
                      ),
                      SizedBox(width: widget.compact ? 8 : 10),
                      Text(
                        '今日习惯',
                        style: TextStyle(
                          fontSize: widget.compact ? 16 : 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                          color: textColor,
                        ),
                      ),
                      if (display.showSummaryBadge &&
                          !_loading &&
                          _snapshot != null &&
                          _snapshot!.goals.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _buildSummaryBadge(colorScheme),
                      ],
                      const Spacer(),
                      if (widget.onTap != null)
                        ExcludeSemantics(
                          child: Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: subColor,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: widget.compact ? 2 : 4),

            // ── 内容 ──
            AppSkeletonSwitcher(
              isLoading: _loading && _snapshot == null,
              expand: false,
              slideOffset: 6.0,
              skeletonBuilder: (_) => AppSkeletonScope(
                isLightSurface: widget.isLight,
                child: Column(
                  children: List.generate(
                    2,
                    (index) => Padding(
                      padding: EdgeInsets.only(bottom: index == 0 ? 8 : 0),
                      child: AppSkeletonCard(
                        borderRadius: 16,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 12 : 14,
                          vertical: widget.compact ? 10 : 12,
                        ),
                        child: Row(
                          children: [
                            AppSkeletonCircle(size: widget.compact ? 32 : 36),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FractionallySizedBox(
                                    widthFactor: 0.52,
                                    child: AppSkeletonLine(height: 13),
                                  ),
                                  SizedBox(height: 7),
                                  FractionallySizedBox(
                                    widthFactor: 0.34,
                                    child: AppSkeletonLine(height: 10),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            AppSkeletonBox(
                              width: widget.compact ? 52 : 60,
                              height: widget.compact ? 26 : 30,
                              borderRadius: 15,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              childBuilder: (_) => (_snapshot == null || _snapshot!.isEmpty)
                  ? _buildEmpty(subColor)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 首页仅展示配置数量，超出通过「查看全部」进入习惯中心。
                        ..._snapshot!.goalsForDisplay
                            .take(displayLimit)
                            .map((goal) => _buildCard(goal, display)),
                        if (_snapshot!.goals.length > displayLimit)
                          Center(
                            child: TextButton.icon(
                              onPressed: widget.onTap,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              icon: Icon(
                                Icons.apps_rounded,
                                size: 16,
                                color: subColor,
                              ),
                              label: Text(
                                '查看全部习惯（共 ${_snapshot!.goals.length} 个）',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: subColor,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  /// 今日达标汇总徽章（如「2/3 达标」）。
  Widget _buildSummaryBadge(ColorScheme colorScheme) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final useLightHeader = widget.isLight || isDark;
    var planned = 0;
    var met = 0;
    for (final progress in _snapshot!.progressByHabit.values) {
      if (!progress.isPlanned) continue;
      planned++;
      if (progress.goalMet) met++;
    }
    if (planned == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: useLightHeader
              ? Colors.white.withValues(alpha: 0.2)
              : colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '${_snapshot!.goals.length} 个',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: useLightHeader
                ? Colors.white
                : colorScheme.onTertiaryContainer,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: useLightHeader
            ? Colors.white.withValues(alpha: 0.2)
            : met == planned
            ? colorScheme.tertiaryContainer
            : colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$met/$planned 达标',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: useLightHeader
              ? Colors.white
              : met == planned
              ? colorScheme.onTertiaryContainer
              : colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }

  Widget _buildEmpty(Color subColor) {
    final colorScheme = Theme.of(context).colorScheme;
    final useDarkGlass = colorScheme.brightness == Brightness.dark;
    return OptionalLiquidGlassCard(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: widget.compact ? 14 : 20,
        horizontal: 16,
      ),
      borderRadius: 24,
      tint: colorScheme.tertiary.withValues(alpha: 0.16),
      isDark: useDarkGlass,
      fallbackDecoration: BoxDecoration(
        color: widget.isLight
            ? (useDarkGlass
                  ? colorScheme.surfaceContainerLow.withValues(alpha: 0.75)
                  : colorScheme.surface.withValues(alpha: 0.92))
            : colorScheme.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: widget.isLight
              ? (useDarkGlass
                    ? Colors.white.withValues(alpha: 0.15)
                    : Colors.white.withValues(alpha: 0.6))
              : Theme.of(context).dividerColor.withValues(alpha: 0.4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: widget.isLight ? 0.08 : (useDarkGlass ? 0.2 : 0.04),
            ),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 30,
            color: subColor.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 8),
          Text(
            '还没有习惯，去创建第一个吧',
            style: TextStyle(color: subColor, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(HabitGoal goal, HabitDisplayOptions display) {
    final progress = _snapshot!.progressOf(goal);
    final rule = _snapshot!.ruleOf(goal);
    final dayProgress = HabitDayProgress(
      habit: goal,
      logicalDate: HabitSleepDurationService.displayLogicalDateFor(
        goal,
        DateTime.now(),
      ),
      status: progress.dayStatus,
      progress: progress,
    );
    return Padding(
      key: ValueKey('habit-today-wrap-${goal.uuid}'),
      padding: EdgeInsets.only(bottom: widget.compact ? 4 : 10),
      child: RepaintBoundary(
        child: HabitCard(
          key: ValueKey('habit-today-card-${goal.uuid}'),
          animationKey: _cardKeyFor(goal),
          compact: widget.compact,
          goal: goal,
          rule: rule,
          dayProgress: dayProgress,
          sleepCoachingMetric: _snapshot!.sleepCoachingMetricFor(goal),
          username: widget.username,
          isLight: widget.isLight,
          displayOptions: display,
          onChanged: _refreshData,
          onStartFocus: widget.onStartFocus ?? _startFocus,
          onViewRecords: widget.onViewRecords ?? () => _viewRecords(goal),
          onTap: () => _viewRecords(goal),
        ),
      ),
    );
  }
}
