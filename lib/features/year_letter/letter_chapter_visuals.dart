import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'letter_atmosphere.dart';
import 'letter_typography.dart';

/// Four-season grainy color-block mosaic inspired by NetEase Cloud Music's
/// 2026 annual report season breakdown (`夏 30% / 冬 27% / 春 24% / 秋 19%`).
/// Flexibly sizes from content so narrow 340px / 1.45x viewports never overflow.
class LetterSeasonMosaic extends StatelessWidget {
  final List<int> monthlyCounts;
  final LetterAtmosphere atmosphere;

  const LetterSeasonMosaic({
    super.key,
    required this.monthlyCounts,
    required this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final counts = monthlyCounts.length == 12
        ? monthlyCounts
        : List<int>.filled(12, 0);
    // Meteorological seasons matching Chinese annual reports:
    // 春: 3–5, 夏: 6–8, 秋: 9–11, 冬: 12, 1, 2
    final spring = counts[2] + counts[3] + counts[4];
    final summer = counts[5] + counts[6] + counts[7];
    final autumn = counts[8] + counts[9] + counts[10];
    final winter = counts[11] + counts[0] + counts[1];
    final raw = [summer, winter, spring, autumn];
    final total = raw.fold<int>(0, (a, b) => a + b);
    final percents = _largestRemainderPercents(raw, total);
    final blocks = atmosphere.seasonBlocks;

    // Conventional reading order: 春 / 夏 / 秋 / 冬
    final tiles = [
      (
        label: '春',
        percent: percents[2],
        days: spring,
        tag: '万物正生长',
        palette: blocks.spring,
        align: Alignment.centerLeft,
        seed: 202,
      ),
      (
        label: '夏',
        percent: percents[0],
        days: summer,
        tag: '鲜活又明亮',
        palette: blocks.summer,
        align: Alignment.centerRight,
        seed: 101,
      ),
      (
        label: '秋',
        percent: percents[3],
        days: autumn,
        tag: '澄澈而丰盈',
        palette: blocks.autumn,
        align: Alignment.centerLeft,
        seed: 404,
      ),
      (
        label: '冬',
        percent: percents[1],
        days: winter,
        tag: '美好未完待续',
        palette: blocks.winter,
        align: Alignment.centerRight,
        seed: 303,
      ),
    ];

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: atmosphere.cardBorder, width: 0.9),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: (tiles[0].percent >= tiles[1].percent) ? 11 : 10,
                      child: _SeasonTile(tile: tiles[0]),
                    ),
                    Expanded(
                      flex: (tiles[1].percent > tiles[0].percent) ? 11 : 10,
                      child: _SeasonTile(tile: tiles[1]),
                    ),
                  ],
                ),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: (tiles[2].percent >= tiles[3].percent) ? 11 : 10,
                      child: _SeasonTile(tile: tiles[2]),
                    ),
                    Expanded(
                      flex: (tiles[3].percent > tiles[2].percent) ? 11 : 10,
                      child: _SeasonTile(tile: tiles[3]),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Largest-remainder rounding so percentages sum to 100 when total > 0.
  static List<int> _largestRemainderPercents(List<int> values, int total) {
    if (total <= 0) return const [0, 0, 0, 0];
    final floors = <int>[];
    final remainders = <({int index, double rem})>[];
    var sum = 0;
    for (var i = 0; i < values.length; i++) {
      final exact = values[i] * 100 / total;
      final fl = exact.floor();
      floors.add(fl);
      sum += fl;
      remainders.add((index: i, rem: exact - fl));
    }
    remainders.sort((a, b) => b.rem.compareTo(a.rem));
    var left = 100 - sum;
    for (var i = 0; i < remainders.length && left > 0; i++) {
      if (values[remainders[i].index] > 0) {
        floors[remainders[i].index]++;
        left--;
      }
    }
    return floors;
  }
}

typedef _SeasonTileData = ({
  String label,
  int percent,
  int days,
  String tag,
  SeasonBlockPalette palette,
  Alignment align,
  int seed,
});

class _SeasonTile extends StatelessWidget {
  final _SeasonTileData tile;

  const _SeasonTile({required this.tile});

  @override
  Widget build(BuildContext context) {
    final font = Theme.of(context).textTheme;
    final right = tile.align == Alignment.centerRight;
    final textAlign = right ? TextAlign.right : TextAlign.left;
    final crossAlign = right
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    return Stack(
      alignment: right ? Alignment.topRight : Alignment.topLeft,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _SeasonTilePainter(
                top: tile.palette.top,
                bottom: tile.palette.bottom,
                ink: tile.palette.ink,
                seed: tile.seed,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: crossAlign,
            children: [
              Text(
                tile.label,
                textAlign: textAlign,
                style: letterDisplayStyle(
                  font.titleLarge,
                  color: tile.palette.accent,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: right ? Alignment.centerRight : Alignment.centerLeft,
                child: Text(
                  '${tile.percent}%',
                  maxLines: 1,
                  style:
                      letterDisplayStyle(
                        font.headlineMedium,
                        color: tile.palette.ink,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        height: 1.05,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tile.tag,
                textAlign: textAlign,
                style: font.labelSmall?.copyWith(
                  color: tile.palette.mutedInk,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeasonTilePainter extends CustomPainter {
  final Color top;
  final Color bottom;
  final Color ink;
  final int seed;

  const _SeasonTilePainter({
    required this.top,
    required this.bottom,
    required this.ink,
    required this.seed,
  });

  double _rand(int s) {
    var x = (s * 1103515245 + 12345) & 0x7fffffff;
    x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff;
    return (x & 0xffffff) / 0xffffff;
  }

  @override
  bool shouldRepaint(_SeasonTilePainter old) =>
      old.top != top || old.bottom != bottom || old.seed != seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
    // Subtle grainy mist texture + floating sparkles reminiscent of NetEase season tiles.
    final grain = Paint();
    for (var i = 0; i < 64; i++) {
      final gx = _rand(seed + i * 3) * size.width;
      final gy = _rand(seed + i * 3 + 1) * size.height;
      final gr = 0.45 + _rand(seed + i * 3 + 2) * 0.7;
      canvas.drawCircle(
        Offset(gx, gy),
        gr,
        grain..color = (i.isEven ? ink : top).withValues(alpha: 0.06),
      );
    }
    final star = Paint()..isAntiAlias = true;
    for (var i = 0; i < 8; i++) {
      final sx = _rand(seed + 500 + i * 5) * size.width;
      final sy = _rand(seed + 500 + i * 5 + 1) * size.height;
      canvas.drawCircle(
        Offset(sx, sy),
        i % 3 == 0 ? 1.8 : 1.0,
        star
          ..color = HSLColor.fromColor(top)
              .withLightness(0.95)
              .toColor()
              .withValues(alpha: i % 3 == 0 ? 0.62 : 0.34),
      );
    }
  }
}

/// Glowing winding S-curve trail painter for 12-month pulse visualization,
/// inspired by NetEase Cloud Music's 2026 ski-trail monthly chart.
class WindingMonthTrailPainter extends CustomPainter {
  final List<int> counts;
  final int highlightMonth;
  final Color accent;
  final Color muted;
  final Color baseline;
  final Color coreInk;

  const WindingMonthTrailPainter({
    required this.counts,
    required this.highlightMonth,
    required this.accent,
    required this.muted,
    required this.baseline,
    required this.coreInk,
  });

  @override
  bool shouldRepaint(WindingMonthTrailPainter old) =>
      old.highlightMonth != highlightMonth ||
      old.accent != accent ||
      old.muted != muted ||
      old.baseline != baseline ||
      old.coreInk != coreInk ||
      !_sameInts(old.counts, counts);

  static bool _sameInts(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final maxVal = counts.fold<int>(0, math.max);
    final baseY = h - 6;
    final topPad = 12.0;
    final usableH = math.max(8.0, baseY - topPad);
    final slot = w / 12;

    // Subtle horizontal track guide & vertical month hairlines.
    canvas.drawLine(
      Offset(0, baseY),
      Offset(w, baseY),
      Paint()
        ..color = baseline
        ..strokeWidth = 0.8,
    );

    final pts = <Offset>[];
    for (var i = 0; i < 12; i++) {
      final cx = slot * i + slot / 2;
      final ratio = (maxVal > 0 && counts[i] > 0) ? (counts[i] / maxVal) : 0.0;
      final y = ratio == 0
          ? baseY - 2.0
          : baseY - math.max(6.0, usableH * ratio);
      pts.add(Offset(cx, y));
    }

    // Build graceful cubic S-curve spline passing through all 12 months.
    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    // Soft glowing area fill under the trail.
    final areaPath = Path.from(linePath)
      ..lineTo(pts.last.dx, baseY)
      ..lineTo(pts.first.dx, baseY)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.34),
            accent.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, topPad, w, usableH + 8)),
    );

    // Outer ambient trail halo.
    canvas.drawPath(
      linePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: 0.18),
    );

    // Crisp luminous spline core.
    canvas.drawPath(
      linePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );

    // Month trail nodes.
    for (var i = 0; i < 12; i++) {
      final p = pts[i];
      final active = counts[i] > 0;
      final isPeak = highlightMonth == i + 1 && active;
      if (isPeak) {
        // Vertical spotlight guide beam for peak month.
        canvas.drawLine(
          Offset(p.dx, p.dy),
          Offset(p.dx, baseY),
          Paint()
            ..color = accent.withValues(alpha: 0.48)
            ..strokeWidth = 1.2,
        );
        // Double glowing beacon halo.
        canvas.drawCircle(
          p,
          9.0,
          Paint()..color = accent.withValues(alpha: 0.20),
        );
        canvas.drawCircle(
          p,
          5.0,
          Paint()..color = accent.withValues(alpha: 0.50),
        );
        canvas.drawCircle(p, 2.6, Paint()..color = coreInk);
      } else if (active) {
        canvas.drawCircle(
          p,
          2.8,
          Paint()..color = accent.withValues(alpha: 0.85),
        );
      } else {
        canvas.drawCircle(p, 1.4, Paint()..color = muted);
      }
    }
  }
}
