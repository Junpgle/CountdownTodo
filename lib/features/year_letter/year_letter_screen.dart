import 'dart:convert';

import 'package:flutter/material.dart';

import '../../storage_service.dart';
import '../../utils/app_dialogs.dart';
import '../../utils/page_transitions.dart';
import '../../utils/time_utils.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/app_sheet_widgets.dart';
import '../../widgets/app_state_views.dart';
import '../../widgets/countdown_section_widget.dart';
import 'letter_atmosphere.dart';
import 'letter_card.dart';
import 'letter_evidence.dart';
import 'letter_share.dart';
import 'letter_typography.dart';
import 'letter_visuals.dart';
import 'year_letter.dart';
import 'year_letter_repository.dart';

part 'year_letter_actions.dart';

class YearLetterScreen extends StatefulWidget {
  final YearLetterRepository repository;
  final VoidCallback? onCountdownAdded;

  const YearLetterScreen({
    super.key,
    required this.repository,
    this.onCountdownAdded,
  });

  @override
  State<YearLetterScreen> createState() => _YearLetterScreenState();
}

class _YearLetterScreenState extends State<YearLetterScreen>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );
  late final _motion = CurvedAnimation(
    parent: _turn,
    curve: Curves.easeInOutCubic,
  );
  final _scroll = ScrollController();
  YearLetter? _letter;
  List<LetterStory> _cards = [];
  final _opened = <String>{};
  final _notes = <String, String>{};
  Set<String> _hidden = {};
  int _index = 0;
  int _generation = 0;
  bool _failed = false;
  bool _busy = false;

  YearLetterRepository get _repository => widget.repository;
  bool get _ending => _index >= _cards.length;
  bool get _animated =>
      PageTransitions.animationsEnabled &&
      !MediaQuery.disableAnimationsOf(context);
  List<LetterQuote> get _quotes => [
    for (final c in _cards)
      if (c.quote != null && _opened.contains(c.id))
        LetterQuote(_repository.year, c.kind, c.quote!),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(YearLetterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository.username != _repository.username ||
        oldWidget.repository.year != _repository.year) {
      _load();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    _turn.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_generation;
    _busy = false;
    _letter = null;
    _failed = false;
    _hidden = {};
    _cards = [];
    _index = 0;
    _notes.clear();
    _opened.clear();
    _turn.value = 0;
    try {
      final (letter, hidden) = await (
        _repository.load(),
        _repository.hidden(),
      ).wait;
      if (!mounted || request != _generation) return;
      setState(() {
        _letter = letter;
        _hidden = hidden;
        _cards = letter.select(hidden);
      });
    } catch (_) {
      if (mounted && request == _generation) setState(() => _failed = true);
    }
  }

  void _change(VoidCallback action) => setState(action);

  void _go(int index) {
    if (_turn.isAnimating || _busy) return;
    setState(() {
      _index = index;
      _turn.value = !_ending && _opened.contains(_cards[index].id) ? 1 : 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _handleSwipe(DragEndDetails details) {
    if (_turn.isAnimating || _busy || _cards.isEmpty || _ending) return;
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -320 && _index < _cards.length - 1) {
      _go(_index + 1);
    } else if (velocity > 320 && _index > 0) {
      _go(_index - 1);
    }
  }

  Future<void> _flip(bool reveal) async {
    if (_turn.isAnimating || _busy) return;
    final card = _cards[_index];
    final request = _generation;
    final target = reveal ? 1.0 : 0.0;
    setState(() => _busy = true);
    if (_animated) {
      try {
        await _turn.animateTo(target).orCancel;
      } on TickerCanceled {
        return;
      }
    } else {
      _turn.value = target;
    }
    if (!mounted || request != _generation) return;
    setState(() {
      if (reveal) _opened.add(card.id);
      _busy = false;
    });
  }

  LetterAtmosphere? _activeAtmosphere(ColorScheme cs) {
    if (_failed || _letter == null || _cards.isEmpty) return null;
    if (_ending) return LetterAtmosphere.forClosing(cs);
    final story = _cards[_index];
    return LetterAtmosphere.forStory(
      cs,
      story.kind,
      reverse: _turn.value >= 0.5,
      hasEvidence: story.evidence != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final year = _repository.year;
    final activeKind = (_cards.isNotEmpty && !_ending)
        ? _cards[_index].kind
        : null;
    final accent = letterAccentColor(cs, activeKind);
    final atm = _activeAtmosphere(cs);
    final fillCenter = _failed || _letter == null || _cards.isEmpty;

    final body = switch ((_failed, _letter)) {
      (true, _) => AppEmptyState(
        title: '暂时无法整理来信',
        message: '请稍后再试。',
        actionLabel: '重新读取',
        onAction: () {
          setState(() {});
          _load();
        },
      ),
      (_, null) => const AppLoadingView(message: '正在整理这一年的片段…'),
      (_, final letter?) =>
        _cards.isEmpty
            ? AppEmptyState(
                icon: Icons.mark_email_read_outlined,
                title: _hidden.isEmpty ? '$year 年还没有可回顾的片段' : '这封信里的片段已隐藏',
                message: _hidden.isEmpty ? '有了这一年的记录，再来看看吧。' : '仅影响来信，原记录没有变动。',
                actionLabel: _hidden.isEmpty ? '返回' : '恢复隐藏的片段',
                onAction: _hidden.isEmpty
                    ? () => Navigator.pop(context)
                    : _restore,
              )
            : _ending
            ? _closing(letter, atm!)
            : _reading(letter, atm!),
    };
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
        child: body,
      ),
    );
    final subtitle = _letter?.isCurrent == true
        ? '截至 ${AppTimeFormats.dateCn(_letter!.asOf)}'
        : null;

    return Scaffold(
      backgroundColor: atm?.bgTop ?? cs.surfaceContainerLow,
      body: LetterBackdrop(
        accent: accent,
        atmosphere: atm,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Row(
                  children: [
                    LetterCircleIconButton(
                      tooltip: '返回',
                      icon: Icons.arrow_back_rounded,
                      atmosphere: atm,
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$year 年终来信',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: letterDisplayStyle(
                              theme.textTheme.titleMedium,
                              color: atm?.ink ?? cs.onSurface,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              letterSpacing: 0.4,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 1.5),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: atm?.mutedInk ?? cs.onSurfaceVariant,
                                fontSize: 10.5,
                                letterSpacing: .3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_hidden.isNotEmpty && _cards.isNotEmpty)
                      LetterCircleIconButton(
                        tooltip: '恢复隐藏的片段',
                        icon: Icons.visibility_outlined,
                        atmosphere: atm,
                        onPressed: _busy ? null : _restore,
                      )
                    else
                      const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    if (fillCenter)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: content),
                      )
                    else
                      SliverToBoxAdapter(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: content,
                        ),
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

  Widget _reading(YearLetter letter, LetterAtmosphere atm) {
    final story = _cards[_index];
    final back = _turn.value == 1;
    final choices = _alternatives(story);
    final done = _index + 1 == _cards.length;
    final canLookBack = _index > 0 || back;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
          child: LetterStoryProgressRail(
            cards: _cards,
            currentIndex: _index,
            opened: _opened,
            atmosphere: atm,
            onSelect: _go,
          ),
        ),
        Semantics(
          liveRegion: true,
          child: GestureDetector(
            excludeFromSemantics: true,
            onTap: _busy ? null : () => _flip(!back),
            onHorizontalDragEnd: _handleSwipe,
            child: AppEntrance(
              key: ValueKey(story.id),
              card: false,
              child: TurningLetter(
                story: story,
                animation: _motion,
                year: letter.year,
                page: _index + 1,
                length: _cards.length,
                personalLine: _notes[story.id],
              ),
            ),
          ),
        ),
        if (back) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: _privateActions(story, atm),
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            SizedBox(
              width: 46,
              child: canLookBack
                  ? LetterCircleIconButton(
                      tooltip: back ? '翻回正面' : '上一张',
                      icon: back
                          ? Icons.flip_rounded
                          : Icons.arrow_back_rounded,
                      atmosphere: atm,
                      onPressed: _busy
                          ? null
                          : () => back ? _flip(false) : _go(_index - 1),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LetterPrimaryButton(
                atmosphere: atm,
                onPressed: _busy
                    ? null
                    : () => back ? _go(_index + 1) : _flip(true),
                icon: back
                    ? Icons.arrow_forward_rounded
                    : Icons.auto_stories_rounded,
                label: back
                    ? (done ? '读完了' : '下一张')
                    : story.evidence != null
                    ? '揭晓规律'
                    : switch (story.kind) {
                        LetterKind.countdown =>
                          '翻到${AppTimeFormats.format(story.back.date, "M月d日")}',
                        LetterKind.next => '翻到明年',
                        LetterKind.rhythm => '揭开标签',
                        _ => '后来呢？',
                      },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 46,
              child: back
                  ? null
                  : Center(
                      child: LetterQuietButton(
                        atmosphere: atm,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        onPressed: _busy
                            ? null
                            : () {
                                _opened.remove(story.id);
                                _notes.remove(story.id);
                                _go(_index + 1);
                              },
                        label: '跳过',
                      ),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          children: [
            if (choices.isNotEmpty)
              LetterQuietButton(
                atmosphere: atm,
                onPressed: _busy ? null : () => _replace(choices),
                icon: Icons.swap_horiz_rounded,
                label: story.evidence != null ? '换个发现' : '换一件',
              ),
            LetterQuietButton(
              atmosphere: atm,
              onPressed: _busy ? null : () => _hide(story),
              icon: Icons.visibility_off_outlined,
              label: '隐藏这张',
            ),
          ],
        ),
      ],
    );
  }

  Widget _closing(YearLetter letter, LetterAtmosphere atm) {
    final theme = Theme.of(context);
    final quotes = _quotes;
    final discoveries = [
      for (final (i, card) in _cards.indexed)
        if (card.evidence != null && _opened.contains(card.id)) (i, card),
    ];
    final memories = [
      for (final (i, card) in _cards.indexed)
        if (card.evidence == null && _opened.contains(card.id)) (i, card),
    ];
    final invite =
        letter.canAddCountdown &&
        _cards.any(
          (c) => c.kind == LetterKind.countdown && _opened.contains(c.id),
        );
    return AppEntrance(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: LetterWaxSeal(
              size: 74,
              label: '${letter.year}',
              color: atm.highlightAccent,
              atmosphere: atm,
            ),
          ),
          const SizedBox(height: 18),
          LetterRichText(
            invite ? '明年，有哪一天让你想从今天开始倒数？' : '${letter.year} 年的来信\n就读到这里。',
            textAlign: TextAlign.center,
            style: letterDisplayStyle(
              theme.textTheme.headlineSmall,
              color: atm.ink,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.38,
            ),
            highlightColor: atm.highlightAccent,
            glowOnDark: true,
          ),
          if (!letter.summary.isEmpty) ...[
            const SizedBox(height: 22),
            YearFootprintCard(
              summary: letter.summary,
              year: letter.year,
              showTag:
                  _hidden.isEmpty &&
                  _cards.every((c) => _opened.contains(c.id)),
            ),
          ],
          if (discoveries.isNotEmpty) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              decoration: BoxDecoration(
                color: atm.scrimColor.withValues(alpha: 0.34),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: atm.hairline, width: 0.8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '这一年，你发现的规律',
                    style: letterDisplayStyle(
                      theme.textTheme.titleMedium,
                      color: atm.highlightAccent,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      letterSpacing: .4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final (pos, entry) in discoveries.indexed) ...[
                    if (pos > 0)
                      Divider(height: 1, thickness: .6, color: atm.hairline),
                    Material(
                      color: Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 2,
                        ),
                        title: Text(
                          entry.$2.back.title.replaceAll('\n', ''),
                          style: letterDisplayStyle(
                            theme.textTheme.bodyLarge,
                            color: atm.ink,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                        subtitle: Text(
                          entry.$2.kind.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: atm.mutedInk,
                            letterSpacing: .4,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: atm.highlightAccent.withValues(alpha: .85),
                        ),
                        onTap: () => _go(entry.$1),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (memories.length >= 2) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                '已翻开的记忆',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: atm.mutedInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, card) in memories)
                  LetterTonalActionPill(
                    icon: letterKindIcon(card.kind),
                    label: card.kind.label,
                    accent: atm.highlightAccent,
                    atmosphere: atm,
                    onPressed: () => _go(i),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          if (quotes.isNotEmpty) ...[
            LetterPrimaryButton(
              atmosphere: atm,
              onPressed: () => Navigator.push(
                context,
                PageTransitions.material(
                  builder: (_) => LetterShareScreen(quotes: quotes),
                ),
              ),
              icon: Icons.ios_share_rounded,
              label: '预览分享卡',
            ),
            const SizedBox(height: 10),
          ],
          if (invite) ...[
            LetterSecondaryButton(
              atmosphere: atm,
              onPressed: _busy ? null : _addCountdown,
              icon: Icons.event_outlined,
              label: '写下一个日子',
            ),
            const SizedBox(height: 10),
          ],
          LetterSecondaryButton(
            atmosphere: atm,
            onPressed: () => Navigator.pop(context, true),
            icon: Icons.insights_rounded,
            label: '看全年数据',
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              LetterQuietButton(
                atmosphere: atm,
                onPressed: () => _go(_cards.length - 1),
                label: '上一张',
              ),
              LetterQuietButton(
                atmosphere: atm,
                onPressed: () {
                  _opened.clear();
                  _notes.clear();
                  _go(0);
                },
                label: '再看一次',
              ),
              LetterQuietButton(
                atmosphere: atm,
                onPressed: () => Navigator.pop(context),
                label: '收起这封信',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
