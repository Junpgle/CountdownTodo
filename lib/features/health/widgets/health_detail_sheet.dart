import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../utils/app_dialogs.dart';
import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/app_sheet_widgets.dart';
import '../models/wearbar_health_status.dart';

/// 弹出身体健康（华为运动健康 / WearBar）详情底部面板。
Future<void> showWearBarHealthDetailSheet(
  BuildContext context, {
  required WearBarHealthStatus status,
  VoidCallback? onRefresh,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    showDragHandle: false,
    builder: (sheetContext) =>
        WearBarHealthDetailSheet(status: status, onRefresh: onRefresh),
  );
}

class WearBarHealthDetailSheet extends StatelessWidget {
  final WearBarHealthStatus status;
  final VoidCallback? onRefresh;

  const WearBarHealthDetailSheet({
    super.key,
    required this.status,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final syncDt = status.lastSync?.syncedAtDateTime;
    final subtitleParts = <String>[
      if (status.date != null) status.date!,
      if (syncDt != null) '同步于 ${AppTimeFormats.compactDateTime(syncDt)}',
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSheetDragHandle(),
          AppSheetHeader(
            icon: Icons.monitor_heart_outlined,
            title: '身体健康详情',
            subtitle: subtitleParts.isEmpty
                ? '华为运动健康云端摘要'
                : subtitleParts.join(' · '),
            trailing: onRefresh != null
                ? IconButton(
                    onPressed: () {
                      onRefresh?.call();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: '刷新数据',
                  )
                : null,
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.viewPaddingOf(context).bottom + 28,
              ),
              shrinkWrap: true,
              children: [
                if (status.latestSleep != null) ...[
                  _DetailSectionCard(
                    index: 0,
                    title: '睡眠分析',
                    icon: Icons.bedtime_outlined,
                    rows: _buildSleepRows(status.latestSleep!),
                  ),
                  const SizedBox(height: 12),
                ],
                if (status.restingHrLatest != null ||
                    status.hrvLatest != null) ...[
                  _DetailSectionCard(
                    index: 1,
                    title: '心率与恢复',
                    icon: Icons.favorite_outline_rounded,
                    rows: _buildRecoveryRows(status),
                  ),
                  const SizedBox(height: 12),
                ],
                if (status.athleticPerformance != null ||
                    status.trainingLoadLatest != null) ...[
                  _DetailSectionCard(
                    index: 2,
                    title: '运动表现与负荷',
                    icon: Icons.speed_rounded,
                    rows: _buildPerformanceRows(status),
                  ),
                  const SizedBox(height: 12),
                ],
                if (status.bodySnapshot != null) ...[
                  _DetailSectionCard(
                    index: 3,
                    title: '体能与身体指标',
                    icon: Icons.accessibility_new_rounded,
                    rows: _buildBodyRows(status.bodySnapshot!),
                  ),
                  const SizedBox(height: 12),
                ],
                if (status.recent7dTraining != null &&
                    status.recent7dTraining!.activityCount > 0) ...[
                  _DetailSectionCard(
                    index: 4,
                    title: '近${status.recent7dTraining!.lookbackDays}天训练统计',
                    icon: Icons.directions_run_rounded,
                    rows: _buildTrainingRows(status.recent7dTraining!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_DetailRow> _buildSleepRows(WearBarSleepSummary s) {
    final fallAsleep = s.fallAsleepTime != null
        ? JsonValueParser.localDateTime(s.fallAsleepTime)
        : null;
    final wakeUp = s.wakeUpTime != null
        ? JsonValueParser.localDateTime(s.wakeUpTime)
        : null;
    return [
      if (s.sleepScore != null) _DetailRow('睡眠得分', '${s.sleepScore} 分'),
      if (s.totalSleepMinutes != null)
        _DetailRow('总睡眠时长', formatMinutesChinese(s.totalSleepMinutes!)),
      if (fallAsleep != null && wakeUp != null)
        _DetailRow(
          '入睡 - 清醒',
          '${AppTimeFormats.clock(fallAsleep)} - ${AppTimeFormats.clock(wakeUp)}',
        ),
      if (s.sleepEfficiencyPercent != null)
        _DetailRow('睡眠效率', '${s.sleepEfficiencyPercent}%'),
      if (s.deepSleepMinutes != null)
        _DetailRow('深睡', '${s.deepSleepMinutes} 分钟'),
      if (s.lightSleepMinutes != null)
        _DetailRow('浅睡', '${s.lightSleepMinutes} 分钟'),
      if (s.dreamSleepMinutes != null)
        _DetailRow('REM 快速眼动', '${s.dreamSleepMinutes} 分钟'),
      if (s.awakeMinutes != null) _DetailRow('清醒时长', '${s.awakeMinutes} 分钟'),
      if (s.wakeupCount != null) _DetailRow('清醒次数', '${s.wakeupCount} 次'),
    ];
  }

  List<_DetailRow> _buildRecoveryRows(WearBarHealthStatus status) {
    final rhr = status.restingHrLatest;
    final hrv = status.hrvLatest;
    return [
      if (rhr?.avg != null) _DetailRow('最新静息心率', '${_fmtNum(rhr!.avg)} bpm'),
      if (status.restingHr7dAvg != null)
        _DetailRow(
          '7日平均静息心率',
          '${status.restingHr7dAvg!.toStringAsFixed(1)} bpm',
        ),
      if (rhr?.min != null && rhr?.max != null)
        _DetailRow('当日心率范围', '${_fmtNum(rhr!.min)} - ${_fmtNum(rhr.max)} bpm'),
      if (hrv?.avg != null) _DetailRow('最新夜间 HRV', '${_fmtNum(hrv!.avg)} ms'),
      if (status.hrv7dAvg != null)
        _DetailRow('7日平均 HRV', '${status.hrv7dAvg!.toStringAsFixed(1)} ms'),
      if (hrv != null && hrv.hasBaseline)
        _DetailRow(
          'HRV 个人基准',
          '${_fmtNum(hrv.baselineMin)} - ${_fmtNum(hrv.baselineMax)} ms',
        ),
    ];
  }

  List<_DetailRow> _buildPerformanceRows(WearBarHealthStatus status) {
    final perf = status.athleticPerformance;
    final load = status.trainingLoadLatest;
    final rows = <_DetailRow>[
      if (perf?.runningAbility != null)
        _DetailRow('跑力指数', perf!.runningAbility!.toStringAsFixed(1)),
      if (perf?.condition != null)
        _DetailRow(
          '训练指数',
          '${perf!.condition! >= 0 ? '+' : ''}${perf.condition!.toStringAsFixed(1)}',
        ),
      if (perf?.fitness != null)
        _DetailRow('体能指数', perf!.fitness!.toStringAsFixed(1)),
      if (perf?.fatigue != null)
        _DetailRow('疲劳指数', perf!.fatigue!.toStringAsFixed(1)),
      if (perf?.ranking != null)
        _DetailRow('跑者排名', '超过 ${perf!.ranking!.toStringAsFixed(1)}%'),
      if ((load?.avg ?? load?.max) != null)
        _DetailRow('最新训练负荷', _fmtNum(load!.avg ?? load.max)),
    ];
    if (perf != null && perf.predictedTimes.isNotEmpty) {
      for (final entry in perf.predictedTimes.entries) {
        final label = _predictionLabel(entry.key);
        final formatted = _formatPredictionValue(entry.value);
        if (formatted != null) {
          rows.add(_DetailRow('预测 $label', formatted));
        }
      }
    }
    return rows;
  }

  List<_DetailRow> _buildBodyRows(WearBarBodySnapshot body) {
    final rows = <_DetailRow>[
      if (body.vo2Max != null) _DetailRow('最大摄氧量', '${body.vo2Max} ml/kg/min'),
      if (body.bodyWeightKg != null)
        _DetailRow('体重', '${body.bodyWeightKg!.toStringAsFixed(1)} kg'),
      if (body.bmi != null) _DetailRow('BMI', body.bmi!.toStringAsFixed(1)),
    ];
    final zones = body.heartRateZones;
    if (zones != null) {
      final zoneEntries = _extractZoneLabels(zones);
      for (final entry in zoneEntries) {
        rows.add(_DetailRow(entry.$1, entry.$2));
      }
    }
    return rows;
  }

  List<_DetailRow> _buildTrainingRows(WearBarTrainingSummary t) => [
    _DetailRow('运动次数', '${t.activityCount} 次'),
    if (t.totalDistanceMeters > 0)
      _DetailRow('总距离', '${t.totalDistanceKm.toStringAsFixed(2)} km'),
    if (t.totalActiveMinutes > 0)
      _DetailRow('总时长', formatMinutesChinese(t.totalActiveMinutes.round())),
    if (t.totalTrainingLoad > 0)
      _DetailRow('累计负荷', t.totalTrainingLoad.toStringAsFixed(0)),
    if (t.avgPaceSecPerKm != null)
      _DetailRow('平均配速', _formatPace(t.avgPaceSecPerKm!)),
    if (t.totalCalories > 0)
      _DetailRow('消耗热量', '${t.totalCalories.toStringAsFixed(0)} kcal'),
    if (t.averageHeartRate != null)
      _DetailRow('平均心率', '${t.averageHeartRate!.toStringAsFixed(0)} bpm'),
    if (t.maxHeartRate != null)
      _DetailRow('最高心率', '${t.maxHeartRate!.toStringAsFixed(0)} bpm'),
  ];

  static String _fmtNum(double? value) {
    if (value == null) return '--';
    if ((value - value.roundToDouble()).abs() < 0.05) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1);
  }

  static String _formatPace(double secPerKm) {
    final total = secPerKm.round();
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return "$m'$s\"/km";
  }

  static String _predictionLabel(String rawKey) {
    switch (rawKey.toLowerCase()) {
      case '5k':
      case '5km':
      case 'five_km':
        return '5 公里';
      case '10k':
      case '10km':
      case 'ten_km':
        return '10 公里';
      case 'half':
      case 'half_marathon':
      case 'hm':
        return '半马';
      case 'full':
      case 'marathon':
      case 'fm':
        return '全马';
      default:
        return rawKey;
    }
  }

  static String? _formatPredictionValue(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final sec = value.round();
      final h = sec ~/ 3600;
      final m = ((sec % 3600) ~/ 60).toString().padLeft(2, '0');
      final s = (sec % 60).toString().padLeft(2, '0');
      return h > 0 ? '$h:$m:$s' : '$m:$s';
    }
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static List<(String, String)> _extractZoneLabels(Map<String, dynamic> zones) {
    final out = <(String, String)>[];
    for (final entry in zones.entries) {
      final key = entry.key;
      final val = entry.value;
      if (val is Map) {
        final min = val['min'] ?? val['low'];
        final max = val['max'] ?? val['high'];
        if (min != null && max != null) {
          out.add((key, '$min - $max bpm'));
        }
      } else if (val is String && val.trim().isNotEmpty) {
        out.add((key, val.trim()));
      }
    }
    return out;
  }
}

class _DetailRow {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);
}

class _DetailSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<_DetailRow> rows;

  final int index;
  const _DetailSectionCard({
    required this.index,
    required this.title,
    required this.icon,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return AppEntrance(
      index: index,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              Row(
                children: [
                  Text(
                    rows[i].label,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const Spacer(),
                  AppMetricText(
                    rows[i].value,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
