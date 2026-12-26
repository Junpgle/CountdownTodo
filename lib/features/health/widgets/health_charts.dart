import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

/// 健康仪表盘通用配色（根据浅/深色模式自动适配对比度，基于 ColorScheme）。
class HealthPalette {
  final Color orange;
  final Color blue;
  final Color teal;
  final Color sky;
  final Color sleepIndigo;
  final Color sleepLight;
  final Color sleepRem;
  final Color heartRed;
  final Color hrvCyan;
  final Color loadRose;
  final Color purple;
  final Color green;

  const HealthPalette({
    required this.orange,
    required this.blue,
    required this.teal,
    required this.sky,
    required this.sleepIndigo,
    required this.sleepLight,
    required this.sleepRem,
    required this.heartRed,
    required this.hrvCyan,
    required this.loadRose,
    required this.purple,
    required this.green,
  });

  static HealthPalette of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const HealthPalette(
        orange: Color(0xFFFF9F2E),
        blue: Color(0xFF3A9BFF),
        teal: Color(0xFF2DD4BF),
        sky: Color(0xFF5AC8FA),
        sleepIndigo: Color(0xFF7C7CFF),
        sleepLight: Color(0xFF2196F3),
        sleepRem: Color(0xFF38BDF8),
        heartRed: Color(0xFFFF5263),
        hrvCyan: Color(0xFF22D3EE),
        loadRose: Color(0xFFFF3B6B),
        purple: Color(0xFFA855F7),
        green: Color(0xFF34D399),
      );
    }
    return const HealthPalette(
      orange: Color(0xFFD97706),
      blue: Color(0xFF1D4ED8),
      teal: Color(0xFF0D9488),
      sky: Color(0xFF0284C7),
      sleepIndigo: Color(0xFF4F46E5),
      sleepLight: Color(0xFF2563EB),
      sleepRem: Color(0xFF0891B2),
      heartRed: Color(0xFFE11D48),
      hrvCyan: Color(0xFF0891B2),
      loadRose: Color(0xFFDB2777),
      purple: Color(0xFF7C3AED),
      green: Color(0xFF059669),
    );
  }
}

/// 环形进度仪表（对齐 macOS 跑力指数圆环）。
class HealthRingGauge extends StatelessWidget {
  final double progress; // 0..1
  final Color color;
  final double size;
  final double strokeWidth;

  const HealthRingGauge({
    super.key,
    required this.progress,
    required this.color,
    this.size = 48,
    this.strokeWidth = 5.5,
  });

  @override
  Widget build(BuildContext context) {
    final trackColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.1);
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: AppAnimatedBar(
          value: progress.clamp(0.0, 1.0),
          builder: (value) => CustomPaint(
            painter: _RingGaugePainter(
              progress: value,
              color: color,
              trackColor: trackColor,
              strokeWidth: strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  const _RingGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    if (progress > 0.001) {
      final valuePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        valuePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

class HealthChartPoint {
  final String label;
  final double value;
  final double? bandMin;
  final double? bandMax;

  const HealthChartPoint({
    required this.label,
    required this.value,
    this.bandMin,
    this.bandMax,
  });
}

/// 平滑面积折线图（对齐 macOS 静息心率、睡眠 HRV 含基准带、负荷趋势）。
class HealthAreaLineChart extends StatelessWidget {
  final List<HealthChartPoint> points;
  final Color color;
  final Color? bandColor;
  final double height;
  final bool showArea;
  final double? minY;
  final double? maxY;
  final int yTicks;

  const HealthAreaLineChart({
    super.key,
    required this.points,
    required this.color,
    this.bandColor,
    this.height = 132,
    this.showArea = true,
    this.minY,
    this.maxY,
    this.yTicks = 3,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (points.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            '暂无足够历史数据',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
      );
    }
    return AppChartReveal(
      trigger: Object.hashAll(
        points.map((p) => (p.label, p.value, p.bandMin, p.bandMax)),
      ),
      builder: (progress) => RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _AreaLineChartPainter(
              progress: progress,
              points: points,
              color: color,
              bandColor: bandColor ?? color.withValues(alpha: 0.16),
              gridColor: cs.onSurface.withValues(alpha: 0.08),
              labelColor: cs.onSurfaceVariant.withValues(alpha: 0.8),
              showArea: showArea,
              explicitMinY: minY,
              explicitMaxY: maxY,
              yTicks: yTicks,
            ),
          ),
        ),
      ),
    );
  }
}

class _AreaLineChartPainter extends CustomPainter {
  final List<HealthChartPoint> points;
  final Color color;
  final Color bandColor;
  final Color gridColor;
  final Color labelColor;
  final bool showArea;
  final double? explicitMinY;
  final double? explicitMaxY;
  final int yTicks;

  final Animation<double> progress;
  _AreaLineChartPainter({
    required this.progress,
    required this.points,
    required this.color,
    required this.bandColor,
    required this.gridColor,
    required this.labelColor,
    required this.showArea,
    required this.explicitMinY,
    required this.explicitMaxY,
    required this.yTicks,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 52 || size.height < 38) return;
    const rightAxisWidth = 30.0;
    const bottomAxisHeight = 20.0;
    const topPad = 8.0;
    const leftPad = 6.0;

    final chartRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightAxisWidth - 4),
      math.max(10, size.height - topPad - bottomAxisHeight),
    );

    double dataMin = double.infinity;
    double dataMax = double.negativeInfinity;
    for (final p in points) {
      dataMin = math.min(dataMin, p.value);
      dataMax = math.max(dataMax, p.value);
      if (p.bandMin != null) dataMin = math.min(dataMin, p.bandMin!);
      if (p.bandMax != null) dataMax = math.max(dataMax, p.bandMax!);
    }
    if (!dataMin.isFinite || !dataMax.isFinite) return;

    final span = math.max(dataMax - dataMin, 1.0);
    final lo = explicitMinY ?? (dataMin - span * 0.16);
    final hi = explicitMaxY ?? (dataMax + span * 0.16);
    final range = math.max(hi - lo, 1.0);

    double xFor(int idx) {
      if (points.length <= 1) return chartRect.center.dx;
      return chartRect.left + chartRect.width * (idx / (points.length - 1));
    }

    double yFor(double v) =>
        chartRect.bottom -
        ((v - lo) / range).clamp(0.0, 1.0) * chartRect.height;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    final tickCount = math.max(2, yTicks);
    for (var i = 0; i <= tickCount; i++) {
      final frac = i / tickCount;
      final val = lo + range * frac;
      final y = chartRect.bottom - chartRect.height * frac;
      canvas.drawLine(
        Offset(chartRect.left, y),
        Offset(chartRect.right, y),
        gridPaint,
      );
      _drawText(
        canvas,
        val.round().toString(),
        Offset(chartRect.right + 6, y - 6),
        labelColor,
        10,
      );
    }

    canvas.save();
    _clipTrend(canvas, chartRect, progress.value);
    // Optional shaded baseline band (e.g. HRV personal range)
    final bandPts = <(double x, double yLo, double yHi)>[];
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (p.bandMin != null && p.bandMax != null) {
        bandPts.add((xFor(i), yFor(p.bandMin!), yFor(p.bandMax!)));
      }
    }
    if (bandPts.length >= 2) {
      final bandPath = Path()..moveTo(bandPts.first.$1, bandPts.first.$3);
      for (var i = 1; i < bandPts.length; i++) {
        bandPath.lineTo(bandPts[i].$1, bandPts[i].$3);
      }
      for (var i = bandPts.length - 1; i >= 0; i--) {
        bandPath.lineTo(bandPts[i].$1, bandPts[i].$2);
      }
      bandPath.close();
      canvas.drawPath(bandPath, Paint()..color = bandColor);
    }

    final offsets = <Offset>[
      for (var i = 0; i < points.length; i++)
        Offset(xFor(i), yFor(points[i].value)),
    ];

    final linePath = _buildSmoothPath(offsets);

    if (showArea && offsets.length >= 2) {
      final areaPath = Path.from(linePath)
        ..lineTo(offsets.last.dx, chartRect.bottom)
        ..lineTo(offsets.first.dx, chartRect.bottom)
        ..close();
      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.34),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(chartRect);
      canvas.drawPath(areaPath, areaPaint);
    }

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    // Draw markers (compact if many points)
    final drawAllDots = points.length <= 16;
    final dotPaint = Paint()..color = color;
    for (var i = 0; i < offsets.length; i++) {
      if (drawAllDots || i == 0 || i == offsets.length - 1) {
        canvas.drawCircle(
          offsets[i],
          i == offsets.length - 1 ? 3.8 : 2.8,
          dotPaint,
        );
      }
    }

    canvas.restore();
    // X-axis labels (avoid crowding)
    final maxLabels = math.max(2, (chartRect.width / 46).floor());
    final step = math.max(1, (points.length / maxLabels).ceil());
    for (var i = 0; i < points.length; i++) {
      final show =
          i == 0 ||
          i == points.length - 1 ||
          (i % step == 0 && points.length - 1 - i >= (step * 0.6).ceil());
      if (!show) continue;
      final label = points[i].label;
      final x = offsets[i].dx;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: labelColor,
            fontSize: 9.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final clampedX = _labelLeft(x, tp.width, size.width);
      tp.paint(canvas, Offset(clampedX, chartRect.bottom + 5));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _AreaLineChartPainter old) =>
      old.points != points ||
      old.color != color ||
      old.bandColor != bandColor ||
      old.gridColor != gridColor ||
      old.showArea != showArea ||
      old.explicitMinY != explicitMinY ||
      old.explicitMaxY != explicitMaxY ||
      old.labelColor != labelColor ||
      old.yTicks != yTicks;
}

class HealthLineSeries {
  final String name;
  final Color color;
  final List<double?> values;

  const HealthLineSeries({
    required this.name,
    required this.color,
    required this.values,
  });
}

/// 多折线趋势图（对齐 macOS「训练指数 / 体能 / 疲劳」）。
class HealthMultiLineChart extends StatelessWidget {
  final List<String> labels;
  final List<HealthLineSeries> series;
  final double height;

  const HealthMultiLineChart({
    super.key,
    required this.labels,
    required this.series,
    this.height = 148,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasAny = series.any((s) => s.values.any((v) => v != null));
    if (labels.isEmpty || !hasAny) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            '暂无足够历史数据',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppChartReveal(
          trigger: Object.hash(
            Object.hashAll(labels),
            Object.hashAll(
              series.map((s) => (s.name, Object.hashAll(s.values))),
            ),
          ),
          builder: (progress) => RepaintBoundary(
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(
                painter: _MultiLinePainter(
                  progress: progress,
                  labels: labels,
                  series: series,
                  gridColor: cs.onSurface.withValues(alpha: 0.08),
                  labelColor: cs.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final s in series)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: s.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    s.name,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _MultiLinePainter extends CustomPainter {
  final List<String> labels;
  final List<HealthLineSeries> series;
  final Color gridColor;
  final Color labelColor;

  final Animation<double> progress;
  _MultiLinePainter({
    required this.progress,
    required this.labels,
    required this.series,
    required this.gridColor,
    required this.labelColor,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 52 || size.height < 38) return;
    const rightAxisWidth = 30.0;
    const bottomAxisHeight = 20.0;
    const topPad = 8.0;
    const leftPad = 6.0;

    final rect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightAxisWidth - 4),
      math.max(10, size.height - topPad - bottomAxisHeight),
    );

    double minV = double.infinity;
    double maxV = double.negativeInfinity;
    for (final s in series) {
      for (final v in s.values) {
        if (v == null) continue;
        minV = math.min(minV, v);
        maxV = math.max(maxV, v);
      }
    }
    if (!minV.isFinite || !maxV.isFinite) return;
    final span = math.max(maxV - minV, 1.0);
    final lo = minV - span * 0.15;
    final hi = maxV + span * 0.15;
    final range = math.max(hi - lo, 1.0);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final frac = i / 2;
      final y = rect.bottom - rect.height * frac;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
      _drawText(
        canvas,
        (lo + range * frac).round().toString(),
        Offset(rect.right + 6, y - 6),
        labelColor,
        10,
      );
    }

    double xFor(int idx) => labels.length <= 1
        ? rect.center.dx
        : rect.left + rect.width * (idx / (labels.length - 1));
    double yFor(double v) =>
        rect.bottom - ((v - lo) / range).clamp(0.0, 1.0) * rect.height;

    canvas.save();
    _clipTrend(canvas, rect, progress.value);
    for (final s in series) {
      final pts = <Offset>[];
      for (var i = 0; i < math.min(labels.length, s.values.length); i++) {
        final v = s.values[i];
        if (v != null) pts.add(Offset(xFor(i), yFor(v)));
      }
      if (pts.isEmpty) continue;
      if (pts.length == 1) {
        canvas.drawCircle(pts.single, 3, Paint()..color = s.color);
        continue;
      }
      final path = _buildSmoothPath(pts);
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.restore();
    final indices = labels.length <= 3
        ? List<int>.generate(labels.length, (i) => i)
        : [0, labels.length ~/ 2, labels.length - 1];
    for (final i in indices) {
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(color: labelColor, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = _labelLeft(xFor(i), tp.width, size.width);
      tp.paint(canvas, Offset(x, rect.bottom + 5));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _MultiLinePainter old) =>
      old.labels != labels ||
      old.series != series ||
      old.labelColor != labelColor ||
      old.gridColor != gridColor;
}

/// 三泳道睡眠阶段条（对齐 macOS 浅睡 / REM / 深睡 视觉效果）。
class HealthSleepStageBar extends StatelessWidget {
  final int deepMinutes;
  final int lightMinutes;
  final int remMinutes;
  final String? rangeStart;
  final String? rangeEnd;

  const HealthSleepStageBar({
    super.key,
    required this.deepMinutes,
    required this.lightMinutes,
    required this.remMinutes,
    this.rangeStart,
    this.rangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HealthPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final total = math.max(1, deepMinutes + lightMinutes + remMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StageLane(
          label: '浅睡',
          color: palette.sleepLight,
          fraction: lightMinutes / total,
          minutes: lightMinutes,
          patternSeed: 1,
        ),
        const SizedBox(height: 8),
        _StageLane(
          label: 'REM',
          color: palette.sleepRem,
          fraction: remMinutes / total,
          minutes: remMinutes,
          patternSeed: 2,
        ),
        const SizedBox(height: 8),
        _StageLane(
          label: '深睡',
          color: palette.sleepIndigo,
          fraction: deepMinutes / total,
          minutes: deepMinutes,
          patternSeed: 3,
        ),
        if (rangeStart != null && rangeEnd != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 36),
              Text(
                rangeStart!,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text(
                rangeEnd!,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StageLane extends StatelessWidget {
  final String label;
  final Color color;
  final double fraction;
  final int minutes;
  final int patternSeed;

  const _StageLane({
    required this.label,
    required this.color,
    required this.fraction,
    required this.minutes,
    required this.patternSeed,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 36,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.05),
                ),
                child: AppAnimatedBar(
                  value: fraction.clamp(0.0, 1.0),
                  builder: (width) => Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: width,
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            '${minutes}m',
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// 竖向圆角柱状图（用于睡眠得分趋势 & 运动记录周期统计）。
class HealthBarChart extends StatelessWidget {
  final List<HealthChartPoint> points;
  final Color color;
  final double height;
  final double? maxY;

  const HealthBarChart({
    super.key,
    required this.points,
    required this.color,
    this.height = 140,
    this.maxY,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (points.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            '当前周期暂无数据',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
      );
    }
    return AppChartReveal(
      trigger: Object.hashAll(points.map((p) => (p.label, p.value))),
      builder: (progress) => RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _BarChartPainter(
              progress: progress,
              points: points,
              color: color,
              gridColor: cs.onSurface.withValues(alpha: 0.08),
              labelColor: cs.onSurfaceVariant.withValues(alpha: 0.8),
              explicitMaxY: maxY,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarChartPainter extends CustomPainter {
  final List<HealthChartPoint> points;
  final Color color;
  final Color gridColor;
  final Color labelColor;
  final double? explicitMaxY;

  final Animation<double> progress;
  _BarChartPainter({
    required this.progress,
    required this.points,
    required this.color,
    required this.gridColor,
    required this.labelColor,
    required this.explicitMaxY,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 52 || size.height < 38) return;
    const rightAxisWidth = 28.0;
    const bottomAxisHeight = 20.0;
    const topPad = 8.0;
    const leftPad = 6.0;

    final rect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightAxisWidth - 4),
      math.max(10, size.height - topPad - bottomAxisHeight),
    );

    final dataMax = points.fold<double>(0, (m, p) => math.max(m, p.value));
    final hi = explicitMaxY ?? math.max(dataMax * 1.18, 1.0);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final frac = i / 2;
      final y = rect.bottom - rect.height * frac;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
      _drawText(
        canvas,
        (hi * frac).round().toString(),
        Offset(rect.right + 6, y - 6),
        labelColor,
        10,
      );
    }

    final slotW = rect.width / points.length;
    // Dense time ranges must fit their own slots throughout the animation.
    final barW = math.min(
      28.0,
      math.min(slotW * .9, math.max(6.0, slotW * .56)),
    );
    final barPaint = Paint()..color = color;

    final maxLabels = math.max(2, (rect.width / 46).floor());
    final step = math.max(1, (points.length / maxLabels).ceil());

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = rect.left + slotW * (i + 0.5);
      final h = (p.value / hi).clamp(0.0, 1.0) * rect.height * progress.value;
      final barRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, rect.bottom - h, barW, h),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(barRect, barPaint);

      final showLabel =
          i == 0 ||
          i == points.length - 1 ||
          (i % step == 0 && points.length - 1 - i >= (step * 0.6).ceil());
      if (showLabel) {
        final tp = TextPainter(
          text: TextSpan(
            text: p.label,
            style: TextStyle(color: labelColor, fontSize: 9.5),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = _labelLeft(cx, tp.width, size.width);
        tp.paint(canvas, Offset(x, rect.bottom + 5));
        tp.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter old) =>
      old.points != points ||
      old.color != color ||
      old.gridColor != gridColor ||
      old.labelColor != labelColor ||
      old.explicitMaxY != explicitMaxY;
}

double _labelLeft(double center, double width, double viewport) =>
    (center - width / 2).clamp(0.0, math.max(0.0, viewport - width)).toDouble();

void _clipTrend(Canvas canvas, Rect rect, double t) {
  if (t >= 1) return;
  final bounds = rect.inflate(5);
  canvas.clipRect(
    Rect.fromLTWH(bounds.left, bounds.top, bounds.width * t, bounds.height),
  );
}

Path _buildSmoothPath(List<Offset> pts) {
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  if (pts.length == 2) {
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }
  for (var i = 0; i < pts.length - 1; i++) {
    final p0 = pts[i];
    final p1 = pts[i + 1];
    final cx = (p0.dx + p1.dx) / 2;
    path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
  }
  return path;
}

void _drawText(
  Canvas canvas,
  String text,
  Offset offset,
  Color color,
  double fontSize,
) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, offset);
  tp.dispose();
}
