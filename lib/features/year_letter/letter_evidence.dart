import 'package:flutter/material.dart';

import '../../utils/app_dialogs.dart';
import '../../utils/page_transitions.dart';
import '../../utils/time_utils.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/app_sheet_widgets.dart';
import 'letter_atmosphere.dart';
import 'letter_typography.dart';
import 'letter_visuals.dart';
import 'year_letter.dart';

/// Private side of a discovery styled as a cosmic nebula split comparison
/// (inspired by NetEase 2026 "星河闪烁" genre breakdown).
/// The share card accepts only a LetterQuote.
class LetterComparison extends StatelessWidget {
  final LetterEvidence evidence;
  final bool onDark;
  final LetterAtmosphere? atmosphere;

  const LetterComparison({
    super.key,
    required this.evidence,
    this.onDark = false,
    this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = LetterPalette.of(context);
    final atm = atmosphere;
    final dark = atm?.isDarkSurface ?? onDark;
    final primaryInk = atm?.ink ?? (onDark ? p.nightInk : p.ink);
    final muted = atm?.mutedInk ?? (onDark ? p.nightMutedInk : p.mutedInk);
    final line = atm?.hairline ?? (onDark ? p.nightHairline : p.hairline);
    final primaryBar =
        atm?.highlightAccent ?? (onDark ? p.nightAccent : p.accent);
    final secondaryBar =
        atm?.secondaryAccent ??
        (onDark
            ? p.nightInk.withValues(alpha: .42)
            : p.ink.withValues(alpha: .30));
    final panelBg = atm != null
        ? (dark
              ? atm.scrimColor.withValues(alpha: 0.34)
              : atm.scrimColor.withValues(alpha: 0.52))
        : (dark
              ? p.nightInk.withValues(alpha: 0.06)
              : p.ink.withValues(alpha: 0.03));

    final second = evidence.second;
    final badgeText = second != null
        ? '相差 ${evidence.differenceLabel}'
        : '共 ${evidence.first.total} 天';
    final previewStates = evidence.first.dates.length <= 24
        ? [
            for (final d in evidence.first.dates)
              evidence.first.matches.contains(d),
          ]
        : [
            for (final d in evidence.first.dates.sublist(
              evidence.first.dates.length - 24,
            ))
              evidence.first.matches.contains(d),
          ];

    Widget sampleBar(LetterSample sample, Color color, {required bool lead}) {
      Widget bar(double value) => LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth * value.clamp(0.0, 1.0);
          return Container(
            height: 6,
            decoration: BoxDecoration(
              color: line.withValues(alpha: dark ? 0.24 : 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.centerLeft,
            child: Container(
              width: w,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: lead ? 0.72 : 0.45),
                    color,
                  ],
                ),
                boxShadow: lead && dark
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.46),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
          );
        },
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      sample.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: primaryInk,
                      ),
                    ),
                    Text(
                      '${sample.hits} / ${sample.total} 天',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                sample.percent,
                style: letterDisplayStyle(
                  theme.textTheme.titleLarge,
                  color: lead ? primaryBar : primaryInk,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  shadows: lead && dark
                      ? [
                          Shadow(
                            color: primaryBar.withValues(alpha: 0.42),
                            blurRadius: 12,
                          ),
                        ]
                      : null,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: PageTransitions.animationsEnabled
                ? AppAnimatedBar(value: sample.rate, builder: bar)
                : bar(sample.rate),
          ),
        ],
      );
    }

    Widget splitColumn(LetterSample sample, Color color, {required bool lead}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            sample.percent,
            style: letterDisplayStyle(
              theme.textTheme.headlineMedium,
              color: lead ? primaryBar : primaryInk,
              fontSize: 32,
              fontWeight: FontWeight.w900,
              height: 1.0,
              shadows: lead && dark
                  ? [
                      Shadow(
                        color: primaryBar.withValues(alpha: 0.42),
                        blurRadius: 14,
                      ),
                    ]
                  : null,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 6),
          Text(
            sample.label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: primaryInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${sample.hits} / ${sample.total} 天',
            style: theme.textTheme.labelSmall?.copyWith(
              color: muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    }

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: panelBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: atm?.cardBorder ?? line, width: 0.9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    evidence.measure,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: muted,
                      fontWeight: FontWeight.w600,
                      letterSpacing: .2,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: primaryBar.withValues(alpha: dark ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: primaryBar.withValues(alpha: dark ? 0.38 : 0.24),
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      badgeText,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: primaryBar,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final useSplit =
                    second != null &&
                    constraints.maxWidth >= 340 &&
                    MediaQuery.textScalerOf(context).scale(1) <= 1.15;
                if (useSplit) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: splitColumn(
                            evidence.first,
                            primaryBar,
                            lead: true,
                          ),
                        ),
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                line.withValues(alpha: 0.0),
                                primaryBar.withValues(alpha: 0.55),
                                line.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: splitColumn(second, secondaryBar, lead: false),
                        ),
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    sampleBar(evidence.first, primaryBar, lead: true),
                    if (second != null) ...[
                      const SizedBox(height: 14),
                      sampleBar(second, secondaryBar, lead: false),
                    ],
                  ],
                );
              },
            ),
            if (previewStates.isNotEmpty) ...[
              const SizedBox(height: 16),
              Divider(height: 1, thickness: 0.6, color: line),
              const SizedBox(height: 10),
              Text(
                '${evidence.first.label} · 最近 ${previewStates.length} 次，实心为符合',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 7),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5.5,
                  children: [
                    for (final hit in previewStates)
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hit ? primaryBar : null,
                          boxShadow: hit && dark
                              ? [
                                  BoxShadow(
                                    color: primaryBar.withValues(alpha: 0.45),
                                    blurRadius: 5,
                                  ),
                                ]
                              : null,
                          border: Border.all(
                            color: hit ? primaryBar : line,
                            width: 1.0,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showLetterEvidence(
  BuildContext context,
  LetterEvidence evidence,
) => showAppModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .82,
      child: _SampleSheet(evidence),
    ),
  ),
);

class _SampleSheet extends StatefulWidget {
  final LetterEvidence evidence;
  const _SampleSheet(this.evidence);
  @override
  State<_SampleSheet> createState() => _SampleSheetState();
}

class _SampleSheetState extends State<_SampleSheet> {
  bool _second = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.evidence;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sample = _second ? data.second! : data.first;
    final color = _second ? cs.tertiary : cs.primary;
    final onColor = _second ? cs.onTertiary : cs.onPrimary;
    final months = <int, List<DateTime>>{};
    for (final d in sample.dates) {
      (months[d.month] ??= []).add(d);
    }
    final groups = months.entries.toList();
    return Column(
      children: [
        const AppSheetDragHandle(),
        AppSheetHeader(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
          icon: Icons.manage_search_rounded,
          title: '怎么看出来的？',
          trailing: IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: .45),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    data.method,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.65,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '只描述已记录的日子，不能据此判断原因。',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        data.measure,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (data.second case final other?) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: Text(data.first.label),
                              selected: !_second,
                              onSelected: (_) =>
                                  setState(() => _second = false),
                            ),
                            ChoiceChip(
                              label: Text(other.label),
                              selected: _second,
                              onSelected: (_) => setState(() => _second = true),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        '共 ${sample.total} 天，实心标出符合条件的 ${sample.hits} 天。',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        children: [
                          _legendDot(context, color, '符合', filled: true),
                          _legendDot(
                            context,
                            cs.outlineVariant,
                            '不符合',
                            filled: false,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                sliver: SliverList.builder(
                  itemCount: groups.length,
                  itemBuilder: (context, i) {
                    final month = groups[i];
                    final hits = month.value
                        .where(sample.matches.contains)
                        .length;
                    return RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${month.key} 月',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: .1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$hits / ${month.value.length}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: color,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final day in month.value)
                                  Semantics(
                                    label:
                                        '${AppTimeFormats.monthDayCn(day)}，${sample.matches.contains(day) ? "符合" : "不符合"}',
                                    excludeSemantics: true,
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minWidth: 34,
                                        minHeight: 34,
                                      ),
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(
                                          color: sample.matches.contains(day)
                                              ? color
                                              : cs.outlineVariant,
                                        ),
                                        color: sample.matches.contains(day)
                                            ? color
                                            : cs.surface,
                                      ),
                                      child: Text(
                                        '${day.day}',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color:
                                                  sample.matches.contains(day)
                                                  ? onColor
                                                  : cs.onSurfaceVariant,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _legendDot(
    BuildContext context,
    Color color,
    String label, {
    required bool filled,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          color: filled ? color : Theme.of(context).colorScheme.surface,
          border: Border.all(color: color),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}
