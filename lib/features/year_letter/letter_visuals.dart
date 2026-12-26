import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/time_utils.dart';
import 'letter_art.dart';
import 'letter_atmosphere.dart';
import 'letter_chapter_visuals.dart';
import 'letter_typography.dart';
import 'year_letter.dart';

/// Shared serif typography helper reserved for poetic whispers and small labels.
TextStyle letterSerifStyle(
  TextStyle? base, {
  required Color color,
  double? fontSize,
  FontWeight fontWeight = FontWeight.w700,
  double height = 1.38,
  double? letterSpacing,
}) => (base ?? const TextStyle()).copyWith(
  fontFamilyFallback: const [
    'Songti SC',
    'STSong',
    'Noto Serif CJK SC',
    'Hiragino Mincho ProN',
    'SimSun',
    'serif',
  ],
  color: color,
  fontSize: fontSize,
  fontWeight: fontWeight,
  height: height,
  letterSpacing: letterSpacing,
);

/// Material 3 ColorScheme-derived baseline palette used when no chapter
/// [LetterAtmosphere] is active.
class LetterPalette {
  final ColorScheme cs;
  final bool isDark;
  final Color canvas;
  final Color paper;
  final Color nightPaper;
  final Color ink;
  final Color mutedInk;
  final Color nightInk;
  final Color nightMutedInk;
  final Color accent;
  final Color nightAccent;
  final Color accentWash;
  final Color hairline;
  final Color nightHairline;
  final Color shadow;

  const LetterPalette._({
    required this.cs,
    required this.isDark,
    required this.canvas,
    required this.paper,
    required this.nightPaper,
    required this.ink,
    required this.mutedInk,
    required this.nightInk,
    required this.nightMutedInk,
    required this.accent,
    required this.nightAccent,
    required this.accentWash,
    required this.hairline,
    required this.nightHairline,
    required this.shadow,
  });

  factory LetterPalette.of(BuildContext context) =>
      LetterPalette.fromScheme(Theme.of(context).colorScheme);

  factory LetterPalette.fromScheme(ColorScheme cs) {
    final isDark = cs.brightness == Brightness.dark;
    final canvas = Color.lerp(
      cs.surface,
      cs.surfaceContainerLow,
      isDark ? .55 : .88,
    )!;
    final paper = isDark
        ? Color.lerp(cs.surfaceContainerLow, cs.surfaceContainerHigh, .52)!
        : cs.surfaceContainerLowest;
    final nightPaper = isDark
        ? Color.lerp(cs.surfaceContainerLowest, cs.primaryContainer, .16)!
        : Color.lerp(cs.inverseSurface, cs.primary, .10)!;
    final ink = cs.onSurface;
    final mutedInk = cs.onSurfaceVariant;
    final nightInk = isDark ? cs.onSurface : cs.onInverseSurface;
    final nightMutedInk = nightInk.withValues(alpha: .74);
    final accent = cs.primary;
    final nightAccent = isDark
        ? cs.primary
        : Color.lerp(cs.onInverseSurface, cs.primaryContainer, .56)!;
    final accentWash = accent.withValues(alpha: isDark ? .14 : .08);
    final hairline = ink.withValues(alpha: isDark ? .20 : .12);
    final nightHairline = nightInk.withValues(alpha: .16);
    return LetterPalette._(
      cs: cs,
      isDark: isDark,
      canvas: canvas,
      paper: paper,
      nightPaper: nightPaper,
      ink: ink,
      mutedInk: mutedInk,
      nightInk: nightInk,
      nightMutedInk: nightMutedInk,
      accent: accent,
      nightAccent: nightAccent,
      accentWash: accentWash,
      hairline: hairline,
      nightHairline: nightHairline,
      shadow: cs.shadow,
    );
  }
}

Color letterAccentColor(ColorScheme cs, LetterKind? kind) => switch (kind) {
  LetterKind.countdown || LetterKind.peakDay || LetterKind.next => cs.tertiary,
  LetterKind.seasons || LetterKind.habit || LetterKind.rhythm => cs.secondary,
  _ => cs.primary,
};

IconData letterKindIcon(LetterKind kind) => switch (kind) {
  LetterKind.countdown => Icons.event_available_outlined,
  LetterKind.milestone => Icons.route_rounded,
  LetterKind.todo => Icons.task_alt_rounded,
  LetterKind.habit => Icons.spa_outlined,
  LetterKind.rhythm => Icons.graphic_eq_rounded,
  LetterKind.peakDay => Icons.wb_sunny_outlined,
  LetterKind.deepFocus => Icons.hourglass_bottom_rounded,
  LetterKind.lateNight => Icons.nights_stay_outlined,
  LetterKind.seasons => Icons.calendar_month_outlined,
  LetterKind.recurring => Icons.repeat_rounded,
  LetterKind.challenge => Icons.flag_outlined,
  LetterKind.focus => Icons.timer_outlined,
  LetterKind.log => Icons.schedule_rounded,
  LetterKind.course => Icons.menu_book_outlined,
  LetterKind.journal => Icons.lock_outline_rounded,
  LetterKind.bookends => Icons.compare_arrows_rounded,
  LetterKind.clusters => Icons.done_all_rounded,
  LetterKind.encore => Icons.replay_rounded,
  LetterKind.handoff => Icons.swap_horiz_rounded,
  LetterKind.weekend => Icons.weekend_outlined,
  LetterKind.shift => Icons.trending_up_rounded,
  LetterKind.ritual => Icons.access_time_rounded,
  LetterKind.companions => Icons.groups_2_outlined,
  LetterKind.rebound => Icons.undo_rounded,
  LetterKind.anticipation => Icons.hourglass_top_rounded,
  LetterKind.next => Icons.flight_takeoff_rounded,
};

// ───────────────────────────────────────────────────────────────────────────
// Atmospheric controls immune to global liquid-glass ButtonStyle overrides.
// ───────────────────────────────────────────────────────────────────────────

/// Luminous primary pill CTA adapting cleanly to dark cosmic or bright dawn scenes.
class LetterPrimaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final Color? accent;
  final LetterAtmosphere? atmosphere;

  const LetterPrimaryButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.accent,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final enabled = onPressed != null;

    final Color bg;
    final Color fg;
    final Color border;
    if (atm != null && atm.isDarkSurface) {
      bg = atm.highlightAccent;
      fg = atm.scrimColor;
      border = atm.ink.withValues(alpha: 0.35);
    } else if (atm != null) {
      bg = atm.ink;
      fg = atm.glowPrimary;
      border = atm.ink.withValues(alpha: 0.14);
    } else {
      bg = p.isDark ? p.accent : p.ink;
      fg = p.isDark ? p.cs.onPrimary : p.paper;
      border = Colors.transparent;
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: enabled ? bg : bg.withValues(alpha: .52),
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: border, width: 0.8),
            boxShadow: enabled && atm != null && atm.isDarkSurface
                ? [
                    BoxShadow(
                      color: bg.withValues(alpha: 0.28),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: InkWell(
            onTap: onPressed,
            splashColor: fg.withValues(alpha: .16),
            highlightColor: fg.withValues(alpha: .08),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted capsule secondary button tuned to the active scene mood.
class LetterSecondaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final LetterAtmosphere? atmosphere;

  const LetterSecondaryButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final enabled = onPressed != null;
    final bg = atm != null
        ? atm.pillFill
        : p.paper.withValues(alpha: p.isDark ? .55 : .78);
    final border = atm != null ? atm.pillBorder : p.hairline;
    final fg = atm != null
        ? (enabled ? atm.ink : atm.mutedInk)
        : (enabled ? p.ink : p.mutedInk);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: border, width: .9),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: fg.withValues(alpha: .9)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Translucent frosted circular icon button with tooltip.
class LetterCircleIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final LetterAtmosphere? atmosphere;

  const LetterCircleIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.size = 40,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final enabled = onPressed != null;
    final iconColor = atm != null
        ? (enabled ? atm.ink : atm.mutedInk.withValues(alpha: .42))
        : (enabled
              ? p.ink.withValues(alpha: .86)
              : p.mutedInk.withValues(alpha: .4));
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: Material(
          color: atm != null ? atm.pillFill : Colors.transparent,
          shape: CircleBorder(
            side: atm != null
                ? BorderSide(color: atm.pillBorder, width: 0.8)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet borderless atmospheric text link.
class LetterQuietButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData? icon;
  final String label;
  final EdgeInsetsGeometry padding;
  final LetterAtmosphere? atmosphere;

  const LetterQuietButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final enabled = onPressed != null;
    final fg = atm != null
        ? (enabled
              ? atm.mutedInk.withValues(alpha: .94)
              : atm.mutedInk.withValues(alpha: .4))
        : (enabled
              ? p.mutedInk.withValues(alpha: .88)
              : p.mutedInk.withValues(alpha: .4));
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w500,
                      letterSpacing: .3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass action pill for secondary opt-in actions.
class LetterTonalActionPill extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final Color accent;
  final LetterAtmosphere? atmosphere;

  const LetterTonalActionPill({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    required this.accent,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final enabled = onPressed != null;
    final iconColor = atm != null
        ? (enabled ? atm.highlightAccent : atm.mutedInk)
        : (enabled ? accent : p.mutedInk);
    final textColor = atm != null
        ? (enabled ? atm.ink : atm.mutedInk)
        : (enabled ? p.ink : p.mutedInk);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: atm != null
            ? atm.pillFill
            : p.paper.withValues(alpha: p.isDark ? .35 : .65),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: atm != null ? atm.pillBorder : p.hairline,
              width: .85,
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14.5, color: iconColor),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────
// Full-bleed atmospheric chapter backdrop & glowing progress rail.
// ───────────────────────────────────────────────────────────────────────────

class LetterBackdrop extends StatelessWidget {
  final Color accent;
  final LetterAtmosphere? atmosphere;
  final Widget child;

  const LetterBackdrop({
    super.key,
    required this.accent,
    this.atmosphere,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (atm != null)
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: const Alignment(-0.35, -1.0),
                end: const Alignment(0.35, 1.0),
                colors: [atm.bgTop, atm.bgMid, atm.bgBottom],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          )
        else
          ColoredBox(color: p.canvas),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BackdropAtmospherePainter(
                  speck: (atm?.ink ?? p.ink).withValues(
                    alpha: (atm?.isDarkSurface ?? p.isDark) ? .032 : .022,
                  ),
                  wash: (atm?.glowPrimary ?? p.accent).withValues(
                    alpha: (atm?.isDarkSurface ?? p.isDark) ? .18 : .14,
                  ),
                  wash2: (atm?.glowSecondary ?? p.accent).withValues(
                    alpha: (atm?.isDarkSurface ?? p.isDark) ? .12 : .10,
                  ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _BackdropAtmospherePainter extends CustomPainter {
  final Color speck;
  final Color wash;
  final Color wash2;

  const _BackdropAtmospherePainter({
    required this.speck,
    required this.wash,
    required this.wash2,
  });

  @override
  bool shouldRepaint(_BackdropAtmospherePainter old) =>
      old.speck != speck || old.wash != wash || old.wash2 != wash2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.6, -0.78),
          radius: 1.05,
          colors: [wash, wash.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.75, 0.72),
          radius: 0.95,
          colors: [wash2, wash2.withValues(alpha: 0)],
        ).createShader(rect),
    );
    final paint = Paint()..color = speck;
    const count = 360;
    var seed = 17389;
    double next() {
      seed = (seed * 16807) % 2147483647;
      return (seed - 1) / 2147483646;
    }

    for (var i = 0; i < count; i++) {
      final x = next() * size.width;
      final y = next() * size.height;
      final r = 0.45 + next() * 0.7;
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }
}

/// Luminous story-rail progress indicator matching NetEase / Instagram story chrome.
class LetterStoryProgressRail extends StatelessWidget {
  final List<LetterStory> cards;
  final int currentIndex;
  final Set<String> opened;
  final ValueChanged<int> onSelect;
  final LetterAtmosphere? atmosphere;

  const LetterStoryProgressRail({
    super.key,
    required this.cards,
    required this.currentIndex,
    required this.opened,
    required this.onSelect,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final activeColor = atm?.highlightAccent ?? p.ink;
    final seenColor = (atm?.ink ?? p.ink).withValues(alpha: .46);
    final idleColor = (atm?.ink ?? p.ink).withValues(alpha: .16);
    return Row(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            flex: i == currentIndex ? 2 : 1,
            child: Semantics(
              button: true,
              selected: i == currentIndex,
              label: '第 ${i + 1} 张，${cards[i].kind.label}',
              child: InkWell(
                onTap: () => onSelect(i),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    height: i == currentIndex ? 3.2 : 2.0,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      color: i == currentIndex
                          ? activeColor
                          : opened.contains(cards[i].id)
                          ? seenColor
                          : idleColor,
                      boxShadow:
                          i == currentIndex && atm != null && atm.isDarkSurface
                          ? [
                              BoxShadow(
                                color: activeColor.withValues(alpha: 0.45),
                                blurRadius: 6,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────
// Frosted poster highlight metrics & S-curve monthly trail visuals.
// ───────────────────────────────────────────────────────────────────────────

/// Poster-style frosted metric strip with oversized bold tabular values.
class LetterHighlightStrip extends StatelessWidget {
  final List<LetterHighlight> items;
  final Color accent;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const LetterHighlightStrip({
    super.key,
    required this.items,
    required this.accent,
    this.onDark = false,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final primaryInk = atm?.ink ?? (onDark ? p.nightInk : p.ink);
    final secondaryInk =
        atm?.mutedInk ?? (onDark ? p.nightMutedInk : p.mutedInk);
    final line = atm?.hairline ?? (onDark ? p.nightHairline : p.hairline);
    final fill = atm != null
        ? (atm.isDarkSurface
              ? atm.ink.withValues(alpha: 0.09)
              : atm.scrimColor.withValues(alpha: 0.72))
        : (onDark
              ? p.nightInk.withValues(alpha: 0.07)
              : p.ink.withValues(alpha: 0.04));
    final perRow = items.length == 4 ? 2 : 3;
    final rows = <List<LetterHighlight>>[
      for (var i = 0; i < items.length; i += perRow)
        items.sublist(i, math.min(i + perRow, items.length)),
    ];

    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line, width: .8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Divider(height: 1, thickness: .6, color: line),
              ),
            Row(
              children: [
                for (var c = 0; c < rows[r].length; c++) ...[
                  if (c > 0)
                    Container(
                      width: .7,
                      height: 30,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: line,
                    ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[r][c].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: secondaryInk,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            rows[r][c].value,
                            maxLines: 1,
                            style:
                                letterDisplayStyle(
                                  theme.textTheme.titleMedium,
                                  color: c == 0 && r == 0 ? accent : primaryInk,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  height: 1.12,
                                ).copyWith(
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
          ],
        ],
      ),
    );
  }
}

/// Inline mini-chart / timeline ribbon / dot strip.
class LetterMiniVisualView extends StatelessWidget {
  final LetterMiniVisual visual;
  final Color accent;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const LetterMiniVisualView({
    super.key,
    required this.visual,
    required this.accent,
    this.onDark = false,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: switch (visual) {
        final LetterMonthPulse pulse => LetterMonthPulseChart(
          counts: pulse.counts,
          highlightMonth: pulse.highlightMonth,
          caption: pulse.caption,
          accent: accent,
          onDark: onDark,
          atmosphere: atmosphere,
        ),
        final LetterTimelineRibbon ribbon => _TimelineRibbonView(
          ribbon: ribbon,
          accent: accent,
          onDark: onDark,
          atmosphere: atmosphere,
        ),
        final LetterDotStrip strip => _DotStripView(
          strip: strip,
          accent: accent,
          onDark: onDark,
          atmosphere: atmosphere,
        ),
      },
    );
  }
}

/// Glowing 12-month winding S-curve trajectory inspired by NetEase's 2026
/// ski-trail monthly listening report.
class LetterMonthPulseChart extends StatelessWidget {
  final List<int> counts;
  final int highlightMonth;
  final String? caption;
  final Color accent;
  final double height;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const LetterMonthPulseChart({
    super.key,
    required this.counts,
    this.highlightMonth = 0,
    this.caption,
    required this.accent,
    this.height = 54,
    this.onDark = false,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final muted = atm?.mutedInk ?? (onDark ? p.nightMutedInk : p.mutedInk);
    final line = atm?.hairline ?? (onDark ? p.nightHairline : p.hairline);
    final coreInk = atm?.ink ?? (onDark ? p.nightInk : p.paper);
    final values = counts.length == 12 ? counts : List<int>.filled(12, 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: height,
            child: CustomPaint(
              painter: WindingMonthTrailPainter(
                counts: values,
                highlightMonth: highlightMonth,
                accent: accent,
                muted: muted.withValues(alpha: .32),
                baseline: line,
                coreInk: coreInk,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var m = 1; m <= 12; m++)
              Expanded(
                child: Text(
                  '$m',
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9.5,
                    color: m == highlightMonth
                        ? accent
                        : muted.withValues(alpha: .78),
                    fontWeight: m == highlightMonth
                        ? FontWeight.w800
                        : FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        if (caption != null) ...[
          const SizedBox(height: 6),
          Text(
            caption!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: muted,
              fontWeight: FontWeight.w500,
              letterSpacing: .2,
            ),
          ),
        ],
      ],
    );
  }
}

class _TimelineRibbonView extends StatelessWidget {
  final LetterTimelineRibbon ribbon;
  final Color accent;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const _TimelineRibbonView({
    required this.ribbon,
    required this.accent,
    required this.onDark,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final primaryInk = atm?.ink ?? (onDark ? p.nightInk : p.ink);
    final muted = atm?.mutedInk ?? (onDark ? p.nightMutedInk : p.mutedInk);
    final line = atm?.hairline ?? (onDark ? p.nightHairline : p.hairline);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 1.8),
              ),
            ),
            Expanded(
              child: Container(
                height: 1.4,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [line, accent.withValues(alpha: 0.72)],
                  ),
                ),
              ),
            ),
            if (ribbon.middleLabel != null) ...[
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.36),
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    ribbon.middleLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: 1.4,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accent.withValues(alpha: 0.72), accent],
                    ),
                  ),
                ),
              ),
            ],
            Container(
              width: 8.5,
              height: 8.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                ribbon.startLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ribbon.endLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: primaryInk,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DotStripView extends StatelessWidget {
  final LetterDotStrip strip;
  final Color accent;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const _DotStripView({
    required this.strip,
    required this.accent,
    required this.onDark,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final muted = atm?.mutedInk ?? (onDark ? p.nightMutedInk : p.mutedInk);
    final line = atm?.hairline ?? (onDark ? p.nightHairline : p.hairline);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 5.5,
          runSpacing: 5.5,
          children: [
            for (final lit in strip.states)
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: lit ? accent : null,
                  boxShadow: lit
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.42),
                            blurRadius: 5,
                          ),
                        ]
                      : null,
                  border: Border.all(color: lit ? accent : line, width: 1.0),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          strip.caption,
          style: theme.textTheme.labelSmall?.copyWith(
            color: muted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────
// Luminous orbital seal & Golden-Horizon Annual Footprint Keepsake Card.
// ───────────────────────────────────────────────────────────────────────────

/// Glowing double-ring orbital emblem.
class LetterWaxSeal extends StatelessWidget {
  final double size;
  final String? label;
  final IconData? icon;
  final Color? color;
  final LetterAtmosphere? atmosphere;

  const LetterWaxSeal({
    super.key,
    this.size = 64,
    this.label,
    this.icon,
    this.color,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final p = LetterPalette.of(context);
    final tone = color ?? atmosphere?.highlightAccent ?? p.accent;
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _OrbitalEmblemPainter(
            ring: tone.withValues(alpha: .68),
            inner: tone.withValues(alpha: .34),
            fill: tone.withValues(alpha: .14),
            dot: atmosphere?.ink ?? tone,
          ),
          child: Center(
            child: icon != null
                ? Icon(icon, size: size * .38, color: tone)
                : label != null
                ? Text(
                    label!,
                    textScaler: TextScaler.noScaling,
                    style: letterDisplayStyle(
                      Theme.of(context).textTheme.titleMedium,
                      color: tone,
                      fontSize: size * .22,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      letterSpacing: 0.8,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _OrbitalEmblemPainter extends CustomPainter {
  final Color ring;
  final Color inner;
  final Color fill;
  final Color dot;

  const _OrbitalEmblemPainter({
    required this.ring,
    required this.inner,
    required this.fill,
    required this.dot,
  });

  @override
  bool shouldRepaint(_OrbitalEmblemPainter old) =>
      old.ring != ring ||
      old.inner != inner ||
      old.fill != fill ||
      old.dot != dot;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(colors: [fill, fill.withValues(alpha: 0.02)])
            .createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      c,
      r * .82,
      Paint()
        ..color = inner
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    // Tiny orbiting spark on top-right rim.
    final angle = -math.pi * 0.22;
    final spark = c + Offset(math.cos(angle) * r, math.sin(angle) * r);
    canvas.drawCircle(spark, 3.0, Paint()..color = dot.withValues(alpha: 0.9));
  }
}

/// Golden-horizon keepsake poster card inspired by NetEase's 2026
/// golden soul persona & 10-year timeline pages.
class YearFootprintCard extends StatelessWidget {
  final YearLetterSummary summary;
  final int year;
  final bool showTag;

  const YearFootprintCard({
    super.key,
    required this.summary,
    required this.year,
    this.showTag = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final atm = LetterAtmosphere.forClosing(cs);
    final stats = <({String label, String value})>[
      if (summary.completedTodos > 0)
        (label: '完成待办', value: '${summary.completedTodos}'),
      if (summary.focusSeconds > 0)
        (label: '专注时长', value: formatDurationChinese(summary.focusSeconds))
      else if (summary.focusSessions > 0)
        (label: '专注段数', value: '${summary.focusSessions}'),
      if (summary.habitMetDays > 0)
        (label: '习惯达标', value: '${summary.habitMetDays}天'),
      if (summary.countdownsPassed > 0)
        (label: '走过的重要日', value: '${summary.countdownsPassed}'),
      if (summary.journalDays > 0)
        (label: '写下日记', value: '${summary.journalDays}天'),
      if (summary.logDays > 0) (label: '时间日志', value: '${summary.logDays}天'),
      if (summary.challengeCompleted > 0)
        (label: '完成挑战', value: '${summary.challengeCompleted}'),
    ];
    final shown = stats.take(3).toList();
    final activeMonths = summary.monthlyActiveDays.where((c) => c > 0).length;
    final busiest = summary.busiestMonth;
    final spanText =
        summary.firstActiveDate != null && summary.lastActiveDate != null
        ? '${AppTimeFormats.format(summary.firstActiveDate!, 'M月d日')} — ${AppTimeFormats.format(summary.lastActiveDate!, 'M月d日')}'
        : null;

    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: atm.bgTop,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: atm.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: atm.shadow.withValues(alpha: 0.24),
              blurRadius: 24,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: LetterArt(
                  kind: LetterKind.seasons,
                  stamp: '$year',
                  atmosphere: atm,
                  fillParent: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$year 年度足迹',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: atm.highlightAccent,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (spanText != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: LetterGlassCapsule(
                            label: spanText,
                            atmosphere: atm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${summary.activeDays}',
                        style:
                            letterDisplayStyle(
                              theme.textTheme.displayMedium,
                              color: atm.highlightAccent,
                              fontSize: 54,
                              fontWeight: FontWeight.w900,
                              height: 0.98,
                              shadows: [
                                Shadow(
                                  color: atm.glowPrimary.withValues(
                                    alpha: 0.45,
                                  ),
                                  blurRadius: 18,
                                ),
                              ],
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '天留有足迹',
                          style: letterDisplayStyle(
                            theme.textTheme.titleMedium,
                            color: atm.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (showTag && summary.topTagName != null) ...[
                    const SizedBox(height: 10),
                    LetterRichText(
                      '这一年常伴你的标签是「${summary.topTagName}」',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: atm.mutedInk,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                      highlightColor: atm.highlightAccent,
                      glowOnDark: true,
                    ),
                  ],
                  if (shown.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    LetterHighlightStrip(
                      items: [
                        for (final s in shown) (label: s.label, value: s.value),
                      ],
                      accent: atm.highlightAccent,
                      onDark: true,
                      atmosphere: atm,
                    ),
                  ],
                  if (activeMonths >= 2 && busiest != null) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                      decoration: BoxDecoration(
                        color: atm.scrimColor.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: atm.hairline, width: 0.7),
                      ),
                      child: LetterMonthPulseChart(
                        counts: summary.monthlyActiveDays,
                        highlightMonth: busiest,
                        accent: atm.highlightAccent,
                        onDark: true,
                        atmosphere: atm,
                        height: 50,
                        caption:
                            '$busiest 月最为充实 · 共 ${summary.monthlyActiveDays[busiest - 1]} 天',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      LetterTravelerMark(atmosphere: atm, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LetterEpigraph(
                          text: '走过的每一个寻常日子\n都在悄悄把你照亮',
                          atmosphere: atm,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
