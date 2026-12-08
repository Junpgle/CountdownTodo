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
    with TickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;
  int _displayIndex = 0;
  int _prevIndex = 0;
  bool _showPrevious = false;

  @override
  void initState() {
    super.initState();
    _displayIndex = widget.index;
    _prevIndex = widget.index;
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    final curved = _ctrl.drive(CurveTween(curve: widget.curve));
    _fadeAnim = curved;
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.15, 0.0),
      end: Offset.zero,
    ).animate(curved);
    _ctrl.value = 1.0;
  }

  @override
  void didUpdateWidget(FadingIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _prevIndex = _displayIndex;
      _showPrevious = true;
      _ctrl.reverse().then((_) {
        if (mounted) {
          setState(() {
            _displayIndex = widget.index;
            _showPrevious = false;
          });
          _ctrl.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parentTickerEnabled = TickerMode.valuesOf(context).enabled;
    return ValueListenableBuilder<bool>(
      valueListenable: AndroidWindowRenderingPolicy.disableShaderContentFade,
      builder: (context, disableTransitions, child) {
        // A HyperOS freeform resize can suspend the ticker halfway through
        // the initial fade. Render the selected page directly in that mode so
        // the workbench cannot remain at opacity zero behind the bottom bar.
        if (disableTransitions) {
          return IndexedStack(
            index: widget.index,
            children: _tickerScopedChildren(
              activeIndex: widget.index,
              parentTickerEnabled: parentTickerEnabled,
            ),
          );
        }

        final activeIndex = _showPrevious ? _prevIndex : _displayIndex;
        final stack = IndexedStack(
          index: activeIndex,
          children: _tickerScopedChildren(
            activeIndex: activeIndex,
            parentTickerEnabled: parentTickerEnabled,
          ),
        );
        return AnimatedBuilder(
          animation: _ctrl,
          child: stack,
          builder: (context, child) {
            if (!_showPrevious && _ctrl.value >= 0.999) {
              return child!;
            }
            return FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(position: _slideAnim, child: child!),
            );
          },
        );
      },
    );
  }

  List<Widget> _tickerScopedChildren({
    required int activeIndex,
    required bool parentTickerEnabled,
  }) {
    return List<Widget>.generate(widget.children.length, (index) {
      return TickerMode(
        enabled: parentTickerEnabled && index == activeIndex,
        child: widget.children[index],
      );
    });
  }
}
