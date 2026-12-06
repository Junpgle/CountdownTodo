part of '../page_transitions.dart';

/// 懒加载揭示门控：入场动画进行期间显示占位遮罩层（类似原生启动页的
/// 图标遮罩），目标页面在遮罩下完成构建与首帧挂载；入场动画结束后
/// 内容从中心缩放展开，遮罩同步淡出。
///
/// 揭示一旦发生不再回退——预测返回手势会让动画短暂回到 forward 状态，
/// 不能因此重新遮住已可见的页面。兜底定时器保证遮罩最多持续一个
/// 转场时长，绝不卡在遮罩上。
class LazyPageReveal extends StatefulWidget {
  const LazyPageReveal({
    super.key,
    required this.animation,
    required this.child,
    this.icon = Icons.blur_on_rounded,
  });

  final Animation<double> animation;
  final Widget child;

  /// 占位遮罩中央展示的语义图标（通常为目标页面的代表性图标）。
  final IconData icon;

  @override
  State<LazyPageReveal> createState() => _LazyPageRevealState();
}

class _LazyPageRevealState extends State<LazyPageReveal> {
  bool _revealed = false;
  Timer? _fallbackTimer;

  bool get _isEntranceComplete =>
      widget.animation.value >= 1.0 - _epsilon ||
      widget.animation.status == AnimationStatus.completed;

  @override
  void initState() {
    super.initState();
    // 挂载时入场动画已经结束（例如页面子树晚一帧才挂载、或从后台恢复），
    // 直接显示内容；只有"转场确实在进行中"才需要占位遮罩。
    if (!_AnimSettings.lazyLoad || _isEntranceComplete) {
      _revealed = true;
    } else {
      // 入场动画自然完成时提前揭示。
      widget.animation.addStatusListener(_revealOnCompleted);
      // 兜底：无论如何，占位遮罩最多持续一个转场时长。
      _fallbackTimer = Timer(
        Duration(milliseconds: _AnimSettings.duration),
        () {
          if (mounted) _reveal();
        },
      );
    }
  }

  void _revealOnCompleted(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _reveal();
  }

  void _reveal() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    widget.animation.removeStatusListener(_revealOnCompleted);
    if (mounted && !_revealed) setState(() => _revealed = true);
  }

  @override
  void didUpdateWidget(covariant LazyPageReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animation != oldWidget.animation && !_revealed) {
      oldWidget.animation.removeStatusListener(_revealOnCompleted);
      widget.animation.addStatusListener(_revealOnCompleted);
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    widget.animation.removeStatusListener(_revealOnCompleted);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_revealed) return widget.child;
    // 动画已推进到结尾但状态回调尚未触发时，直接揭示，避免卡在遮罩上。
    // 揭示本身推迟到帧末执行，避免在构建期调用 setState。
    if (_isEntranceComplete) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
      return widget.child;
    }
    return _buildPlaceholder(context);
  }

  /// 占位遮罩层：主题化底色 + 居中语义图标，呼应全局液态玻璃品牌。
  Widget _buildPlaceholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      key: const ValueKey('page-lazy-placeholder'),
      color: scheme.surface,
      child: Center(
        child: SizedBox(
          width: 64,
          height: 64,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
            ),
            child: Icon(
              widget.icon,
              size: 30,
              color: scheme.primary.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogContainerTransform extends StatefulWidget {
  const _DialogContainerTransform({
    required this.animation,
    required this.sourceRect,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.targetBorderRadius,
    required this.availablePadding,
    this.placeholderIcon,
    required this.child,
  });

  final Animation<double> animation;
  final Rect sourceRect;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final BorderRadius targetBorderRadius;
  final EdgeInsets availablePadding;
  final IconData? placeholderIcon;
  final Widget child;

  @override
  State<_DialogContainerTransform> createState() =>
      _DialogContainerTransformState();
}

class _DialogContainerTransformState extends State<_DialogContainerTransform> {
  late final CurvedAnimation _curvedAnimation;
  late final SnapshotController _contentSnapshot;

  @override
  void initState() {
    super.initState();
    _curvedAnimation = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _contentSnapshot = SnapshotController(allowSnapshotting: true);
    widget.animation.addStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _contentSnapshot.allowSnapshotting = false;
    } else if (status == AnimationStatus.reverse ||
        status == AnimationStatus.forward) {
      _contentSnapshot.allowSnapshotting = true;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_handleAnimationStatus);
    _contentSnapshot.dispose();
    _curvedAnimation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshottedChild = SnapshotWidget(
      controller: _contentSnapshot,
      mode: SnapshotMode.permissive,
      child: RepaintBoundary(child: widget.child),
    );
    return AnimatedBuilder(
      animation: _curvedAnimation,
      child: snapshottedChild,
      builder: (context, child) {
        return _DialogMorphLayout(
          progress: _curvedAnimation.value,
          sourceRect: widget.sourceRect,
          sourceColor: widget.sourceColor,
          sourceBorderRadius: widget.sourceBorderRadius,
          targetBorderRadius: widget.targetBorderRadius,
          availablePadding: widget.availablePadding,
          child: child,
        );
      },
    );
  }
}

class _DialogMorphLayout extends SingleChildRenderObjectWidget {
  const _DialogMorphLayout({
    required this.progress,
    required this.sourceRect,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.targetBorderRadius,
    required this.availablePadding,
    super.child,
  });

  final double progress;
  final Rect sourceRect;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final BorderRadius targetBorderRadius;
  final EdgeInsets availablePadding;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDialogMorphLayout(
      progress,
      sourceRect,
      sourceColor,
      sourceBorderRadius,
      targetBorderRadius,
      availablePadding,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderDialogMorphLayout renderObject,
  ) {
    renderObject
      ..progress = progress
      ..sourceRect = sourceRect
      ..sourceColor = sourceColor
      ..sourceBorderRadius = sourceBorderRadius
      ..targetBorderRadius = targetBorderRadius
      ..availablePadding = availablePadding;
  }
}

class _RenderDialogMorphLayout extends RenderShiftedBox {
  _RenderDialogMorphLayout(
    this._progress,
    this._sourceRect,
    this._sourceColor,
    this._sourceBorderRadius,
    this._targetBorderRadius,
    this._availablePadding,
  ) : super(null);

  double _progress;
  double get progress => _progress;
  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsPaint();
  }

  Rect _sourceRect;
  Rect get sourceRect => _sourceRect;
  set sourceRect(Rect value) {
    if (_sourceRect == value) return;
    _sourceRect = value;
    markNeedsPaint();
  }

  Color _sourceColor;
  Color get sourceColor => _sourceColor;
  set sourceColor(Color value) {
    if (_sourceColor == value) return;
    _sourceColor = value;
    markNeedsPaint();
  }

  BorderRadius _sourceBorderRadius;
  BorderRadius get sourceBorderRadius => _sourceBorderRadius;
  set sourceBorderRadius(BorderRadius value) {
    if (_sourceBorderRadius == value) return;
    _sourceBorderRadius = value;
    markNeedsPaint();
  }

  BorderRadius _targetBorderRadius;
  BorderRadius get targetBorderRadius => _targetBorderRadius;
  set targetBorderRadius(BorderRadius value) {
    if (_targetBorderRadius == value) return;
    _targetBorderRadius = value;
    markNeedsPaint();
  }

  EdgeInsets _availablePadding;
  EdgeInsets get availablePadding => _availablePadding;
  set availablePadding(EdgeInsets value) {
    if (_availablePadding == value) return;
    _availablePadding = value;
    markNeedsLayout();
  }

  Rect _targetRect = Rect.zero;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) {
      _targetRect = Rect.zero;
      return;
    }

    final availableRect = _availablePadding.deflateRect(Offset.zero & size);
    final childConstraints = BoxConstraints(
      maxWidth: availableRect.width.clamp(0.0, double.infinity),
      maxHeight: availableRect.height.clamp(0.0, double.infinity),
    );
    child.layout(childConstraints, parentUsesSize: true);
    _targetRect = Alignment.center.inscribe(child.size, availableRect);
    (child.parentData as BoxParentData).offset = _targetRect.topLeft;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_progress < 0.9) return false;
    return super.hitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _targetRect.width <= 0 || _targetRect.height <= 0) {
      return;
    }

    final t = _progress.clamp(0.0, 1.0);
    if (t >= 1.0 - _epsilon) {
      context.paintChild(child, offset + _targetRect.topLeft);
      return;
    }
    if (t <= _epsilon) {
      return;
    }

    final currentRect = Rect.lerp(_sourceRect, _targetRect, t)!;
    final currentRadius = BorderRadius.lerp(
      _sourceBorderRadius,
      _targetBorderRadius,
      t,
    )!;
    final shiftedRect = currentRect.shift(offset);
    final clipRRect = currentRadius.toRRect(shiftedRect);
    final contentProgress = ((t - 0.12) / 0.34).clamp(0.0, 1.0);
    final contentAlpha = (contentProgress * 255).round().clamp(0, 255);

    context.pushClipRRect(
      needsCompositing,
      offset,
      currentRect,
      clipRRect,
      clipBehavior: Clip.hardEdge,
      (context, innerOffset) {
        final paintRect = currentRect.shift(innerOffset);
        context.canvas.drawRect(paintRect, Paint()..color = _sourceColor);

        if (contentAlpha <= 0) return;

        final scale = currentRect.width / _targetRect.width;
        final transform = Matrix4.identity()
          ..translateByDouble(paintRect.left, paintRect.top, 0.0, 1.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0);

        context.pushTransform(needsCompositing, Offset.zero, transform, (
          context,
          childOffset,
        ) {
          if (contentAlpha >= 255) {
            context.paintChild(child, childOffset);
          } else {
            context.pushOpacity(
              childOffset,
              contentAlpha,
              (context, opacityOffset) =>
                  context.paintChild(child, opacityOffset),
            );
          }
        });
      },
    );
  }
}
