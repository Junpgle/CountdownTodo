import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/time_utils.dart';
import 'letter_art.dart';
import 'letter_atmosphere.dart';
import 'letter_chapter_visuals.dart';
import 'letter_evidence.dart';
import 'letter_typography.dart';
import 'letter_visuals.dart';
import 'year_letter.dart';

export 'letter_atmosphere.dart' show LetterPosterStyle;

/// Immersive NetEase-2026-inspired 3D turning story poster.
/// Front and back faces swap between distinct atmospheric chapter worlds
/// while preserving the exact perspective flip Transform contract.
class TurningLetter extends StatelessWidget {
  final LetterStory story;
  final Animation<double> animation;
  final int page;
  final int length;
  final int year;
  final String? personalLine;

  const TurningLetter({
    super.key,
    required this.story,
    required this.animation,
    required this.page,
    required this.length,
    required this.year,
    this.personalLine,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasEvidence = story.evidence != null;
    final frontAtm = LetterAtmosphere.forStory(
      cs,
      story.kind,
      reverse: false,
      hasEvidence: hasEvidence,
    );
    final backAtm = LetterAtmosphere.forStory(
      cs,
      story.kind,
      reverse: true,
      hasEvidence: hasEvidence,
    );

    Widget face(bool reverse) {
      final data = reverse ? story.back : story.front;
      final insight = story.evidence;
      final concealDate =
          !reverse &&
          const {
            LetterKind.habit,
            LetterKind.journal,
            LetterKind.course,
            LetterKind.recurring,
            LetterKind.focus,
            LetterKind.rhythm,
            LetterKind.milestone,
            LetterKind.peakDay,
            LetterKind.deepFocus,
            LetterKind.lateNight,
            LetterKind.seasons,
          }.contains(story.kind);
      final caption = insight != null
          ? '年度发现  ·  ${story.kind.label}'
          : concealDate
          ? story.kind.label
          : '${AppTimeFormats.dateCn(data.date)}  ·  ${story.kind.label}';
      final number = '$page / $length';

      if (!reverse) {
        return _PosterFront(
          year: year,
          caption: caption,
          number: number,
          title: data.title,
          body: data.body,
          kind: story.kind,
          atmosphere: frontAtm,
          animation: animation,
        );
      }
      return _PosterBack(
        year: year,
        caption: caption,
        number: number,
        title: data.title,
        body: data.body,
        kind: story.kind,
        atmosphere: backAtm,
        animation: animation,
        evidence: insight,
        highlights: story.highlights,
        visual: insight == null ? story.visual : null,
        extraLines: story.extraLines,
        personalLine: personalLine,
      );
    }

    final front = face(false);
    final back = face(true);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        final reverse = t >= .5;
        final side = reverse ? back : front;
        final shadowColor = (reverse ? backAtm : frontAtm).shadow;
        final sheenColor = (reverse ? backAtm : frontAtm).ink;
        if (t == 0 || t == 1) return side;
        final depth = math.sin(math.pi * t);
        final transform = Matrix4.identity()
          ..setEntry(3, 2, .0012)
          ..rotateX(-.06 * depth)
          ..rotateY(math.pi * (reverse ? t - 1 : t))
          ..scaleByDouble(1 - .07 * depth, 1 - .07 * depth, 1, 1);
        return Transform(
          alignment: Alignment.center,
          transform: transform,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: reverse ? Alignment.centerRight : Alignment.centerLeft,
                end: reverse ? Alignment.centerLeft : Alignment.centerRight,
                colors: [
                  shadowColor.withValues(alpha: depth * .28),
                  sheenColor.withValues(alpha: depth * .08),
                  shadowColor.withValues(alpha: depth * .08),
                ],
                stops: const [0, .55, 1],
              ),
            ),
            child: side,
          ),
        );
      },
    );
  }
}

class _PosterFront extends StatelessWidget {
  final int year;
  final String caption;
  final String number;
  final String title;
  final String body;
  final LetterKind kind;
  final LetterAtmosphere atmosphere;
  final Animation<double> animation;

  const _PosterFront({
    required this.year,
    required this.caption,
    required this.number,
    required this.title,
    required this.body,
    required this.kind,
    required this.atmosphere,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    final font = Theme.of(context).textTheme;
    final atm = atmosphere;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final compact = scale > 1.25;

    return RepaintBoundary(
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 310 : 396),
        decoration: BoxDecoration(
          color: atm.bgTop,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: atm.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: atm.shadow.withValues(
                alpha: atm.isDarkSurface ? .24 : .10,
              ),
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
                  kind: kind,
                  stamp: '$year',
                  evening: atm.isDarkSurface,
                  atmosphere: atm,
                  turn: animation,
                  fillParent: true,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                compact ? 18 : 22,
                24,
                compact ? 18 : 22,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: atm.highlightAccent,
                          boxShadow: atm.isDarkSurface
                              ? [
                                  BoxShadow(
                                    color: atm.highlightAccent.withValues(
                                      alpha: 0.65,
                                    ),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: font.labelSmall?.copyWith(
                            color: atm.mutedInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: .5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LetterGlassCapsule(
                        label: number,
                        atmosphere: atm,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 28 : 48),
                  Text(
                    '$year  ·  年度来信',
                    style: font.labelSmall?.copyWith(
                      color: atm.highlightAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LetterRichText(
                    title,
                    style: letterDisplayStyle(
                      font.headlineMedium,
                      color: atm.ink,
                      fontSize: compact ? 23 : (title.length >= 12 ? 25 : 29),
                      fontWeight: FontWeight.w800,
                      height: 1.28,
                    ),
                    highlightColor: atm.highlightAccent,
                    glowOnDark: atm.isDarkSurface,
                  ),
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 36,
                      height: 3.0,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: LinearGradient(
                          colors: [
                            atm.highlightAccent,
                            atm.secondaryAccent.withValues(alpha: 0.4),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  LetterRichText(
                    body,
                    style: font.bodyMedium?.copyWith(
                      color: atm.mutedInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.75,
                    ),
                    highlightColor: atm.highlightAccent,
                  ),
                  SizedBox(height: compact ? 24 : 36),
                  if (!compact) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: LetterTravelerMark(atmosphere: atm, size: 32),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Divider(height: 1, thickness: .7, color: atm.hairline),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        '后来呢？',
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.15),
                        style: letterDisplayStyle(
                          font.labelMedium,
                          color: atm.highlightAccent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'CountDownTodo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.15),
                          style: font.labelSmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            letterSpacing: .8,
                            color: atm.mutedInk.withValues(alpha: .78),
                          ),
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

class _PosterBack extends StatelessWidget {
  final int year;
  final String caption;
  final String number;
  final String title;
  final String body;
  final LetterKind kind;
  final LetterAtmosphere atmosphere;
  final Animation<double> animation;
  final LetterEvidence? evidence;
  final List<LetterHighlight> highlights;
  final LetterMiniVisual? visual;
  final List<String> extraLines;
  final String? personalLine;

  const _PosterBack({
    required this.year,
    required this.caption,
    required this.number,
    required this.title,
    required this.body,
    required this.kind,
    required this.atmosphere,
    required this.animation,
    this.evidence,
    this.highlights = const [],
    this.visual,
    this.extraLines = const [],
    this.personalLine,
  });

  @override
  Widget build(BuildContext context) {
    final font = Theme.of(context).textTheme;
    final atm = atmosphere;
    final hasNotes = extraLines.isNotEmpty || personalLine != null;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final compact = scale > 1.25;
    final showSeasonMosaic =
        kind == LetterKind.seasons && visual is LetterMonthPulse;

    return RepaintBoundary(
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 310 : 396),
        decoration: BoxDecoration(
          color: atm.bgTop,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: atm.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: atm.shadow.withValues(
                alpha: atm.isDarkSurface ? .26 : .12,
              ),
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
                  kind: kind,
                  stamp: '$year',
                  evening: atm.isDarkSurface,
                  atmosphere: atm,
                  turn: animation,
                  fillParent: true,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                compact ? 18 : 22,
                22,
                compact ? 18 : 22,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: font.labelSmall?.copyWith(
                            color: atm.highlightAccent,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LetterGlassCapsule(
                        label: number,
                        atmosphere: atm,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 18 : 26),
                  LetterRichText(
                    title,
                    style: letterDisplayStyle(
                      font.headlineMedium,
                      color: atm.ink,
                      fontSize: compact ? 21 : (title.length >= 10 ? 23.5 : 27),
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                    ),
                    highlightColor: atm.highlightAccent,
                    glowOnDark: atm.isDarkSurface,
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    LetterRichText(
                      body,
                      style: font.bodyMedium?.copyWith(
                        color: atm.mutedInk,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        height: 1.72,
                      ),
                      highlightColor: atm.highlightAccent,
                    ),
                  ],
                  if (evidence case final data?) ...[
                    const SizedBox(height: 20),
                    LetterComparison(
                      evidence: data,
                      onDark: atm.isDarkSurface,
                      atmosphere: atm,
                    ),
                  ],
                  if (showSeasonMosaic) ...[
                    const SizedBox(height: 18),
                    LetterSeasonMosaic(
                      monthlyCounts: (visual! as LetterMonthPulse).counts,
                      atmosphere: atm,
                    ),
                  ],
                  if (highlights.isNotEmpty && evidence == null) ...[
                    const SizedBox(height: 20),
                    LetterHighlightStrip(
                      items: highlights,
                      accent: atm.highlightAccent,
                      onDark: atm.isDarkSurface,
                      atmosphere: atm,
                    ),
                  ],
                  if (visual case final mini?) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                      decoration: BoxDecoration(
                        color: atm.isDarkSurface
                            ? atm.scrimColor.withValues(alpha: 0.34)
                            : atm.scrimColor.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: atm.isDarkSurface
                              ? atm.hairline
                              : atm.ink.withValues(alpha: 0.14),
                          width: 0.85,
                        ),
                      ),
                      child: LetterMiniVisualView(
                        visual: mini,
                        accent: atm.highlightAccent,
                        onDark: atm.isDarkSurface,
                        atmosphere: atm,
                      ),
                    ),
                  ],
                  if (hasNotes) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                      decoration: BoxDecoration(
                        color: atm.isDarkSurface
                            ? atm.ink.withValues(alpha: 0.08)
                            : atm.scrimColor.withValues(alpha: 0.48),
                        borderRadius: BorderRadius.circular(12),
                        border: Border(
                          left: BorderSide(
                            color: atm.highlightAccent,
                            width: 2.6,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in extraLines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: LetterRichText(
                                line,
                                style: font.bodySmall?.copyWith(
                                  color: atm.mutedInk,
                                  height: 1.58,
                                ),
                                highlightColor: atm.highlightAccent,
                              ),
                            ),
                          if (personalLine != null)
                            Padding(
                              padding: EdgeInsets.only(
                                top: extraLines.isEmpty ? 0 : 4,
                              ),
                              child: Text(
                                personalLine!,
                                style: font.bodyMedium?.copyWith(
                                  color: atm.ink,
                                  height: 1.65,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (!compact && !showSeasonMosaic) ...[
                        LetterTravelerMark(atmosphere: atm, size: 32),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: LetterEpigraph(
                          text: letterPoeticEpigraph(
                            kind,
                            hasEvidence: evidence != null,
                          ),
                          atmosphere: atm,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _PosterFooter(
                    label: 'CountDownTodo · $year',
                    color: atm.mutedInk,
                    dividerColor: atm.hairline,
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

/// Independent atmospheric share poster rendered strictly from [LetterQuote].
class PublicLetterCard extends StatelessWidget {
  final LetterQuote quote;
  final LetterPosterStyle style;

  const PublicLetterCard({
    super.key,
    required this.quote,
    this.style = LetterPosterStyle.paper,
  });

  @override
  Widget build(BuildContext context) {
    final font = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final atm = LetterAtmosphere.forPoster(cs, quote.kind, style);

    return RepaintBoundary(
      child: Container(
        constraints: const BoxConstraints(minHeight: 420),
        decoration: BoxDecoration(
          color: atm.bgTop,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: atm.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: atm.shadow.withValues(alpha: 0.22),
              blurRadius: 22,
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
                  kind: quote.kind,
                  stamp: '${quote.year}',
                  evening: atm.isDarkSurface,
                  atmosphere: atm,
                  fillParent: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 26, 26, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: style == LetterPosterStyle.paper
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      LetterGlassCapsule(
                        label: '${quote.year} · ${quote.kind.label}',
                        atmosphere: atm,
                      ),
                      const Spacer(),
                      Text(
                        '${quote.year}',
                        style:
                            letterDisplayStyle(
                              font.labelMedium,
                              color: atm.highlightAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.8,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 62),
                  if (style == LetterPosterStyle.tonal)
                    Container(
                      padding: const EdgeInsets.only(left: 16),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: atm.highlightAccent,
                            width: 3.0,
                          ),
                        ),
                      ),
                      child: LetterRichText(
                        quote.text,
                        style: letterDisplayStyle(
                          font.headlineSmall,
                          color: atm.ink,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1.48,
                        ),
                        highlightColor: atm.highlightAccent,
                        glowOnDark: true,
                      ),
                    )
                  else
                    LetterRichText(
                      quote.text,
                      textAlign: style == LetterPosterStyle.paper
                          ? TextAlign.center
                          : TextAlign.start,
                      style: letterDisplayStyle(
                        font.headlineSmall,
                        color: atm.ink,
                        fontSize: style == LetterPosterStyle.paper ? 24 : 26,
                        fontWeight: FontWeight.w800,
                        height: 1.52,
                      ),
                      highlightColor: atm.highlightAccent,
                      glowOnDark: true,
                    ),
                  const SizedBox(height: 26),
                  Align(
                    alignment: style == LetterPosterStyle.paper
                        ? Alignment.center
                        : Alignment.centerLeft,
                    child: Container(
                      width: 32,
                      height: 2.5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: atm.highlightAccent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 46),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      LetterTravelerMark(atmosphere: atm, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LetterEpigraph(
                          text: letterPoeticEpigraph(
                            quote.kind,
                            hasEvidence: false,
                          ),
                          atmosphere: atm,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _PosterFooter(
                    label: '后来呢？ · ${quote.year} 年终来信 · CountDownTodo',
                    color: atm.mutedInk,
                    dividerColor: atm.hairline,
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

class _PosterFooter extends StatelessWidget {
  final String label;
  final Color color;
  final Color dividerColor;

  const _PosterFooter({
    required this.label,
    required this.color,
    required this.dividerColor,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Divider(
          indent: 2,
          endIndent: 10,
          color: dividerColor,
          thickness: .6,
        ),
      ),
      Flexible(
        flex: 5,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: 1.15),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontStyle: FontStyle.italic,
              letterSpacing: .5,
              color: color,
            ),
          ),
        ),
      ),
      Expanded(
        child: Divider(
          indent: 10,
          endIndent: 2,
          color: dividerColor,
          thickness: .6,
        ),
      ),
    ],
  );
}
