import 'package:flutter/material.dart';

import '../../../widgets/app_motion.dart';
import '../../../utils/page_transitions.dart';
import '../../../utils/app_image_filters.dart';
import '../../../utils/app_dialogs.dart';
import '../../../widgets/app_skeleton.dart';
import '../../../widgets/floating_bottom_bar.dart';
import '../../../widgets/optional_liquid_glass_surface.dart';
import '../../../widgets/platform_backdrop_filter.dart';
import '../models/habit_goal.dart';
import '../models/habit_goal_rule.dart';
import '../models/habit_progress.dart';
import '../services/habit_day_loader.dart';
import '../services/habit_sleep_duration_service.dart';
import '../services/habit_focus_launcher.dart';
import '../services/habit_freeze_service.dart';
import '../widgets/habit_card.dart';
import 'habit_detail_screen.dart';
import 'habit_edit_screen.dart';

/// 习惯中心「今日」标签页：今日概览 + 全部习惯卡片。
class HabitTodayTab extends StatefulWidget {
  final double topPadding;
  final double extraBottomPadding;
  final String username;

  /// 教程要高亮的第一张习惯卡片。
  final GlobalKey? coachTargetKey;

  /// 数据变化后自增，触发重新加载。
  final int reloadTick;

  /// 今日板块顶部的推广 Banner。
  final Widget? topBanner;

  /// 内部数据变化回调（如快速打卡）。
  final VoidCallback? onChanged;

  const HabitTodayTab({
    super.key,
    this.topPadding = 0,
    this.extraBottomPadding = 0,
    required this.username,
    this.coachTargetKey,
    this.reloadTick = 0,
    this.topBanner,
    this.onChanged,
  });

  @override
  State<HabitTodayTab> createState() => _HabitTodayTabState();
}

class _HabitTodayTabState extends State<HabitTodayTab> {
  HabitDaySnapshot? _snapshot;
  final Map<String, GlobalKey> _cardKeys = {};
  HabitDaySnapshot? _groupedGoalsSnapshot;
  List<(String, IconData, List<HabitGoal>)> _groupedGoalsCache = const [];
  bool _loading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadData(showLoadingIndicator: true);
  }

  @override
  void didUpdateWidget(HabitTodayTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadTick != widget.reloadTick) {
      _loadData();
    }
  }

  Future<void> _loadData({bool showLoadingIndicator = false}) async {
    if (!mounted) return;
    final loadGen = ++_loadGeneration;
    if (showLoadingIndicator || _snapshot == null) {
      setState(() => _loading = true);
    }
    final snapshot = await HabitDayLoader.loadForDate(
      DateTime.now(),
      username: widget.username,
    );
    if (mounted && loadGen == _loadGeneration) {
      setState(() {
        _snapshot = snapshot;
        _loading = false;
      });
    }

    // 检查并自动守护昨日遗漏打卡的习惯
    if (snapshot.goals.isNotEmpty) {
      final protected = await HabitFreezeService.autoProtectMissedDays(
        goals: snapshot.goals,
        username: widget.username,
      );
      if (protected.isNotEmpty && mounted) {
        final notice = await HabitFreezeService.popPendingAutoProtectNotice();
        if (notice != null && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            AppSnackBars.showSnackBar(
              context,
              SnackBar(
                content: Text(notice),
                duration: const Duration(seconds: 4),
              ),
            );
          });
        }
      }
    }
  }

  void _handleChanged() {
    widget.onChanged?.call();
    _loadData();
  }

  GlobalKey _cardKeyFor(HabitGoal goal) {
    return _cardKeys.putIfAbsent(goal.uuid, GlobalKey.new);
  }

  Future<void> _openDetail(HabitGoal goal, {GlobalKey? sourceKey}) async {
    final page = HabitDetailScreen(goal: goal, username: widget.username);
    final changed = sourceKey == null
        ? await Navigator.of(context)
              .push(PageTransitions.material(builder: (_) => page))
        : await PageTransitions.pushFromRect(
            context: context,
            page: page,
            sourceKey: sourceKey,
            placeholderBuilder: (_) => Text(
              goal.icon.isNotEmpty ? goal.icon : '🎯',
              style: const TextStyle(fontSize: 30),
            ),
            sourceBorderRadius: BorderRadius.circular(24),
          );
    if (changed == true && mounted) _handleChanged();
  }

  Future<void> _openCreate() async {
    final created = await Navigator.of(
      context,
    ).push(PageTransitions.material(builder: (_) => const HabitEditScreen()));
    if (created == true && mounted) _handleChanged();
  }

  /// 时长型：启动专注并跳转番茄钟，默认时长为习惯设置的默认时长。
  Future<void> _startFocus(HabitGoal goal) => HabitFocusLauncher.open(
    context: context,
    username: widget.username,
    goal: goal,
    sourceKey: _cardKeyFor(goal),
    onReturned: _handleChanged,
  );

  @override
  Widget build(BuildContext context) {
    final isLoading = _loading && _snapshot == null;
    return AppSkeletonSwitcher(
      isLoading: isLoading,
      skeletonBuilder: (_) {
        final skeleton = AppSkeletonListPage(
          topPadding: widget.topPadding + 8,
          maxWidth: 840,
          showHeroCard: true,
          useTwoColumnsOnWide: true,
          wideBreakpoint: 600,
          itemCount: 6,
          itemHeight: 92,
        );
        if (widget.topBanner == null) {
          return skeleton;
        }
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.only(top: widget.topPadding),
              child: widget.topBanner!,
            ),
            Expanded(child: skeleton),
          ],
        );
      },
      childBuilder: (context) {
        final snapshot = _snapshot;
        if (snapshot != null && !snapshot.isEmpty) {
          final bottomPadding =
              floatingBottomNavigationContentPaddingFor(context) +
              widget.extraBottomPadding;
          final groups = _groupedGoals(snapshot);
          final firstGoalUuid = snapshot.goals.first.uuid;
          final hasScrollableBanner = widget.topBanner != null;
          return OptionalLiquidGlassScrollOptimizer(
            child: RefreshIndicator(
              edgeOffset: widget.topPadding,
              onRefresh: _loadData,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 840),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const horizontalPadding = 16.0;
                      const spacing = 12.0;
                      final contentWidth =
                          constraints.maxWidth - horizontalPadding * 2;
                      final crossAxisCount = contentWidth > 600 ? 2 : 1;
                      final cardWidth =
                          (contentWidth - spacing * (crossAxisCount - 1)) /
                          crossAxisCount;
                      return CustomScrollView(
                        slivers: [
                          if (hasScrollableBanner)
                            SliverPadding(
                              padding: EdgeInsets.only(top: widget.topPadding),
                              sliver: SliverToBoxAdapter(
                                child: widget.topBanner!,
                              ),
                            ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              (hasScrollableBanner ? 0.0 : widget.topPadding) +
                                  12,
                              horizontalPadding,
                              0,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: _buildSummaryCard(snapshot),
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 16)),
                          for (final (label, icon, goals) in groups)
                            if (goals.isNotEmpty) ...[
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: _buildGroupHeading(
                                    label,
                                    icon,
                                    goals.length,
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding: const EdgeInsets.only(
                                  left: horizontalPadding,
                                  right: horizontalPadding,
                                  bottom: 16,
                                ),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, rowIndex) {
                                      final firstIndex =
                                          rowIndex * crossAxisCount;
                                      final remaining =
                                          goals.length - firstIndex;
                                      final rowLength =
                                          remaining < crossAxisCount
                                          ? remaining
                                          : crossAxisCount;
                                      final rowChildren = <Widget>[];
                                      for (
                                        var column = 0;
                                        column < rowLength;
                                        column++
                                      ) {
                                        if (column > 0) {
                                          rowChildren.add(
                                            const SizedBox(width: spacing),
                                          );
                                        }
                                        final goal = goals[firstIndex + column];
                                        rowChildren.add(
                                          _buildGoalCard(
                                            snapshot,
                                            goal,
                                            firstGoalUuid,
                                            cardWidth,
                                          ),
                                        );
                                      }
                                      final rowCount =
                                          (goals.length + crossAxisCount - 1) ~/
                                          crossAxisCount;
                                      return RepaintBoundary(
                                        key: ValueKey<int>(rowIndex),
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            bottom: rowIndex + 1 < rowCount
                                                ? spacing
                                                : 0,
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: rowChildren,
                                          ),
                                        ),
                                      );
                                    },
                                    findChildIndexCallback: (Key key) {
                                      if (key is ValueKey<int>) {
                                        final idx = key.value;
                                        final rowCount =
                                            (goals.length +
                                                crossAxisCount -
                                                1) ~/
                                            crossAxisCount;
                                        if (idx >= 0 && idx < rowCount) {
                                          return idx;
                                        }
                                      }
                                      return null;
                                    },
                                    childCount:
                                        (goals.length + crossAxisCount - 1) ~/
                                        crossAxisCount,
                                  ),
                                ),
                              ),
                            ],
                          SliverToBoxAdapter(
                            child: SizedBox(height: bottomPadding),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        }

        final emptyOrShrink = snapshot == null
            ? const SizedBox.shrink()
            : _buildEmpty();
        if (widget.topBanner == null) {
          return emptyOrShrink;
        }
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.only(top: widget.topPadding),
              child: widget.topBanner!,
            ),
            Expanded(child: emptyOrShrink),
          ],
        );
      },
    );
  }

  /// 按设计文档 11.2 分组：清晨 / 白天 / 晚间 / 本周（本月）目标。
  List<(String, IconData, List<HabitGoal>)> _groupedGoals(
    HabitDaySnapshot snapshot,
  ) {
    if (identical(_groupedGoalsSnapshot, snapshot)) {
      return _groupedGoalsCache;
    }

    final groups = <(String, IconData, List<HabitGoal>)>[
      ('清晨打卡', Icons.wb_twilight_rounded, []),
      ('白天打卡', Icons.wb_sunny_rounded, []),
      ('晚间打卡', Icons.nightlight_round, []),
      ('本周目标', Icons.event_repeat_rounded, []),
      ('本月目标', Icons.calendar_month_rounded, []),
    ];
    for (final goal in snapshot.goals) {
      final rule = snapshot.ruleOf(goal);
      final groupIndex = _groupIndex(goal, rule);
      groups[groupIndex].$3.add(goal);
    }
    _groupedGoalsSnapshot = snapshot;
    return _groupedGoalsCache = groups;
  }

  Widget _buildGroupHeading(String label, IconData icon, int goalCount) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$goalCount',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalCard(
    HabitDaySnapshot snapshot,
    HabitGoal goal,
    String firstGoalUuid,
    double width,
  ) {
    return SizedBox(
      key: goal.uuid == firstGoalUuid
          ? widget.coachTargetKey ?? ValueKey(goal.uuid)
          : ValueKey(goal.uuid),
      width: width,
      child: HabitCard(
        key: ValueKey('habit-today-tab-${goal.uuid}'),
        goal: goal,
        rule: snapshot.ruleOf(goal),
        dayProgress: _dayProgress(snapshot, goal),
        sleepCoachingMetric: snapshot.sleepCoachingMetricFor(goal),
        username: widget.username,
        onChanged: _handleChanged,
        onStartFocus: _startFocus,
        animationKey: _cardKeyFor(goal),
        onTap: () => _openDetail(goal, sourceKey: _cardKeyFor(goal)),
      ),
    );
  }

  /// 目标时间分组：清晨 05:00-10:00，晚间 >= 21:00 或 < 05:00（深夜），其余归白天；
  /// 时长型按统计周期归入本周/本月目标。
  int _groupIndex(HabitGoal goal, HabitGoalRuleRevision rule) {
    if (goal.sourceType == HabitSourceType.pomodoroTag ||
        goal.sourceType == HabitSourceType.durationCheckIn) {
      switch (rule.periodType) {
        case HabitPeriodType.weekly:
          return 3;
        case HabitPeriodType.monthly:
          return 4;
        case HabitPeriodType.daily:
        case HabitPeriodType.weekdays:
        case HabitPeriodType.custom:
          return 1;
      }
    }
    if (goal.sourceType == HabitSourceType.timeCheckIn) {
      final minute = rule.targetTimeMinute ?? 0;
      if (minute < 5 * 60 || minute >= 21 * 60) return 2; // 深夜或晚间归入晚间打卡
      if (minute >= 5 * 60 && minute < 10 * 60) return 0; // 05:00-10:00 归入清晨打卡
    }
    return 1;
  }

  HabitDayProgress _dayProgress(HabitDaySnapshot snapshot, HabitGoal goal) {
    final progress = snapshot.progressOf(goal);
    return HabitDayProgress(
      habit: goal,
      logicalDate: HabitSleepDurationService.displayLogicalDateFor(
        goal,
        DateTime.now(),
      ),
      status: progress.dayStatus,
      progress: progress,
    );
  }

  Widget _buildSummaryCard(HabitDaySnapshot snapshot) {
    final colorScheme = Theme.of(context).colorScheme;
    int planned = 0;
    int met = 0;
    for (final goal in snapshot.goals) {
      final progress = snapshot.progressOf(goal);
      if (!progress.isPlanned) continue;
      planned++;
      if (progress.goalMet) met++;
    }

    return PlatformBackdropFilter(
      filter: AppImageFilters.blur30,
      clipBorderRadius: BorderRadius.circular(28),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.primaryContainer.withValues(alpha: 0.7),
              colorScheme.tertiaryContainer.withValues(alpha: 0.3),
            ],
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: colorScheme.onSurface.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '今日进度',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    planned == 0 ? '今天没有计划' : '$met / $planned 已完成',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
            if (planned > 0)
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppAnimatedBar(
                      value: met / planned,
                      builder: (progress) => CircularProgressIndicator(
                        value: progress,
                        semanticsValue: '${(met / planned * 100).round()}%',
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        backgroundColor: colorScheme.onSurface.withValues(
                          alpha: 0.1,
                        ),
                        valueColor: AlwaysStoppedAnimation(colorScheme.primary),
                      ),
                    ),
                    Center(
                      child: AppMetricText(
                        '${(met / planned * 100).round()}%',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 56,
            color: colorScheme.outline.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 16),
          Text(
            '还没有习惯\n创建第一个习惯，开始每日打卡吧',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.6,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _openCreate,
            icon: const Icon(Icons.add_rounded),
            label: const Text('新建习惯'),
          ),
        ],
      ),
    );
  }
}
