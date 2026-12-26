import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../services/browser_file_service.dart';
import '../../utils/app_dialogs.dart';
import '../../utils/time_utils.dart';
import '../../widgets/app_state_views.dart';
import 'letter_atmosphere.dart';
import 'letter_card.dart';
import 'letter_typography.dart';
import 'letter_visuals.dart';
import 'year_letter.dart';

class LetterShareScreen extends StatefulWidget {
  final List<LetterQuote> quotes;
  const LetterShareScreen({super.key, required this.quotes});
  @override
  State<LetterShareScreen> createState() => _LetterShareScreenState();
}

class _LetterShareScreenState extends State<LetterShareScreen> {
  final _boundary = GlobalKey();
  int _index = 0;
  LetterPosterStyle _style = LetterPosterStyle.paper;
  bool _busy = false;

  Future<void> _export({required bool share}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final target =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await target.toImage(
        pixelRatio: (1200 / target.size.width).clamp(1, 4).toDouble(),
      );
      final ByteData? bytes;
      try {
        bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted || bytes == null) return;
      final data = bytes.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      final name =
          'CountDownTodo_${widget.quotes[_index].year}_${AppTimeFormats.fileTimestamp(DateTime.now())}.png';
      if (share) {
        await BrowserFileService.shareBytesFile(
          data,
          name,
          mimeType: 'image/png',
          text: '后来呢？ · CountDownTodo 年终来信',
        );
      } else {
        final path = await BrowserFileService.saveBytesFile(
          data,
          name,
          mimeType: 'image/png',
        );
        if (mounted) {
          AppSnackBars.show(context, kIsWeb ? '已开始下载' : '图片已保存至 $path');
        }
      }
    } catch (_) {
      if (mounted) {
        AppSnackBars.show(context, share ? '分享失败，可尝试保存图片' : '保存图片失败，请稍后再试');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final current = widget.quotes[_index];
    final atm = LetterAtmosphere.forPoster(cs, current.kind, _style);

    return Scaffold(
      backgroundColor: atm.bgTop,
      body: LetterBackdrop(
        accent: atm.highlightAccent,
        atmosphere: atm,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: Row(
                  children: [
                    LetterCircleIconButton(
                      tooltip: '返回',
                      icon: Icons.arrow_back_rounded,
                      atmosphere: atm,
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        '分享预览',
                        textAlign: TextAlign.center,
                        style: letterDisplayStyle(
                          theme.textTheme.titleMedium,
                          color: atm.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RepaintBoundary(
                            key: _boundary,
                            child: PublicLetterCard(
                              quote: current,
                              style: _style,
                            ),
                          ),
                          const SizedBox(height: 18),
                          // Poster style switcher using custom swatches (never ChoiceChip).
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final option in LetterPosterStyle.values)
                                _StyleSwatch(
                                  style: option,
                                  selected: option == _style,
                                  atmosphere: atm,
                                  swatchAtm: LetterAtmosphere.forPoster(
                                    cs,
                                    current.kind,
                                    option,
                                  ),
                                  onTap: _busy
                                      ? null
                                      : () => setState(() => _style = option),
                                ),
                            ],
                          ),
                          if (widget.quotes.length > 1) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                for (int i = 0; i < widget.quotes.length; i++)
                                  ChoiceChip(
                                    label: Text(widget.quotes[i].kind.label),
                                    selected: i == _index,
                                    onSelected: _busy
                                        ? null
                                        : (_) => setState(() => _index = i),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                size: 14,
                                color: atm.mutedInk,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  '只导出上面的明信片，已隐去事项原文、具体日期和账号。',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: atm.mutedInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          if (_busy)
                            const AppLoadingView()
                          else
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              children: [
                                LetterSecondaryButton(
                                  atmosphere: atm,
                                  onPressed: () => _export(share: false),
                                  icon: Icons.file_download_outlined,
                                  label: kIsWeb ? '下载图片' : '保存图片',
                                ),
                                if (!kIsWeb)
                                  LetterPrimaryButton(
                                    atmosphere: atm,
                                    onPressed: () => _export(share: true),
                                    icon: Icons.ios_share_rounded,
                                    label: '分享明信片',
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StyleSwatch extends StatelessWidget {
  final LetterPosterStyle style;
  final bool selected;
  final LetterAtmosphere atmosphere;
  final LetterAtmosphere swatchAtm;
  final VoidCallback? onTap;

  const _StyleSwatch({
    required this.style,
    required this.selected,
    required this.atmosphere,
    required this.swatchAtm,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '卡片风格：${style.label}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(7, 5, 11, 5),
          decoration: BoxDecoration(
            color: selected
                ? atmosphere.highlightAccent.withValues(alpha: 0.22)
                : atmosphere.pillFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? atmosphere.highlightAccent
                  : atmosphere.pillBorder,
              width: selected ? 1.5 : 0.9,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: atmosphere.highlightAccent.withValues(alpha: .28),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [swatchAtm.bgMid, swatchAtm.highlightAccent],
                  ),
                  border: Border.all(
                    color: atmosphere.ink.withValues(alpha: .36),
                    width: .8,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                style.label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? atmosphere.ink : atmosphere.mutedInk,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
