import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../utils/app_dialogs.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/app_sheet_widgets.dart';
import '../models/wearbar_health_dataset.dart';
import 'health_card_shell.dart';
import 'health_charts.dart';

enum _ActivityPeriod {
  week('周'),
  month('月'),
  year('年'),
  all('全部');

  final String label;
  const _ActivityPeriod(this.label);
}

/// 对齐 macOS WearBar 的「运动记录」视图（支持宽屏左右分栏、窄屏弹窗详情）。
class HealthActivitiesTab extends StatefulWidget {
  final WearBarHealthDataset dataset;
  final String? initialActivityId;
  final double topPadding;
  final double bottomPadding;

  const HealthActivitiesTab({
    super.key,
    required this.dataset,
    this.initialActivityId,
    this.topPadding = 12,
    this.bottomPadding = 28,
  });

  @override
  State<HealthActivitiesTab> createState() => _HealthActivitiesTabState();
}

class _HealthActivitiesTabState extends State<HealthActivitiesTab> {
  _ActivityPeriod _period = _ActivityPeriod.month;
  int _offset = 0; // 0 = current period, -1 = previous, ...
  bool _runningOnly = false;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialActivityId;
  }

  @override
  void didUpdateWidget(HealthActivitiesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialActivityId != null &&
        widget.initialActivityId != oldWidget.initialActivityId) {
      _selectedId = widget.initialActivityId;
    }
  }

  (DateTime? start, DateTime? end, String label) _periodWindow() {
    final now = DateTime.now();
    switch (_period) {
      case _ActivityPeriod.week:
        final today = DateTime(now.year, now.month, now.day);
        final monday = today.subtract(Duration(days: today.weekday - 1));
        final start = monday.add(Duration(days: _offset * 7));
        final end = start.add(
          const Duration(days: 6, hours: 23, minutes: 59, seconds: 59),
        );
        return (
          start,
          end,
          '${AppTimeFormats.date(start)} — ${AppTimeFormats.date(end)}',
        );
      case _ActivityPeriod.month:
        final start = DateTime(now.year, now.month + _offset, 1);
        final end = DateTime(start.year, start.month + 1, 0, 23, 59, 59);
        return (
          start,
          end,
          '${AppTimeFormats.date(start)} — ${AppTimeFormats.date(end)}',
        );
      case _ActivityPeriod.year:
        final year = now.year + _offset;
        final start = DateTime(year, 1, 1);
        final end = DateTime(year, 12, 31, 23, 59, 59);
        return (start, end, '$year 年');
      case _ActivityPeriod.all:
        return (null, null, '全部历史运动');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HealthPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final (winStart, winEnd, winLabel) = _periodWindow();

    final filtered = widget.dataset.activities.where((a) {
      if (_runningOnly && !a.isRunning) return false;
      final dt = a.startDateTime;
      if (winStart != null && dt != null && dt.isBefore(winStart)) return false;
      if (winEnd != null && dt != null && dt.isAfter(winEnd)) return false;
      return true;
    }).toList();

    final totalDistKm = filtered.fold<double>(0, (s, a) => s + a.distanceKm);
    final totalActiveMs = filtered.fold<int>(
      0,
      (s, a) => s + (a.activeTimeMs ?? 0),
    );
    final totalLoad = filtered.fold<double>(
      0,
      (s, a) => s + (a.effectiveLoad ?? 0),
    );
    final totalAscent = filtered.fold<double>(0, (s, a) => s + (a.ascent ?? 0));
    final avgPace = totalDistKm > 0 && totalActiveMs > 0
        ? (totalActiveMs / 1000.0) / totalDistKm
        : null;

    // Bar chart sorted ascending by start time
    final asc = List<WearBarActivityRecord>.from(filtered.reversed);
    final barPoints = asc.map((a) {
      final dt = a.startDateTime;
      return HealthChartPoint(
        label: dt != null ? AppTimeFormats.monthDaySlash(dt) : '',
        value: a.distanceKm,
      );
    }).toList();

    final selected = filtered.cast<WearBarActivityRecord?>().firstWhere(
      (a) => a?.activityId == _selectedId,
      orElse: () => null,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;

        final mainContent = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            widget.topPadding,
            16,
            widget.bottomPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '运动记录',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        winLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<_ActivityPeriod>(
                        showSelectedIcon: false,
                        segments: [
                          for (final p in _ActivityPeriod.values)
                            ButtonSegment(value: p, label: Text(p.label)),
                        ],
                        selected: {_period},
                        onSelectionChanged: (s) {
                          if (s.isNotEmpty) {
                            setState(() {
                              _period = s.first;
                              _offset = 0;
                            });
                          }
                        },
                      ),
                      if (_period != _ActivityPeriod.all) ...[
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _offset -= 1),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                          ),
                          tooltip: '上一周期',
                        ),
                        IconButton.outlined(
                          visualDensity: VisualDensity.compact,
                          onPressed: _offset < 0
                              ? () => setState(() => _offset += 1)
                              : null,
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                          ),
                          tooltip: '下一周期',
                        ),
                      ],
                      FilterChip(
                        label: const Text('仅跑步'),
                        selected: _runningOnly,
                        onSelected: (v) => setState(() => _runningOnly = v),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              HealthGlassCard(
                entranceIndex: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HealthCardHeader(
                      icon: Icons.bar_chart_rounded,
                      accent: palette.orange,
                      title: '周期统计',
                      badge: '共 ${filtered.length} 次',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 20,
                      runSpacing: 10,
                      children: [
                        _PeriodMetric(
                          '总距离',
                          '${totalDistKm.toStringAsFixed(2)} km',
                        ),
                        _PeriodMetric(
                          '总时间',
                          formatHealthDurationClock(
                            Duration(milliseconds: totalActiveMs),
                          ),
                        ),
                        _PeriodMetric('总负荷', totalLoad.round().toString()),
                        _PeriodMetric(
                          '累计爬升',
                          '${totalAscent.toStringAsFixed(1)} m',
                        ),
                        _PeriodMetric('平均配速', formatHealthPace(avgPace)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    HealthBarChart(
                      key: ValueKey((_period, _runningOnly)),
                      points: barPoints,
                      color: palette.orange,
                      height: 150,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              HealthGlassCard(
                entranceIndex: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HealthCardHeader(
                      icon: Icons.format_list_bulleted_rounded,
                      accent: palette.orange,
                      title: '运动记录列表',
                      badge: '点击查看详情',
                    ),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            '当前周期暂无运动记录',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < filtered.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 10,
                            color: cs.outlineVariant.withValues(alpha: 0.35),
                          ),
                        _ActivityListRow(
                          activity: filtered[i],
                          palette: palette,
                          selected:
                              wide &&
                              filtered[i].activityId == selected?.activityId,
                          onTap: () {
                            if (wide) {
                              setState(
                                () => _selectedId = filtered[i].activityId,
                              );
                            } else {
                              _showActivityDetailSheet(
                                context,
                                filtered[i],
                                palette,
                              );
                            }
                          },
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        );

        if (!wide || selected == null) {
          return mainContent;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 6, child: mainContent),
            Container(
              width: 1,
              color: cs.outlineVariant.withValues(alpha: 0.35),
            ),
            Expanded(
              flex: 4,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  widget.topPadding,
                  16,
                  widget.bottomPadding,
                ),
                child: AppEntrance(
                  key: ValueKey(selected.activityId),
                  card: false,
                  offset: const Offset(24, 0),
                  child: _ActivityDetailPanel(
                    activity: selected,
                    palette: palette,
                    onClose: () => setState(() => _selectedId = null),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showActivityDetailSheet(
    BuildContext context,
    WearBarActivityRecord activity,
    HealthPalette palette,
  ) {
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      showDragHandle: false,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppSheetDragHandle(),
            AppSheetHeader(
              icon: Icons.directions_run_rounded,
              title: activity.activityTypeLabel,
              subtitle: activity.startDateTime != null
                  ? AppTimeFormats.fullDateTime(activity.startDateTime!)
                  : null,
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  MediaQuery.viewPaddingOf(ctx).bottom + 28,
                ),
                child: _ActivityDetailPanel(
                  activity: activity,
                  palette: palette,
                  showHeader: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodMetric extends StatelessWidget {
  final String label;
  final String value;
  const _PeriodMetric(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        AppMetricText(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ActivityListRow extends StatelessWidget {
  final WearBarActivityRecord activity;
  final HealthPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _ActivityListRow({
    required this.activity,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dt = activity.startDateTime;
    final pace =
        activity.avgPace ??
        (activity.distanceKm > 0 && (activity.activeTimeMs ?? 0) > 0
            ? (activity.activeTimeMs! / 1000.0) / activity.distanceKm
            : null);

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: selected
            ? cs.primaryContainer.withValues(alpha: 0.35)
            : Colors.transparent,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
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
                        activity.activityTypeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (dt != null)
                        Text(
                          AppTimeFormats.compactDateTime(dt),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${activity.distanceKm.toStringAsFixed(2)} km',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      '${formatHealthDurationClock(activity.duration)} · ${formatHealthPace(pace)}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                if (activity.effectiveLoad != null) ...[
                  const SizedBox(width: 8),
                  HealthPill(
                    text: '负荷 ${activity.effectiveLoad!.round()}',
                    color: palette.orange,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityDetailPanel extends StatelessWidget {
  final WearBarActivityRecord activity;
  final HealthPalette palette;
  final VoidCallback? onClose;
  final bool showHeader;

  const _ActivityDetailPanel({
    required this.activity,
    required this.palette,
    this.onClose,
    this.showHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pace =
        activity.avgPace ??
        (activity.distanceKm > 0 && (activity.activeTimeMs ?? 0) > 0
            ? (activity.activeTimeMs! / 1000.0) / activity.distanceKm
            : null);

    final stats = <(String, String)>[
      ('距离', '${activity.distanceKm.toStringAsFixed(2)} km'),
      ('时长', formatHealthDurationClock(activity.duration)),
      ('平均配速', formatHealthPace(pace)),
      (
        '平均心率',
        activity.avgHeartRate != null
            ? '${activity.avgHeartRate!.round()} bpm'
            : '--',
      ),
      (
        '最高心率',
        activity.maxHeartRate != null
            ? '${activity.maxHeartRate!.round()} bpm'
            : '--',
      ),
      (
        '卡路里',
        activity.calories != null ? '${activity.calories!.round()} kcal' : '--',
      ),
      (
        '训练负荷',
        activity.effectiveLoad != null
            ? activity.effectiveLoad!.round().toString()
            : '--',
      ),
      (
        '累计爬升',
        activity.ascent != null
            ? '${activity.ascent!.toStringAsFixed(1)} m'
            : '--',
      ),
      (
        'VO2max',
        activity.vo2Max != null ? activity.vo2Max!.round().toString() : '--',
      ),
    ];

    final splits = activity.paceSplitsList;
    final maxSplit = splits.fold<double>(0, (m, e) => math.max(m, e.$2));
    final zones = activity.paceZoneEntries;
    final totalZoneSec = zones.fold<double>(0, (s, e) => s + e.$2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activity.activityTypeLabel,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (activity.startDateTime != null)
                      Text(
                        AppTimeFormats.compactDateTime(activity.startDateTime!),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: '关闭详情',
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        HealthResponsiveGrid(
          columns: 3,
          spacing: 8,
          children: [
            for (final s in stats)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.$1,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      s.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (splits.isNotEmpty) ...[
          const SizedBox(height: 14),
          HealthGlassCard(
            entranceIndex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.flag_outlined,
                  accent: palette.orange,
                  title: '每公里配速',
                ),
                const SizedBox(height: 10),
                for (final sp in splits) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 68,
                          child: Text(
                            sp.$1,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: AppAnimatedBar(
                              value: maxSplit > 0 ? (sp.$2 / maxSplit) : 0,
                              builder: (fraction) => LinearProgressIndicator(
                                value: fraction,
                                minHeight: 8,
                                color: palette.orange,
                                backgroundColor: cs.onSurface.withValues(
                                  alpha: 0.08,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 44,
                          child: Text(
                            formatHealthPace(sp.$2),
                            textAlign: TextAlign.right,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (zones.isNotEmpty && totalZoneSec > 0) ...[
          const SizedBox(height: 12),
          HealthGlassCard(
            entranceIndex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.equalizer_rounded,
                  accent: palette.hrvCyan,
                  title: '配速区间占比',
                ),
                const SizedBox(height: 10),
                for (final z in zones) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 90,
                          child: Text(
                            z.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: AppAnimatedBar(
                              value: (z.$2 / totalZoneSec).clamp(0.0, 1.0),
                              builder: (fraction) => LinearProgressIndicator(
                                value: fraction,
                                minHeight: 8,
                                color: palette.hrvCyan,
                                backgroundColor: cs.onSurface.withValues(
                                  alpha: 0.08,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 40,
                          child: Text(
                            '${(z.$2 / totalZoneSec * 100).round()}%',
                            textAlign: TextAlign.right,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
