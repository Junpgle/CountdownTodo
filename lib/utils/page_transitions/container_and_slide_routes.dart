part of '../page_transitions.dart';

class ContainerTransformRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final IconData? placeholderIcon;
  final WidgetBuilder? placeholderBuilder;
  final Rect sourceRect;
  final Rect? targetRect;
  final BorderRadius? targetBorderRadius;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;

  ContainerTransformRoute({
    required this.page,
    super.settings,
    this.placeholderIcon,
    this.placeholderBuilder,
    required this.sourceRect,
    required this.sourceColor,
    this.targetRect,
    this.targetBorderRadius,
    this.sourceBorderRadius = const BorderRadius.all(Radius.circular(16)),
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) => page,
         transitionDuration: _AnimSettings.animationsEnabled
             ? Duration(milliseconds: _AnimSettings.duration)
             : Duration.zero,
         reverseTransitionDuration: _AnimSettings.animationsEnabled
             ? Duration(milliseconds: (_AnimSettings.duration * 0.75).round())
             : Duration.zero,
       );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _ContainerTransformWidget(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      sourceRect: sourceRect,
      targetRect: targetRect,
      targetBorderRadius: targetBorderRadius,
      sourceColor: sourceColor,
      sourceBorderRadius: sourceBorderRadius,
      placeholderIcon:
          placeholderIcon ?? PageTransitions.placeholderIconFor(page),
      placeholderBuilder: placeholderBuilder,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}

class _ContainerTransformWidget extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final IconData placeholderIcon;
  final WidgetBuilder? placeholderBuilder;
  final Rect sourceRect;
  final Rect? targetRect;
  final BorderRadius? targetBorderRadius;
  final Color sourceColor;
  final BorderRadius sourceBorderRadius;
  final Widget child;

  const _ContainerTransformWidget({
    required this.animation,
    required this.secondaryAnimation,
    required this.placeholderIcon,
    this.placeholderBuilder,
    required this.sourceRect,
    this.targetRect,
    this.targetBorderRadius,
    required this.sourceColor,
    required this.sourceBorderRadius,
    required this.child,
  });

  @override
  State<_ContainerTransformWidget> createState() =>
      _ContainerTransformWidgetState();
}

class _ContainerTransformWidgetState extends State<_ContainerTransformWidget> {
  bool _contentVisible = false;
  bool _entranceCompleted = false;
  BorderRadius _screenCornerRadii = BorderRadius.zero;
  late final CurvedAnimation _forwardCurve;
  late final CurvedAnimation _backgroundCurve;
  late final Listenable _mergedAnimation;
  late final SnapshotController _contentSnapshot;
  final GlobalKey _contentBoundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _forwardCurve = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _backgroundCurve = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: _pageLayerCurve,
      reverseCurve: _containerTransformReverseCurve,
    );
    _mergedAnimation = Listenable.merge(<Listenable>[
      _forwardCurve,
      _backgroundCurve,
    ]);
    _contentSnapshot = SnapshotController();
    widget.animation.addStatusListener(_handleAnimationStatus);
    _predictiveBackGestureProgress.addListener(
      _handlePredictiveBackGestureProgress,
    );
    if (_AnimSettings.lazyLoad) {
      // 懒加载：容器变换动画期间只显示来源色遮罩盒（类似启动遮罩），
      // 入场动画完成后一次性揭示页面内容。
      _contentVisible = false;
      widget.animation.addStatusListener(_revealOnEntranceCompleted);
      widget.animation.addStatusListener(_handleLazyLoadAnimationStatus);
    } else {
      _contentVisible = true;
      _entranceCompleted = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenCornerRadii = _AnimSettings.screenRadius
        ? _screenCornerRadiiForContext(context)
        : BorderRadius.zero;
  }

  void _revealOnEntranceCompleted(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _entranceCompleted = true;
    widget.animation.removeStatusListener(_revealOnEntranceCompleted);
    _setContentVisible(true);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      _contentSnapshot.allowSnapshotting = true;
    } else if (status == AnimationStatus.forward) {
      _contentSnapshot.allowSnapshotting = false;
    }
  }

  void _setContentVisible(bool visible) {
    if (!mounted || _contentVisible == visible) return;
    setState(() => _contentVisible = visible);
  }

  void _handleLazyLoadAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      if (_entranceCompleted) {
        _setContentVisible(false);
        _contentSnapshot.allowSnapshotting = false;
      }
    } else if (status == AnimationStatus.forward) {
      if (_entranceCompleted) {
        _setContentVisible(true);
      }
    } else if (status == AnimationStatus.completed) {
      _entranceCompleted = true;
    }
  }

  void _handlePredictiveBackGestureProgress() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (_predictiveBackGestureProgress.value > 0.0) {
      // Keep the page mounted throughout an interactive back gesture. The
      // lazy-load mask is only shown after the gesture commits and the route
      // animation enters [AnimationStatus.reverse]; unmounting here would
      // rebuild the page when the gesture is cancelled.
      if (_entranceCompleted) {
        _contentSnapshot.allowSnapshotting = true;
      }
    } else if (widget.animation.status != AnimationStatus.reverse) {
      _contentSnapshot.allowSnapshotting = false;
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_revealOnEntranceCompleted);
    widget.animation.removeStatusListener(_handleAnimationStatus);
    widget.animation.removeStatusListener(_handleLazyLoadAnimationStatus);
    _predictiveBackGestureProgress.removeListener(
      _handlePredictiveBackGestureProgress,
    );
    _contentSnapshot.dispose();
    _forwardCurve.dispose();
    _backgroundCurve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final begin = widget.sourceRect;
    final end =
        widget.targetRect ??
        Rect.fromLTWH(0, 0, screenSize.width, screenSize.height);
    final dLeft = end.left - begin.left;
    final dTop = end.top - begin.top;
    final dWidth = end.width - begin.width;
    final dHeight = end.height - begin.height;

    final beginR = widget.sourceBorderRadius;
    final endR =
        widget.targetBorderRadius ??
        (widget.targetRect == null ? _screenCornerRadii : BorderRadius.zero);
    final dRTLX = endR.topLeft.x - beginR.topLeft.x;
    final dRTLY = endR.topLeft.y - beginR.topLeft.y;
    final dRTRX = endR.topRight.x - beginR.topRight.x;
    final dRTRY = endR.topRight.y - beginR.topRight.y;
    final dRBLX = endR.bottomLeft.x - beginR.bottomLeft.x;
    final dRBLY = endR.bottomLeft.y - beginR.bottomLeft.y;
    final dRBRX = endR.bottomRight.x - beginR.bottomRight.x;
    final dRBRY = endR.bottomRight.y - beginR.bottomRight.y;

    final useLazyLoad = _AnimSettings.lazyLoad;
    final contentStart = useLazyLoad
        ? _AnimSettings.contentStart
        : _defaultContainerContentStart;
    final inverseContentRange = 1.0 / (1.0 - contentStart);
    final backgroundMask = _AnimSettings.backgroundMask;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;

    // Keep the page at a stable full-screen size while the outer container
    // changes dimensions. This prevents the page from being laid out again
    // for every reverse-animation frame.
    final cachedContent = OverflowBox(
      alignment: Alignment.topLeft,
      maxWidth: screenWidth,
      maxHeight: screenHeight,
      child: SizedBox(
        width: screenWidth,
        height: screenHeight,
        child: SnapshotWidget(
          controller: _contentSnapshot,
          mode: SnapshotMode.permissive,
          child: RepaintBoundary(key: _contentBoundaryKey, child: widget.child),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _mergedAnimation,
      child: cachedContent,
      builder: (context, child) {
        final t = _forwardCurve.value.clamp(0.0, 1.0);
        final backgroundProgress = _backgroundCurve.value.clamp(0.0, 1.0);

        final left = begin.left + dLeft * t;
        final top = begin.top + dTop * t;
        final width = begin.width + dWidth * t;
        final height = begin.height + dHeight * t;

        final borderRadius = BorderRadius.only(
          topLeft: Radius.elliptical(
            beginR.topLeft.x + dRTLX * t,
            beginR.topLeft.y + dRTLY * t,
          ),
          topRight: Radius.elliptical(
            beginR.topRight.x + dRTRX * t,
            beginR.topRight.y + dRTRY * t,
          ),
          bottomLeft: Radius.elliptical(
            beginR.bottomLeft.x + dRBLX * t,
            beginR.bottomLeft.y + dRBLY * t,
          ),
          bottomRight: Radius.elliptical(
            beginR.bottomRight.x + dRBRX * t,
            beginR.bottomRight.y + dRBRY * t,
          ),
        );

        final contentProgress = ((t - contentStart) * inverseContentRange)
            .clamp(0.0, 1.0);
        final fadeIn = useLazyLoad ? contentProgress : 1.0;
        final maskOpacity = backgroundMask * backgroundProgress;

        Widget content = child ?? const SizedBox.shrink();

        // Morph into the button's shape when closing (using the rasterized
        // SnapshotWidget bitmap). Skip scaling live un-snapshotted subtrees on
        // forward so Impeller does not re-rasterize glyphs every frame.
        if (_contentSnapshot.allowSnapshotting) {
          final scaleX = width / screenWidth;
          if ((scaleX - 1.0).abs() > _epsilon) {
            content = Transform.scale(
              scale: scaleX,
              alignment: Alignment.topCenter,
              child: content,
            );
          }
        }

        if (fadeIn <= _epsilon) {
          content = const SizedBox.shrink();
        } else if (fadeIn < 1.0 - _epsilon) {
          content = FadeTransition(
            opacity: AlwaysStoppedAnimation(fadeIn),
            child: content,
          );
        }

        final surfaceColor = Theme.of(context).colorScheme.surface;
        final effectiveSourceColor = widget.sourceColor.a < 1.0
            ? Color.alphaBlend(widget.sourceColor, surfaceColor)
            : widget.sourceColor;
        final motionBlurSigma = _AnimSettings.motionBlurFor(t);
        Widget containerBox = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: borderRadius,
          child: ColoredBox(
            color: effectiveSourceColor,
            // 懒加载遮罩阶段：中央显示目标页面语义图标。
            child: !_contentVisible
                ? Center(child: _buildPlaceholder(context))
                : IgnorePointer(
                    // A completed animation can round to 0.9999999999999999.
                    ignoring: fadeIn < 1.0 - _epsilon,
                    child: content,
                  ),
          ),
        );
        if (motionBlurSigma > 0.01) {
          containerBox = ImageFiltered(
            imageFilter: AppImageFilters.quantizedBlur(motionBlurSigma),
            child: containerBox,
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            if (maskOpacity > _epsilon)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: maskOpacity),
                ),
              ),
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: containerBox,
            ),
          ],
        );
      },
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return widget.placeholderBuilder?.call(context) ??
        Icon(
          widget.placeholderIcon,
          size: 30,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.45),
        );
  }
}

class _SlideRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final _PageLayerRouteMode mode;

  // ignore: use_super_parameters
  _SlideRoute({required this.page, required this.mode, RouteSettings? settings})
    : super(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
        reverseTransitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: (_AnimSettings.duration * 0.75).round())
            : Duration.zero,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _SlideWidget(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      mode: mode,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}

class _SlideWidget extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final _PageLayerRouteMode mode;
  final Widget child;

  const _SlideWidget({
    required this.animation,
    required this.secondaryAnimation,
    required this.mode,
    required this.child,
  });

  @override
  State<_SlideWidget> createState() => _SlideWidgetState();
}

class _SlideWidgetState extends State<_SlideWidget> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    // 懒加载的占位与揭示由 _PageLayerTransition 统一处理。
    return _PageLayerTransition(
      animation: widget.animation,
      secondaryAnimation: widget.secondaryAnimation,
      mode: widget.mode,
      child: widget.child,
    );
  }
}

class _FadeRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  // ignore: use_super_parameters
  _FadeRoute({required this.page, RouteSettings? settings})
    : super(
        settings: settings,
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
        reverseTransitionDuration: _AnimSettings.animationsEnabled
            ? Duration(milliseconds: _AnimSettings.duration)
            : Duration.zero,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_AnimSettings.animationsEnabled) {
      return child;
    }
    final transition = _PageLayerTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      mode: _PageLayerRouteMode.fade,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: this, child: transition);
  }
}
