import 'package:flutter/material.dart';

import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';
import '../models/wearbar_health_dataset.dart';
import '../models/wearbar_health_status.dart';
import 'health_card_shell.dart';
import 'health_charts.dart';

/// 对齐 macOS WearBar 的「数据分析」视图。
class HealthAnalyticsTab extends StatefulWidget {
  final WearBarHealthDataset dataset;
  final double topPadding;
  final double bottomPadding;

  const HealthAnalyticsTab({
    super.key,
    required this.dataset,
    this.topPadding = 12,
    this.bottomPadding = 28,
  });

  @override
  State<HealthAnalyticsTab> createState() => _HealthAnalyticsTabState();
}

enum _AnalyticsRange {
  week('1 周', 7),
  month('4 周', 28),
  halfYear('半年', 180),
  year('1 年', 365);

  final String label;
  final int days;
  const _AnalyticsRange(this.label, this.days);
}

class _HealthAnalyticsTabState extends State<HealthAnalyticsTab> {
  _AnalyticsRange _range = _AnalyticsRange.month;

  @override
  Widget build(BuildContext context) {
    final palette = HealthPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final end = DateTime.now();
    final start = end.subtract(Duration(days: _range.days - 1));
    final startKey = AppTimeFormats.date(start);

    List<WearBarDailyMetricRow> slice(String type) => widget.dataset
        .metricsFor(type)
        .where((m) => m.day.compareTo(startKey) >= 0)
        .toList();

    final raRows = slice('running_ability');
    final loadRows = slice('training_load');
    final rhrRows = slice('resting_hr');
    final hrvRows = slice('hrv');
    final tiRows = slice('training_index');
    final fitRows = slice('fitness_index');
    final fatRows = slice('fatigue_index');

    final sleepByDay = <String, List<WearBarSleepSummary>>{};
    for (final s in widget.dataset.mainSleepRecords) {
      final dt = JsonValueParser.localDateTime(
        s.wakeUpTime ?? s.endTime ?? s.startTime,
      );
      if (dt == null || dt.isBefore(start)) continue;
      final key = s.localDayKey ?? AppTimeFormats.date(dt);
      sleepByDay.putIfAbsent(key, () => []).add(s);
    }
    final sleepSlice = <WearBarSleepSummary>[
      for (final key in sleepByDay.keys.toList()..sort())
        if (WearBarDailySleep.fromRecords(sleepByDay[key]!).night != null)
          WearBarDailySleep.fromRecords(sleepByDay[key]!).night!,
    ];

    // Align multi-line index series by day union
    final indexDays = <String>{
      for (final r in tiRows) r.day,
      for (final r in fitRows) r.day,
      for (final r in fatRows) r.day,
    }.toList()..sort();
    Map<String, double?> byDay(List<WearBarDailyMetricRow> list) => {
      for (final r in list) r.day: r.avg ?? r.max,
    };
    final tiMap = byDay(tiRows);
    final fitMap = byDay(fitRows);
    final fatMap = byDay(fatRows);

    String? avgBadge(List<WearBarDailyMetricRow> list, {String suffix = ''}) {
      final vals = list.map((e) => e.avg ?? e.max).whereType<double>().toList();
      if (vals.isEmpty) return null;
      final avg = vals.reduce((a, b) => a + b) / vals.length;
      return '均值 ${avg.toStringAsFixed(1)}$suffix';
    }

    final sleepScores = sleepSlice
        .map((s) => s.sleepScore)
        .whereType<int>()
        .toList();
    final avgSleepScore = sleepScores.isNotEmpty
        ? '均分 ${(sleepScores.reduce((a, b) => a + b) / sleepScores.length).round()}'
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 780 ? 2 : 1;

        final cards = <Widget>[
          HealthGlassCard(
            entranceIndex: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.speed_rounded,
                  accent: palette.orange,
                  title: '跑步能力 (跑力指数)',
                  badge: avgBadge(raRows),
                ),
                const SizedBox(height: 12),
                HealthAreaLineChart(
                  key: ValueKey(_range),
                  points: raRows
                      .where((e) => (e.avg ?? e.max) != null)
                      .map(
                        (e) => HealthChartPoint(
                          label: formatHealthDayShort(e.day),
                          value: (e.avg ?? e.max)!,
                        ),
                      )
                      .toList(),
                  color: palette.orange,
                  height: 152,
                ),
              ],
            ),
          ),
          HealthGlassCard(
            entranceIndex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.local_fire_department_rounded,
                  accent: palette.loadRose,
                  title: '训练负荷趋势',
                  badge: avgBadge(loadRows),
                ),
                const SizedBox(height: 12),
                HealthAreaLineChart(
                  key: ValueKey(_range),
                  points: loadRows
                      .where((e) => (e.avg ?? e.max) != null)
                      .map(
                        (e) => HealthChartPoint(
                          label: formatHealthDayShort(e.day),
                          value: (e.avg ?? e.max)!,
                        ),
                      )
                      .toList(),
                  color: palette.loadRose,
                  minY: 0,
                  height: 152,
                ),
              ],
            ),
          ),
          HealthGlassCard(
            entranceIndex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.show_chart_rounded,
                  accent: palette.blue,
                  title: '训练指数 / 体能 / 疲劳',
                ),
                const SizedBox(height: 12),
                HealthMultiLineChart(
                  key: ValueKey(_range),
                  labels: indexDays.map(formatHealthDayShort).toList(),
                  series: [
                    HealthLineSeries(
                      name: '训练指数',
                      color: palette.blue,
                      values: indexDays.map((d) => tiMap[d]).toList(),
                    ),
                    HealthLineSeries(
                      name: '体能指数',
                      color: palette.sky,
                      values: indexDays.map((d) => fitMap[d]).toList(),
                    ),
                    HealthLineSeries(
                      name: '疲劳指数',
                      color: palette.purple,
                      values: indexDays.map((d) => fatMap[d]).toList(),
                    ),
                  ],
                  height: 132,
                ),
              ],
            ),
          ),
          HealthGlassCard(
            entranceIndex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.favorite_rounded,
                  accent: palette.heartRed,
                  title: '静息心率',
                  badge: avgBadge(rhrRows, suffix: ' bpm'),
                ),
                const SizedBox(height: 12),
                HealthAreaLineChart(
                  key: ValueKey(_range),
                  points: rhrRows
                      .where((e) => (e.avg ?? e.min) != null)
                      .map(
                        (e) => HealthChartPoint(
                          label: formatHealthDayShort(e.day),
                          value: (e.avg ?? e.min)!,
                        ),
                      )
                      .toList(),
                  color: palette.heartRed,
                  height: 152,
                ),
              ],
            ),
          ),
          HealthGlassCard(
            entranceIndex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.ssid_chart_rounded,
                  accent: palette.hrvCyan,
                  title: '睡眠 HRV (含基准范围)',
                  badge: avgBadge(hrvRows, suffix: ' ms'),
                ),
                const SizedBox(height: 12),
                HealthAreaLineChart(
                  key: ValueKey(_range),
                  points: hrvRows
                      .where((e) => e.avg != null)
                      .map(
                        (e) => HealthChartPoint(
                          label: formatHealthDayShort(e.day),
                          value: e.avg!,
                          bandMin: e.baselineMin,
                          bandMax: e.baselineMax,
                        ),
                      )
                      .toList(),
                  color: palette.hrvCyan,
                  height: 152,
                ),
              ],
            ),
          ),
          HealthGlassCard(
            entranceIndex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HealthCardHeader(
                  icon: Icons.bedtime_outlined,
                  accent: palette.sleepIndigo,
                  title: '睡眠得分与时长',
                  badge: avgSleepScore,
                ),
                const SizedBox(height: 12),
                HealthBarChart(
                  key: ValueKey(_range),
                  points: _buildSleepBars(sleepSlice),
                  color: palette.sleepIndigo,
                  maxY: 100,
                  height: 152,
                ),
              ],
            ),
          ),
        ];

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
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '数据分析',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${AppTimeFormats.date(start)} — ${AppTimeFormats.date(end)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  SegmentedButton<_AnalyticsRange>(
                    showSelectedIcon: false,
                    segments: [
                      for (final r in _AnalyticsRange.values)
                        ButtonSegment(value: r, label: Text(r.label)),
                    ],
                    selected: {_range},
                    onSelectionChanged: (s) {
                      if (s.isNotEmpty) setState(() => _range = s.first);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              HealthResponsiveGrid(columns: cols, children: cards),
            ],
          ),
        );
      },
    );
  }

  static List<HealthChartPoint> _buildSleepBars(
    List<WearBarSleepSummary> sleeps,
  ) {
    return sleeps.where((s) => s.sleepScore != null).map((s) {
      final dt = JsonValueParser.localDateTime(s.endTime ?? s.startTime);
      final label = dt != null ? AppTimeFormats.monthDaySlash(dt) : '';
      return HealthChartPoint(label: label, value: s.sleepScore!.toDouble());
    }).toList();
  }
}
