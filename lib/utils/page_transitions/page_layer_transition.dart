part of '../page_transitions.dart';

enum _PageLayerRouteMode { scale, slideEnd, slideBottom, fade }

class _PageLayerMaterialPageTransitionsBuilder extends PageTransitionsBuilder {
  const _PageLayerMaterialPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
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
      mode: _PageLayerRouteMode.scale,
      child: child,
    );
    if (!_AnimSettings.usePredictiveBack) {
      return transition;
    }
    return _PredictiveBackGestureBridge<T>(route: route, child: transition);
  }
}

class _PredictiveBackGestureBridge<T> extends StatefulWidget {
  final PageRoute<T> route;
  final Widget child;

  const _PredictiveBackGestureBridge({
    required this.route,
    required this.child,
  });

  @override
  State<_PredictiveBackGestureBridge<T>> createState() =>
      _PredictiveBackGestureBridgeState<T>();
}

class _PredictiveBackGestureBridgeState<T>
    extends State<_PredictiveBackGestureBridge<T>>
    with WidgetsBindingObserver {
  bool get _canHandle =>
      _AnimSettings.usePredictiveBack &&
      widget.route.isCurrent &&
      widget.route.popGestureEnabled;

  /// Whether this bridge started the current gesture. The raw progress stays
  /// above zero through the committed pop so the exit transition keeps its
  /// rounded corners, and is reset when this route's subtree is disposed.
  bool _ownsGesture = false;

  double _routeProgressForBackGesture(PredictiveBackEvent backEvent) {
    final gestureProgress = backEvent.progress.clamp(0.0, 1.0);
    final visualPopProgress =
        gestureProgress * _predictiveBackMaxInteractiveProgress;
    return 1.0 - visualPopProgress;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    if (_ownsGesture) {
      _ownsGesture = false;
      // Unmount runs while the widget tree is locked — notifying listeners
      // (live transitions below this route) here would throw. Defer the
      // reset to the end of the frame.
      final ValueNotifier<double> progress = _predictiveBackGestureProgress;
      if (progress.value > 0.0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          progress.value = 0.0;
        });
      }
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _setGestureProgress(PredictiveBackEvent backEvent) {
    _predictiveBackGestureProgress.value = backEvent.progress.clamp(0.0, 1.0);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (!_canHandle) {
      return false;
    }
    _ownsGesture = true;
    _setGestureProgress(backEvent);
    widget.route.handleStartBackGesture(
      progress: _routeProgressForBackGesture(backEvent),
    );
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!widget.route.isCurrent) {
      return;
    }
    if (_ownsGesture) {
      _setGestureProgress(backEvent);
    }
    widget.route.handleUpdateBackGestureProgress(
      progress: _routeProgressForBackGesture(backEvent),
    );
  }

  @override
  void handleCancelBackGesture() {
    if (_ownsGesture) {
      _predictiveBackGestureProgress.value = 0.0;
      _ownsGesture = false;
    }
    if (!widget.route.isCurrent) {
      return;
    }
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    if (!widget.route.isCurrent) {
      return;
    }
    final navigator = widget.route.navigator;
    if (navigator == null) {
      return;
    }

    // Flutter's default TransitionRoute implementation reverses from the
    // controller upper bound on commit. For this route, the predictive gesture
    // has already driven the controller to the correct progress, so popping
    // directly avoids a visible jump back to the fully-open page state.
    navigator.pop();
    navigator.didStopUserGesture();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PageLayerTransition extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final _PageLayerRouteMode mode;
  final Widget child;

  const _PageLayerTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.mode,
    required this.child,
  });

  @override
  State<_PageLayerTransition> createState() => _PageLayerTransitionState();
}

class _PageLayerTransitionState extends State<_PageLayerTransition>
    with WidgetsBindingObserver {
  late CurvedAnimation _routeCurve;
  late CurvedAnimation _backgroundCurve;
  late Listenable _mergedAnimation;

  // Cached MediaQuery values — avoid calling MediaQuery.of(context) every frame.
  BorderRadius _cachedScreenCornerRadii = BorderRadius.circular(12.0);

  // Cached _AnimSettings values.
  late double _bgBlur;
  late double _bgMask;
  late bool _useScreenRadius;
  late bool _useMotionBlur;

  // Frame-skip cache.
  double _lastRoute = -1;
  double _lastBg = -1;
  double _lastGestureProgress = -1;
  Widget? _cachedFrame;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _cacheSettings();
    _AnimSettings.revision.addListener(_handleSettingsChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  void _handleSettingsChanged() {
    _cacheSettings();
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cacheMediaQuery();
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
  }

  void _cacheSettings() {
    _bgBlur = _AnimSettings.backgroundBlur;
    _bgMask = _AnimSettings.backgroundMask;
    _useScreenRadius = _AnimSettings.screenRadius;
    _useMotionBlur = _AnimSettings.motionBlur;
  }

  @override
  void didChangeMetrics() {
    _lastRoute = -1;
    _lastBg = -1;
    _lastGestureProgress = -1;
    _cachedFrame = null;
  }

  void _cacheMediaQuery() {
    _cachedScreenCornerRadii = _screenCornerRadiiForContext(context);
  }

  @override
  void didUpdateWidget(covariant _PageLayerTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _disposeAnimations();
      _initAnimations();
      _lastRoute = -1;
      _lastBg = -1;
      _lastGestureProgress = -1;
      _cachedFrame = null;
    } else if (oldWidget.child != widget.child ||
        oldWidget.mode != widget.mode) {
      _lastRoute = -1;
      _lastBg = -1;
      _lastGestureProgress = -1;
      _cachedFrame = null;
    }
  }

  void _initAnimations() {
    _routeCurve = CurvedAnimation(
      parent: widget.animation,
      curve: _pageLayerCurve,
      reverseCurve: _pageLayerCurve,
    );
    _backgroundCurve = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: _pageLayerCurve,
      reverseCurve: _pageLayerCurve,
    );
    _mergedAnimation = Listenable.merge(<Listenable>[
      _routeCurve,
      _backgroundCurve,
      // Rebuild when a predictive back gesture starts, moves or ends — the
      // raw progress drives clipping independently of the eased route value.
      _predictiveBackGestureProgress,
    ]);
  }

  void _disposeAnimations() {
    _routeCurve.dispose();
    _backgroundCurve.dispose();
  }

  @override
  void dispose() {
    _AnimSettings.revision.removeListener(_handleSettingsChanged);
    WidgetsBinding.instance.removeObserver(this);
    _disposeAnimations();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _buildRevealedBody();
  }

  Widget _buildRevealedBody() {
    // Wrap child ONCE outside builder — Flutter caches this as the
    // AnimatedBuilder.child parameter across frames.
    final wrappedChild = RepaintBoundary(child: widget.child);

    return AnimatedBuilder(
      animation: _mergedAnimation,
      child: wrappedChild,
      builder: (context, child) {
        final routeVal = _routeCurve.value;
        final bgVal = _backgroundCurve.value;
        final gestureProgress = _predictiveBackGestureProgress.value;

        // Frame-skip — return cached widget when animation is idle.
        if (routeVal == _lastRoute &&
            bgVal == _lastBg &&
            gestureProgress == _lastGestureProgress &&
            _cachedFrame != null) {
          return _cachedFrame!;
        }
        _lastRoute = routeVal;
        _lastBg = bgVal;
        _lastGestureProgress = gestureProgress;

        final backgroundProgress = bgVal.clamp(0.0, 1.0);
        final foregroundProgress = routeVal.clamp(0.0, 1.0);
        final isBackground = backgroundProgress > 0.0;

        Widget current = child ?? const SizedBox.shrink();

        if (isBackground) {
          final isReverse = widget.animation.status == AnimationStatus.reverse;
          current = _buildBackgroundPage(
            current,
            backgroundProgress,
            isReverse: isReverse,
          );
        }

        if (foregroundProgress < 1.0 ||
            widget.animation.status == AnimationStatus.reverse ||
            gestureProgress > 0.0) {
          current = _buildForegroundPage(
            current,
            foregroundProgress,
            gestureProgress: gestureProgress,
          );
        }

        _cachedFrame = current;
        return current;
      },
    );
  }

  Widget _buildBackgroundPage(
    Widget child,
    double progress, {
    required bool isReverse,
  }) {
    // Direct arithmetic with cached settings — avoids per-frame getter calls.
    final maskOpacity = _bgMask * progress;

    // Avoid per-frame Transform.scale on live background text trees, which
    // invalidates Impeller's glyph atlas every frame; use translation parallax.
    Widget current = progress > _epsilon
        ? FractionalTranslation(
            translation: widget.mode == _PageLayerRouteMode.slideEnd
                ? Offset(-0.08 * progress, 0.0)
                : Offset(0.0, -0.025 * progress),
            child: child,
          )
        : child;

    // Skip expensive ClipRRect + blur during reverse (pop) animation.
    if (!isReverse) {
      final clip = BorderRadius.lerp(
        BorderRadius.zero,
        _cachedScreenCornerRadii,
        progress,
      )!;
      if (_useScreenRadius && _hasVisibleCornerRadius(clip)) {
        current = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: clip,
          child: current,
        );
      }
      final blur = _bgBlur * progress;
      if (blur > 0.01) {
        current = ImageFiltered(
          imageFilter: AppImageFilters.quantizedBlur(blur),
          child: current,
        );
      }
    }

    if (maskOpacity <= _epsilon) return current;

    return Stack(
      fit: StackFit.expand,
      children: [
        current,
        IgnorePointer(
          child: ColoredBox(color: Color.fromRGBO(0, 0, 0, maskOpacity)),
        ),
      ],
    );
  }

  Widget _buildForegroundPage(
    Widget child,
    double progress, {
    required double gestureProgress,
  }) {
    final eased = progress;
    Widget current = child;

    // Rounded corners follow the "screen radius" animation setting
    // (_AnimSettings.screenRadius). During a predictive back gesture the page
    // shrinks into a floating layer, so keep the clip through both the drag
    // and the committed pop — [AnimationStatus.reverse] alone cannot be used,
    // because Flutter drives the drag by setting the controller value while
    // the status stays completed.
    final isReverse = widget.animation.status == AnimationStatus.reverse;
    if (_useScreenRadius && (!isReverse || gestureProgress > 0.0)) {
      final double cornerFactor;
      if (gestureProgress > 0.0) {
        // Follow the RAW gesture progress (not the eased route value, which
        // the curve flattens near 1.0): full screen radius at half drag,
        // held constant while the committed pop finishes.
        cornerFactor = (gestureProgress * 2.0).clamp(0.0, 1.0);
      } else {
        cornerFactor = (1.0 - eased).clamp(0.0, 1.0);
      }
      final corner = BorderRadius.lerp(
        BorderRadius.zero,
        _cachedScreenCornerRadii,
        cornerFactor,
      )!;
      if (_hasVisibleCornerRadius(corner)) {
        current = ClipRRect(
          clipBehavior: Clip.hardEdge,
          borderRadius: corner,
          child: current,
        );
      }
    }

    switch (widget.mode) {
      case _PageLayerRouteMode.scale:
        // Use translation + fade without per-frame scale on live text so
        // Impeller keeps its glyph atlas warm across transition frames.
        final d = (1.0 - eased) * 0.045;
        final opacity = 0.75 + 0.25 * eased;
        if (d > _epsilon) {
          current = FractionalTranslation(
            translation: Offset(0.0, d),
            child: current,
          );
        }
        current = opacity < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(opacity),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
      case _PageLayerRouteMode.slideEnd:
      case _PageLayerRouteMode.slideBottom:
        final isEnd = widget.mode == _PageLayerRouteMode.slideEnd;
        // Direct arithmetic: offset component = 1.0 - eased
        final d = 1.0 - eased;
        if (d > _epsilon) {
          current = FractionalTranslation(
            translation: isEnd ? Offset(d, 0.0) : Offset(0.0, d),
            child: current,
          );
        }
        final opacity = 0.9 + 0.1 * eased;
        current = opacity < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(opacity),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
      case _PageLayerRouteMode.fade:
        current = eased < 1.0 - _epsilon
            ? FadeTransition(
                opacity: AlwaysStoppedAnimation(eased),
                child: current,
              )
            : current;
        return _withMotionBlur(current, eased);
    }
  }

  Widget _withMotionBlur(Widget child, double progress) {
    if (!_useMotionBlur) return child;
    final sigma = _AnimSettings.motionBlurFor(progress);
    if (sigma <= 0.01) return child;
    return ImageFiltered(
      imageFilter: AppImageFilters.quantizedBlur(sigma),
      child: child,
    );
  }
}
