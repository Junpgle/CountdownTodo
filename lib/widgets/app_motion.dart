import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class AppEntrance extends StatefulWidget {
  const AppEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 12),
    this.card = true,
    this.isolatePainting = true,
  });
  final Widget child;
  final int index;
  final Offset offset;
  final bool card;
  final bool isolatePainting;

  @override
  State<AppEntrance> createState() => _AppEntranceState();
}

class _AppEntranceState extends State<AppEntrance>
    with SingleTickerProviderStateMixin {
  late final _delay = widget.index.clamp(0, 8) * 45;
  late final _total = _delay + (widget.card ? 480 : 320);
  late final _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _total),
  );
  late final _motion = _controller.drive(
    CurveTween(curve: Interval(_delay / _total, 1, curve: Curves.easeOutBack)),
  );
  late final _opacity = _controller.drive(
    CurveTween(curve: Interval(_delay / _total, 1, curve: Curves.easeOutCubic)),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      _started = true;
    } else if (!_started && TickerMode.valuesOf(context).enabled) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.isolatePainting
        ? RepaintBoundary(child: widget.child)
        : widget.child;
    return AnimatedBuilder(
      animation: _motion,
      child: FadeTransition(opacity: _opacity, child: content),
      builder: (context, child) {
        final t = _motion.value;
        return IgnorePointer(
          ignoring: t <= .001,
          child: Transform.translate(
            offset: widget.offset * (1 - t),
            child: Transform.scale(
              scale: widget.card ? .985 + .015 * t : 1,
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class AppHover extends StatefulWidget {
  const AppHover({super.key, required this.child});
  final Widget child;
  @override
  State<AppHover> createState() => _AppHoverState();
}

class _AppHoverState extends State<AppHover> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final active = hovered && !MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: active ? 1 : 0),
        builder: (context, t, child) => Transform.translate(
          offset: Offset(0, -t),
          child: Transform.scale(scale: 1 + .015 * t, child: child),
        ),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Keep a single outgoing panel visible without leaving its controls active.
Widget appSwitcherLayout(Widget? current, List<Widget> previous) => Stack(
  alignment: Alignment.topCenter,
  children: [
    if (previous.isNotEmpty)
      IgnorePointer(child: ExcludeFocus(child:ExcludeSemantics(child: previous.last))),
    ?current,
  ],
);

class AppMetricText extends StatelessWidget {
  const AppMetricText(
    this.value, {
    super.key,
    required this.style,
    this.maxLines,
    this.overflow,
  });
  final int? maxLines;
  final TextOverflow? overflow;
  final String value;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final text = Text(
      value,
      key: ValueKey(value),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
    );
    if (MediaQuery.disableAnimationsOf(context)) return text;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        alwaysIncludeSemantics: true,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .18),
            end: Offset.zero,
          ).animate(a),
          child: RepaintBoundary(child: child),
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (previous.isNotEmpty) ExcludeSemantics(child: previous.last),
          ?current,
        ],
      ),
      child: text,
    );
  }
}

class AppChartReveal extends StatefulWidget {
  const AppChartReveal({
    super.key,
    required this.trigger,
    required this.builder,
  }) : _barValue = null;

  /// Drives multiple marks from one displayed value, including interrupted updates.
  const AppChartReveal.value({
    super.key,
    required double value,
    required this.builder,
  }) : _barValue = value,
       trigger = 0;

  final int trigger;
  final double? _barValue;
  final Widget Function(Animation<double>) builder;
  @override
  State<AppChartReveal> createState() => _AppChartRevealState();
}

class _AppChartRevealState extends State<AppChartReveal>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this);
  static const curve = Cubic(.22, 1, .36, 1);
  late final progress = controller.drive(CurveTween(curve: curve));
  late final _barTween = Tween<double>(begin: 0, end: widget._barValue);
  late final _barAnimation = progress.drive(_barTween);
  bool pending = true;
  bool initial = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prepare();
  }

  @override
  void didUpdateWidget(AppChartReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget._barValue;
    if (target != null && target != oldWidget._barValue) {
      // A bar can receive new data before the first reveal finishes.
      // Continue from the painted value using just one animation clock.
      _barTween
        ..begin = _barAnimation.value
        ..end = target;
      if (pending) {
        _prepare();
      } else if (MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled ||
          _barTween.begin == target) {
        controller.value = 1;
      } else {
        controller.duration = const Duration(milliseconds: 320);
        controller.forward(from: 0);
      }
      return;
    }
    if (oldWidget.trigger != widget.trigger) {
      controller.reset();
      pending = true;
      _prepare();
    }
  }

  void _prepare() {
    if (MediaQuery.disableAnimationsOf(context)) {
      pending = false;
      controller.value = 1;
    } else if (pending &&
        widget._barValue != 0 &&
        TickerMode.valuesOf(context).enabled &&
        Scrollable.maybeOf(context) == null) {
      _play();
    }
  }

  void _play() {
    if (!mounted || !pending || !TickerMode.valuesOf(context).enabled) return;
    pending = false;
    controller.duration = Duration(milliseconds: initial ? 720 : 520);
    initial = false;
    controller.forward(from: 0);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChartViewport(
    onVisible:
        pending && widget._barValue != 0 && TickerMode.valuesOf(context).enabled
        ? _play
        : null,
    child: widget.builder(widget._barValue == null ? progress : _barAnimation),
  );
}

/// Observe only until the first visible frame. Composition also catches
/// retained layers moved by a resize or by a sibling changing height.
class _ChartViewport extends SingleChildRenderObjectWidget {
  const _ChartViewport({required this.onVisible, required super.child});
  final VoidCallback? onVisible;
  @override
  _RenderChartViewport createRenderObject(BuildContext context) =>
      _RenderChartViewport()..onVisible = onVisible;
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderChartViewport renderObject,
  ) {
    renderObject.onVisible = onVisible;
  }
}

class _RenderChartViewport extends RenderProxyBox {
  VoidCallback? _onVisible;
  VoidCallback? _cancel;
  bool _scheduled = false;
  set onVisible(VoidCallback? callback) {
    if (_onVisible == callback) return;
    _onVisible = callback;
    _stopObserving();
    if (callback != null) markNeedsPaint();
  }

  void _stopObserving() {
    _cancel?.call();
    _cancel = null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _stopObserving();
    if (_onVisible != null && !size.isEmpty) {
      _cancel = context.addCompositionCallback(_check);
    }
    super.paint(context, offset);
  }

  void _check(Layer layer) {
    if (_scheduled ||
        !attached ||
        !layer.attached ||
        _onVisible == null ||
        !hasSize) {
      return;
    }
    // Intersect the visible part with every viewport, including nested lists
    // along the same axis. A chart wider than its scroll view may be clipped twice.
    RenderObject from = this;
    Rect visible = Offset.zero & size;
    for (
      var viewport = RenderAbstractViewport.maybeOf(parent);
      viewport != null;
      viewport = RenderAbstractViewport.maybeOf(viewport.parent)
    ) {
      visible = MatrixUtils.transformRect(
        from.getTransformTo(viewport),
        visible,
      ).intersect(viewport.paintBounds);
      if (visible.isEmpty) return;
      from = viewport;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!attached || _onVisible == null) return;
      final callback = _onVisible!;
      onVisible = null;
      callback();
    });
  }

  @override
  void detach() {
    _stopObserving();
    super.detach();
  }
}

class AppAnimatedBar extends StatelessWidget {
  const AppAnimatedBar({super.key, required this.value, required this.builder});
  final double value;
  final Widget Function(double) builder;
  @override
  Widget build(BuildContext context) => AppChartReveal.value(
    value: value,
    builder: (progress) => AnimatedBuilder(
      animation: progress,
      builder: (_, _) => builder(progress.value),
    ),
  );
}

/// Reveal a cached plot without rebuilding its painter on each frame.
class AppTrendReveal extends StatelessWidget {
  const AppTrendReveal({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;
  @override
  Widget build(BuildContext context) => AppChartReveal(
    trigger: trigger,
    builder: (progress) =>
        ClipRect(clipper: _TrendClipper(progress), child: child),
  );
}

class _TrendClipper extends CustomClipper<Rect> {
  _TrendClipper(this.progress) : super(reclip: progress);
  final Animation<double> progress;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress.value, size.height);
  @override
  bool shouldReclip(_TrendClipper oldClipper) =>
      oldClipper.progress != progress;
}

/// Keeps the original layout and tap target while bars grow from their baseline.
class AppColumnGrowth extends StatelessWidget {
  const AppColumnGrowth({
    super.key,
    required this.trigger,
    required this.child,
    this.downward = false,
  });
  final int trigger;
  final Widget child;
  final bool downward;
  @override
  Widget build(BuildContext context) => AppChartReveal(
    trigger: trigger,
    builder: (progress) => AnimatedBuilder(
      animation: progress,
      child: RepaintBoundary(child: child),
      builder: (context, child) => Transform.scale(
        scaleX: 1,
        scaleY: progress.value,
        alignment: downward ? Alignment.topCenter : Alignment.bottomCenter,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}
