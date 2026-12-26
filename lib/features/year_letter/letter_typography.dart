import 'package:flutter/material.dart';

import 'letter_atmosphere.dart';
import 'year_letter.dart';

/// Hoisted pattern that highlights numbers, percentages, clocks, durations,
/// date phrases, and quoted titles while keeping plain text 100% intact.
final RegExp _highlightTokenPattern = RegExp(
  r'「[^」]+」|\d+(?:\.\d+)?%|\d{1,2}:\d{2}(?:[–-]\d{1,2}:\d{2})?|\d+\s*(?:个百分点|个日子|个月|小时|分钟|秒|天|年|月|日|点|项|段|次|周|篇)',
);

/// Heavy editorial sans-serif display style inspired by NetEase Cloud Music's
/// 2026 annual report headlines and giant hero statistics.
TextStyle letterDisplayStyle(
  TextStyle? base, {
  required Color color,
  double? fontSize,
  FontWeight fontWeight = FontWeight.w800,
  double height = 1.28,
  double? letterSpacing = -0.2,
  List<Shadow>? shadows,
}) => (base ?? const TextStyle()).copyWith(
  fontFamilyFallback: const [
    'PingFang SC',
    'STHeiti Medium',
    'Heiti SC',
    'STHeiti',
    'Noto Sans CJK SC',
    'sans-serif',
  ],
  color: color,
  fontSize: fontSize,
  fontWeight: fontWeight,
  height: height,
  letterSpacing: letterSpacing,
  shadows: shadows,
);

/// Single [Text.rich] widget that highlights dates, numbers, durations, and
/// `「quoted」` anchors in a luminous contrasting hue without altering
/// [RichText.text.toPlainText()], keeping `find.text(...)` and screen readers
/// 100% character-for-character faithful to the source string.
class LetterRichText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Color highlightColor;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool glowOnDark;

  const LetterRichText(
    this.text, {
    super.key,
    required this.style,
    required this.highlightColor,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow,
    this.glowOnDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final trimmed = text.trim();
    final isSoleQuoted =
        trimmed.startsWith('「') &&
        trimmed.endsWith('」') &&
        trimmed.indexOf('」') == trimmed.length - 1;

    final glowShadows = glowOnDark
        ? [
            Shadow(
              color: highlightColor.withValues(alpha: 0.42),
              blurRadius: 12,
            ),
          ]
        : null;

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _highlightTokenPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('「') && token.endsWith('」') && isSoleQuoted) {
        // Tint only the corner brackets so standalone titles keep crisp white/ink punch.
        spans.add(
          TextSpan(
            text: '「',
            style: TextStyle(color: highlightColor, shadows: glowShadows),
          ),
        );
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: glowOnDark
                ? TextStyle(
                    shadows: [
                      Shadow(
                        color: highlightColor.withValues(alpha: 0.24),
                        blurRadius: 14,
                      ),
                    ],
                  )
                : null,
          ),
        );
        spans.add(
          TextSpan(
            text: '」',
            style: TextStyle(color: highlightColor, shadows: glowShadows),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(
              color: highlightColor,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: glowShadows,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// NetEase-style translucent top-right frosted capsule chrome.
/// Intentionally skips BackdropFilter so 3D-flipping cards stay smooth at 60fps.
class LetterGlassCapsule extends StatelessWidget {
  final String label;
  final LetterAtmosphere atmosphere;
  final IconData? icon;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const LetterGlassCapsule({
    super.key,
    required this.label,
    required this.atmosphere,
    this.icon,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: atmosphere.ink,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: atmosphere.pillFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: atmosphere.pillBorder, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: atmosphere.highlightAccent),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: inner),
    );
  }
}

/// Purely static, privacy-safe poetic epigraph per chapter kind.
String letterPoeticEpigraph(LetterKind kind, {required bool hasEvidence}) {
  if (hasEvidence) {
    return '你以为只是随手留下的日常\n其实早已悄悄写成了节奏';
  }
  return switch (kind) {
    LetterKind.countdown => '有些日子在日历上只占一格\n却在心里亮了很久',
    LetterKind.milestone => '起点和终点之间\n是悄悄走过的整个自己',
    LetterKind.todo => '每一个轻轻落下的勾\n都是对当下的一次作答',
    LetterKind.habit => '不必每天都光芒万丈\n重新点亮本身就很有力量',
    LetterKind.rhythm => '风有自己的方向\n你的时间也有它的韵脚',
    LetterKind.peakDay => '总有那么几天\n像被按下了高光键',
    LetterKind.deepFocus => '安静下来的那段时间\n世界只剩下你和眼前的事',
    LetterKind.lateNight => '城市睡着的时候\n你的灯还替自己亮着',
    LetterKind.seasons => '四季轮转不声不响\n每一步都落在真实的日子里',
    LetterKind.recurring => '把一件事做很多遍\n就成了生活里的锚',
    LetterKind.challenge => '那些以为跨不过的小山\n回头看都成了风景',
    LetterKind.focus => '哪怕只有短暂的几分钟\n也在认真留给当下',
    LetterKind.log => '给时间写下注脚的人\n不容易在忙碌里迷路',
    LetterKind.course => '每一段被认真走过的日程\n都留下了回响',
    LetterKind.journal => '写给那时的自己\n后来终于有了回音',
    LetterKind.next => '把期待先放进日历\n明天就会有一束光在等',
    _ => '时间从不喧哗\n却替你记下了每一次落笔',
  };
}

/// Signature bottom-right poetic two-line epigraph (flexible height for 1.45x scale).
class LetterEpigraph extends StatelessWidget {
  final String text;
  final LetterAtmosphere atmosphere;

  const LetterEpigraph({
    super.key,
    required this.text,
    required this.atmosphere,
  });

  @override
  Widget build(BuildContext context) {
    final font = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Text(
          text,
          textAlign: TextAlign.right,
          style: (font.bodySmall ?? const TextStyle()).copyWith(
            fontFamilyFallback: const [
              'Songti SC',
              'STSong',
              'Noto Serif CJK SC',
              'serif',
            ],
            color: atmosphere.mutedInk.withValues(
              alpha: atmosphere.isDarkSurface ? 0.86 : 0.82,
            ),
            fontSize: 12,
            fontWeight: FontWeight.w400,
            height: 1.55,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// Tiny glowing traveler silhouette participating cleanly in Flex/Row layout
/// so it never collides with text or footer dividers.
class LetterTravelerMark extends StatelessWidget {
  final LetterAtmosphere atmosphere;
  final double size;

  const LetterTravelerMark({
    super.key,
    required this.atmosphere,
    this.size = 34,
  });

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _TravelerMarkPainter(atmosphere: atmosphere),
        ),
      ),
    ),
  );
}

class _TravelerMarkPainter extends CustomPainter {
  final LetterAtmosphere atmosphere;

  const _TravelerMarkPainter({required this.atmosphere});

  @override
  bool shouldRepaint(_TravelerMarkPainter old) =>
      old.atmosphere.isDarkSurface != atmosphere.isDarkSurface ||
      old.atmosphere.highlightAccent != atmosphere.highlightAccent ||
      old.atmosphere.ink != atmosphere.ink;

  @override
  void paint(Canvas canvas, Size size) {
    final foot = Offset(size.width * 0.45, size.height * 0.88);
    final figureColor = atmosphere.isDarkSurface
        ? atmosphere.ink
        : atmosphere.ink.withValues(alpha: 0.82);
    final haloColor = atmosphere.isDarkSurface
        ? atmosphere.highlightAccent
        : atmosphere.glowPrimary;

    // Ground soft shadow.
    canvas.drawOval(
      Rect.fromCenter(center: foot.translate(5, 2), width: 20, height: 4),
      Paint()
        ..color = atmosphere.shadow.withValues(
          alpha: atmosphere.isDarkSurface ? 0.34 : 0.14,
        ),
    );

    // Aura halo.
    canvas.drawCircle(
      foot.translate(0, -12),
      15,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                haloColor.withValues(
                  alpha: atmosphere.isDarkSurface ? 0.34 : 0.52,
                ),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: foot.translate(0, -12), radius: 15),
            ),
    );

    final fill = Paint()
      ..color = figureColor.withValues(alpha: 0.94)
      ..isAntiAlias = true;
    final limb = Paint()
      ..color = figureColor.withValues(alpha: 0.94)
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawCircle(foot.translate(0, -20), 3.0, fill);
    final body = Path()
      ..moveTo(foot.dx - 2.4, foot.dy - 16.5)
      ..lineTo(foot.dx + 2.4, foot.dy - 16.5)
      ..lineTo(foot.dx + 4.1, foot.dy - 7.0)
      ..lineTo(foot.dx - 3.9, foot.dy - 7.0)
      ..close();
    canvas.drawPath(body, fill);
    canvas.drawLine(foot.translate(2.0, -15), foot.translate(7.2, -19.8), limb);
    canvas.drawCircle(
      foot.translate(7.6, -20.5),
      1.6,
      Paint()..color = atmosphere.highlightAccent,
    );
    canvas.drawLine(foot.translate(-1.4, -7.2), foot.translate(-3.1, 0), limb);
    canvas.drawLine(foot.translate(1.4, -7.2), foot.translate(2.9, 0), limb);
  }
}
