import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../services/liquid_glass_effect_service.dart';
import '../services/native_ios_liquid_glass_service.dart';
import '../utils/app_image_filters.dart';
import '../utils/app_platform.dart';
import 'native_ios_liquid_glass_surface.dart';
import 'optional_liquid_glass_backdrop.dart';

export 'optional_liquid_glass_backdrop.dart';

@visibleForTesting
GlassQuality liquidGlassPanelQualityFor(LiquidGlassEffectMode mode) {
  return mode == LiquidGlassEffectMode.enhanced
      ? GlassQuality.standard
      : GlassQuality.minimal;
}

@visibleForTesting
GlassQuality liquidGlassSurfaceQualityFor(LiquidGlassEffectMode mode) {
  return liquidGlassQualityForMode(mode);
}

@visibleForTesting
double liquidGlassPanelBackerOpacityFor(
  LiquidGlassEffectMode mode, {
  required bool isDark,
}) {
  final enhanced = mode == LiquidGlassEffectMode.enhanced;
  // White foreground content over photography needs a neutral dark dim rather
  // than an opaque light veil. Keep the light treatment stronger because dark
  // foreground content needs more separation from a busy backdrop.
  return isDark ? (enhanced ? 0.35 : 0.28) : (enhanced ? 0.58 : 0.52);
}

@visibleForTesting
double liquidGlassAdaptiveStaticOpacityFor({required bool isDark}) {
  return isDark ? 0.34 : 0.55;
}

@visibleForTesting
double liquidGlassHighContrastStaticOpacityFor({required bool isDark}) {
  // Dense-content surfaces (folders, lists) need a stronger fill than chip-like
  // adaptive cards, while still staying translucent enough to read as glass.
  return isDark ? 0.76 : 0.84;
}

@visibleForTesting
double liquidGlassSurfaceBackerOpacityFor(
  LiquidGlassEffectMode mode, {
  required bool isDark,
}) {
  final enhanced = mode == LiquidGlassEffectMode.enhanced;
  return isDark ? (enhanced ? 0.56 : 0.5) : (enhanced ? 0.64 : 0.58);
}

/// Rendering strategy for content-sized, potentially repeated glass panels.
enum OptionalLiquidGlassPanelMode {
  /// A single shader-free frosted layer with live backdrop blur.
  frosted,

  /// A card that follows the user's quality preference.
  ///
  /// Standard mode uses a translucent material with the regular blur path.
  /// Enhanced mode promotes the card to a live grouped blur where supported.
  /// Android scrollables, wide Android layouts, and the disabled Windows
  /// default use static material to avoid repeated backdrop sampling.
  adaptiveRepeated,

  /// A translucent material treatment without backdrop sampling.
  ///
  /// Use this for repeated cards in scroll views. Multiple backdrop filters
  /// compound quickly on Android GPUs even when each filter is inexpensive.
  staticMaterial,
}

@visibleForTesting
bool liquidGlassUsesGroupedBackdropFor(
  LiquidGlassEffectMode effectMode,
  OptionalLiquidGlassPanelMode panelMode,
) {
  return effectMode == LiquidGlassEffectMode.enhanced &&
      panelMode == OptionalLiquidGlassPanelMode.adaptiveRepeated &&
      !AppPlatform.isWindows;
}

/// Uses static translucent / pre-blurred chrome on Android wide layouts
/// (e.g., 120 Hz tablets) in Standard mode when an ancestor backdrop scope is
/// mounted so scrolled chrome stays below the GPU saveLayer cliff.
bool liquidGlassPrefersStaticChromeFor({
  required bool isAndroid,
  required double viewportWidth,
  required LiquidGlassEffectMode mode,
  required bool hasBackdropScope,
}) {
  return isAndroid &&
      viewportWidth >= 768 &&
      mode == LiquidGlassEffectMode.standard &&
      hasBackdropScope;
}

/// Keeps real live frosted blur on Android wide chrome (both Standard and
/// Enhanced) using shared `BackdropFilter.grouped` and direct color alpha
/// modulation instead of per-button fragment shaders and `Opacity` layers.
@visibleForTesting
bool liquidGlassPrefersGroupedFrostedChromeFor({
  required bool isAndroid,
  required double viewportWidth,
  required bool hasBackdropScope,
}) {
  return isAndroid && viewportWidth >= 768 && hasBackdropScope;
}

/// Whether every corner of [radius] shares the same circular value, which is
/// the only per-corner-free shape the superellipse clip renders faithfully.
bool _hasUniformRadius(BorderRadiusGeometry radius) {
  if (radius is! BorderRadius) return false;
  final value = radius.topLeft.x;
  return radius.topLeft.y == value &&
      radius.topRight.x == value &&
      radius.topRight.y == value &&
      radius.bottomLeft.x == value &&
      radius.bottomLeft.y == value &&
      radius.bottomRight.x == value &&
      radius.bottomRight.y == value;
}

/// Isolates a glass-heavy scrollable and provides one shared backdrop group.
///
/// Any grouped backdrop filters in the subtree share the engine's single
/// backdrop input instead of creating independent captures.
class OptionalLiquidGlassScrollOptimizer extends StatelessWidget {
  const OptionalLiquidGlassScrollOptimizer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BackdropGroup(child: child);
  }
}

/// Marks content rendered inside one of the app's modal overlay surfaces.
///
/// The outer surface already samples and blurs the backdrop. Panels inside
/// that route should use translucent material instead of adding another
/// backdrop capture over the same moving page.
class OptionalLiquidGlassOverlayScope extends InheritedWidget {
  const OptionalLiquidGlassOverlayScope({
    super.key,
    required super.child,
    this.hasOuterSurface = false,
  });

  /// Whether the overlay route already draws the sheet's rounded surface.
  final bool hasOuterSurface;

  static bool isActive(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<
            OptionalLiquidGlassOverlayScope
          >() !=
      null;

  static bool hasOuterSurfaceFor(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<OptionalLiquidGlassOverlayScope>();
    return scope?.hasOuterSurface ?? false;
  }

  @override
  bool updateShouldNotify(OptionalLiquidGlassOverlayScope oldWidget) =>
      hasOuterSurface != oldWidget.hasOuterSurface;
}

Widget _buildGlassBackdropChild({
  required OptionalLiquidGlassBackdropScope? backdropScope,
  required ui.ImageFilter blurFilter,
  required Widget child,
}) {
  if (backdropScope != null && backdropScope.isSolidBackground) {
    return child;
  }
  final blurredListenable = backdropScope?.blurredWallpaperListenable;
  if (blurredListenable != null) {
    return ValueListenableBuilder<PreblurredWallpaperSnapshot?>(
      valueListenable: blurredListenable,
      child: child,
      builder: (context, snapshot, cachedChild) {
        final content = cachedChild!;
        if (snapshot == null) {
          return BackdropFilter.grouped(filter: blurFilter, child: content);
        }
        return Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Positioned.fill(
              child: RepaintBoundary(
                child: PreblurredWallpaperFill(
                  snapshotListenable: blurredListenable,
                  viewportKey: backdropScope!.viewportKey,
                ),
              ),
            ),
            content,
          ],
        );
      },
    );
  }
  return BackdropFilter.grouped(filter: blurFilter, child: child);
}

/// A content-sized glass panel for shared cards, drawers, and compact controls.
///
/// Single prominent panels use the package's shader-free frosted tier. Repeated
/// cards can opt into [OptionalLiquidGlassPanelMode.adaptiveRepeated] to follow
/// the user-selected quality without forcing an expensive filter in standard
/// mode. Prominent static surfaces such as the bottom navigation bar use the
/// dedicated component below. The fallback is returned unchanged when the
/// global effect is disabled.
class OptionalLiquidGlassPanel extends StatelessWidget {
  const OptionalLiquidGlassPanel({
    super.key,
    required this.child,
    required this.fallback,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius = 20,
    this.borderRadiusGeometry,
    this.circular = false,
    this.highContrast = false,
    this.tint,
    this.isDark,
    this.clipBehavior = Clip.antiAlias,
    this.mode = OptionalLiquidGlassPanelMode.frosted,
    this.staticMaterialOpacity,
  });

  final Widget child;
  final Widget fallback;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;

  /// Per-corner override for shapes the uniform [borderRadius] cannot express
  /// (e.g. a card whose top corners are rounded but bottom corners square so
  /// it merges flush into an attached sheet). Supported by the static
  /// material and grouped backdrop tiers; the frosted GlassContainer tier
  /// falls back to the uniform radius.
  final BorderRadiusGeometry? borderRadiusGeometry;
  final bool circular;

  /// Boosts the fill opacity so dense text stays legible over busy backdrops
  /// while the blur and tint still read as glass. Use for content-bearing
  /// surfaces (folders, lists), not for chips or decorative panels.
  final bool highContrast;
  final Color? tint;
  final bool? isDark;
  final Clip clipBehavior;
  final OptionalLiquidGlassPanelMode mode;
  final double? staticMaterialOpacity;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LiquidGlassEffectConfiguration>(
      valueListenable: LiquidGlassEffectService.configurationListenable,
      builder: (context, configuration, _) {
        final useStaticWindowsMaterial =
            AppPlatform.isWindows && !configuration.enabled;
        if (!configuration.enabled && !useStaticWindowsMaterial) {
          return fallback;
        }

        final colorScheme = Theme.of(context).colorScheme;
        final dark = isDark ?? colorScheme.brightness == Brightness.dark;
        final enhanced = configuration.mode == LiquidGlassEffectMode.enhanced;
        final effectiveClipBehavior =
            AppPlatform.isWindows && clipBehavior == Clip.antiAlias
            ? Clip.hardEdge
            : clipBehavior;
        final useStaticOverlayMaterial =
            OptionalLiquidGlassOverlayScope.isActive(context);
        final tintSource = tint ?? colorScheme.primary;
        final neutralBase = dark
            ? const Color(0xFF16181D)
            : colorScheme.surface;
        final resolvedTint = Color.alphaBlend(
          tintSource.withValues(
            alpha: tint == null ? 0.06 : (dark ? 0.12 : 0.1),
          ),
          neutralBase,
        ).withValues(alpha: dark ? 0.24 : 0.3);

        final backdropScope = OptionalLiquidGlassBackdropScope.maybeOf(context);
        final isSolidScopedBackdrop =
            backdropScope != null && backdropScope.isSolidBackground;
        final useStaticMaterial =
            mode == OptionalLiquidGlassPanelMode.staticMaterial ||
            useStaticOverlayMaterial ||
            useStaticWindowsMaterial ||
            (mode == OptionalLiquidGlassPanelMode.adaptiveRepeated &&
                !enhanced);
        // Per-corner radii are only expressible by the tiers that clip with
        // BorderRadius; the superellipse shader shape needs a uniform radius.
        final resolvedRadius =
            borderRadiusGeometry ?? BorderRadius.circular(borderRadius);
        final hasUniformRadius = !circular && _hasUniformRadius(resolvedRadius);
        if (useStaticMaterial) {
          final isAdaptiveCard =
              mode == OptionalLiquidGlassPanelMode.adaptiveRepeated;
          // The Windows default keeps the static fallback while Liquid Glass
          // is off. Turning the setting on restores the standard glass path;
          // repeated standard cards still use their shared blur treatment
          // unless an ancestor backdrop scope guarantees a solid background.
          final shouldBlur =
              mode != OptionalLiquidGlassPanelMode.staticMaterial &&
              !useStaticOverlayMaterial &&
              !useStaticWindowsMaterial &&
              !isSolidScopedBackdrop;
          final blurFilter = configuration.blurFilter;
          final originalOpacity =
              staticMaterialOpacity ??
              (isAdaptiveCard
                  ? (highContrast
                        ? liquidGlassHighContrastStaticOpacityFor(isDark: dark)
                        : liquidGlassAdaptiveStaticOpacityFor(isDark: dark))
                  : (dark ? 0.58 : 0.72));
          final materialOpacity = liquidGlassBackerOpacity(
            originalOpacity,
            configuration,
          );
          final baseColor = Color.alphaBlend(
            resolvedTint.withValues(alpha: dark ? 0.18 : 0.12),
            neutralBase,
          ).withValues(alpha: materialOpacity);
          final highlightBase = dark ? Colors.white : Colors.white;
          final highlightColor =
              Color.alphaBlend(
                highlightBase.withValues(alpha: dark ? 0.08 : 0.14),
                baseColor.withValues(alpha: 1),
              ).withValues(
                alpha: liquidGlassBackerOpacity(
                  (originalOpacity + (dark ? 0.03 : 0.04))
                      .clamp(0.0, 1.0)
                      .toDouble(),
                  configuration,
                ),
              );
          final shadow = <BoxShadow>[
            BoxShadow(
              color: (dark ? Colors.black : colorScheme.shadow).withValues(
                alpha: dark ? (shouldBlur ? 0.25 : 0.12) : 0.06,
              ),
              blurRadius: shouldBlur ? 16 : 12,
              offset: const Offset(0, 4),
            ),
          ];
          final decoration = BoxDecoration(
            shape: circular ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circular ? null : resolvedRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[highlightColor, baseColor],
            ),
            border: Border.all(
              color: (dark ? Colors.white : Colors.black).withValues(
                alpha: dark ? 0.20 : 0.10,
              ),
              width: 0.8,
            ),
            boxShadow: shouldBlur ? null : shadow,
          );

          if (!shouldBlur) {
            return Container(
              key: const ValueKey<String>('optional-liquid-glass-static-panel'),
              width: width,
              height: height,
              padding: padding,
              margin: margin,
              clipBehavior: effectiveClipBehavior,
              decoration: decoration,
              child: child,
            );
          }

          final innerChild = useStaticOverlayMaterial
              ? child
              : OptionalLiquidGlassOverlayScope(
                  hasOuterSurface: false,
                  child: child,
                );
          final filtered = _buildGlassBackdropChild(
            backdropScope: backdropScope,
            blurFilter: blurFilter,
            child: Container(
              key: const ValueKey<String>('optional-liquid-glass-static-panel'),
              width: width,
              height: height,
              padding: padding,
              decoration: decoration,
              child: innerChild,
            ),
          );
          final clipped = circular
              ? ClipOval(clipBehavior: effectiveClipBehavior, child: filtered)
              : hasUniformRadius
              ? ClipRSuperellipse(
                  borderRadius: resolvedRadius as BorderRadius,
                  clipBehavior: effectiveClipBehavior,
                  child: filtered,
                )
              : ClipRRect(
                  borderRadius: resolvedRadius,
                  clipBehavior: effectiveClipBehavior,
                  child: filtered,
                );
          return Container(
            margin: margin,
            decoration: BoxDecoration(
              shape: circular ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circular ? null : resolvedRadius,
              boxShadow: shadow,
            ),
            child: clipped,
          );
        }

        if (liquidGlassUsesGroupedBackdropFor(configuration.mode, mode)) {
          // Flutter can batch sibling backdrop filters carrying the same
          // BackdropKey into one blur operation. This keeps a real, live
          // frosted background throughout a 120 Hz scroll gesture without
          // paying one offscreen blur + fragment shader pass per visible card.
          final baseColor =
              Color.alphaBlend(
                resolvedTint.withValues(alpha: dark ? 0.2 : 0.14),
                neutralBase,
              ).withValues(
                alpha: liquidGlassBackerOpacity(
                  highContrast ? (dark ? 0.5 : 0.6) : (dark ? 0.32 : 0.44),
                  configuration,
                ),
              );
          final highlightBase = dark
              ? colorScheme.surfaceBright
              : colorScheme.surfaceContainerHighest;
          final highlightColor =
              Color.alphaBlend(
                highlightBase.withValues(alpha: dark ? 0.12 : 0.18),
                baseColor.withValues(alpha: 1),
              ).withValues(
                alpha: liquidGlassBackerOpacity(
                  highContrast ? (dark ? 0.56 : 0.68) : (dark ? 0.38 : 0.5),
                  configuration,
                ),
              );
          final decoration = BoxDecoration(
            shape: circular ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circular ? null : resolvedRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[highlightColor, baseColor],
            ),
            border: Border.all(
              color: (dark ? Colors.white : colorScheme.outlineVariant)
                  .withValues(alpha: dark ? 0.22 : 0.45),
              width: 0.8,
            ),
            boxShadow: (AppPlatform.isAndroid && backdropScope != null)
                ? null
                : <BoxShadow>[
                    BoxShadow(
                      color: (dark ? Colors.black : colorScheme.shadow)
                          .withValues(alpha: dark ? 0.25 : 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
          );
          final filtered = _buildGlassBackdropChild(
            backdropScope: backdropScope,
            blurFilter: configuration.blurFilter,
            child: Container(
              key: const ValueKey<String>(
                'optional-liquid-glass-grouped-panel',
              ),
              width: width,
              height: height,
              padding: padding,
              decoration: decoration,
              child: OptionalLiquidGlassOverlayScope(
                hasOuterSurface: false,
                child: child,
              ),
            ),
          );
          // ClipRSuperellipse only renders uniform radii faithfully; per-corner
          // shapes fall back to an anti-aliased rounded rect.
          final clipped = circular
              ? ClipOval(clipBehavior: effectiveClipBehavior, child: filtered)
              : hasUniformRadius
              ? ClipRSuperellipse(
                  borderRadius: resolvedRadius as BorderRadius,
                  clipBehavior: effectiveClipBehavior,
                  child: filtered,
                )
              : ClipRRect(
                  borderRadius: resolvedRadius,
                  clipBehavior: effectiveClipBehavior,
                  child: filtered,
                );
          return Container(margin: margin, child: clipped);
        }

        return RepaintBoundary(
          child: GlassContainer(
            width: width,
            height: height,
            padding: padding,
            margin: margin,
            shape: circular
                ? const LiquidOval()
                : LiquidRoundedSuperellipse(borderRadius: borderRadius),
            settings: LiquidGlassSettings(
              bodyMode: GlassBodyMode.clear,
              glassColor: resolvedTint,
              thickness: enhanced ? 24 : 18,
              blur: configuration.blurSigma,
              chromaticAberration: enhanced ? 0.008 : 0.004,
              lightIntensity: enhanced
                  ? (dark ? 0.72 : 0.6)
                  : (dark ? 0.58 : 0.46),
              ambientStrength: enhanced
                  ? (dark ? 0.22 : 0.16)
                  : (dark ? 0.16 : 0.1),
              fresnelStrength: enhanced ? 0.94 : 0.78,
              refractiveIndex: enhanced ? 1.2 : 1.12,
              saturation: enhanced ? 1.06 : 0.95,
              standardOpacityMultiplier: dark ? 0.62 : 0.5,
              shadowElevation: enhanced ? 1.4 : 0.8,
              backerColor: resolvedTint.withValues(
                alpha: liquidGlassBackerOpacity(
                  liquidGlassPanelBackerOpacityFor(
                    configuration.mode,
                    isDark: dark,
                  ),
                  configuration,
                ),
              ),
            ),
            useOwnLayer: true,
            quality: liquidGlassPanelQualityFor(configuration.mode),
            clipBehavior: clipBehavior,
            child: child,
          ),
        );
      },
    );
  }
}

/// Uses the Liquid Glass renderer only when the user has enabled it, otherwise
/// returning the caller's existing platform-aware implementation unchanged.
///
/// Enhanced mode pins the prominent surface (floating bottom bar) to a single,
/// consistent live frosted-glass rendering: one real-time backdrop blur with a
/// specular white rim. This avoids the premium pipeline's per-frame backdrop
/// texture recapture while content scrolls beneath the bar — the dominant
/// raster cost of a scrolling glass dashboard, and prone to desync that made
/// the glass appear to vanish mid-fling — while keeping the same glassy read
/// in every frame. Standard mode keeps the lightweight shader container.
class OptionalLiquidGlassSurface extends StatelessWidget {
  const OptionalLiquidGlassSurface({
    super.key,
    required this.child,
    required this.fallback,
    required this.height,
    required this.margin,
    required this.borderRadius,
    required this.tint,
    required this.isDark,
    this.haloColor,
    this.haloOpacity,
    this.backerOpacity,
    this.shellOpacity = 1.0,
    this.useTopBarGlass = false,
    this.allowChildOverflow = false,
  });

  final Widget child;
  final Widget fallback;
  final double height;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final Color tint;
  final bool isDark;

  /// Scales the outer colored halo without changing the glass fill. Top-bar
  /// controls use a restrained value so their material follows the page
  /// surface instead of leaving a detached shadow stain behind.
  final double? haloOpacity;
  final Color? haloColor;

  /// Optional opacity for the neutral pad behind the glass. Small controls
  /// can use a lighter pad so the backdrop remains visible through the lens.
  final double? backerOpacity;

  /// Modulates surface fill, border, optical highlights, and halo alpha in
  /// place without inserting an offscreen [Opacity] `saveLayer` ancestor.
  final double shellOpacity;

  /// Uses the low-distortion, page-derived liquid-glass recipe reserved for
  /// small top-bar controls. It still renders through [GlassContainer]; this
  /// only changes the shader settings so a small lens does not become a gray
  /// disk over dark text.
  final bool useTopBarGlass;

  /// Paints [child] above the clipped glass shell so elevated controls can
  /// extend beyond the surface without losing their shadow or refraction rim.
  final bool allowChildOverflow;

  @override
  Widget build(BuildContext context) {
    final backdropScope = OptionalLiquidGlassBackdropScope.maybeOf(context);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    return ValueListenableBuilder<LiquidGlassEffectConfiguration>(
      valueListenable: LiquidGlassEffectService.configurationListenable,
      builder: (context, configuration, _) {
        final useStaticWindowsMaterial =
            AppPlatform.isWindows && !configuration.enabled;
        if (!configuration.enabled && !useStaticWindowsMaterial) {
          return fallback;
        }
        final enhanced = configuration.mode == LiquidGlassEffectMode.enhanced;
        final clampedOpacity = shellOpacity.clamp(0.0, 1.0).toDouble();
        final useStaticOverlayMaterial =
            OptionalLiquidGlassOverlayScope.isActive(context);

        if (AppPlatform.isIOS &&
            !useStaticOverlayMaterial &&
            clampedOpacity > 0.001) {
          return ValueListenableBuilder<bool>(
            valueListenable: NativeIosLiquidGlassService.supportedListenable,
            builder: (context, _, _) {
              if (NativeIosLiquidGlassService.isSupported) {
                return NativeIosLiquidGlassSurface(
                  height: height,
                  margin: margin,
                  borderRadius: borderRadius,
                  tint: tint,
                  isDark: isDark,
                  shellOpacity: clampedOpacity,
                  useTopBarGlass: useTopBarGlass,
                  allowChildOverflow: allowChildOverflow,
                  child: child,
                );
              }
              return _buildFlutterSurface(
                context,
                configuration: configuration,
                backdropScope: backdropScope,
                viewportWidth: viewportWidth,
                enhanced: enhanced,
                clampedOpacity: clampedOpacity,
                useStaticWindowsMaterial: useStaticWindowsMaterial,
              );
            },
          );
        }

        return _buildFlutterSurface(
          context,
          configuration: configuration,
          backdropScope: backdropScope,
          viewportWidth: viewportWidth,
          enhanced: enhanced,
          clampedOpacity: clampedOpacity,
          useStaticWindowsMaterial: useStaticWindowsMaterial,
        );
      },
    );
  }

  Widget _buildFlutterSurface(
    BuildContext context, {
    required LiquidGlassEffectConfiguration configuration,
    required OptionalLiquidGlassBackdropScope? backdropScope,
    required double viewportWidth,
    required bool enhanced,
    required double clampedOpacity,
    required bool useStaticWindowsMaterial,
  }) {
    if (useStaticWindowsMaterial) {
      // Windows uses this no-blur material only while Liquid Glass is
      // disabled; opting in restores the standard glass implementation
      // below. Windows keeps fixed floating controls on the cached material
      // path while content scrolls behind them.
      final staticShell = OptionalLiquidGlassPanel(
        height: height,
        borderRadius: borderRadius,
        tint: tint.withValues(alpha: tint.a * clampedOpacity),
        isDark: isDark,
        mode: OptionalLiquidGlassPanelMode.staticMaterial,
        staticMaterialOpacity:
            (useTopBarGlass
                ? (backerOpacity ?? (isDark ? 0.34 : 0.42))
                : liquidGlassAdaptiveStaticOpacityFor(isDark: isDark)) *
            clampedOpacity,
        fallback: fallback,
        child: allowChildOverflow ? const SizedBox.expand() : child,
      );

      return _wrapSurfaceHaloShell(
        height: height,
        margin: margin,
        borderRadius: borderRadius,
        tint: tint,
        haloColor: haloColor,
        haloOpacity: (haloOpacity ?? 1.0) * clampedOpacity,
        shadowColor: Theme.of(context).colorScheme.shadow,
        isDark: isDark,
        allowChildOverflow: allowChildOverflow,
        surfaceShell: staticShell,
        child: child,
      );
    }

    if (liquidGlassPrefersGroupedFrostedChromeFor(
      isAndroid: AppPlatform.isAndroid,
      viewportWidth: viewportWidth,
      hasBackdropScope: backdropScope != null,
    )) {
      return _FrostedGlassSurface(
        height: height,
        margin: margin,
        borderRadius: borderRadius,
        tint: tint,
        haloColor: haloColor,
        haloOpacity: haloOpacity,
        isDark: isDark,
        backerOpacity: backerOpacity,
        shellOpacity: clampedOpacity,
        useTopBarGlass: useTopBarGlass,
        configuration: configuration,
        allowChildOverflow: allowChildOverflow,
        child: child,
      );
    }

    if (liquidGlassPrefersStaticChromeFor(
      isAndroid: AppPlatform.isAndroid,
      viewportWidth: viewportWidth,
      mode: configuration.mode,
      hasBackdropScope: backdropScope != null,
    )) {
      return _StaticTranslucentGlassSurface(
        height: height,
        margin: margin,
        borderRadius: borderRadius,
        tint: tint,
        haloColor: haloColor,
        haloOpacity: haloOpacity,
        isDark: isDark,
        backerOpacity: backerOpacity,
        shellOpacity: clampedOpacity,
        useTopBarGlass: useTopBarGlass,
        configuration: configuration,
        backdropScope: backdropScope,
        allowChildOverflow: allowChildOverflow,
        child: child,
      );
    }

    if (useTopBarGlass) {
      return _TopBarLiquidGlassSurface(
        height: height,
        margin: margin,
        borderRadius: borderRadius,
        tint: tint,
        haloColor: haloColor,
        haloOpacity: haloOpacity,
        isDark: isDark,
        backerOpacity: backerOpacity,
        shellOpacity: clampedOpacity,
        configuration: configuration,
        allowChildOverflow: allowChildOverflow,
        child: child,
      );
    }

    // One consistent frosted-glass treatment: a single live backdrop blur
    // samples the moving backdrop every frame without the premium
    // pipeline's texture capture, so scrolling stays smooth and the glass
    // never flickers away.
    if (enhanced) {
      return _FrostedGlassSurface(
        height: height,
        margin: margin,
        borderRadius: borderRadius,
        tint: tint,
        haloColor: haloColor,
        haloOpacity: haloOpacity,
        isDark: isDark,
        backerOpacity: backerOpacity,
        shellOpacity: clampedOpacity,
        configuration: configuration,
        allowChildOverflow: allowChildOverflow,
        child: child,
      );
    }

    // Keep saturation at 1.0 so Standard GlassContainer uses a single
    // ImageFilter.blur pass rather than ImageFilter.compose(ColorMatrix).
    final effectiveBackerAlpha =
        liquidGlassBackerOpacity(
          backerOpacity ??
              liquidGlassSurfaceBackerOpacityFor(
                configuration.mode,
                isDark: isDark,
              ),
          configuration,
        ) *
        clampedOpacity;
    final glassShell = GlassContainer(
      height: height,
      shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
      settings: LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: tint.withValues(alpha: tint.a * clampedOpacity),
        thickness: 20,
        blur: (configuration.blurSigma * 1.8).clamp(1.5, 12.0),
        chromaticAberration: 0.006,
        lightIntensity: (isDark ? 0.62 : 0.48) * clampedOpacity,
        ambientStrength: (isDark ? 0.18 : 0.1) * clampedOpacity,
        fresnelStrength: 0.85 * clampedOpacity,
        refractiveIndex: 1.14,
        saturation: 1.0,
        standardOpacityMultiplier: clampedOpacity,
        shadowElevation: 1.0 * clampedOpacity,
        // Keep the refraction, but place a stronger neutral pad behind it
        // so busy wallpapers cannot compete with tab labels/icons.
        backerColor: tint.withValues(alpha: effectiveBackerAlpha),
      ),
      useOwnLayer: true,
      quality: liquidGlassSurfaceQualityFor(configuration.mode),
      clipBehavior: Clip.antiAlias,
      child: allowChildOverflow ? const SizedBox.expand() : child,
    );

    return _wrapSurfaceHaloShell(
      height: height,
      margin: margin,
      borderRadius: borderRadius,
      tint: tint,
      haloColor: haloColor,
      haloOpacity: (haloOpacity ?? 1.0) * clampedOpacity,
      shadowColor: Theme.of(context).colorScheme.shadow,
      isDark: isDark,
      allowChildOverflow: allowChildOverflow,
      surfaceShell: glassShell,
      child: child,
    );
  }
}

Widget _wrapSurfaceHaloShell({
  required double height,
  required EdgeInsetsGeometry margin,
  required double borderRadius,
  required Color tint,
  required Color? haloColor,
  required double? haloOpacity,
  required Color shadowColor,
  required bool isDark,
  required bool allowChildOverflow,
  required Widget surfaceShell,
  required Widget child,
}) {
  return RepaintBoundary(
    child: Container(
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: _surfaceHaloShadows(
          haloColor: haloColor ?? tint,
          shadowColor: shadowColor,
          isDark: isDark,
          haloOpacity: haloOpacity,
        ),
      ),
      child: allowChildOverflow
          ? Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: <Widget>[surfaceShell, child],
            )
          : surfaceShell,
    ),
  );
}

class _StaticTranslucentGlassSurface extends StatelessWidget {
  const _StaticTranslucentGlassSurface({
    required this.height,
    required this.margin,
    required this.borderRadius,
    required this.tint,
    required this.haloColor,
    required this.haloOpacity,
    required this.isDark,
    required this.backerOpacity,
    required this.shellOpacity,
    required this.useTopBarGlass,
    required this.configuration,
    required this.backdropScope,
    required this.allowChildOverflow,
    required this.child,
  });

  final double height;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final Color tint;
  final Color? haloColor;
  final double? haloOpacity;
  final bool isDark;
  final double? backerOpacity;
  final double shellOpacity;
  final bool useTopBarGlass;
  final LiquidGlassEffectConfiguration configuration;
  final OptionalLiquidGlassBackdropScope? backdropScope;
  final bool allowChildOverflow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final opacity = shellOpacity.clamp(0.0, 1.0).toDouble();
    final isSolid = backdropScope?.isSolidBackground ?? false;
    final blurredListenable = isSolid
        ? null
        : backdropScope?.blurredWallpaperListenable;
    final hasSnapshot = blurredListenable?.value != null;
    final neutralBase = useTopBarGlass
        ? (isDark
              ? colorScheme.surfaceContainerHigh
              : colorScheme.surfaceContainerLow)
        : (isDark ? colorScheme.surfaceContainerHighest : colorScheme.surface);
    final baseFillOpacity = hasSnapshot
        ? (backerOpacity ??
              (useTopBarGlass
                  ? (isDark ? 0.34 : 0.42)
                  : (isDark ? 0.48 : 0.58)))
        : (backerOpacity ??
              (useTopBarGlass
                  ? (isDark ? 0.58 : 0.72)
                  : (isDark ? 0.74 : 0.86)));
    final effectiveFillAlpha =
        liquidGlassBackerOpacity(baseFillOpacity, configuration) * opacity;
    final pageTint = Color.alphaBlend(
      tint.withValues(alpha: isDark ? 0.16 : 0.10),
      neutralBase,
    );
    final baseColor = pageTint.withValues(alpha: effectiveFillAlpha);
    final highlightBase = isDark ? colorScheme.surfaceBright : Colors.white;
    final highlightColor = Color.alphaBlend(
      highlightBase.withValues(alpha: isDark ? 0.12 : 0.22),
      pageTint,
    ).withValues(alpha: (effectiveFillAlpha + 0.06 * opacity).clamp(0.0, 1.0));

    final decoratedContent = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[highlightColor, baseColor],
        ),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.white).withValues(
            alpha: (isDark ? 0.24 : 0.62) * opacity,
          ),
          width: 0.9,
        ),
      ),
      child: allowChildOverflow ? const SizedBox.expand() : child,
    );

    final innerContent = blurredListenable != null
        ? ValueListenableBuilder<PreblurredWallpaperSnapshot?>(
            valueListenable: blurredListenable,
            child: decoratedContent,
            builder: (context, snapshot, cachedChild) {
              final overlay = cachedChild!;
              if (snapshot == null) return overlay;
              return Stack(
                fit: StackFit.passthrough,
                children: <Widget>[
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: PreblurredWallpaperFill(
                        snapshotListenable: blurredListenable,
                        viewportKey: backdropScope!.viewportKey,
                      ),
                    ),
                  ),
                  overlay,
                ],
              );
            },
          )
        : decoratedContent;

    final clippedSurface = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(borderRadius),
      clipBehavior: Clip.antiAlias,
      child: innerContent,
    );

    return _wrapSurfaceHaloShell(
      height: height,
      margin: margin,
      borderRadius: borderRadius,
      tint: tint,
      haloColor: haloColor,
      haloOpacity: (haloOpacity ?? 1.0) * opacity,
      shadowColor: colorScheme.shadow,
      isDark: isDark,
      allowChildOverflow: allowChildOverflow,
      surfaceShell: clippedSurface,
      child: child,
    );
  }
}

/// A small, page-derived liquid-glass lens for top-bar controls.
///
/// Top-bar controls remain inside a scrolling route, so they intentionally use
/// the package's standard real-time shader instead of the premium texture
/// capture. This is still the actual Liquid Glass renderer; the recipe simply
/// uses a lighter tint, lower refraction, and a restrained backer so the lens
/// inherits the page rather than becoming a detached gray circle.
class _TopBarLiquidGlassSurface extends StatelessWidget {
  const _TopBarLiquidGlassSurface({
    required this.height,
    required this.margin,
    required this.borderRadius,
    required this.tint,
    required this.haloColor,
    required this.haloOpacity,
    required this.isDark,
    required this.backerOpacity,
    required this.shellOpacity,
    required this.configuration,
    required this.allowChildOverflow,
    required this.child,
  });

  final double height;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final Color tint;
  final Color? haloColor;
  final double? haloOpacity;
  final bool isDark;
  final double? backerOpacity;
  final double shellOpacity;
  final LiquidGlassEffectConfiguration configuration;
  final bool allowChildOverflow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final opacity = shellOpacity.clamp(0.0, 1.0).toDouble();
    final pageBase = isDark
        ? colorScheme.surfaceContainerHigh
        : colorScheme.surfaceContainerLow;
    final pageTint = Color.alphaBlend(
      tint.withValues(alpha: isDark ? 0.16 : 0.1),
      pageBase,
    );
    final glassColor = pageTint.withValues(
      alpha: (isDark ? 0.14 : 0.1) * opacity,
    );
    final effectiveBackerOpacity =
        liquidGlassBackerOpacity(
          backerOpacity ?? (isDark ? 0.34 : 0.42),
          configuration,
        ) *
        opacity;
    final backerColor = pageTint.withValues(alpha: effectiveBackerOpacity);
    final glassShell = GlassContainer(
      height: height,
      shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
      settings: LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: glassColor,
        thickness: isDark ? 12 : 10,
        blur: (configuration.blurSigma * 0.4).clamp(1.0, 15.0),
        chromaticAberration: 0.0015,
        lightIntensity: (isDark ? 0.46 : 0.64) * opacity,
        ambientStrength: (isDark ? 0.08 : 0.11) * opacity,
        ambientRim: 0.04 * opacity,
        fresnelStrength: 0.48 * opacity,
        refractiveIndex: 1.08,
        saturation: 1.0,
        standardOpacityMultiplier: opacity,
        shadowElevation: 0.22 * opacity,
        whitenStrength: (isDark ? 0.04 : 0.06) * opacity,
        backerColor: backerColor,
      ),
      useOwnLayer: true,
      // The top bar moves with a scrollable route. Standard is the package's
      // lightweight real-time Liquid Glass shader and remains stable here;
      // premium texture capture is reserved for static showcase surfaces.
      quality: GlassQuality.standard,
      clipBehavior: Clip.antiAlias,
      child: allowChildOverflow ? const SizedBox.expand() : child,
    );

    return _wrapSurfaceHaloShell(
      height: height,
      margin: margin,
      borderRadius: borderRadius,
      tint: tint,
      haloColor: haloColor,
      haloOpacity: (haloOpacity ?? 1.0) * opacity,
      shadowColor: colorScheme.shadow,
      isDark: isDark,
      allowChildOverflow: allowChildOverflow,
      surfaceShell: glassShell,
      child: child,
    );
  }
}

/// Live blurred-glass treatment for the prominent surface. A single
/// [BackdropFilter] samples the backdrop every frame — far cheaper than the
/// premium pipeline's texture capture and immune to its mid-scroll desync —
/// while the white specular rim and tint gradient keep a strong frosted-glass
/// read over any wallpaper.
class _FrostedGlassSurface extends StatelessWidget {
  const _FrostedGlassSurface({
    required this.height,
    required this.margin,
    required this.borderRadius,
    required this.tint,
    required this.haloColor,
    required this.haloOpacity,
    required this.isDark,
    required this.backerOpacity,
    required this.shellOpacity,
    this.useTopBarGlass = false,
    required this.configuration,
    required this.allowChildOverflow,
    required this.child,
  });

  final double height;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final Color tint;
  final Color? haloColor;
  final double? haloOpacity;
  final bool isDark;
  final double? backerOpacity;
  final double shellOpacity;
  final bool useTopBarGlass;
  final LiquidGlassEffectConfiguration configuration;
  final bool allowChildOverflow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final opacity = shellOpacity.clamp(0.0, 1.0).toDouble();
    final neutralBase = useTopBarGlass
        ? (isDark
              ? colorScheme.surfaceContainerHigh
              : colorScheme.surfaceContainerLow)
        : (isDark ? colorScheme.scrim : colorScheme.surface);
    final baseAlpha =
        liquidGlassBackerOpacity(
          backerOpacity ??
              (useTopBarGlass
                  ? (isDark ? 0.34 : 0.42)
                  : (isDark ? 0.34 : 0.46)),
          configuration,
        ) *
        opacity;
    final baseColor = Color.alphaBlend(
      tint.withValues(
        alpha: useTopBarGlass ? (isDark ? 0.16 : 0.1) : (isDark ? 0.2 : 0.14),
      ),
      neutralBase,
    ).withValues(alpha: baseAlpha);
    final highlightBase = isDark
        ? colorScheme.surfaceBright
        : colorScheme.surfaceContainerHighest;
    final highlightColor =
        Color.alphaBlend(
          highlightBase.withValues(alpha: isDark ? 0.12 : 0.18),
          baseColor.withValues(alpha: 1),
        ).withValues(
          alpha:
              liquidGlassBackerOpacity(
                useTopBarGlass ? (isDark ? 0.42 : 0.5) : (isDark ? 0.4 : 0.52),
                configuration,
              ) *
              opacity,
        );
    final blurFilter = AppImageFilters.quantizedClampedBlur(
      (configuration.blurSigma * 1.8).clamp(3.0, 12.0),
    );

    final clippedSurface = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(borderRadius),
      clipBehavior: Clip.antiAlias,
      child: BackdropFilter.grouped(
        filter: blurFilter,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[highlightColor, baseColor],
            ),
            border: Border.all(
              color: Colors.white.withValues(
                alpha: (isDark ? 0.4 : 0.62) * opacity,
              ),
              width: useTopBarGlass ? 0.9 : 1.0,
            ),
          ),
          child: allowChildOverflow ? const SizedBox.expand() : child,
        ),
      ),
    );

    return _wrapSurfaceHaloShell(
      height: height,
      margin: margin,
      borderRadius: borderRadius,
      tint: tint,
      haloColor: haloColor,
      haloOpacity: (haloOpacity ?? 1.0) * opacity,
      shadowColor: colorScheme.shadow,
      isDark: isDark,
      allowChildOverflow: allowChildOverflow,
      surfaceShell: clippedSurface,
      child: child,
    );
  }
}

List<BoxShadow> _surfaceHaloShadows({
  required Color haloColor,
  required Color shadowColor,
  required bool isDark,
  double? haloOpacity,
}) {
  final opacity = (haloOpacity ?? 1.0).clamp(0.0, 1.0).toDouble();
  return [
    BoxShadow(
      color: haloColor.withValues(alpha: (isDark ? 0.16 : 0.22) * opacity),
      blurRadius: 26,
      spreadRadius: 1,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: shadowColor.withValues(alpha: (isDark ? 0.2 : 0.08) * opacity),
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ];
}

/// Rounded-top content shell for app bottom sheets.
///
/// Sheets on the shared glass route use that route's single rounded surface;
/// other sheets draw their own adaptive surface here. The fallback keeps the
/// caller's original decoration when the effect is disabled.
class OptionalLiquidGlassSheet extends StatelessWidget {
  const OptionalLiquidGlassSheet({
    super.key,
    required this.child,
    required this.fallbackDecoration,
    this.topRadius = 24,
    this.padding,
  });

  final Widget child;
  final Decoration fallbackDecoration;
  final double topRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    if (OptionalLiquidGlassOverlayScope.hasOuterSurfaceFor(context)) {
      // GlassSheet already owns the rounded, blurred surface. Keep the
      // caller's content spacing without drawing a second panel over it.
      return Material(
        color: Colors.transparent,
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      );
    }

    return Material(
      color: Colors.transparent,
      child: OptionalLiquidGlassPanel(
        mode: OptionalLiquidGlassPanelMode.adaptiveRepeated,
        highContrast: true,
        clipBehavior: Clip.antiAlias,
        borderRadiusGeometry: BorderRadius.vertical(
          top: Radius.circular(topRadius),
        ),
        padding: padding,
        fallback: Container(
          padding: padding,
          decoration: fallbackDecoration,
          child: child,
        ),
        child: child,
      ),
    );
  }
}

/// Drop-in card shell that preserves the original decoration while the effect
/// is disabled, then follows the user's standard/enhanced glass preference.
class OptionalLiquidGlassCard extends StatelessWidget {
  const OptionalLiquidGlassCard({
    super.key,
    required this.child,
    required this.fallbackDecoration,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.alignment,
    this.constraints,
    this.borderRadius = 20,
    this.borderRadiusGeometry,
    this.highContrast = false,
    this.tint,
    this.isDark,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final Decoration fallbackDecoration;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;
  final double borderRadius;

  /// Per-corner override forwarded to the underlying panel; see
  /// [OptionalLiquidGlassPanel.borderRadiusGeometry].
  final BorderRadiusGeometry? borderRadiusGeometry;

  /// Boosts the fill opacity for dense-content surfaces; see
  /// [OptionalLiquidGlassPanel.highContrast].
  final bool highContrast;
  final Color? tint;
  final bool? isDark;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final content = alignment == null
        ? child
        : Align(alignment: alignment!, child: child);
    final fallback = Container(
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      alignment: alignment,
      constraints: constraints,
      clipBehavior: clipBehavior,
      decoration: fallbackDecoration,
      child: child,
    );
    Widget result = OptionalLiquidGlassPanel(
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      borderRadius: borderRadius,
      borderRadiusGeometry: borderRadiusGeometry,
      highContrast: highContrast,
      tint: tint,
      isDark: isDark,
      clipBehavior: clipBehavior,
      mode: OptionalLiquidGlassPanelMode.adaptiveRepeated,
      fallback: fallback,
      child: content,
    );
    if (constraints != null) {
      result = ConstrainedBox(constraints: constraints!, child: result);
    }
    return result;
  }
}
