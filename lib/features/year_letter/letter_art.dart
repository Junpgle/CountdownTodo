import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'letter_atmosphere.dart';
import 'year_letter.dart';

/// Multi-layered NetEase-2026-inspired atmospheric poster backdrop:
///   1. Lush multi-stop ColorScheme-derived gradient + radial nebula blooms
///   2. Mood-specific scene art (Milky Way, diagonal stage beams, bokeh stars,
///      dreamy snow-cloud ridges, golden dunes, orbital time-rings)
///   3. Analog film grain, subtle readability scrim & tiny glowing traveler
class LetterArt extends StatelessWidget {
  final LetterKind kind;
  final String stamp;
  final bool evening;
  final LetterAtmosphere? atmosphere;
  final bool showTraveler;
  final Animation<double>? turn;
  final double aspectRatio;
  final BorderRadius borderRadius;
  final Widget? topLeftBadge;
  final bool fillParent;

  const LetterArt({
    super.key,
    required this.kind,
    required this.stamp,
    this.evening = false,
    this.atmosphere,
    this.showTraveler = false,
    this.turn,
    this.aspectRatio = 1.92,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.topLeftBadge,
    this.fillParent = false,
  });

  @override
  Widget build(BuildContext context) {
    final atm =
        atmosphere ??
        LetterAtmosphere.forStory(
          Theme.of(context).colorScheme,
          kind,
          reverse: evening,
          hasEvidence: false,
        );
    final seed = kind.index * 397 + (evening ? 173 : 29) + atm.mood.index * 91;

    final child = Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _AtmosphereBasePainter(atmosphere: atm)),
        ),
        _plane(
          RepaintBoundary(
            child: CustomPaint(
              painter: _MoodScenePainter(atmosphere: atm, seed: seed),
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _FilmAndTravelerPainter(
              atmosphere: atm,
              seed: seed + 57,
              showTraveler: showTraveler,
            ),
          ),
        ),
        if (topLeftBadge != null)
          Positioned(top: 12, left: 12, child: topLeftBadge!),
      ],
    );
    if (fillParent) return child;
    return ClipRRect(
      borderRadius: borderRadius,
      child: AspectRatio(aspectRatio: aspectRatio, child: child),
    );
  }

  Widget _plane(Widget child) {
    final animation = turn;
    if (animation == null) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final shift = math.sin(animation.value * math.pi);
        final side = animation.value < .5 ? 1 : -1;
        return Transform.translate(
          offset: Offset(side * shift * 10, -shift * 3),
          child: child,
        );
      },
    );
  }
}

double _hashRand(int seed) {
  var x = (seed * 1103515245 + 12345) & 0x7fffffff;
  x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff;
  return (x & 0xffffff) / 0xffffff;
}

class _AtmosphereBasePainter extends CustomPainter {
  final LetterAtmosphere atmosphere;

  const _AtmosphereBasePainter({required this.atmosphere});

  @override
  bool shouldRepaint(_AtmosphereBasePainter old) =>
      old.atmosphere.mood != atmosphere.mood ||
      old.atmosphere.bgTop != atmosphere.bgTop ||
      old.atmosphere.bgMid != atmosphere.bgMid ||
      old.atmosphere.bgBottom != atmosphere.bgBottom ||
      old.atmosphere.glowPrimary != atmosphere.glowPrimary;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (rect.isEmpty) return;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.4, -1.0),
          end: const Alignment(0.4, 1.0),
          colors: [atmosphere.bgTop, atmosphere.bgMid, atmosphere.bgBottom],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // Primary nebula / aurora bloom.
    final primaryCenter = switch (atmosphere.mood) {
      LetterSceneMood.goldenHorizon => const Alignment(0.18, 0.42),
      LetterSceneMood.nebula => const Alignment(0.55, -0.35),
      LetterSceneMood.stageBeam => const Alignment(-0.35, -0.62),
      LetterSceneMood.cosmicRings => const Alignment(0.28, -0.18),
      LetterSceneMood.pastelDawn => const Alignment(-0.45, -0.55),
      LetterSceneMood.seasonMosaic => const Alignment(0.35, -0.45),
    };
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: primaryCenter,
          radius: atmosphere.mood == LetterSceneMood.goldenHorizon ? 1.1 : 1.05,
          colors: [
            atmosphere.glowPrimary.withValues(
              alpha: atmosphere.isDarkSurface ? 0.34 : 0.45,
            ),
            atmosphere.glowPrimary.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );

    // Secondary opposing atmospheric glow.
    final secondaryCenter = switch (atmosphere.mood) {
      LetterSceneMood.goldenHorizon => const Alignment(-0.62, 0.85),
      LetterSceneMood.nebula => const Alignment(-0.55, 0.58),
      LetterSceneMood.stageBeam => const Alignment(0.62, 0.52),
      LetterSceneMood.cosmicRings => const Alignment(-0.45, 0.65),
      LetterSceneMood.pastelDawn => const Alignment(0.65, 0.55),
      LetterSceneMood.seasonMosaic => const Alignment(-0.55, 0.65),
    };
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: secondaryCenter,
          radius: 0.95,
          colors: [
            atmosphere.glowSecondary.withValues(
              alpha: atmosphere.isDarkSurface ? 0.24 : 0.32,
            ),
            atmosphere.glowSecondary.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );
  }
}

class _MoodScenePainter extends CustomPainter {
  final LetterAtmosphere atmosphere;
  final int seed;

  const _MoodScenePainter({required this.atmosphere, required this.seed});

  @override
  bool shouldRepaint(_MoodScenePainter old) =>
      old.atmosphere.mood != atmosphere.mood ||
      old.seed != seed ||
      old.atmosphere.glowPrimary != atmosphere.glowPrimary ||
      old.atmosphere.glowSecondary != atmosphere.glowSecondary;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    switch (atmosphere.mood) {
      case LetterSceneMood.nebula:
        _paintNebula(canvas, w, h);
      case LetterSceneMood.stageBeam:
        _paintStageBeam(canvas, w, h);
      case LetterSceneMood.pastelDawn:
        _paintPastelDawn(canvas, w, h);
      case LetterSceneMood.seasonMosaic:
        _paintSeasonMotes(canvas, w, h);
      case LetterSceneMood.goldenHorizon:
        _paintGoldenHorizon(canvas, w, h);
      case LetterSceneMood.cosmicRings:
        _paintCosmicRings(canvas, w, h);
    }
  }

  void _paintNebula(Canvas canvas, double w, double h) {
    // Diagonal Milky Way ribbon sweeping across the upper half.
    final ribbon = Path()
      ..moveTo(-w * 0.15, h * 0.42)
      ..cubicTo(w * 0.22, h * 0.22, w * 0.56, h * 0.36, w * 1.15, h * 0.05)
      ..lineTo(w * 1.15, h * 0.34)
      ..cubicTo(w * 0.62, h * 0.58, w * 0.26, h * 0.42, -w * 0.15, h * 0.64)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            atmosphere.glowSecondary.withValues(alpha: 0.02),
            atmosphere.glowPrimary.withValues(alpha: 0.22),
            atmosphere.highlightAccent.withValues(alpha: 0.14),
            atmosphere.glowSecondary.withValues(alpha: 0.0),
          ],
          stops: const [0, 0.35, 0.72, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Subtle astrolabe halo arc on upper right.
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = atmosphere.ink.withValues(alpha: 0.12);
    canvas.drawCircle(
      Offset(w * 0.92, h * 0.14),
      math.min(w, h) * 0.44,
      ringPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.92, h * 0.14),
      math.min(w, h) * 0.62,
      ringPaint..color = atmosphere.highlightAccent.withValues(alpha: 0.12),
    );

    _paintStarfield(canvas, w, h, count: 34, maxYFraction: 0.90, bokehCount: 4);
    _paintFourPointStar(
      canvas,
      Offset(w * 0.90, h * 0.14),
      radius: 9,
      color: atmosphere.ink.withValues(alpha: 0.72),
    );
    _paintFourPointStar(
      canvas,
      Offset(w * 0.09, h * 0.80),
      radius: 6,
      color: atmosphere.highlightAccent.withValues(alpha: 0.52),
    );
  }

  void _paintStageBeam(Canvas canvas, double w, double h) {
    // Two diagonal stage spotlight cones intersecting cleanly above center.
    final leftBeam = Path()
      ..moveTo(-w * 0.08, -h * 0.04)
      ..lineTo(w * 0.26, -h * 0.04)
      ..lineTo(w * 0.96, h * 0.72)
      ..lineTo(w * 0.24, h * 0.78)
      ..close();
    canvas.drawPath(
      leftBeam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            atmosphere.glowPrimary.withValues(alpha: 0.24),
            atmosphere.glowPrimary.withValues(alpha: 0.08),
            atmosphere.glowPrimary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    final rightBeam = Path()
      ..moveTo(w * 0.74, -h * 0.05)
      ..lineTo(w * 1.08, -h * 0.05)
      ..lineTo(w * 0.64, h * 0.80)
      ..lineTo(w * 0.18, h * 0.74)
      ..close();
    canvas.drawPath(
      rightBeam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            atmosphere.glowSecondary.withValues(alpha: 0.22),
            atmosphere.glowSecondary.withValues(alpha: 0.06),
            atmosphere.glowSecondary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Softer lower bokeh starlight crowd glow kept below main text area.
    final bokeh = Paint()..isAntiAlias = true;
    for (var i = 0; i < 24; i++) {
      final bx = _hashRand(seed + 100 + i * 5) * w;
      final tY = _hashRand(seed + 100 + i * 5 + 1);
      final by = h * (0.72 + tY * tY * 0.26);
      final r = 0.85 + _hashRand(seed + 100 + i * 5 + 2) * 1.8;
      final warm = i % 3 == 0;
      final color = warm ? atmosphere.glowSecondary : atmosphere.ink;
      canvas.drawCircle(
        Offset(bx, by),
        r * 2.6,
        bokeh..color = color.withValues(alpha: 0.055),
      );
      canvas.drawCircle(
        Offset(bx, by),
        r * 0.85,
        bokeh..color = color.withValues(alpha: i % 4 == 0 ? 0.48 : 0.26),
      );
    }

    _paintStarfield(canvas, w, h, count: 14, maxYFraction: 0.45, bokehCount: 2);
  }

  void _paintPastelDawn(Canvas canvas, double w, double h) {
    // Sweeping soft snow/cloud ridges for dreamy light chapters.
    final ridge1 = Path()
      ..moveTo(-10, h * 0.72)
      ..cubicTo(w * 0.28, h * 0.56, w * 0.66, h * 0.86, w + 10, h * 0.64)
      ..lineTo(w + 10, h + 10)
      ..lineTo(-10, h + 10)
      ..close();
    canvas.drawPath(
      ridge1,
      Paint()..color = atmosphere.glowPrimary.withValues(alpha: 0.34),
    );

    final ridge2 = Path()
      ..moveTo(-10, h * 0.86)
      ..cubicTo(w * 0.36, h * 0.72, w * 0.72, h * 0.94, w + 10, h * 0.79)
      ..lineTo(w + 10, h + 10)
      ..lineTo(-10, h + 10)
      ..close();
    canvas.drawPath(
      ridge2,
      Paint()..color = atmosphere.glowPrimary.withValues(alpha: 0.50),
    );

    // Floating translucent cloud bokeh spheres.
    final paint = Paint()..isAntiAlias = true;
    for (var i = 0; i < 12; i++) {
      final cx = _hashRand(seed + 210 + i * 7) * w;
      final cy = _hashRand(seed + 210 + i * 7 + 1) * h * 0.78;
      final r = 10 + _hashRand(seed + 210 + i * 7 + 2) * 28;
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        paint
          ..color =
              (i.isEven ? atmosphere.glowPrimary : atmosphere.glowSecondary)
                  .withValues(alpha: i.isEven ? 0.22 : 0.12),
      );
    }

    // Subtle crisp sparkles.
    for (var i = 0; i < 14; i++) {
      final sx = _hashRand(seed + 320 + i * 3) * w;
      final sy = _hashRand(seed + 320 + i * 3 + 1) * h * 0.7;
      canvas.drawCircle(
        Offset(sx, sy),
        i % 4 == 0 ? 1.8 : 1.0,
        paint..color = atmosphere.glowPrimary.withValues(alpha: 0.75),
      );
    }
  }

  void _paintSeasonMotes(Canvas canvas, double w, double h) {
    final paint = Paint()..isAntiAlias = true;
    // Soft diagonal light sheen.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            atmosphere.scrimColor.withValues(alpha: 0.24),
            Colors.transparent,
            atmosphere.glowSecondary.withValues(alpha: 0.18),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    for (var i = 0; i < 20; i++) {
      final cx = _hashRand(seed + 410 + i * 5) * w;
      final cy = _hashRand(seed + 410 + i * 5 + 1) * h;
      final r = 1.0 + _hashRand(seed + 410 + i * 5 + 2) * 2.4;
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        paint..color = atmosphere.scrimColor.withValues(alpha: 0.55),
      );
    }
  }

  void _paintGoldenHorizon(Canvas canvas, double w, double h) {
    // Horizon sun flare behind the dune ridge.
    final sunCenter = Offset(w * 0.62, h * 0.66);
    canvas.drawCircle(
      sunCenter,
      math.max(w, h) * 0.56,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                atmosphere.highlightAccent.withValues(alpha: 0.34),
                atmosphere.glowPrimary.withValues(alpha: 0.14),
                Colors.transparent,
              ],
              stops: const [0, 0.42, 1],
            ).createShader(
              Rect.fromCircle(center: sunCenter, radius: math.max(w, h) * 0.56),
            ),
    );

    // Sweeping back golden dune silhouette.
    final backDune = Path()
      ..moveTo(-10, h * 0.72)
      ..quadraticBezierTo(w * 0.28, h * 0.56, w * 0.64, h * 0.69)
      ..quadraticBezierTo(w * 0.88, h * 0.76, w + 10, h * 0.66)
      ..lineTo(w + 10, h + 10)
      ..lineTo(-10, h + 10)
      ..close();
    canvas.drawPath(
      backDune,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            atmosphere.glowPrimary.withValues(alpha: 0.34),
            atmosphere.bgMid.withValues(alpha: 0.50),
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.56, w, h * 0.44)),
    );

    // Foreground warm dune rim.
    final frontDune = Path()
      ..moveTo(-10, h * 0.82)
      ..cubicTo(w * 0.34, h * 0.68, w * 0.68, h * 0.90, w + 10, h * 0.76)
      ..lineTo(w + 10, h + 10)
      ..lineTo(-10, h + 10)
      ..close();
    canvas.drawPath(
      frontDune,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            atmosphere.highlightAccent.withValues(alpha: 0.24),
            atmosphere.bgTop.withValues(alpha: 0.65),
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.68, w, h * 0.32)),
    );

    // Rim highlight along crest.
    final crest = Path()
      ..moveTo(-10, h * 0.72)
      ..quadraticBezierTo(w * 0.28, h * 0.56, w * 0.64, h * 0.69)
      ..quadraticBezierTo(w * 0.88, h * 0.76, w + 10, h * 0.66);
    canvas.drawPath(
      crest,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = atmosphere.highlightAccent.withValues(alpha: 0.42),
    );

    _paintFourPointStar(
      canvas,
      Offset(w * 0.62, h * 0.62),
      radius: 10,
      color: atmosphere.highlightAccent.withValues(alpha: 0.75),
    );
    _paintStarfield(canvas, w, h, count: 22, maxYFraction: 0.75, bokehCount: 5);
  }

  void _paintCosmicRings(Canvas canvas, double w, double h) {
    // Layered rotated geometric diamond facets (inspired by annual album poster).
    final cx = w * 0.54;
    final cy = h * 0.48;
    for (var i = 0; i < 6; i++) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(-0.18 + i * 0.14);
      final side = math.min(w, h) * (0.42 + i * 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: side, height: side),
          const Radius.circular(18),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 1 ? 1.4 : 0.9
          ..color = (i.isEven ? atmosphere.glowPrimary : atmosphere.ink)
              .withValues(alpha: 0.10 - i * 0.01),
      );
      canvas.restore();
    }

    // Tilted luminous orbital rings descending diagonally (inspired by timeline rings).
    for (var i = 0; i < 4; i++) {
      final rx = w * (0.28 + i * 0.08);
      final ry = rx * 0.28;
      final ox = w * (0.34 + i * 0.12);
      final oy = h * (0.26 + i * 0.17);
      canvas.save();
      canvas.translate(ox, oy);
      canvas.rotate(0.18);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 2 ? 2.6 : 1.5
          ..color =
              (i.isEven ? atmosphere.highlightAccent : atmosphere.glowSecondary)
                  .withValues(alpha: 0.22 + i * 0.03),
      );
      canvas.drawCircle(
        Offset(rx * 0.85, ry * 0.4),
        2.5,
        Paint()..color = atmosphere.ink.withValues(alpha: 0.72),
      );
      canvas.restore();
    }

    _paintStarfield(canvas, w, h, count: 24, maxYFraction: 0.9, bokehCount: 4);
  }

  void _paintStarfield(
    Canvas canvas,
    double w,
    double h, {
    required int count,
    required double maxYFraction,
    required int bokehCount,
  }) {
    final paint = Paint()..isAntiAlias = true;
    for (var i = 0; i < count; i++) {
      final sx = _hashRand(seed + 600 + i * 5) * w;
      final sy = _hashRand(seed + 600 + i * 5 + 1) * h * maxYFraction;
      final sr = i % 6 == 0 ? 1.55 : (i % 3 == 0 ? 1.05 : 0.65);
      final alpha = i % 6 == 0 ? 0.72 : (i % 3 == 0 ? 0.42 : 0.24);
      final color = i % 5 == 0 ? atmosphere.highlightAccent : atmosphere.ink;
      canvas.drawCircle(
        Offset(sx, sy),
        sr,
        paint..color = color.withValues(alpha: alpha),
      );
    }
    for (var i = 0; i < bokehCount; i++) {
      final bx = _hashRand(seed + 900 + i * 7) * w;
      final by = _hashRand(seed + 900 + i * 7 + 1) * h * maxYFraction;
      final br = 12 + _hashRand(seed + 900 + i * 7 + 2) * 20;
      final color = i.isEven
          ? atmosphere.glowPrimary
          : atmosphere.glowSecondary;
      canvas.drawCircle(
        Offset(bx, by),
        br,
        paint..color = color.withValues(alpha: 0.08),
      );
    }
  }

  void _paintFourPointStar(
    Canvas canvas,
    Offset center, {
    required double radius,
    required Color color,
  }) {
    final inner = radius * 0.22;
    final star = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - radius)
      ..close();
    canvas.drawCircle(
      center,
      radius * 1.15,
      Paint()..color = color.withValues(alpha: 0.16),
    );
    canvas.drawPath(star, Paint()..color = color);
    canvas.drawCircle(
      center,
      inner,
      Paint()..color = atmosphere.ink.withValues(alpha: 0.9),
    );
  }
}

class _FilmAndTravelerPainter extends CustomPainter {
  final LetterAtmosphere atmosphere;
  final int seed;
  final bool showTraveler;

  const _FilmAndTravelerPainter({
    required this.atmosphere,
    required this.seed,
    required this.showTraveler,
  });

  @override
  bool shouldRepaint(_FilmAndTravelerPainter old) =>
      old.atmosphere.isDarkSurface != atmosphere.isDarkSurface ||
      old.atmosphere.scrimColor != atmosphere.scrimColor ||
      old.showTraveler != showTraveler ||
      old.seed != seed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    // Gentle readability scrim along upper text band and bottom edge.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            atmosphere.scrimColor.withValues(
              alpha: atmosphere.isDarkSurface ? 0.34 : 0.18,
            ),
            Colors.transparent,
            atmosphere.scrimColor.withValues(
              alpha: atmosphere.isDarkSurface ? 0.28 : 0.12,
            ),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Offset.zero & size),
    );

    // Dual-tone analog film grain.
    final grain = Paint();
    final grainCount = math.min(280, ((w * h) / 480).round().clamp(120, 280));
    for (var i = 0; i < grainCount; i++) {
      final gx = _hashRand(seed + i * 3) * w;
      final gy = _hashRand(seed + i * 3 + 1) * h;
      final gr = 0.4 + _hashRand(seed + i * 3 + 2) * 0.65;
      final lightSpeck = i.isEven;
      grain.color = (lightSpeck ? atmosphere.ink : atmosphere.shadow)
          .withValues(
            alpha: atmosphere.isDarkSurface
                ? (lightSpeck ? 0.042 : 0.055)
                : (lightSpeck ? 0.022 : 0.036),
          );
      canvas.drawCircle(Offset(gx, gy), gr, grain);
    }
  }
}
