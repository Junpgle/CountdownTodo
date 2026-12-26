import 'package:flutter/material.dart';

import '../../utils/page_transitions.dart';
import 'letter_art.dart';
import 'letter_atmosphere.dart';
import 'letter_typography.dart';
import 'letter_visuals.dart';
import 'year_letter.dart';
import 'year_letter_repository.dart';
import 'year_letter_screen.dart';

/// Atmospheric NetEase-2026-inspired mini-cover entry card on Home & Reports.
class YearLetterEntry extends StatefulWidget {
  final String username;
  final int? reportYear;
  final int revision;
  final ValueChanged<int>? onAnnualReport;
  final VoidCallback? onCountdownAdded;
  @visibleForTesting
  final DateTime? debugNow;
  const YearLetterEntry({
    super.key,
    required this.username,
    this.reportYear,
    this.revision = 0,
    this.onAnnualReport,
    this.onCountdownAdded,
    this.debugNow,
  });
  @override
  State<YearLetterEntry> createState() => _YearLetterEntryState();
}

class _YearLetterEntryState extends State<YearLetterEntry> {
  String? _hint;
  int? _year;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(YearLetterEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.username != widget.username ||
        oldWidget.reportYear != widget.reportYear ||
        oldWidget.debugNow != widget.debugNow) {
      _refresh();
    } else if (oldWidget.revision != widget.revision) {
      _refresh(keepHint: true);
    }
  }

  void _refresh({bool keepHint = false}) {
    final now = (widget.debugNow ?? DateTime.now()).toLocal();
    final year = widget.reportYear ?? YearLetterRepository.season(now);
    final id = ++_loadId;
    if (!keepHint || year != _year) _hint = null;
    _year = year;
    if (year == null || year > now.year) return;
    if (widget.reportYear != null) {
      _hint = '翻开这一年，看看那些事后来怎么样了。';
      return;
    }
    _probe(YearLetterRepository(widget.username, year), now, id);
  }

  Future<void> _probe(YearLetterRepository repo, DateTime now, int id) async {
    try {
      final hint = await repo.invitation(now);
      if (mounted && id == _loadId) setState(() => _hint = hint);
    } catch (_) {
      // Nonessential on Home. Reports still provides manual access.
    }
  }

  Future<void> _open() async {
    final year = _year!;
    final account = widget.username;
    final report = await Navigator.push<bool>(
      context,
      PageTransitions.material(
        builder: (_) => YearLetterScreen(
          repository: YearLetterRepository(account, year),
          onCountdownAdded: widget.onCountdownAdded,
        ),
      ),
    );
    if (!mounted || account != widget.username) return;
    setState(() => _refresh(keepHint: true));
    if (report == true) widget.onAnnualReport?.call(year);
  }

  @override
  Widget build(BuildContext context) {
    if (_hint == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final atm = LetterAtmosphere.fromMood(
      theme.colorScheme,
      LetterSceneMood.nebula,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: RepaintBoundary(
        child: Container(
          decoration: BoxDecoration(
            color: atm.bgTop,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: atm.cardBorder, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: atm.shadow.withValues(alpha: 0.20),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _open,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LetterArt(
                        kind: LetterKind.seasons,
                        stamp: '$_year',
                        evening: true,
                        atmosphere: atm,
                        fillParent: true,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 16, 18),
                    child: Row(
                      children: [
                        LetterWaxSeal(
                          size: 48,
                          icon: Icons.auto_awesome_rounded,
                          color: atm.highlightAccent,
                          atmosphere: atm,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LetterGlassCapsule(
                                label: '$_year 年终来信',
                                atmosphere: atm,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '后来呢？',
                                style: letterDisplayStyle(
                                  theme.textTheme.titleLarge,
                                  color: atm.ink,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  height: 1.18,
                                  shadows: [
                                    Shadow(
                                      color: atm.highlightAccent.withValues(
                                        alpha: 0.35,
                                      ),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _hint!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: atm.mutedInk,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: atm.pillFill,
                            border: Border.all(
                              color: atm.pillBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 19,
                            color: atm.ink,
                          ),
                        ),
                      ],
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
