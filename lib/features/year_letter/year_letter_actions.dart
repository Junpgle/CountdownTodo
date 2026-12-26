part of 'year_letter_screen.dart';

extension _LetterActions on _YearLetterScreenState {
  Iterable<LetterStory> _alternatives(LetterStory story) {
    final rest = _cards.where((c) => c != story).toList();
    return _letter!
        .available(rest, _hidden)
        .where(
          (c) =>
              c.id != story.id &&
              (c.evidence != null) == (story.evidence != null) &&
              (c.kind == LetterKind.next) == (story.kind == LetterKind.next),
        );
  }

  List<LetterStory> _groupChoices(Iterable<LetterStory> options) {
    // Surface one of each type before listing other records of the same kind.
    final first = <LetterKind, LetterStory>{};
    final others = <LetterStory>[];
    for (final c in options) {
      if (first.containsKey(c.kind)) {
        others.add(c);
      } else {
        first[c.kind] = c;
      }
    }
    return [...first.values, ...others];
  }

  Future<T?> _choose<T>(
    String title,
    List<T> items,
    String Function(T) label, {
    String? subtitle,
  }) => showAppModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppSheetDragHandle(),
            AppSheetHeader(
              icon: Icons.markunread_outlined,
              title: title,
              subtitle: subtitle,
            ),
            Flexible(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => ListTile(
                  title: Text(label(items[i])),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheet, items[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _replace(Iterable<LetterStory> choices) async {
    final finding = _cards[_index].evidence != null;
    final replacement = await _choose(
      finding ? '换个发现' : '换一件事',
      _groupChoices(choices),
      (c) => finding
          ? '${c.kind.label}\n${c.front.title}'
          : '${c.kind.label} · ${AppTimeFormats.monthDayCn(c.front.date)}\n${c.front.title}',
      subtitle: '只替换这次阅读中的一张，原始记录保持不变。',
    );
    if (!mounted || replacement == null) return;
    final old = _cards[_index];
    _notes.remove(old.id);
    _opened.remove(old.id);
    _cards[_index] = replacement;
    _go(_index);
  }

  Future<void> _hide(LetterStory story) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '隐藏这张明信片？',
      message: '只在本机的 ${_repository.year} 年来信中隐藏，原记录会保留。随时可以恢复。',
      confirmLabel: '隐藏',
    );
    if (!mounted || !confirmed) return;
    final hidden = {
      ..._hidden,
      story.id,
      ...story.related.where((id) => id.startsWith('todo:')),
    };
    try {
      await _repository.saveHidden(hidden);
      if (!mounted) return;
      _hidden = hidden;
      _opened.remove(story.id);
      _notes.remove(story.id);
      _cards.removeAt(_index);
      if (_cards.every((c) => c.kind == LetterKind.next)) {
        _cards = _letter!.select(hidden);
      }
      _go(_cards.isEmpty ? 0 : _index.clamp(0, _cards.length - 1));
    } catch (_) {
      if (mounted) AppSnackBars.show(context, '暂时无法保存隐藏设置');
    }
  }

  Future<void> _restore() async {
    if (!await AppDialogs.confirm(
          context,
          title: '恢复隐藏的片段？',
          message: '重新从这一年的所有记录中选择故事。',
          confirmLabel: '恢复',
        ) ||
        !mounted) {
      return;
    }
    try {
      await _repository.saveHidden({});
      if (!mounted) return;
      _hidden = {};
      _cards = _letter!.select(_hidden);
      _opened.clear();
      _notes.clear();
      _go(0);
    } catch (_) {
      if (mounted) AppSnackBars.show(context, '暂时无法恢复，请稍后再试');
    }
  }

  Future<void> _addCountdown() async {
    final account = _repository.username;
    _change(() => _busy = true);
    try {
      final list = await StorageService.getCountdowns(account);
      if (!mounted) return;
      var added = false;
      await showCountdownEditorDialog(
        context: context,
        username: account,
        countdowns: list,
        initialDate: DateTime(_repository.year + 1),
        onDataChanged: () => added = true,
      );
      if (added && mounted) {
        widget.onCountdownAdded?.call();
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) AppSnackBars.show(context, '暂时无法打开重要日');
    } finally {
      if (mounted) _change(() => _busy = false);
    }
  }

  List<Widget> _privateActions(LetterStory story, LetterAtmosphere atm) {
    final task = story.challenge;
    return [
      if (story.evidence case final evidence?)
        LetterTonalActionPill(
          accent: atm.highlightAccent,
          atmosphere: atm,
          icon: Icons.manage_search_rounded,
          label: '怎么看出来的？',
          onPressed: _busy ? null : () => showLetterEvidence(context, evidence),
        ),
      if (story.kind == LetterKind.journal)
        LetterTonalActionPill(
          accent: atm.highlightAccent,
          atmosphere: atm,
          icon: Icons.lock_outline,
          label: '选择一句日记',
          onPressed: _busy ? null : () => _journal(story),
        ),
      if (story.courseTags.isNotEmpty)
        LetterTonalActionPill(
          accent: atm.highlightAccent,
          atmosphere: atm,
          icon: Icons.sell_outlined,
          label: '选择课后专注标签',
          onPressed: _busy
              ? null
              : () async {
                  final tag = await _choose(
                    '选择这门课的专注标签',
                    story.courseTags.keys.toList(),
                    (name) => name,
                    subtitle: '仅列出本年课表中这门课最后一个排课日之后仍有记录的标签。',
                  );
                  if (!mounted || tag == null) return;
                  _change(
                    () => _notes[story.id] =
                        '在这门课本年的最后一个排课日之后，还有 ${story.courseTags[tag]} 天留下了「$tag」的专注记录。',
                  );
                },
        ),
      if (task != null &&
          (task.feeling.isNotEmpty || task.imageBase64?.isNotEmpty == true))
        LetterTonalActionPill(
          accent: atm.highlightAccent,
          atmosphere: atm,
          icon: Icons.photo_outlined,
          label: '查看当时的感受与照片',
          onPressed: _busy
              ? null
              : () {
                  Image? image;
                  try {
                    if (task.imageBase64?.isNotEmpty == true) {
                      image = Image.memory(
                        base64Decode(task.imageBase64!),
                        cacheWidth: 960,
                        errorBuilder: (_, _, _) => const Text('图片暂时无法显示'),
                      );
                    }
                  } on FormatException {
                    image = null;
                  }
                  showAppDialog<void>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: const Text('只给自己看'),
                      content: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ?image,
                            if (task.feeling.isNotEmpty) Text(task.feeling),
                          ],
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('收起'),
                        ),
                      ],
                    ),
                  );
                },
        ),
      if (_notes.containsKey(story.id))
        LetterTonalActionPill(
          accent: atm.mutedInk,
          atmosphere: atm,
          icon: Icons.close_rounded,
          label: '收起补充内容',
          onPressed: () => _change(() => _notes.remove(story.id)),
        ),
    ];
  }

  static final _sentenceBreak = RegExp(r'(?<=[。！？!?])|[\r\n]+');
  Future<void> _journal(LetterStory story) async {
    final allow = await AppDialogs.confirm(
      context,
      title: '打开一篇私密日记？',
      message: '选择日期后，才会在本机读取该篇正文。选中的句子只在这次阅读中显示，不会加入分享卡。',
      confirmLabel: '选择日记',
    );
    if (!allow || !mounted) return;
    final moment = await _choose(
      '选择一篇日记',
      _letter!.journal,
      (m) => AppTimeFormats.fullDateTime(m.date),
    );
    if (!mounted || moment == null) return;
    try {
      final text = await _repository.readJournalMoment(moment);
      if (!mounted) return;
      final lines = (text ?? '')
          .split(_sentenceBreak)
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (lines.isEmpty) {
        AppSnackBars.show(context, '这篇日记没有可选文字');
        return;
      }
      final line = await _choose(
        '留下一句话',
        lines,
        (s) => s,
        subtitle: '仅在当前来信中显示',
      );
      if (!mounted || line == null) return;
      _change(
        () =>
            _notes[story.id] = '${AppTimeFormats.dateCn(moment.date)}\n「$line」',
      );
    } catch (_) {
      if (mounted) AppSnackBars.show(context, '这篇日记暂时无法打开');
    }
  }
}
