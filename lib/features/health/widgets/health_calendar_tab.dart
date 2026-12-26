import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../utils/time_utils.dart';
import '../models/wearbar_health_dataset.dart';
import '../models/wearbar_health_status.dart';
import 'health_card_shell.dart';
import 'health_charts.dart';

/// 对齐 macOS WearBar 的「日历」视图。
class HealthCalendarTab extends StatefulWidget {
  final WearBarHealthDataset dataset;
  final String? loadingMonthKey;
  final void Function(DateTime month, {bool force})? onMonthChanged;
  final ValueChanged<DateTime>? onOpenDayInDashboard;
  final ValueChanged<WearBarActivityRecord>? onSelectActivity;
  final double topPadding;
  final double bottomPadding;

  const HealthCalendarTab({
    super.key,
    required this.dataset,
    this.loadingMonthKey,
    this.onMonthChanged,
    this.onOpenDayInDashboard,
    this.onSelectActivity,
    this.topPadding = 12,
    this.bottomPadding = 28,
  });

  @override
  State<HealthCalendarTab> createState() => _HealthCalendarTabState();
}

class _HealthCalendarTabState extends State<HealthCalendarTab> {
  late DateTime _month;
  late DateTime _selectedDay;
  int _monthDirection = 1;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onMonthChanged?.call(_month);
    });
  }

  String get _currentMonthKey => AppTimeFormats.yearMonth(_month);

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta, 1);
    setState(() {
      _month = next;
      _monthDirection = delta.sign;
    });
    widget.onMonthChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HealthPalette.of(context);
    final cs = Theme.of(context).colorScheme;

    // Index data by YYYY-MM-DD
    final sleepRecordsByDay = <String, List<WearBarSleepSummary>>{};
    for (final s in widget.dataset.sleepRecords) {
      final key = s.localDayKey;
      if (key != null) {
        sleepRecordsByDay.putIfAbsent(key, () => []).add(s);
      }
    }
    final sleepByDay = <String, WearBarDailySleep>{
      for (final entry in sleepRecordsByDay.entries)
        entry.key: WearBarDailySleep.fromRecords(entry.value),
    };
    final actByDay = <String, List<WearBarActivityRecord>>{};
    for (final a in widget.dataset.activities) {
      final dt = a.startDateTime;
      if (dt == null) continue;
      final k = AppTimeFormats.date(dt);
      actByDay.putIfAbsent(k, () => []).add(a);
    }
    final rhrByDay = <String, WearBarDailyMetricRow>{
      for (final m in widget.dataset.metricsFor('resting_hr')) m.day: m,
    };
    final hrvByDay = <String, WearBarDailyMetricRow>{
      for (final m in widget.dataset.metricsFor('hrv')) m.day: m,
    };

    final selectedKey = AppTimeFormats.date(_selectedDay);
    final daySleep = sleepByDay[selectedKey];
    final dayNightSleep = daySleep?.night;
    final dayNaps = daySleep?.naps ?? const <WearBarSleepSummary>[];
    final dayNapMinutes = daySleep?.napMinutes;
    final dayActs = actByDay[selectedKey] ?? const [];
    final dayRhr = rhrByDay[selectedKey];
    final dayHrv = hrvByDay[selectedKey];
    final dayVo2 = widget.dataset.metricForDay('vo2_max', selectedKey);
    final dayWeight = widget.dataset.metricForDay('body_weight', selectedKey);
    final dayBmi = widget.dataset.metricForDay('bmi', selectedKey);
    final isLoadingMonth = widget.loadingMonthKey == _currentMonthKey;

    final firstWeekdayOffset = _month.weekday - 1; // Mon=0..Sun=6
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final totalCells = ((firstWeekdayOffset + daysInMonth) / 7).ceil() * 7;

    final calendarCard = HealthGlassCard(
      entranceIndex: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${_month.year}年${_month.month}月',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (isLoadingMonth) ...[
                      const SizedBox(width: 8),
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.onMonthChanged != null)
                IconButton.outlined(
                  visualDensity: VisualDensity.compact,
                  tooltip: '重新加载本月历史',
                  onPressed: isLoadingMonth
                      ? null
                      : () => widget.onMonthChanged!(_month, force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              const SizedBox(width: 4),
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final w in AppTimeFormats.weekdayShortLabelsZh)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          AppEntrance(
            key: ValueKey(_month),
            card: false,
            offset: Offset(10.0 * _monthDirection, 0),
            child: Column(
              children: [
                for (var r = 0; r < totalCells ~/ 7; r++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: _buildDayCell(
                              context,
                              r * 7 + c - firstWeekdayOffset + 1,
                              daysInMonth,
                              sleepByDay,
                              actByDay,
                              palette,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LegendDot(color: palette.sleepIndigo, label: '睡眠'),
              const SizedBox(width: 16),
              _LegendDot(color: palette.orange, label: '运动'),
            ],
          ),
        ],
      ),
    );

    final inspectorCard = HealthGlassCard(
      entranceIndex: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: HealthCardHeader(
                  icon: Icons.event_note_outlined,
                  accent: palette.teal,
                  title:
                      '${AppTimeFormats.dateCn(_selectedDay)} ${AppTimeFormats.weekdayZh(_selectedDay.weekday)}',
                ),
              ),
              if (widget.onOpenDayInDashboard != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => widget.onOpenDayInDashboard!(_selectedDay),
                  icon: const Icon(Icons.open_in_new_rounded, size: 14),
                  label: const Text('在仪表盘查看'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if ((daySleep == null || daySleep.isEmpty) &&
              dayActs.isEmpty &&
              dayRhr == null &&
              dayHrv == null &&
              dayVo2 == null &&
              dayWeight == null &&
              dayBmi == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  '当日暂无记录',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else ...[
            if (dayNightSleep != null) ...[
              _InspectorRow(
                icon: Icons.bedtime_outlined,
                color: palette.sleepIndigo,
                title: '睡眠 ${dayNightSleep.sleepScore ?? '--'} 分',
                subtitle: dayNightSleep.totalSleepMinutes != null
                    ? '总时长 ${formatHealthMinutesHM(dayNightSleep.totalSleepMinutes!)}'
                          '${dayNightSleep.sleepEfficiencyPercent != null ? ' · 效率 ${dayNightSleep.sleepEfficiencyPercent}%' : ''}'
                    : '睡眠记录',
              ),
              const SizedBox(height: 10),
            ],
            if (dayNaps.isNotEmpty) ...[
              _InspectorRow(
                icon: Icons.nights_stay_outlined,
                color: palette.teal,
                title: dayNaps.length > 1
                    ? '零星小睡 · ${dayNaps.length} 次'
                    : '零星小睡',
                subtitle: dayNapMinutes != null
                    ? '共 $dayNapMinutes 分钟'
                    : '时长未记录',
              ),
              const SizedBox(height: 10),
            ],
            if (dayRhr != null || dayHrv != null) ...[
              Row(
                children: [
                  if (dayRhr != null)
                    Expanded(
                      child: _InspectorMiniMetric(
                        key: const ValueKey('静息心率'),
                        label: '静息心率',
                        value:
                            '${formatHealthNum(dayRhr.avg ?? dayRhr.min)} bpm',
                        color: palette.heartRed,
                      ),
                    ),
                  if (dayRhr != null && dayHrv != null)
                    const SizedBox(width: 8),
                  if (dayHrv != null)
                    Expanded(
                      child: _InspectorMiniMetric(
                        key: const ValueKey('夜间 HRV'),
                        label: '夜间 HRV',
                        value: '${formatHealthNum(dayHrv.avg)} ms',
                        color: palette.hrvCyan,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (dayVo2 != null || dayWeight != null || dayBmi != null) ...[
              Row(
                children: [
                  if (dayVo2 != null)
                    Expanded(
                      child: _InspectorMiniMetric(
                        key: const ValueKey('VO2Max'),
                        label: 'VO2Max',
                        value: formatHealthNum(
                          dayVo2.primaryValue,
                          decimals: 0,
                        ),
                        color: palette.teal,
                      ),
                    ),
                  if (dayVo2 != null && (dayWeight != null || dayBmi != null))
                    const SizedBox(width: 8),
                  if (dayWeight != null || dayBmi != null)
                    Expanded(
                      child: _InspectorMiniMetric(
                        key: const ValueKey('体重 / BMI'),
                        label: '体重 / BMI',
                        value:
                            '${dayWeight?.primaryValue != null ? '${dayWeight!.primaryValue!.toStringAsFixed(1)} kg' : '--'}'
                            '${dayBmi?.primaryValue != null ? ' / ${dayBmi!.primaryValue!.toStringAsFixed(1)}' : ''}',
                        color: palette.sky,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            for (final a in dayActs) ...[
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => widget.onSelectActivity?.call(a),
                child: _InspectorRow(
                  icon: Icons.directions_run_rounded,
                  color: palette.orange,
                  title:
                      '${a.activityTypeLabel} · ${a.distanceKm.toStringAsFixed(2)} km',
                  subtitle:
                      '用时 ${formatHealthDurationClock(a.duration)}'
                      '${a.effectiveLoad != null ? ' · 负荷 ${a.effectiveLoad!.round()}' : ''}',
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            widget.topPadding,
            16,
            widget.bottomPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '日历',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: calendarCard),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: inspectorCard),
                  ],
                )
              else ...[
                calendarCard,
                const SizedBox(height: 12),
                inspectorCard,
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDayCell(
    BuildContext context,
    int dayNum,
    int daysInMonth,
    Map<String, WearBarDailySleep> sleepByDay,
    Map<String, List<WearBarActivityRecord>> actByDay,
    HealthPalette palette,
  ) {
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 44);
    }
    final cs = Theme.of(context).colorScheme;
    final date = DateTime(_month.year, _month.month, dayNum);
    final key = AppTimeFormats.date(date);
    final isSelected = AppTimeFormats.isSameDay(date, _selectedDay);
    final isToday = AppTimeFormats.isSameDay(date, DateTime.now());
    final daySleep = sleepByDay[key];
    final hasSleep = daySleep != null && !daySleep.isEmpty;
    final hasAct = actByDay.containsKey(key);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _selectedDay = date),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        height: 44,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: isSelected
              ? cs.primary.withValues(alpha: 0.18)
              : (isToday
                    ? cs.surfaceContainerHighest.withValues(alpha: 0.5)
                    : Colors.transparent),
          borderRadius: BorderRadius.circular(12),
          border: isSelected ? Border.all(color: cs.primary, width: 1.4) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$dayNum',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: isSelected || isToday
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: isSelected ? cs.primary : cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (hasSleep)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.sleepIndigo,
                      shape: BoxShape.circle,
                    ),
                  ),
                if (hasSleep && hasAct) const SizedBox(width: 3),
                if (hasAct)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _InspectorRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _InspectorRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectorMiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _InspectorMiniMetric({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color),
          ),
          const SizedBox(height: 2),
          AppMetricText(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
