import 'package:flutter/widgets.dart';

/// Optionally keeps a visited homepage section mounted after it leaves the list
/// cache. Platforms that opt out can reuse their loaded data through the
/// dashboard section cache and let the list release the section subtree.
class HomeDashboardScrollSection extends StatefulWidget {
  const HomeDashboardScrollSection({
    super.key,
    required this.child,
    this.keepAlive = true,
  });

  final Widget child;
  final bool keepAlive;

  @override
  State<HomeDashboardScrollSection> createState() =>
      _HomeDashboardScrollSectionState();
}

class _HomeDashboardScrollSectionState extends State<HomeDashboardScrollSection>
    with AutomaticKeepAliveClientMixin<HomeDashboardScrollSection> {
  @override
  bool get wantKeepAlive => widget.keepAlive;

  @override
  void didUpdateWidget(covariant HomeDashboardScrollSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.keepAlive != widget.keepAlive) updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Keep both visited pages mounted, with one instance of each keyed section
/// even if the user reverses the switch before its transition ends.
class HomeDashboardTabs extends StatefulWidget {
  const HomeDashboardTabs({
    super.key,
    required this.home,
    required this.focus,
    required this.showFocus,
    required this.animate,
  });

  final Widget home;
  final Widget? focus;
  final bool showFocus;
  final bool animate;

  @override
  State<HomeDashboardTabs> createState() => _HomeDashboardTabsState();
}

class _HomeDashboardTabsState extends State<HomeDashboardTabs>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 240),
    value: widget.showFocus ? 1 : 0,
  );
  late final _focus = _controller.drive(
    CurveTween(curve: Curves.easeInOutCubic),
  );
  late final _home = ReverseAnimation(_focus);
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    // Offstage the outgoing list once the transition reaches either end.
    if (!status.isAnimating) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (_reduced) _controller.value = widget.showFocus ? 1 : 0;
  }

  @override
  void didUpdateWidget(HomeDashboardTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_reduced || !widget.animate) {
      _controller.value = widget.showFocus ? 1 : 0;
    } else if (oldWidget.showFocus != widget.showFocus) {
      if (widget.showFocus) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  Widget _pane(
    Widget page,
    Animation<double> opacity,
    bool active,
    double direction,
  ) => Offstage(
    offstage: !active && !_controller.isAnimating,
    child: IgnorePointer(
      ignoring: !active,
      child: ExcludeFocus(
        excluding: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: FadeTransition(
            opacity: opacity,
            child: SlideTransition(
              position: opacity.drive(
                Tween(begin: Offset(.035 * direction, 0), end: Offset.zero),
              ),
              child: TickerMode(enabled: active, child: page),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _pane(widget.home, _home, !widget.showFocus, -1),
      if (widget.focus != null)
        _pane(widget.focus!, _focus, widget.showFocus, 1),
    ],
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
