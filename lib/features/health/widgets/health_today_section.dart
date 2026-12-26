import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../utils/json_value_parser.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/home_sections.dart';
import '../../../widgets/optional_liquid_glass_surface.dart';
import '../models/wearbar_health_status.dart';

/// 专注 Tab「身体健康」摘要卡片。
///
/// 无数据时展示连接华为运动健康入口与「隐藏此板块」按钮。
class HealthTodaySection extends StatelessWidget {
  final WearBarHealthStatus? status;
  final bool isLight;
  final bool needsHuaweiLogin;
  final VoidCallback? onTap;
  final VoidCallback? onRefresh;
  final VoidCallback? onReloginHuawei;
  final VoidCallback? onConnectHuawei;
  final VoidCallback? onHideSection;

  const HealthTodaySection({
    super.key,
    required this.status,
    this.isLight = false,
    this.needsHuaweiLogin = false,
    this.onTap,
    this.onRefresh,
    this.onReloginHuawei,
    this.onConnectHuawei,
    this.onHideSection,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final currentStatus = status;

    if (currentStatus == null || !currentStatus.hasData) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: '身体健康',
            icon: Icons.monitor_heart_outlined,
            isLight: isLight,
            onAction: onRefresh,
            actionIcon: Icons.refresh_rounded,
            actionTooltip: '刷新健康数据',
          ),
          const SizedBox(height: 4),
          OptionalLiquidGlassCard(
            borderRadius: 24,
            tint: colorScheme.primary.withValues(alpha: 0.14),
            isDark: isDark,
            fallbackDecoration: _fallbackDecoration(colorScheme, isDark),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer.withValues(
                            alpha: isDark ? 0.65 : 0.85,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.watch_outlined,
                          size: 20,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '连接华为运动健康',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '登录华为训练营，同步睡眠、静息心率、HRV、跑力指数与运动记录',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: onConnectHuawei ?? onTap,
                        icon: const Icon(Icons.login_rounded, size: 17),
                        label: const Text('连接华为'),
                      ),
                      if (onHideSection != null)
                        TextButton(
                          onPressed: onHideSection,
                          child: const Text('隐藏此板块'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final useLightStyle = isLight || isDark;
    final textColor = colorScheme.onSurface;
    final subColor = colorScheme.onSurfaceVariant;

    final sleep = currentStatus.latestSleep;
    final rhr = currentStatus.restingHrLatest;
    final hrv = currentStatus.hrvLatest;
    final perf = currentStatus.athleticPerformance;
    final body = currentStatus.bodySnapshot;
    final load = currentStatus.trainingLoadLatest;
    final recent = currentStatus.recent7dTraining;

    final compactStats = <_CompactMetric>[
      if (perf?.runningAbility != null)
        _CompactMetric('跑力', perf!.runningAbility!.toStringAsFixed(1)),
      if (perf?.condition != null)
        _CompactMetric(
          '状态',
          '${perf!.condition! >= 0 ? '+' : ''}${perf.condition!.toStringAsFixed(1)}',
        ),
      if (body?.vo2Max != null) _CompactMetric('VO2', '${body!.vo2Max}'),
      if ((load?.avg ?? load?.max) != null)
        _CompactMetric('负荷', (load!.avg ?? load.max)!.toStringAsFixed(0)),
      if (body?.bodyWeightKg != null)
        _CompactMetric('体重', '${body!.bodyWeightKg!.toStringAsFixed(1)}kg'),
    ];

    final syncedText = _formatSyncText(currentStatus.lastSync);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: '身体健康',
          icon: Icons.monitor_heart_outlined,
          isLight: isLight,
          onAction: onRefresh,
          actionIcon: Icons.refresh_rounded,
          actionTooltip: '刷新健康数据',
        ),
        const SizedBox(height: 4),
        OptionalLiquidGlassCard(
          borderRadius: 24,
          tint: colorScheme.primary.withValues(alpha: 0.14),
          isDark: isDark,
          fallbackDecoration: _fallbackDecoration(colorScheme, isDark),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (needsHuaweiLogin) ...[
                      Material(
                        color: colorScheme.errorContainer.withValues(
                          alpha: isDark ? 0.72 : 0.9,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onReloginHuawei,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '华为登录已过期，点此重新登录',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colorScheme.onErrorContainer,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: colorScheme.onErrorContainer,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer.withValues(
                              alpha: useLightStyle ? 0.72 : 0.85,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.watch_outlined,
                                size: 13,
                                color: colorScheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '华为运动健康',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onPrimaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            syncedText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: subColor),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: subColor,
                        ),
                      ],
                    ),
                    if (sleep != null) ...[
                      const SizedBox(height: 14),
                      _SleepSummaryBlock(sleep: sleep),
                    ],
                    if (rhr != null || hrv != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (rhr != null)
                            Expanded(
                              child: _MetricTile(
                                icon: Icons.favorite_rounded,
                                accent: colorScheme.error,
                                label: '静息心率',
                                value: _formatNumber(rhr.avg ?? rhr.min),
                                unit: 'bpm',
                                subtitle: currentStatus.restingHr7dAvg != null
                                    ? '7日均 ${currentStatus.restingHr7dAvg!.toStringAsFixed(1)}'
                                    : (rhr.day ?? '最新'),
                              ),
                            ),
                          if (rhr != null && hrv != null)
                            const SizedBox(width: 10),
                          if (hrv != null)
                            Expanded(
                              child: _MetricTile(
                                icon: Icons.ssid_chart_rounded,
                                accent: colorScheme.tertiary,
                                label: '夜间 HRV',
                                value: _formatNumber(hrv.avg),
                                unit: 'ms',
                                subtitle: hrv.hasBaseline
                                    ? '基准 ${_formatNumber(hrv.baselineMin)}-${_formatNumber(hrv.baselineMax)}'
                                    : (currentStatus.hrv7dAvg != null
                                          ? '7日均 ${currentStatus.hrv7dAvg!.toStringAsFixed(1)}'
                                          : (hrv.day ?? '最新')),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (compactStats.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: isDark ? 0.36 : 0.45,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            for (var i = 0; i < compactStats.length; i++)
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      compactStats[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: subColor),
                                    ),
                                    const SizedBox(height: 2),
                                    AppMetricText(
                                      compactStats[i].value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: textColor,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (recent != null && recent.activityCount > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer.withValues(
                            alpha: isDark ? 0.28 : 0.42,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.directions_run_rounded,
                              size: 16,
                              color: colorScheme.secondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '近${recent.lookbackDays}天运动 ${recent.activityCount} 次',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: colorScheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const Spacer(),
                            Text(
                              _formatTrainingSummary(recent),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSecondaryContainer
                                        .withValues(alpha: 0.85),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  BoxDecoration _fallbackDecoration(ColorScheme colorScheme, bool isDark) =>
      BoxDecoration(
        color: isLight
            ? (isDark
                  ? colorScheme.surfaceContainerLow.withValues(alpha: 0.78)
                  : colorScheme.surface.withValues(alpha: 0.92))
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isLight
              ? (isDark
                    ? colorScheme.onSurface.withValues(alpha: 0.14)
                    : colorScheme.surface.withValues(alpha: 0.65))
              : colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(
              alpha: isLight ? 0.08 : (isDark ? 0.22 : 0.05),
            ),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      );

  static String _formatSyncText(WearBarSyncInfo? sync) {
    final dt = sync?.syncedAtDateTime;
    if (dt == null) return '已检测到云端数据';
    final now = DateTime.now();
    if (AppTimeFormats.isSameDay(dt, now)) {
      return '同步于 ${AppTimeFormats.clock(dt)}';
    }
    return '同步于 ${AppTimeFormats.compactDateTime(dt)}';
  }

  static String _formatTrainingSummary(WearBarTrainingSummary summary) {
    final parts = <String>[];
    if (summary.totalDistanceMeters > 0) {
      parts.add('${summary.totalDistanceKm.toStringAsFixed(1)} km');
    }
    if (summary.totalActiveMinutes > 0) {
      parts.add('${summary.totalActiveMinutes.round()} 分钟');
    }
    return parts.isEmpty ? '点击查看详情' : parts.join(' · ');
  }
}

class _CompactMetric {
  final String label;
  final String value;
  const _CompactMetric(this.label, this.value);
}

class _SleepSummaryBlock extends StatelessWidget {
  final WearBarSleepSummary sleep;
  const _SleepSummaryBlock({required this.sleep});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final deep = sleep.deepSleepMinutes ?? 0;
    final light = sleep.lightSleepMinutes ?? 0;
    final rem = sleep.dreamSleepMinutes ?? 0;
    final stageTotal = deep + light + rem;
    final fallAsleep = sleep.fallAsleepTime != null
        ? JsonValueParser.localDateTime(sleep.fallAsleepTime)
        : null;
    final wakeUp = sleep.wakeUpTime != null
        ? JsonValueParser.localDateTime(sleep.wakeUpTime)
        : null;
    final rangeText = (fallAsleep != null && wakeUp != null)
        ? '${AppTimeFormats.clock(fallAsleep)} - ${AppTimeFormats.clock(wakeUp)}'
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.34 : 0.42,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.bedtime_outlined,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                '昨晚睡眠',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (sleep.sleepEfficiencyPercent != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '效率 ${sleep.sleepEfficiencyPercent}%',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (sleep.sleepScore != null) ...[
                Text(
                  '${sleep.sleepScore}',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '分',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (sleep.totalSleepMinutes != null)
                    Text(
                      _formatMinutesShort(sleep.totalSleepMinutes!),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (rangeText != null)
                    Text(
                      rangeText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (stageTotal > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: AppChartReveal(
                trigger: Object.hash(deep, light, rem),
                builder: (progress) => AnimatedBuilder(
                  animation: progress,
                  builder: (context, child) => Transform.scale(
                    scaleX: progress.value,
                    scaleY: 1,
                    alignment: Alignment.centerLeft,
                    child: child,
                  ),
                  child: SizedBox(
                    height: 7,
                    child: Row(
                      children: [
                        if (deep > 0)
                          Expanded(
                            flex: deep,
                            child: ColoredBox(color: colorScheme.primary),
                          ),
                        if (light > 0)
                          Expanded(
                            flex: light,
                            child: ColoredBox(color: colorScheme.secondary),
                          ),
                        if (rem > 0)
                          Expanded(
                            flex: rem,
                            child: ColoredBox(color: colorScheme.tertiary),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _StageLegend(color: colorScheme.primary, label: '深睡 ${deep}m'),
                _StageLegend(
                  color: colorScheme.secondary,
                  label: '浅睡 ${light}m',
                ),
                _StageLegend(color: colorScheme.tertiary, label: 'REM ${rem}m'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StageLegend extends StatelessWidget {
  final Color color;
  final String label;
  const _StageLegend({required this.color, required this.label});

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
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final String unit;
  final String subtitle;

  const _MetricTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.unit,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.34 : 0.42,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: accent, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppMetricText(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 3),
              Padding(
                padding: const EdgeInsets.only(bottom: 1.5),
                child: Text(
                  unit,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _formatNumber(double? value) {
  if (value == null) return '--';
  if ((value - value.roundToDouble()).abs() < 0.05) {
    return value.round().toString();
  }
  return value.toStringAsFixed(1);
}

String _formatMinutesShort(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  return '${m}m';
}
