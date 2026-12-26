import 'package:flutter/material.dart';

import 'year_letter.dart';

enum LetterPosterStyle {
  paper('暖纸'),
  dusk('夜色'),
  tonal('印记');

  const LetterPosterStyle(this.label);
  final String label;
}

/// Visual mood for each chapter inspired by the 2026 NetEase Cloud Music
/// annual report: distinct atmospheric worlds connected by film grain,
/// luminous inline accents, bokeh/light rays, and quiet poetic epigraphs.
enum LetterSceneMood {
  nebula,
  stageBeam,
  pastelDawn,
  seasonMosaic,
  goldenHorizon,
  cosmicRings,
}

typedef SeasonBlockPalette = ({
  Color top,
  Color bottom,
  Color ink,
  Color mutedInk,
  Color accent,
});

typedef LetterSeasonBlocks = ({
  SeasonBlockPalette summer,
  SeasonBlockPalette winter,
  SeasonBlockPalette spring,
  SeasonBlockPalette autumn,
});

/// Dynamic, ColorScheme-derived atmospheric palette.
/// Every color originates from the active Material 3 [ColorScheme] via
/// [HSLColor] harmonic transforms and [Color.lerp] — zero hardcoded palette colors.
class LetterAtmosphere {
  final LetterSceneMood mood;
  final bool isDarkSurface;
  final Color bgTop;
  final Color bgMid;
  final Color bgBottom;
  final Color glowPrimary;
  final Color glowSecondary;
  final Color ink;
  final Color mutedInk;
  final Color highlightAccent;
  final Color secondaryAccent;
  final Color cardBorder;
  final Color hairline;
  final Color pillFill;
  final Color pillBorder;
  final Color scrimColor;
  final Color shadow;
  final LetterSeasonBlocks seasonBlocks;

  const LetterAtmosphere({
    required this.mood,
    required this.isDarkSurface,
    required this.bgTop,
    required this.bgMid,
    required this.bgBottom,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.ink,
    required this.mutedInk,
    required this.highlightAccent,
    required this.secondaryAccent,
    required this.cardBorder,
    required this.hairline,
    required this.pillFill,
    required this.pillBorder,
    required this.scrimColor,
    required this.shadow,
    required this.seasonBlocks,
  });

  static double _wrapHue(double h) {
    final mod = h % 360.0;
    return mod < 0 ? mod + 360.0 : mod;
  }

  static Color _shift(
    Color base, {
    double hueDelta = 0,
    double? saturation,
    double? lightness,
    double minSaturation = 0.0,
    double maxSaturation = 0.88,
  }) {
    final hsl = HSLColor.fromColor(base);
    final sat = (saturation ?? hsl.saturation).clamp(
      minSaturation,
      maxSaturation,
    );
    final light = (lightness ?? hsl.lightness).clamp(0.04, 0.98);
    return hsl
        .withHue(_wrapHue(hsl.hue + hueDelta))
        .withSaturation(sat)
        .withLightness(light)
        .toColor();
  }

  static Color _tone(ColorScheme cs, Color anchor, double s, double l) {
    final base = HSLColor.fromColor(anchor).saturation < 0.08
        ? cs.primary
        : anchor;
    return _shift(base, saturation: s, lightness: l, minSaturation: 0.24);
  }

  static LetterSeasonBlocks _buildSeasonBlocks(ColorScheme cs) {
    final p = HSLColor.fromColor(cs.primary);
    final s = HSLColor.fromColor(cs.secondary);
    final t = HSLColor.fromColor(cs.tertiary);
    final baseInk = cs.onSurface;

    SeasonBlockPalette block({
      required double hueA,
      required double hueB,
      required double sat,
      required double lightTop,
      required double lightBottom,
      required Color anchor,
    }) {
      final top = HSLColor.fromColor(anchor)
          .withHue(_wrapHue(hueA))
          .withSaturation(sat)
          .withLightness(lightTop)
          .toColor();
      final bottom = HSLColor.fromColor(anchor)
          .withHue(_wrapHue(hueB))
          .withSaturation((sat + 0.08).clamp(0.28, 0.72))
          .withLightness(lightBottom)
          .toColor();
      final ink = _shift(
        baseInk,
        hueDelta: 0,
        saturation: 0.26,
        lightness: 0.14,
      );
      final mutedInk = ink.withValues(alpha: 0.76);
      final accent = HSLColor.fromColor(anchor)
          .withHue(_wrapHue(hueB))
          .withSaturation((sat + 0.18).clamp(0.45, 0.85))
          .withLightness(0.30)
          .toColor();
      return (
        top: top,
        bottom: bottom,
        ink: ink,
        mutedInk: mutedInk,
        accent: accent,
      );
    }

    // Derive four distinct seasonal worlds anchored around the ColorScheme
    // saturation/lightness profile with authentic seasonal hue separation.
    final spring = block(
      hueA: _wrapHue(158 + (s.hue - 220) * 0.06),
      hueB: _wrapHue(116 + (s.hue - 220) * 0.06),
      sat: 0.48,
      lightTop: 0.82,
      lightBottom: 0.70,
      anchor: cs.secondary,
    );
    final summer = block(
      hueA: _wrapHue(332 + (t.hue - 315) * 0.08),
      hueB: _wrapHue(352 + (t.hue - 315) * 0.08),
      sat: 0.58,
      lightTop: 0.81,
      lightBottom: 0.68,
      anchor: cs.tertiary,
    );
    final autumn = block(
      hueA: _wrapHue(40 + (t.hue - 315) * 0.06),
      hueB: _wrapHue(22 + (t.hue - 315) * 0.06),
      sat: 0.60,
      lightTop: 0.80,
      lightBottom: 0.66,
      anchor: cs.tertiary,
    );
    final winter = block(
      hueA: _wrapHue(214 + (p.hue - 230) * 0.08),
      hueB: _wrapHue(232 + (p.hue - 230) * 0.08),
      sat: 0.58,
      lightTop: 0.79,
      lightBottom: 0.66,
      anchor: cs.primary,
    );

    return (summer: summer, winter: winter, spring: spring, autumn: autumn);
  }

  factory LetterAtmosphere.fromMood(ColorScheme cs, LetterSceneMood mood) {
    final primary = cs.primary;
    final secondary = cs.secondary;
    final tertiary = cs.tertiary;
    final inverseAnchor = cs.inverseSurface;
    final seasonBlocks = _buildSeasonBlocks(cs);

    final lightOnDark = Color.lerp(
      cs.onInverseSurface,
      _shift(primary, saturation: 0.14, lightness: 0.96),
      cs.brightness == Brightness.dark ? 0.65 : 0.72,
    )!;
    final deepOnLight = _shift(cs.onSurface, saturation: 0.22, lightness: 0.14);

    switch (mood) {
      case LetterSceneMood.nebula:
        final bgTop = _tone(cs, primary, 0.54, 0.11);
        final bgMid = _shift(
          Color.lerp(primary, secondary, 0.35)!,
          hueDelta: 12,
          saturation: 0.58,
          lightness: 0.22,
          minSaturation: 0.40,
        );
        final bgBottom = _shift(
          Color.lerp(inverseAnchor, primary, 0.42)!,
          hueDelta: 8,
          saturation: 0.62,
          lightness: 0.15,
          minSaturation: 0.42,
        );
        final glowPrimary = _shift(
          primary,
          hueDelta: -10,
          saturation: 0.72,
          lightness: 0.58,
          minSaturation: 0.48,
        );
        final glowSecondary = _shift(
          tertiary,
          hueDelta: 14,
          saturation: 0.68,
          lightness: 0.66,
          minSaturation: 0.44,
        );
        final ink = lightOnDark;
        final highlight = _shift(
          Color.lerp(primary, tertiary, 0.32)!,
          saturation: 0.78,
          lightness: 0.80,
          minSaturation: 0.55,
        );
        final secondaryAccent = _shift(
          secondary,
          hueDelta: 18,
          saturation: 0.72,
          lightness: 0.76,
          minSaturation: 0.48,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: true,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: ink.withValues(alpha: 0.78),
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: ink.withValues(alpha: 0.18),
          hairline: ink.withValues(alpha: 0.16),
          pillFill: ink.withValues(alpha: 0.14),
          pillBorder: ink.withValues(alpha: 0.26),
          scrimColor: _shift(bgTop, saturation: 0.45, lightness: 0.06),
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );

      case LetterSceneMood.stageBeam:
        final bgTop = _shift(
          Color.lerp(inverseAnchor, primary, 0.28)!,
          saturation: 0.34,
          lightness: 0.09,
          minSaturation: 0.22,
        );
        final bgMid = _shift(
          Color.lerp(primary, secondary, 0.48)!,
          hueDelta: -6,
          saturation: 0.42,
          lightness: 0.14,
          minSaturation: 0.28,
        );
        final bgBottom = _shift(
          inverseAnchor,
          saturation: 0.38,
          lightness: 0.07,
          minSaturation: 0.20,
        );
        final glowPrimary = _shift(
          primary,
          hueDelta: -18,
          saturation: 0.70,
          lightness: 0.62,
          minSaturation: 0.46,
        );
        final glowSecondary = _shift(
          tertiary,
          hueDelta: 6,
          saturation: 0.74,
          lightness: 0.68,
          minSaturation: 0.48,
        );
        final ink = lightOnDark;
        final highlight = _shift(
          Color.lerp(primary, cs.primaryContainer, 0.45)!,
          hueDelta: -12,
          saturation: 0.80,
          lightness: 0.78,
          minSaturation: 0.56,
        );
        final secondaryAccent = _shift(
          tertiary,
          saturation: 0.78,
          lightness: 0.78,
          minSaturation: 0.54,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: true,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: ink.withValues(alpha: 0.78),
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: ink.withValues(alpha: 0.18),
          hairline: ink.withValues(alpha: 0.15),
          pillFill: ink.withValues(alpha: 0.14),
          pillBorder: ink.withValues(alpha: 0.28),
          scrimColor: bgBottom,
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );

      case LetterSceneMood.pastelDawn:
        final bgTop = _shift(
          primary,
          hueDelta: -8,
          saturation: 0.48,
          lightness: 0.90,
          minSaturation: 0.34,
        );
        final bgMid = _shift(
          Color.lerp(secondary, tertiary, 0.44)!,
          saturation: 0.46,
          lightness: 0.86,
          minSaturation: 0.32,
        );
        final bgBottom = _shift(
          tertiary,
          hueDelta: 12,
          saturation: 0.50,
          lightness: 0.82,
          minSaturation: 0.36,
        );
        final glowPrimary = _shift(
          cs.surfaceContainerLowest,
          saturation: 0.15,
          lightness: 0.97,
        );
        final glowSecondary = _shift(
          primary,
          hueDelta: 22,
          saturation: 0.62,
          lightness: 0.74,
          minSaturation: 0.44,
        );
        final ink = deepOnLight;
        final mutedInk = _shift(ink, saturation: 0.24, lightness: 0.30);
        final highlight = _shift(
          primary,
          saturation: 0.76,
          lightness: 0.33,
          minSaturation: 0.58,
        );
        final secondaryAccent = _shift(
          tertiary,
          saturation: 0.74,
          lightness: 0.36,
          minSaturation: 0.56,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: false,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: mutedInk,
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: ink.withValues(alpha: 0.10),
          hairline: ink.withValues(alpha: 0.14),
          pillFill: glowPrimary.withValues(alpha: 0.66),
          pillBorder: ink.withValues(alpha: 0.14),
          scrimColor: glowPrimary,
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );

      case LetterSceneMood.seasonMosaic:
        final bgTop = _shift(
          tertiary,
          hueDelta: -10,
          saturation: 0.52,
          lightness: 0.87,
          minSaturation: 0.36,
        );
        final bgMid = _shift(
          primary,
          hueDelta: 12,
          saturation: 0.44,
          lightness: 0.83,
          minSaturation: 0.30,
        );
        final bgBottom = _shift(
          secondary,
          saturation: 0.46,
          lightness: 0.78,
          minSaturation: 0.32,
        );
        final glowPrimary = _shift(
          tertiary,
          hueDelta: -16,
          saturation: 0.65,
          lightness: 0.78,
          minSaturation: 0.44,
        );
        final glowSecondary = _shift(
          primary,
          hueDelta: 10,
          saturation: 0.58,
          lightness: 0.74,
          minSaturation: 0.40,
        );
        final ink = deepOnLight;
        final mutedInk = _shift(ink, saturation: 0.22, lightness: 0.29);
        final highlight = _shift(
          tertiary,
          hueDelta: -8,
          saturation: 0.78,
          lightness: 0.32,
          minSaturation: 0.58,
        );
        final secondaryAccent = _shift(
          primary,
          saturation: 0.74,
          lightness: 0.34,
          minSaturation: 0.54,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: false,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: mutedInk,
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: ink.withValues(alpha: 0.12),
          hairline: ink.withValues(alpha: 0.14),
          pillFill: cs.surfaceContainerLowest.withValues(alpha: 0.68),
          pillBorder: ink.withValues(alpha: 0.14),
          scrimColor: cs.surfaceContainerLowest,
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );

      case LetterSceneMood.goldenHorizon:
        final tHsl = HSLColor.fromColor(tertiary);
        final goldHueDelta = (tHsl.hue >= 270 || tHsl.hue <= 12)
            ? 74.0
            : (tHsl.hue >= 140 && tHsl.hue < 270)
            ? -140.0
            : 14.0;
        final warmAnchor = _shift(
          tertiary,
          hueDelta: goldHueDelta,
          saturation: 0.72,
          lightness: 0.54,
          minSaturation: 0.52,
        );
        final bgTop = _shift(
          Color.lerp(inverseAnchor, warmAnchor, 0.22)!,
          hueDelta: 0,
          saturation: 0.36,
          lightness: 0.10,
          minSaturation: 0.22,
        );
        final bgMid = _shift(
          warmAnchor,
          hueDelta: -2,
          saturation: 0.54,
          lightness: 0.22,
          minSaturation: 0.38,
        );
        final bgBottom = _shift(
          warmAnchor,
          hueDelta: 6,
          saturation: 0.66,
          lightness: 0.38,
          minSaturation: 0.46,
        );
        final glowPrimary = _shift(
          warmAnchor,
          hueDelta: 8,
          saturation: 0.82,
          lightness: 0.66,
          minSaturation: 0.60,
        );
        final glowSecondary = _shift(
          warmAnchor,
          hueDelta: -10,
          saturation: 0.70,
          lightness: 0.56,
          minSaturation: 0.48,
        );
        final ink = lightOnDark;
        final highlight = _shift(
          warmAnchor,
          hueDelta: 10,
          saturation: 0.88,
          lightness: 0.79,
          minSaturation: 0.66,
        );
        final secondaryAccent = _shift(
          cs.onInverseSurface,
          hueDelta: 14,
          saturation: 0.50,
          lightness: 0.90,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: true,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: ink.withValues(alpha: 0.82),
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: highlight.withValues(alpha: 0.28),
          hairline: ink.withValues(alpha: 0.18),
          pillFill: ink.withValues(alpha: 0.14),
          pillBorder: highlight.withValues(alpha: 0.30),
          scrimColor: _shift(bgTop, saturation: 0.40, lightness: 0.06),
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );

      case LetterSceneMood.cosmicRings:
        final bgTop = _shift(
          Color.lerp(primary, secondary, 0.52)!,
          hueDelta: -14,
          saturation: 0.58,
          lightness: 0.12,
          minSaturation: 0.38,
        );
        final bgMid = _shift(
          primary,
          hueDelta: -6,
          saturation: 0.64,
          lightness: 0.23,
          minSaturation: 0.46,
        );
        final bgBottom = _shift(
          Color.lerp(inverseAnchor, primary, 0.35)!,
          hueDelta: 6,
          saturation: 0.56,
          lightness: 0.14,
          minSaturation: 0.36,
        );
        final glowPrimary = _shift(
          primary,
          hueDelta: -14,
          saturation: 0.78,
          lightness: 0.64,
          minSaturation: 0.52,
        );
        final glowSecondary = _shift(
          tertiary,
          hueDelta: 10,
          saturation: 0.72,
          lightness: 0.66,
          minSaturation: 0.48,
        );
        final ink = lightOnDark;
        final highlight = _shift(
          Color.lerp(primary, secondary, 0.3)!,
          hueDelta: -12,
          saturation: 0.80,
          lightness: 0.80,
          minSaturation: 0.56,
        );
        final secondaryAccent = _shift(
          tertiary,
          saturation: 0.74,
          lightness: 0.78,
          minSaturation: 0.52,
        );
        return LetterAtmosphere(
          mood: mood,
          isDarkSurface: true,
          bgTop: bgTop,
          bgMid: bgMid,
          bgBottom: bgBottom,
          glowPrimary: glowPrimary,
          glowSecondary: glowSecondary,
          ink: ink,
          mutedInk: ink.withValues(alpha: 0.78),
          highlightAccent: highlight,
          secondaryAccent: secondaryAccent,
          cardBorder: ink.withValues(alpha: 0.20),
          hairline: ink.withValues(alpha: 0.17),
          pillFill: ink.withValues(alpha: 0.14),
          pillBorder: ink.withValues(alpha: 0.28),
          scrimColor: _shift(bgTop, saturation: 0.45, lightness: 0.06),
          shadow: cs.shadow,
          seasonBlocks: seasonBlocks,
        );
    }
  }

  /// Resolves the chapter atmosphere for front vs. reverse face so the user
  /// travels through bright dawn openers into rich cosmic/stage reveals.
  factory LetterAtmosphere.forStory(
    ColorScheme cs,
    LetterKind kind, {
    required bool reverse,
    required bool hasEvidence,
  }) {
    if (hasEvidence) {
      return LetterAtmosphere.fromMood(
        cs,
        reverse ? LetterSceneMood.nebula : LetterSceneMood.cosmicRings,
      );
    }
    if (!reverse) {
      final mood = switch (kind) {
        LetterKind.countdown ||
        LetterKind.peakDay ||
        LetterKind.todo ||
        LetterKind.challenge ||
        LetterKind.lateNight ||
        LetterKind.deepFocus ||
        LetterKind.focus ||
        LetterKind.journal => LetterSceneMood.stageBeam,
        LetterKind.next => LetterSceneMood.goldenHorizon,
        LetterKind.seasons ||
        LetterKind.habit ||
        LetterKind.recurring ||
        LetterKind.rhythm ||
        LetterKind.course ||
        LetterKind.log ||
        LetterKind.milestone => LetterSceneMood.pastelDawn,
        _ => LetterSceneMood.cosmicRings,
      };
      return LetterAtmosphere.fromMood(cs, mood);
    }
    final backMood = switch (kind) {
      LetterKind.seasons => LetterSceneMood.seasonMosaic,
      LetterKind.next => LetterSceneMood.goldenHorizon,
      LetterKind.countdown ||
      LetterKind.peakDay ||
      LetterKind.todo ||
      LetterKind.challenge => LetterSceneMood.stageBeam,
      LetterKind.milestone ||
      LetterKind.rhythm ||
      LetterKind.recurring ||
      LetterKind.course => LetterSceneMood.cosmicRings,
      LetterKind.habit ||
      LetterKind.lateNight ||
      LetterKind.deepFocus ||
      LetterKind.focus ||
      LetterKind.journal ||
      LetterKind.log => LetterSceneMood.nebula,
      _ => LetterSceneMood.nebula,
    };
    return LetterAtmosphere.fromMood(cs, backMood);
  }

  factory LetterAtmosphere.forPoster(
    ColorScheme cs,
    LetterKind kind,
    LetterPosterStyle style,
  ) => switch (style) {
    LetterPosterStyle.paper => LetterAtmosphere.fromMood(
      cs,
      LetterSceneMood.goldenHorizon,
    ),
    LetterPosterStyle.dusk => LetterAtmosphere.fromMood(
      cs,
      LetterSceneMood.nebula,
    ),
    LetterPosterStyle.tonal => LetterAtmosphere.fromMood(
      cs,
      LetterSceneMood.cosmicRings,
    ),
  };

  factory LetterAtmosphere.forClosing(ColorScheme cs) =>
      LetterAtmosphere.fromMood(cs, LetterSceneMood.goldenHorizon);
}
