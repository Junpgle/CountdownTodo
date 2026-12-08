import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Renders Apple's native iOS 26+ `UIGlassEffect` behind a floating Flutter
/// control via `UiKitView`, without intercepting Flutter pointer events.
class NativeIosLiquidGlassSurface extends StatefulWidget {
  const NativeIosLiquidGlassSurface({
    super.key,
    required this.height,
    required this.margin,
    required this.borderRadius,
    required this.tint,
    required this.isDark,
    required this.shellOpacity,
    required this.useTopBarGlass,
    required this.allowChildOverflow,
    required this.child,
  });

  final double height;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final Color tint;
  final bool isDark;
  final double shellOpacity;
  final bool useTopBarGlass;
  final bool allowChildOverflow;
  final Widget child;

  @override
  State<NativeIosLiquidGlassSurface> createState() =>
      _NativeIosLiquidGlassSurfaceState();
}

class _NativeIosLiquidGlassSurfaceState
    extends State<NativeIosLiquidGlassSurface> {
  static const String _viewType = 'countdown_todo/native_liquid_glass';

  MethodChannel? _channel;
  Map<String, dynamic> _lastParams = const <String, dynamic>{};

  Map<String, dynamic> _buildParams() {
    final opacity = widget.shellOpacity.clamp(0.0, 1.0).toDouble();
    final subtleAlpha = (widget.tint.a * 0.55).clamp(0.0, 0.24).toDouble();
    final effectiveTint = widget.tint.withValues(alpha: subtleAlpha);
    return <String, dynamic>{
      'borderRadius': widget.borderRadius,
      'isDark': widget.isDark,
      'opacity': opacity,
      'style': widget.useTopBarGlass ? 'clear' : 'regular',
      'interactive': false,
      'tintArgb': effectiveTint.toARGB32(),
    };
  }

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('countdown_todo/native_liquid_glass_$viewId');
    _channel = channel;
    final params = _buildParams();
    _lastParams = params;
    unawaited(_pushUpdate(channel, params));
  }

  Future<void> _pushUpdate(
    MethodChannel channel,
    Map<String, dynamic> params,
  ) async {
    try {
      await channel.invokeMethod<void>('update', params);
    } on MissingPluginException {
      // View may already be disposed during a rapid route transition.
    } on PlatformException {
      // Ignore transient platform-view teardown races.
    }
  }

  @override
  void initState() {
    super.initState();
    _lastParams = _buildParams();
  }

  @override
  void didUpdateWidget(covariant NativeIosLiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextParams = _buildParams();
    if (!mapEquals(nextParams, _lastParams)) {
      _lastParams = nextParams;
      final channel = _channel;
      if (channel != null) {
        unawaited(_pushUpdate(channel, nextParams));
      }
    }
  }

  @override
  void dispose() {
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final creationParams = _buildParams();
    final childContent = widget.allowChildOverflow
        ? widget.child
        : ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: widget.child,
          );

    return RepaintBoundary(
      child: Container(
        height: widget.height,
        margin: widget.margin,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: widget.allowChildOverflow ? Clip.none : Clip.hardEdge,
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: UiKitView(
                  viewType: _viewType,
                  hitTestBehavior: PlatformViewHitTestBehavior.transparent,
                  creationParams: creationParams,
                  creationParamsCodec: const StandardMessageCodec(),
                  onPlatformViewCreated: _onPlatformViewCreated,
                ),
              ),
            ),
            childContent,
          ],
        ),
      ),
    );
  }
}
