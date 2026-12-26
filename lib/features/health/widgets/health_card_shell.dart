import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../widgets/optional_liquid_glass_surface.dart';

/// 与 CountDownTodo 主题和 macOS WearBar 卡片风格对齐的通用容器。
class HealthGlassCard extends StatelessWidget {
  final int entranceIndex;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double borderRadius;

  const HealthGlassCard({
    super.key,
    required this.child,
    this.entranceIndex = 0,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderRadius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final content = Padding(padding: padding, child: child);
    return AppEntrance(
      index: entranceIndex,
      child: AppHover(
        child: OptionalLiquidGlassCard(
          borderRadius: borderRadius,
          tint: cs.primary.withValues(alpha: isDark ? 0.1 : 0.06),
          isDark: isDark,
          fallbackDecoration: BoxDecoration(
            color: isDark ? cs.surfaceContainerLow : cs.surface,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: isDark ? 0.42 : 0.6),
            ),
            boxShadow: [
              BoxShadow(
                color: cs.shadow.withValues(alpha: isDark ? 0.18 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: onTap == null
              ? content
              : Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(borderRadius),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(borderRadius),
                    onTap: onTap,
                    child: content,
                  ),
                ),
        ),
      ),
    );
  }
}

/// 卡片顶部标题行（左侧彩色图标 + 标题，右侧可选胶囊徽章）。
class HealthCardHeader extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String? badge;
  final Color? badgeColor;
  final VoidCallback? onBadgeTap;

  const HealthCardHeader({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    this.badge,
    this.badgeColor,
    this.onBadgeTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pillColor = badgeColor ?? accent;
    return Row(
      children: [
        Icon(icon, size: 15, color: accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.9),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (badge != null) ...[
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onBadgeTap,
            child: HealthPill(text: badge!, color: pillColor),
          ),
        ],
      ],
    );
  }
}

/// 彩色胶囊标签（对齐 macOS B级 / 很好 / 效率 93% / 基准 83-141 / 配速标签）。
class HealthPill extends StatelessWidget {
  final String text;
  final Color color;

  const HealthPill({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: AppMetricText(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// 响应式多列网格布局（使用 LayoutBuilder，无 shrinkWrap ListView）。
class HealthResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  final double spacing;

  const HealthResponsiveGrid({
    super.key,
    required this.children,
    required this.columns,
    this.spacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final cols = columns.clamp(1, 4);
    if (cols == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      final rowChildren = <Widget>[];
      for (var c = 0; c < cols; c++) {
        if (c > 0) rowChildren.add(SizedBox(width: spacing));
        final idx = i + c;
        rowChildren.add(
          Expanded(
            child: idx < children.length
                ? children[idx]
                : const SizedBox.shrink(),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rowChildren,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

String formatHealthDayShort(String day) {
  final parts = day.split('-');
  if (parts.length == 3) {
    final m = int.tryParse(parts[1]) ?? 0;
    final d = int.tryParse(parts[2]) ?? 0;
    if (m > 0 && d > 0) return '$m/$d';
  }
  return day;
}

String formatHealthPace(double? secPerKm) {
  if (secPerKm == null || secPerKm <= 0) return '--';
  final total = secPerKm.round();
  final m = total ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return "$m'$s\"";
}

String formatHealthDurationClock(Duration d) {
  final totalSec = d.inSeconds;
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatHealthMinutesHM(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  return '${m}m';
}

String formatHealthNum(double? value, {int decimals = 1}) {
  if (value == null) return '--';
  if ((value - value.roundToDouble()).abs() < 0.05) {
    return value.round().toString();
  }
  return value.toStringAsFixed(decimals);
}
