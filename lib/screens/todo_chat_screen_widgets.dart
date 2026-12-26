part of 'todo_chat_screen.dart';

class _StaggeredFadeSlide extends StatelessWidget {
  final Widget child;
  final Duration delay;

  const _StaggeredFadeSlide({required this.child, this.delay = Duration.zero});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + delay.inMilliseconds),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final delayedValue = delay.inMilliseconds == 0
            ? value
            : ((value * (360 + delay.inMilliseconds) - delay.inMilliseconds) /
                      360)
                  .clamp(0.0, 1.0);
        if (delayedValue >= 0.999) return child!;
        if (delayedValue <= 0.001) {
          return Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: child!,
          );
        }
        return Opacity(
          opacity: delayedValue,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - delayedValue)),
            child: child,
          ),
        );
      },
      child: RepaintBoundary(child: child),
    );
  }
}

class _PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final BorderRadius borderRadius;

  const _PressableScale({
    required this.child,
    required this.onTap,
    required this.borderRadius,
  });

  @override
  State<_PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<_PressableScale> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.96 : (_hovered ? 1.03 : 1.0);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Material(
            color: Colors.transparent,
            borderRadius: widget.borderRadius,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: widget.borderRadius,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _IridescentActionPanel extends StatefulWidget {
  final Widget child;
  final bool isDark;

  const _IridescentActionPanel({required this.child, required this.isDark});

  @override
  State<_IridescentActionPanel> createState() => _IridescentActionPanelState();
}

class _IridescentActionPanelState extends State<_IridescentActionPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
    PowerSaveModeService.enabledListenable.addListener(_syncAnimation);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (AndroidEnergyPolicy.shouldRunDecorativeMotion) {
      if (!_controller.isAnimating) {
        _controller.repeat(
          count: AndroidEnergyPolicy.decorativeRepeatCount(androidCount: 2),
        );
      }
    } else {
      _controller
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    PowerSaveModeService.enabledListenable.removeListener(_syncAnimation);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _IridescentBorderPainter(
          animation: _controller,
          isDark: widget.isDark,
        ),
        child: RepaintBoundary(
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _IridescentGradientTransform extends GradientTransform {
  const _IridescentGradientTransform(this.animation);

  final Animation<double> animation;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    final radians = animation.value * math.pi * 2;
    final sinRadians = math.sin(radians);
    final oneMinusCosRadians = 1 - math.cos(radians);
    final center = bounds.center;
    final originX = sinRadians * center.dy + oneMinusCosRadians * center.dx;
    final originY = -sinRadians * center.dx + oneMinusCosRadians * center.dy;

    return Matrix4.identity()
      ..translateByDouble(originX, originY, 0, 1)
      ..rotateZ(radians);
  }
}

class _IridescentBorderPainter extends CustomPainter {
  _IridescentBorderPainter({required this.animation, required this.isDark})
    : super(repaint: animation);

  final Animation<double> animation;
  final bool isDark;
  static const BorderRadius _baseBorderRadius = BorderRadius.all(
    Radius.circular(18),
  );
  static const List<BorderRadius> _rippleBorderRadii = [
    BorderRadius.all(Radius.circular(18)),
    BorderRadius.all(Radius.circular(17)),
    BorderRadius.all(Radius.circular(16)),
  ];
  static const BorderRadius _highlightBorderRadius = BorderRadius.all(
    Radius.circular(16),
  );
  Size? _cachedSize;
  Rect? _cachedRect;
  Rect? _cachedBorderRect;
  RRect? _cachedBaseRRect;
  late final List<Color> _gradientColors = [
    const Color(0xFF5EFCE8).withValues(alpha: isDark ? 0.88 : 0.82),
    const Color(0xFF736EFE).withValues(alpha: isDark ? 0.82 : 0.74),
    const Color(0xFFFF7CE5).withValues(alpha: isDark ? 0.90 : 0.78),
    const Color(0xFFFFF275).withValues(alpha: isDark ? 0.86 : 0.72),
    const Color(0xFF7CFF8A).withValues(alpha: isDark ? 0.84 : 0.70),
    const Color(0xFF5EFCE8).withValues(alpha: isDark ? 0.88 : 0.82),
  ];
  late final SweepGradient _gradient = SweepGradient(
    colors: _gradientColors,
    stops: const [0, 0.18, 0.38, 0.58, 0.78, 1],
    transform: _IridescentGradientTransform(animation),
  );
  late final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 5.0
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  late final List<Paint> _ripplePaints = List<Paint>.generate(
    3,
    (index) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = index == 0 ? 2.1 : 1.1
      ..blendMode = BlendMode.srcOver,
    growable: false,
  );
  late final Paint _sheenPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = Colors.white.withValues(alpha: isDark ? 0.28 : 0.38);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    if (_cachedSize != size) {
      _cachedSize = size;
      final rect = Offset.zero & size;
      final borderRect = rect.deflate(2.0);
      _cachedRect = rect;
      _cachedBorderRect = borderRect;
      _cachedBaseRRect = _baseBorderRadius.toRRect(borderRect);
    }

    final progress = animation.value;
    final rect = _cachedRect!;
    final center = rect.center;
    final borderRect = _cachedBorderRect!;
    final radius = _cachedBaseRRect!;
    final shader = _gradient.createShader(rect);

    _glowPaint.shader = shader;
    canvas.drawRRect(radius, _glowPaint);

    for (var i = 0; i < 3; i++) {
      final wave = math.sin((progress * math.pi * 2) + i * 1.7);
      final drift = Offset(
        math.cos(progress * math.pi * 2 + i) * 0.8,
        math.sin(progress * math.pi * 2 + i * 1.3) * 0.8,
      );
      final rippleRect = Rect.fromCenter(
        center: center + drift,
        width: borderRect.width - (i * 1.2) + wave,
        height: borderRect.height - (i * 1.2) - wave,
      );
      final ripple = _rippleBorderRadii[i].toRRect(rippleRect);
      final paint = _ripplePaints[i]..shader = shader;
      canvas.drawRRect(ripple, paint);
    }

    final highlightRect = borderRect
        .deflate(1.2)
        .shift(
          Offset(
            math.cos(progress * math.pi * 2) * 0.7,
            math.sin(progress * math.pi * 2) * 0.7,
          ),
        );
    canvas.drawRRect(
      _highlightBorderRadius.toRRect(highlightRect),
      _sheenPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _IridescentBorderPainter oldDelegate) {
    return oldDelegate.animation != animation || oldDelegate.isDark != isDark;
  }
}

class _PulseAvatar extends StatefulWidget {
  final Widget child;
  const _PulseAvatar({required this.child});
  @override
  State<_PulseAvatar> createState() => _PulseAvatarState();
}

class _PulseAvatarState extends State<_PulseAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _scaleAnimation = Tween<double>(
      begin: 0.95,
      end: 1.05,
    ).animate(_controller.drive(CurveTween(curve: Curves.easeInOut)));
    PowerSaveModeService.enabledListenable.addListener(_syncAnimation);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (AndroidEnergyPolicy.shouldRunDecorativeMotion) {
      if (!_controller.isAnimating) {
        _controller.repeat(
          reverse: true,
          count: AndroidEnergyPolicy.decorativeRepeatCount(),
        );
      }
    } else {
      _controller
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    PowerSaveModeService.enabledListenable.removeListener(_syncAnimation);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        if (!_controller.isAnimating && _controller.value == 0.0) {
          return child!;
        }
        return RepaintBoundary(
          child: ScaleTransition(scale: _scaleAnimation, child: child),
        );
      },
    );
  }
}

class _ThinkingLoader extends StatefulWidget {
  const _ThinkingLoader();
  @override
  State<_ThinkingLoader> createState() => _ThinkingLoaderState();
}

class _ThinkingLoaderState extends State<_ThinkingLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    PowerSaveModeService.enabledListenable.addListener(_syncAnimation);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (AndroidEnergyPolicy.shouldRunDecorativeMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    PowerSaveModeService.enabledListenable.removeListener(_syncAnimation);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.4)
            : colorScheme.surface,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(4),
          bottomRight: Radius.circular(20),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                3,
                (index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: CustomPaint(
                    size: const Size.square(6),
                    painter: _ThinkingDotPainter(
                      animation: _controller,
                      color: colorScheme.primary,
                      index: index,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '正在思考',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurface.withValues(alpha: 0.5),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ThinkingDotPainter extends CustomPainter {
  _ThinkingDotPainter({
    required this.animation,
    required this.color,
    required this.index,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;
  final int index;
  static final Paint _dotPaint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final value = (animation.value + index * 0.2) % 1.0;
    final alpha = 0.2 + (0.8 * (1.0 - (value - 0.5).abs() * 2));
    _dotPaint.color = color.withValues(alpha: alpha);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.shortestSide / 2,
      _dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ThinkingDotPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.color != color ||
      oldDelegate.index != index;
}

class _DanmakuSuggestions extends StatefulWidget {
  final List<String> suggestions;
  final Function(String) onTap;

  const _DanmakuSuggestions({required this.suggestions, required this.onTap});

  @override
  State<_DanmakuSuggestions> createState() => _DanmakuSuggestionsState();
}

class _DanmakuSuggestionsState extends State<_DanmakuSuggestions>
    with WidgetsBindingObserver {
  late ScrollController _scrollCtrl1;
  late ScrollController _scrollCtrl2;
  late ScrollController _scrollCtrl3;
  Timer? _timer;
  bool _appInForeground = true;
  bool _tickerModeEnabled = false;

  bool get _shouldScroll =>
      mounted &&
      _appInForeground &&
      _tickerModeEnabled &&
      AndroidEnergyPolicy.shouldRunDecorativeMotion &&
      widget.suggestions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PowerSaveModeService.enabledListenable.addListener(
      _syncScrollingWithVisibility,
    );
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _appInForeground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _scrollCtrl1 = ScrollController();
    _scrollCtrl2 = ScrollController();
    _scrollCtrl3 = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScrollingWithVisibility();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerModeEnabled = TickerMode.valuesOf(context).enabled;
    if (_tickerModeEnabled == tickerModeEnabled) return;
    _tickerModeEnabled = tickerModeEnabled;
    _syncScrollingWithVisibility();
  }

  @override
  void didUpdateWidget(covariant _DanmakuSuggestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestions.isEmpty != widget.suggestions.isEmpty) {
      _syncScrollingWithVisibility();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
    _syncScrollingWithVisibility();
  }

  void _syncScrollingWithVisibility() {
    if (_shouldScroll) {
      _scheduleScrollTick(Duration.zero);
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _scheduleScrollTick(Duration delay) {
    if (!_shouldScroll || _timer != null) return;
    _timer = Timer(delay, _handleScrollTick);
  }

  void _handleScrollTick() {
    _timer = null;
    if (!_shouldScroll) return;

    final scrollInterval = AndroidEnergyPolicy.decorativeScrollInterval(
      const Duration(milliseconds: 50),
    );
    // Distances scale with the interval so Android halves timer wakeups while
    // preserving the original pixels-per-second speed.
    final intervalScale =
        scrollInterval.inMicroseconds /
        const Duration(milliseconds: 30).inMicroseconds;
    final moved1 = _autoScroll(_scrollCtrl1, 0.35 * intervalScale);
    final moved2 = _autoScroll(_scrollCtrl2, 0.55 * intervalScale);
    final moved3 = _autoScroll(_scrollCtrl3, 0.45 * intervalScale);
    final moved = moved1 || moved2 || moved3;
    _scheduleScrollTick(moved ? scrollInterval : const Duration(seconds: 1));
  }

  bool _autoScroll(ScrollController ctrl, double distance) {
    if (ctrl.hasClients) {
      final max = ctrl.position.maxScrollExtent;
      if (max > 0) {
        final next = ctrl.offset + distance;
        if (next >= max) {
          ctrl.jumpTo(0);
        } else {
          ctrl.jumpTo(next);
        }
        return true;
      }
    }
    return false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PowerSaveModeService.enabledListenable.removeListener(
      _syncScrollingWithVisibility,
    );
    _timer?.cancel();
    _scrollCtrl1.dispose();
    _scrollCtrl2.dispose();
    _scrollCtrl3.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.suggestions.isEmpty) return const SizedBox.shrink();

    // 分成三行
    final row1 = <String>[];
    final row2 = <String>[];
    final row3 = <String>[];

    for (int i = 0; i < widget.suggestions.length; i++) {
      if (i % 3 == 0) {
        row1.add(widget.suggestions[i]);
      } else if (i % 3 == 1) {
        row2.add(widget.suggestions[i]);
      } else {
        row3.add(widget.suggestions[i]);
      }
    }

    // 为了实现无缝循环，每行内容加倍
    final items1 = [...row1, ...row1, ...row1];
    final items2 = [...row2, ...row2, ...row2];
    final items3 = [...row3, ...row3, ...row3];

    return RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect bounds) {
          final fadeWidth = math.min(56.0, bounds.width * 0.12);
          final stop = bounds.width > 0
              ? (fadeWidth / bounds.width).clamp(0.0, 0.25)
              : 0.08;
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: const [
              Colors.transparent,
              Colors.black,
              Colors.black,
              Colors.transparent,
            ],
            stops: [0.0, stop, 1.0 - stop, 1.0],
          ).createShader(bounds);
        },
        child: Column(
          children: [
            if (row1.isNotEmpty) _buildRow(_scrollCtrl1, items1),
            if (row2.isNotEmpty) const SizedBox(height: 10),
            if (row2.isNotEmpty) _buildRow(_scrollCtrl2, items2),
            if (row3.isNotEmpty) const SizedBox(height: 10),
            if (row3.isNotEmpty) _buildRow(_scrollCtrl3, items3),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(ScrollController ctrl, List<String> items) {
    return Expanded(
      child: ListView.builder(
        controller: ctrl,
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, index) {
          return RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: _DanmakuItem(
                  text: items[index],
                  onTap: () => widget.onTap(items[index]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DanmakuItem extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _DanmakuItem({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RepaintBoundary(
      child: Material(
        color: isDark ? colorScheme.surfaceContainerHigh : colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.1),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
