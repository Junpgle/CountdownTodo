import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../utils/app_dialogs.dart';
import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';
import '../models/wearbar_health_dataset.dart';
import '../models/wearbar_health_status.dart';
import 'health_card_shell.dart';
import 'health_charts.dart';

/// 对齐 macOS WearBar 的「仪表盘」视图。
class HealthDashboardTab extends StatelessWidget {
  final WearBarHealthDataset dataset;
  final DateTime? selectedDate;
  final bool isLoadingHistory;
  final ValueChanged<DateTime>? onSelectDate;
  final VoidCallback? onOpenActivities;
  final ValueChanged<WearBarActivityRecord>? onSelectActivity;
  final double topPadding;
  final double bottomPadding;

  const HealthDashboardTab({
    super.key,
    required this.dataset,
    this.selectedDate,
    this.isLoadingHistory = false,
    this.onSelectDate,
    this.onOpenActivities,
    this.onSelectActivity,
    this.topPadding = 12,
    this.bottomPadding = 28,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HealthPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rawDate = selectedDate ?? today;
    final effectiveDate = DateTime(rawDate.year, rawDate.month, rawDate.day);
    final dayKey = AppTimeFormats.date(effectiveDate);
    final isViewingToday = AppTimeFormats.isSameDay(effectiveDate, today);

    final perf = isViewingToday ? dataset.athleticPerformance : null;
    final body = isViewingToday ? dataset.bodySnapshot : null;
    final dailySleep = dataset.dailySleepForDay(dayKey);
    final sleep =
        dailySleep.night ?? (isViewingToday ? dataset.latestSleep : null);
    final dayNaps = dailySleep.naps;
    final dayNapMinutes = dailySleep.napMinutes;
    final rhr7 = dataset.trailingMetrics('resting_hr', dayKey, days: 7);
    final hrv7 = dataset.trailingMetrics('hrv', dayKey, days: 7);
    final load7 = dataset.trailingMetrics('training_load', dayKey, days: 7);
    final dayRhr =
        dataset.metricForDay('resting_hr', dayKey) ??
        (isViewingToday && rhr7.isNotEmpty ? rhr7.last : null);
    final dayHrv =
        dataset.metricForDay('hrv', dayKey) ??
        (isViewingToday && hrv7.isNotEmpty ? hrv7.last : null);
    final dayLoad =
        dataset.metricForDay('training_load', dayKey) ??
        (isViewingToday && load7.isNotEmpty ? load7.last : null);
    final dayRa = dataset.metricForDay('running_ability', dayKey);
    final dayTi = dataset.metricForDay('training_index', dayKey);
    final dayFi = dataset.metricForDay('fitness_index', dayKey);
    final dayFa = dataset.metricForDay('fatigue_index', dayKey);
    final dayVo2Exact = dataset.metricForDay('vo2_max', dayKey);
    final dayVo2Prior = dataset.latestMetricOnOrBefore('vo2_max', dayKey);
    final dayWeightExact = dataset.metricForDay('body_weight', dayKey);
    final dayWeightPrior = dataset.latestMetricOnOrBefore(
      'body_weight',
      dayKey,
    );
    final dayBmiExact = dataset.metricForDay('bmi', dayKey);
    final dayBmiPrior = dataset.latestMetricOnOrBefore('bmi', dayKey);

    final syncDt = dataset.lastSyncedDateTime;
    final subtitleParts = <String>[
      '${AppTimeFormats.dateCn(effectiveDate)} ${AppTimeFormats.weekdayZh(effectiveDate.weekday)}',
      if (isViewingToday && syncDt != null)
        '更新于 ${AppTimeFormats.clock(syncDt)}'
      else if (!isViewingToday)
        '历史回看',
    ];

    final recentActs = dataset.activitiesOnOrBefore(dayKey, limit: 4);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final kpiCols = w >= 900 ? 4 : 2;
        final midCols = w >= 960 ? 3 : 1;
        final bottomCols = w >= 780 ? 2 : 1;

        final kpiCards = <Widget>[
          _RunningAbilityKpi(
            perf: perf,
            dayMetric: dayRa,
            isViewingToday: isViewingToday,
            palette: palette,
          ),
          _TrainingIndexKpi(
            perf: perf,
            dayIndex: dayTi,
            dayFitness: dayFi,
            dayFatigue: dayFa,
            isViewingToday: isViewingToday,
            palette: palette,
          ),
          _Vo2MaxKpi(
            body: body,
            exactMetric: dayVo2Exact,
            priorMetric: dayVo2Prior,
            isViewingToday: isViewingToday,
            palette: palette,
          ),
          _WeightBmiKpi(
            body: body,
            exactWeight: dayWeightExact,
            priorWeight: dayWeightPrior,
            exactBmi: dayBmiExact,
            priorBmi: dayBmiPrior,
            isViewingToday: isViewingToday,
            palette: palette,
          ),
        ];

        final midCards = <Widget>[
          _SleepCard(
            sleep: sleep,
            naps: dayNaps,
            napMinutes: dayNapMinutes,
            title: isViewingToday ? '昨晚睡眠' : '当日睡眠',
            palette: palette,
          ),
          _RestingHrCard(rows: rhr7, primaryRow: dayRhr, palette: palette),
          _HrvCard(rows: hrv7, primaryRow: dayHrv, palette: palette),
        ];

        final trainCards = <Widget>[
          _TrainingLoadCard(
            rows: load7,
            primaryRow: dayLoad,
            badgeText: isViewingToday
                ? '近7日'
                : '截至 ${formatHealthDayShort(dayKey)}',
            palette: palette,
          ),
          _RecentActivitiesCard(
            activities: recentActs,
            title: isViewingToday ? '最近运动' : '截至当日运动',
            palette: palette,
            onViewAll: onOpenActivities,
            onSelectActivity: onSelectActivity,
          ),
          _PredictionsCard(perf: dataset.athleticPerformance, palette: palette),
        ];

        final zoneRows = _extractHeartRateZones(
          dataset.bodySnapshot?.heartRateZones,
          palette,
        );
        final bottomCards = <Widget>[
          if (zoneRows.isNotEmpty)
            _HeartRateZonesCard(
              maxHr: JsonValueParser.toNullableInt(
                dataset.bodySnapshot?.heartRateZones?['max_hr'],
              ),
              rows: zoneRows,
              palette: palette,
            ),
          if (dataset.personalBests.isNotEmpty)
            _PersonalBestsCard(
              items: dataset.personalBests.take(6).toList(),
              palette: palette,
            ),
        ];

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, bottomPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '仪表盘',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                  if (onSelectDate != null)
                    _DashboardDateNavigator(
                      date: effectiveDate,
                      today: today,
                      isViewingToday: isViewingToday,
                      isLoading: isLoadingHistory,
                      onSelectDate: onSelectDate!,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              HealthResponsiveGrid(columns: kpiCols, children: kpiCards),
              const SizedBox(height: 12),
              HealthResponsiveGrid(columns: midCols, children: midCards),
              const SizedBox(height: 12),
              HealthResponsiveGrid(columns: midCols, children: trainCards),
              if (bottomCards.isNotEmpty) ...[
                const SizedBox(height: 12),
                HealthResponsiveGrid(
                  columns: bottomCols == 2 && bottomCards.length >= 2 ? 2 : 1,
                  children: bottomCards,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DashboardDateNavigator extends StatelessWidget {
  final DateTime date;
  final DateTime today;
  final bool isViewingToday;
  final bool isLoading;
  final ValueChanged<DateTime> onSelectDate;

  const _DashboardDateNavigator({
    required this.date,
    required this.today,
    required this.isViewingToday,
    required this.isLoading,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        if (isLoading)
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          tooltip: '前一天',
          onPressed: () =>
              onSelectDate(DateTime(date.year, date.month, date.day - 1)),
          icon: const Icon(Icons.chevron_left_rounded, size: 18),
        ),
        ActionChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.calendar_today_rounded, size: 14),
          label: Text(
            AppTimeFormats.date(date),
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          onPressed: () async {
            final picked = await showAppDatePicker(
              context: context,
              initialDate: date,
              firstDate: DateTime(2020, 1, 1),
              lastDate: today,
            );
            if (picked != null) {
              onSelectDate(picked);
            }
          },
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          tooltip: '后一天',
          onPressed: isViewingToday
              ? null
              : () =>
                    onSelectDate(DateTime(date.year, date.month, date.day + 1)),
          icon: const Icon(Icons.chevron_right_rounded, size: 18),
        ),
        if (!isViewingToday)
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: cs.primary,
            ),
            onPressed: () => onSelectDate(today),
            child: const Text('今天'),
          ),
      ],
    );
  }
}

class _RunningAbilityKpi extends StatelessWidget {
  final WearBarAthleticPerformance? perf;
  final WearBarDailyMetricRow? dayMetric;
  final bool isViewingToday;
  final HealthPalette palette;
  const _RunningAbilityKpi({
    required this.perf,
    required this.dayMetric,
    required this.isViewingToday,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ra = perf?.runningAbility ?? dayMetric?.primaryValue;
    final grade = _runningGrade(ra);
    final ranking = perf?.ranking;
    final progress = ra != null ? ((ra - 20) / 48).clamp(0.08, 1.0) : 0.0;
    final subtitle = ranking != null
        ? '超过 ${ranking.toStringAsFixed(1)}% 跑者'
        : (isViewingToday
              ? '跑步能力综合评分'
              : (dayMetric != null ? '当日记录' : '当日无记录'));

    return HealthGlassCard(
      entranceIndex: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.speed_rounded,
            accent: palette.orange,
            title: '跑力指数',
            badge: grade,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppMetricText(
                      ra != null ? ra.toStringAsFixed(1) : '--',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              HealthRingGauge(progress: progress, color: palette.orange),
            ],
          ),
        ],
      ),
    );
  }

  static String _runningGrade(double? ra) {
    if (ra == null) return '--';
    if (ra < 29) return 'D级';
    if (ra < 34) return 'C级';
    if (ra < 40) return 'B级';
    if (ra < 48) return 'A级';
    if (ra < 56) return 'S级';
    if (ra < 64) return 'S+级';
    return 'S++级';
  }
}

class _TrainingIndexKpi extends StatelessWidget {
  final WearBarAthleticPerformance? perf;
  final WearBarDailyMetricRow? dayIndex;
  final WearBarDailyMetricRow? dayFitness;
  final WearBarDailyMetricRow? dayFatigue;
  final bool isViewingToday;
  final HealthPalette palette;
  const _TrainingIndexKpi({
    required this.perf,
    required this.dayIndex,
    required this.dayFitness,
    required this.dayFatigue,
    required this.isViewingToday,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cond = perf?.condition ?? dayIndex?.primaryValue;
    final fitness = perf?.fitness ?? dayFitness?.primaryValue;
    final fatigue = perf?.fatigue ?? dayFatigue?.primaryValue;
    final label = _conditionLabel(cond);
    final valueText = cond == null
        ? '--'
        : '${cond >= 0 ? '+' : ''}${cond.toStringAsFixed(1)}';
    return HealthGlassCard(
      entranceIndex: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.trending_up_rounded,
            accent: palette.blue,
            title: '训练指数',
            badge: label,
          ),
          const SizedBox(height: 12),
          AppMetricText(
            valueText,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          if (fitness != null || fatigue != null)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (fitness != null)
                  HealthPill(
                    text: '体能 ${fitness.toStringAsFixed(1)}',
                    color: palette.blue,
                  ),
                if (fatigue != null)
                  HealthPill(
                    text: '疲劳 ${fatigue.toStringAsFixed(1)}',
                    color: palette.purple,
                  ),
              ],
            )
          else
            Text(
              isViewingToday ? '暂无体能/疲劳数据' : '当日无体能/疲劳数据',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  static String _conditionLabel(double? c) {
    if (c == null) return '--';
    if (c < -5) return '很差';
    if (c < -1) return '较差';
    if (c < 1) return '正常';
    if (c < 3) return '较好';
    return '很好';
  }
}

class _Vo2MaxKpi extends StatelessWidget {
  final WearBarBodySnapshot? body;
  final WearBarDailyMetricRow? exactMetric;
  final WearBarDailyMetricRow? priorMetric;
  final bool isViewingToday;
  final HealthPalette palette;
  const _Vo2MaxKpi({
    required this.body,
    required this.exactMetric,
    required this.priorMetric,
    required this.isViewingToday,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dt = body?.vo2MaxTime != null
        ? JsonValueParser.localDateTime(body!.vo2MaxTime)
        : null;
    final value =
        body?.vo2Max ?? (exactMetric ?? priorMetric)?.primaryValue?.round();
    final subtitle = isViewingToday && dt != null
        ? '更新于 ${AppTimeFormats.monthDaySlash(dt)}'
        : (exactMetric != null
              ? '当日记录'
              : (priorMetric != null
                    ? '记录于 ${formatHealthDayShort(priorMetric!.day)}'
                    : '心肺耐力评估'));
    return HealthGlassCard(
      entranceIndex: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.air_rounded,
            accent: palette.teal,
            title: '最大摄氧量',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                value?.toString() ?? '--',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  'ml/kg/min',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _WeightBmiKpi extends StatelessWidget {
  final WearBarBodySnapshot? body;
  final WearBarDailyMetricRow? exactWeight;
  final WearBarDailyMetricRow? priorWeight;
  final WearBarDailyMetricRow? exactBmi;
  final WearBarDailyMetricRow? priorBmi;
  final bool isViewingToday;
  final HealthPalette palette;
  const _WeightBmiKpi({
    required this.body,
    required this.exactWeight,
    required this.priorWeight,
    required this.exactBmi,
    required this.priorBmi,
    required this.isViewingToday,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dt = body?.weightTime != null
        ? JsonValueParser.localDateTime(body!.weightTime)
        : null;
    final weightVal =
        body?.bodyWeightKg ?? (exactWeight ?? priorWeight)?.primaryValue;
    final bmiVal = body?.bmi ?? (exactBmi ?? priorBmi)?.primaryValue;
    final subtitle = isViewingToday && dt != null
        ? '记录于 ${AppTimeFormats.monthDaySlash(dt)}'
        : (exactWeight != null
              ? '当日记录'
              : (priorWeight != null
                    ? '记录于 ${formatHealthDayShort(priorWeight!.day)}'
                    : '体成分快照'));
    return HealthGlassCard(
      entranceIndex: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.monitor_weight_outlined,
            accent: palette.sky,
            title: '体重 & BMI',
            badge: bmiVal != null ? 'BMI ${bmiVal.toStringAsFixed(1)}' : null,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                weightVal != null ? weightVal.toStringAsFixed(1) : '--',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  'kg',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SleepCard extends StatelessWidget {
  final WearBarSleepSummary? sleep;
  final List<WearBarSleepSummary> naps;
  final int? napMinutes;
  final String title;
  final HealthPalette palette;
  const _SleepCard({
    required this.sleep,
    this.naps = const [],
    this.napMinutes,
    this.title = '昨晚睡眠',
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = sleep;
    final fallAsleep = s?.fallAsleepTime != null
        ? JsonValueParser.localDateTime(s!.fallAsleepTime)
        : null;
    final wakeUp = s?.wakeUpTime != null
        ? JsonValueParser.localDateTime(s!.wakeUpTime)
        : null;

    return HealthGlassCard(
      entranceIndex: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.bedtime_outlined,
            accent: palette.sleepIndigo,
            title: title,
            badge: s?.sleepEfficiencyPercent != null
                ? '效率 ${s!.sleepEfficiencyPercent}%'
                : null,
          ),
          const SizedBox(height: 10),
          if (s == null)
            Padding(
              padding: EdgeInsets.symmetric(vertical: naps.isEmpty ? 32 : 16),
              child: Center(
                child: Text(
                  '暂无睡眠数据',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppMetricText(
                  s.sleepScore?.toString() ?? '--',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '分',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (s.totalSleepMinutes != null)
                      Text(
                        formatHealthMinutesHM(s.totalSleepMinutes!),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    if (fallAsleep != null && wakeUp != null)
                      Text(
                        '${AppTimeFormats.clock(fallAsleep)} - ${AppTimeFormats.clock(wakeUp)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            HealthSleepStageBar(
              deepMinutes: s.deepSleepMinutes ?? 0,
              lightMinutes: s.lightSleepMinutes ?? 0,
              remMinutes: s.dreamSleepMinutes ?? 0,
              rangeStart: fallAsleep != null
                  ? AppTimeFormats.clock(fallAsleep)
                  : null,
              rangeEnd: wakeUp != null ? AppTimeFormats.clock(wakeUp) : null,
            ),
          ],
          if (naps.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: palette.teal.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.nights_stay_outlined,
                    size: 14,
                    color: palette.teal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '零星小睡',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: palette.teal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (naps.length > 1) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${naps.length} 次',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Text(
                    napMinutes != null ? '$napMinutes 分钟' : '时长未记录',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: palette.teal,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RestingHrCard extends StatelessWidget {
  final List<WearBarDailyMetricRow> rows;
  final WearBarDailyMetricRow? primaryRow;
  final HealthPalette palette;
  const _RestingHrCard({
    required this.rows,
    this.primaryRow,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final vals = rows.map((e) => e.avg ?? e.min).whereType<double>().toList();
    final latest = primaryRow?.avg ?? primaryRow?.min;
    final badge = vals.length >= 2
        ? '7日 ${vals.reduce(math.min).round()}-${vals.reduce(math.max).round()}'
        : null;
    final points = rows
        .where((e) => (e.avg ?? e.min) != null)
        .map(
          (e) => HealthChartPoint(
            label: formatHealthDayShort(e.day),
            value: (e.avg ?? e.min)!,
          ),
        )
        .toList();

    return HealthGlassCard(
      entranceIndex: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.favorite_rounded,
            accent: palette.heartRed,
            title: '静息心率',
            badge: badge,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                formatHealthNum(latest),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'bpm',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HealthAreaLineChart(points: points, color: palette.heartRed),
        ],
      ),
    );
  }
}

class _HrvCard extends StatelessWidget {
  final List<WearBarDailyMetricRow> rows;
  final WearBarDailyMetricRow? primaryRow;
  final HealthPalette palette;
  const _HrvCard({required this.rows, this.primaryRow, required this.palette});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final latestRow = primaryRow;
    final badge = latestRow != null && latestRow.hasBaseline
        ? '基准 ${latestRow.baselineMin!.round()}-${latestRow.baselineMax!.round()}'
        : null;
    final points = rows
        .where((e) => e.avg != null)
        .map(
          (e) => HealthChartPoint(
            label: formatHealthDayShort(e.day),
            value: e.avg!,
            bandMin: e.baselineMin,
            bandMax: e.baselineMax,
          ),
        )
        .toList();

    return HealthGlassCard(
      entranceIndex: 6,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.ssid_chart_rounded,
            accent: palette.hrvCyan,
            title: '睡眠 HRV',
            badge: badge,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                formatHealthNum(latestRow?.avg),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'ms',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HealthAreaLineChart(
            points: points,
            color: palette.hrvCyan,
            bandColor: palette.hrvCyan.withValues(alpha: 0.16),
          ),
        ],
      ),
    );
  }
}

class _TrainingLoadCard extends StatelessWidget {
  final List<WearBarDailyMetricRow> rows;
  final WearBarDailyMetricRow? primaryRow;
  final String badgeText;
  final HealthPalette palette;
  const _TrainingLoadCard({
    required this.rows,
    this.primaryRow,
    this.badgeText = '近7日',
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final latest = primaryRow?.avg ?? primaryRow?.max;
    final points = rows
        .where((e) => (e.avg ?? e.max) != null)
        .map(
          (e) => HealthChartPoint(
            label: formatHealthDayShort(e.day),
            value: (e.avg ?? e.max)!,
          ),
        )
        .toList();

    return HealthGlassCard(
      entranceIndex: 7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.local_fire_department_rounded,
            accent: palette.loadRose,
            title: '负荷趋势',
            badge: badgeText,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                formatHealthNum(latest, decimals: 0),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '当前负荷',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HealthAreaLineChart(points: points, color: palette.loadRose, minY: 0),
        ],
      ),
    );
  }
}

class _RecentActivitiesCard extends StatelessWidget {
  final List<WearBarActivityRecord> activities;
  final String title;
  final HealthPalette palette;
  final VoidCallback? onViewAll;
  final ValueChanged<WearBarActivityRecord>? onSelectActivity;

  const _RecentActivitiesCard({
    required this.activities,
    this.title = '最近运动',
    required this.palette,
    this.onViewAll,
    this.onSelectActivity,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return HealthGlassCard(
      entranceIndex: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.directions_run_rounded,
            accent: palette.orange,
            title: title,
            badge: '查看详情',
            onBadgeTap: onViewAll,
          ),
          const SizedBox(height: 10),
          if (activities.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  '暂无运动记录',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            for (var i = 0; i < activities.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 12,
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelectActivity?.call(activities[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: palette.orange.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.directions_run_rounded,
                          size: 18,
                          color: palette.orange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${activities[i].activityTypeLabel} · ${activities[i].distanceKm.toStringAsFixed(2)} km',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            if (activities[i].startDateTime != null)
                              Text(
                                AppTimeFormats.compactDateTime(
                                  activities[i].startDateTime!,
                                ),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: cs.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatHealthDurationClock(activities[i].duration),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _PredictionsCard extends StatelessWidget {
  final WearBarAthleticPerformance? perf;
  final HealthPalette palette;
  const _PredictionsCard({required this.perf, required this.palette});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = _extractPredictions(perf?.predictedTimes);

    return HealthGlassCard(
      entranceIndex: 9,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.timer_outlined,
            accent: palette.purple,
            title: '成绩预测',
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  '暂无预测成绩',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].label,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    rows[i].time,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (rows[i].pace != null) ...[
                    const SizedBox(width: 8),
                    HealthPill(text: rows[i].pace!, color: palette.purple),
                  ],
                ],
              ),
            ],
        ],
      ),
    );
  }

  static List<({String label, String time, String? pace})> _extractPredictions(
    Map<String, dynamic>? raw,
  ) {
    if (raw == null || raw.isEmpty) return const [];
    const order = [
      ('5km', '5 公里', 5.0),
      ('5k', '5 公里', 5.0),
      ('10km', '10 公里', 10.0),
      ('10k', '10 公里', 10.0),
      ('half_marathon', '半程马拉松', 21.0975),
      ('half', '半程马拉松', 21.0975),
      ('hm', '半程马拉松', 21.0975),
      ('marathon', '全程马拉松', 42.195),
      ('full', '全程马拉松', 42.195),
      ('fm', '全程马拉松', 42.195),
    ];
    final used = <String>{};
    final out = <({String label, String time, String? pace})>[];
    for (final spec in order) {
      if (used.contains(spec.$2)) continue;
      final matchKey = raw.keys.cast<String?>().firstWhere(
        (k) => k?.toLowerCase() == spec.$1,
        orElse: () => null,
      );
      if (matchKey == null) continue;
      final val = JsonValueParser.toNullableDouble(raw[matchKey]);
      if (val == null || val <= 0) continue;
      final secs = val > 86400 ? val / 1000.0 : val;
      used.add(spec.$2);
      out.add((
        label: spec.$2,
        time: formatHealthDurationClock(Duration(seconds: secs.round())),
        pace: formatHealthPace(secs / spec.$3),
      ));
    }
    return out;
  }
}

class _HeartRateZonesCard extends StatelessWidget {
  final int? maxHr;
  final List<({String name, String range, Color color})> rows;
  final HealthPalette palette;

  const _HeartRateZonesCard({
    required this.maxHr,
    required this.rows,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return HealthGlassCard(
      entranceIndex: 10,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.favorite_border_rounded,
            accent: palette.heartRed,
            title: '心率区间',
            badge: maxHr != null ? '最大 $maxHr bpm' : null,
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 12,
                color: cs.outlineVariant.withValues(alpha: 0.3),
              ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: rows[i].color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  rows[i].name,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                Text(
                  '${rows[i].range} bpm',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PersonalBestsCard extends StatelessWidget {
  final List<WearBarPersonalBest> items;
  final HealthPalette palette;
  const _PersonalBestsCard({required this.items, required this.palette});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return HealthGlassCard(
      entranceIndex: 11,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HealthCardHeader(
            icon: Icons.emoji_events_outlined,
            accent: palette.orange,
            title: '个人最佳 (PB)',
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 12,
                color: cs.outlineVariant.withValues(alpha: 0.3),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    items[i].displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Text(
                  items[i].formattedValue,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (items[i].dateTime != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    AppTimeFormats.monthDaySlash(items[i].dateTime!),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

List<({String name, String range, Color color})> _extractHeartRateZones(
  Map<String, dynamic>? raw,
  HealthPalette palette,
) {
  if (raw == null || raw.isEmpty) return const [];
  final maxHr = JsonValueParser.toNullableInt(raw['max_hr']);
  final bounds = [
    JsonValueParser.toNullableInt(raw['warm_up']),
    JsonValueParser.toNullableInt(raw['fat_burn']),
    JsonValueParser.toNullableInt(raw['aerobic']),
    JsonValueParser.toNullableInt(raw['anaerobic']),
    JsonValueParser.toNullableInt(raw['extreme']),
  ].whereType<int>().toList();

  if (maxHr != null && bounds.length >= 4) {
    final sorted = bounds.where((b) => b > 0 && b < maxHr).toSet().toList()
      ..sort();
    while (sorted.length > 5) {
      sorted.removeLast();
    }
    final labels = [
      ('热身', Colors.grey),
      ('燃脂', palette.blue),
      ('有氧耐力', palette.green),
      ('无氧耐力', palette.orange),
      ('极限', palette.heartRed),
    ];
    final rows = <({String name, String range, Color color})>[];
    for (var i = 0; i < sorted.length; i++) {
      final low = sorted[i];
      final high = i + 1 < sorted.length
          ? math.max(low, sorted[i + 1] - 1)
          : maxHr;
      final meta = labels[math.min(i, labels.length - 1)];
      rows.add((name: meta.$1, range: '$low ~ $high', color: meta.$2));
    }
    return rows.reversed.toList();
  }
  return const [];
}
