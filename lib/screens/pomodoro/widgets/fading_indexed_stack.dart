import 'package:flutter/material.dart';

import '../../../services/android_window_rendering_policy.dart';

class FadingIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;
  final Curve curve;

  const FadingIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 280),
    this.curve = Curves.easeInOut,
  });

  @override
  State<FadingIndexedStack> createState() => _FadingIndexedStackState();
}

class _FadingIndexedStackState extends State<FadingIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;
  late int _displayIndex;
  bool _reduceMotion = false;
  final _compactPolicy = AndroidWindowRenderingPolicy.disableShaderContentFade;

  bool get _skip =>
      _reduceMotion || _compactPolicy.value || widget.duration == Duration.zero;

  @override
  void initState() {
    super.initState();
    _displayIndex = widget.index;
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1,
    );
    _updateAnimations();
    _compactPolicy.addListener(_onCompactChange);
  }

  void _updateAnimations() {
    _fadeAnim = _ctrl.drive(CurveTween(curve: widget.curve));
    _slideAnim = Tween<Offset>(
      begin: const Offset(.15, 0),
      end: Offset.zero,
    ).animate(_fadeAnim);
  }

  void _settle() {
    _ctrl.value = 1;
    _displayIndex = widget.index;
  }

  // A HyperOS freeform resize may suspend the ticker halfway through the
  // fade. Cancel the pending switch as soon as this policy takes effect.
  void _onCompactChange() {
    if (_compactPolicy.value) setState(_settle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (_skip) _settle();
  }

  @override
  void didUpdateWidget(FadingIndexedStack old) {
    super.didUpdateWidget(old);
    _ctrl.duration = widget.duration;
    if (widget.curve != old.curve) _updateAnimations();
    if (_skip || _displayIndex >= widget.children.length) {
      _settle();
    } else if (old.index != widget.index) {
      if (_displayIndex == widget.index) {
        // A second tap returned to the still-visible page. Reverse in place.
        _ctrl.forward();
      } else {
        _ctrl.reverse().then((_) {
          if (!mounted) return;
          setState(() => _displayIndex = widget.index);
          _ctrl.forward();
        });
      }
    }
  }

  @override
  void dispose() {
    _compactPolicy.removeListener(_onCompactChange);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the same ancestors at both ends of the transition. Removing
    // them after a fade discards page-local state and restarts chart reveals.
    return IgnorePointer(
      ignoring: _displayIndex != widget.index,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: IndexedStack(
            index: _displayIndex,
            children: [
              for (var i = 0; i < widget.children.length; i++)
                TickerMode(
                  enabled: i == _displayIndex,
                  child: widget.children[i],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
