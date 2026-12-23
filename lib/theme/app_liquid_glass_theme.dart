import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../services/liquid_glass_effect_service.dart';
import '../utils/app_platform.dart';
import '../widgets/optional_liquid_glass_surface.dart';

@visibleForTesting
bool liquidGlassUsesLightweightButtonSurfaceFor({
  required bool inOverlayScope,
  required bool hasBackdropScope,
  required bool isAndroid,
}) {
  return inOverlayScope || (hasBackdropScope && isAndroid);
}

double _clampOpacity(double value) => value.clamp(0.0, 1.0).toDouble();

WidgetStateProperty<Color?> _glassButtonForeground(
  Color base, {
  Color? disabled,
}) {
  return WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) {
      return disabled ?? base.withValues(alpha: 0.38);
    }
    return base;
  });
}

WidgetStateProperty<Color?> _glassButtonOverlay(Color color) {
  return WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.pressed)) {
      return color.withValues(alpha: 0.16);
    }
    if (states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused)) {
      return color.withValues(alpha: 0.08);
    }
    return Colors.transparent;
  });
}

ButtonLayerBuilder _glassButtonBackgroundBuilder({
  required Color Function(Set<WidgetState> states) tintForStates,
  required double Function(Set<WidgetState> states) opacityForStates,
  double Function(Set<WidgetState> states)? tintOpacityForStates,
  required bool isDark,
  required double borderRadius,
  required LiquidGlassEffectConfiguration configuration,
  bool circular = false,
}) {
  return (context, states, child) {
    final colorScheme = Theme.of(context).colorScheme;
    final tint = tintForStates(states);
    final tintOpacity = _clampOpacity(
      tintOpacityForStates?.call(states) ?? (isDark ? 0.16 : 0.12),
    );
    final base = Color.alphaBlend(
      tint.withValues(alpha: tintOpacity),
      isDark ? colorScheme.scrim : colorScheme.surface,
    );
    final opacity = liquidGlassBackerOpacity(
      _clampOpacity(opacityForStates(states)),
      configuration,
    );
    final backer = base.withValues(alpha: opacity);
    final highlight =
        (isDark
                ? colorScheme.surfaceBright
                : colorScheme.surfaceContainerHighest)
            .withValues(alpha: isDark ? 0.1 : 0.16);
    final backdropScope = OptionalLiquidGlassBackdropScope.maybeOf(context);
    final inOverlayScope = OptionalLiquidGlassOverlayScope.isActive(context);
    if (liquidGlassUsesLightweightButtonSurfaceFor(
      inOverlayScope: inOverlayScope,
      hasBackdropScope: backdropScope != null,
      isAndroid: AppPlatform.isAndroid,
    )) {
      final resolvedHighlight = Color.alphaBlend(highlight, backer);
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: circular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circular ? null : BorderRadius.circular(borderRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[resolvedHighlight, backer],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.55),
            width: 0.8,
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    }

    final shouldBlurButton =
        configuration.mode == LiquidGlassEffectMode.enhanced &&
        backdropScope != null &&
        !backdropScope.isSolidBackground;
    final blur = shouldBlurButton
        ? (configuration.blurSigma * 0.75).clamp(2.0, 20.0)
        : 0.0;

    return GlassContainer(
      shape: circular
          ? const LiquidOval()
          : LiquidRoundedSuperellipse(borderRadius: borderRadius),
      settings: LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: tint.withValues(alpha: isDark ? 0.12 : 0.1),
        thickness: configuration.mode == LiquidGlassEffectMode.enhanced
            ? 20
            : 16,
        blur: blur,
        chromaticAberration: 0.0015,
        lightIntensity: isDark ? 0.48 : 0.58,
        ambientStrength: isDark ? 0.08 : 0.1,
        fresnelStrength: 0.5,
        refractiveIndex: 1.08,
        saturation: 1.0,
        standardOpacityMultiplier: 1.0,
        shadowElevation: 0.35,
        backerColor: backer,
      ),
      useOwnLayer: true,
      quality: GlassQuality.standard,
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              highlight,
              tint.withValues(alpha: isDark ? 0.04 : 0.06),
            ],
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  };
}

/// Applies the shared liquid-glass treatment to stock Material surfaces used
/// throughout the app. Standard buttons render their own lightweight glass
/// layer through [ButtonStyle.backgroundBuilder], while prominent shared
/// surfaces continue to use the dedicated glass widgets.
ThemeData applyAppLiquidGlassTheme(
  ThemeData base, {
  required bool enabled,
  LiquidGlassEffectMode mode = LiquidGlassEffectMode.standard,
  int transparencyPercent =
      LiquidGlassEffectConfiguration.defaultTransparencyPercent,
  int scrimCoveragePercent =
      LiquidGlassEffectConfiguration.defaultScrimCoveragePercent,
  double blurSigma = LiquidGlassEffectConfiguration.defaultBlurSigma,
}) {
  if (!enabled) return base;

  final scheme = base.colorScheme;
  final isDark = scheme.brightness == Brightness.dark;
  final enhanced = mode == LiquidGlassEffectMode.enhanced;
  final configuration = LiquidGlassEffectConfiguration(
    enabled: enabled,
    mode: mode,
    transparencyPercent: transparencyPercent,
    scrimCoveragePercent: scrimCoveragePercent,
    blurSigma: blurSigma,
  );
  double materialOpacity(double opacity) =>
      liquidGlassBackerOpacity(opacity, configuration);
  final surface = scheme.surface.withValues(
    alpha: materialOpacity(
      isDark ? (enhanced ? 0.8 : 0.86) : (enhanced ? 0.84 : 0.9),
    ),
  );
  final elevatedSurface =
      Color.alphaBlend(
        scheme.primary.withValues(
          alpha: isDark ? (enhanced ? 0.13 : 0.08) : (enhanced ? 0.09 : 0.05),
        ),
        scheme.surface,
      ).withValues(
        alpha: materialOpacity(
          isDark ? (enhanced ? 0.84 : 0.9) : (enhanced ? 0.88 : 0.93),
        ),
      );
  final quietSurface =
      Color.alphaBlend(
        scheme.primary.withValues(alpha: enhanced ? 0.1 : 0.05),
        scheme.surfaceContainerLow,
      ).withValues(
        alpha: materialOpacity(
          isDark ? (enhanced ? 0.7 : 0.78) : (enhanced ? 0.76 : 0.84),
        ),
      );
  final outline = scheme.outlineVariant.withValues(
    alpha: isDark ? (enhanced ? 0.58 : 0.46) : (enhanced ? 0.68 : 0.58),
  );

  final buttonRadius = BorderRadius.circular(18);
  final glassSurface = scheme.surfaceContainerHighest;
  // GlassContainer already paints the button's single specular rim. Keeping
  // a Material `side` as well draws a second outline at the same bounds.
  const noButtonSide = WidgetStatePropertyAll<BorderSide?>(BorderSide.none);
  final filledGlassStyle = ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (_) => scheme.primaryContainer,
      opacityForStates: (_) =>
          isDark ? (enhanced ? 0.74 : 0.68) : (enhanced ? 0.84 : 0.78),
      isDark: isDark,
      borderRadius: 18,
      configuration: configuration,
    ),
    foregroundColor: _glassButtonForeground(scheme.onPrimaryContainer),
    overlayColor: _glassButtonOverlay(scheme.onPrimaryContainer),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: noButtonSide,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: buttonRadius),
    ),
  );
  final elevatedGlassStyle = ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (_) => glassSurface,
      opacityForStates: (_) =>
          isDark ? (enhanced ? 0.62 : 0.56) : (enhanced ? 0.72 : 0.66),
      isDark: isDark,
      borderRadius: 18,
      configuration: configuration,
    ),
    foregroundColor: _glassButtonForeground(scheme.onSurface),
    overlayColor: _glassButtonOverlay(scheme.primary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: noButtonSide,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: buttonRadius),
    ),
  );
  final outlinedGlassStyle = ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (_) => glassSurface,
      opacityForStates: (_) => isDark ? 0.24 : 0.2,
      isDark: isDark,
      borderRadius: 18,
      configuration: configuration,
    ),
    foregroundColor: _glassButtonForeground(scheme.primary),
    overlayColor: _glassButtonOverlay(scheme.primary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: noButtonSide,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: buttonRadius),
    ),
  );
  final textGlassStyle = ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (_) => glassSurface,
      opacityForStates: (_) => isDark ? 0.18 : 0.14,
      isDark: isDark,
      borderRadius: 16,
      configuration: configuration,
    ),
    foregroundColor: _glassButtonForeground(scheme.primary),
    overlayColor: _glassButtonOverlay(scheme.primary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: noButtonSide,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
  final iconGlassStyle = ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (_) => glassSurface,
      opacityForStates: (_) =>
          isDark ? (enhanced ? 0.4 : 0.34) : (enhanced ? 0.46 : 0.4),
      isDark: isDark,
      borderRadius: 22,
      configuration: configuration,
      circular: true,
    ),
    foregroundColor: _glassButtonForeground(scheme.onSurface),
    overlayColor: _glassButtonOverlay(scheme.primary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: noButtonSide,
    shape: const WidgetStatePropertyAll(CircleBorder()),
  );
  final segmentedGlassStyle = ButtonStyle(
    // SegmentedButton paints each segment fill from backgroundColor and its
    // outer border/dividers from side, so keep unselected transparent for the
    // glass backer while giving the selected segment an unmistakable fill.
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return Colors.transparent;
      }
      if (states.contains(WidgetState.selected)) {
        return scheme.secondaryContainer.withValues(
          alpha: isDark ? 0.92 : 0.95,
        );
      }
      return Colors.transparent;
    }),
    backgroundBuilder: _glassButtonBackgroundBuilder(
      tintForStates: (states) {
        final selected = states.contains(WidgetState.selected);
        return selected ? scheme.secondaryContainer : glassSurface;
      },
      tintOpacityForStates: (states) {
        final selected = states.contains(WidgetState.selected);
        // Give the selected segment a clear fill even when the liquid-glass
        // backer is translucent.
        return selected ? 0.52 : (isDark ? 0.16 : 0.12);
      },
      opacityForStates: (states) {
        final selected = states.contains(WidgetState.selected);
        return selected
            ? (isDark ? (enhanced ? 0.72 : 0.66) : (enhanced ? 0.82 : 0.76))
            : (isDark ? 0.3 : 0.24);
      },
      isDark: isDark,
      borderRadius: 16,
      configuration: configuration,
    ),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return scheme.onSurface.withValues(alpha: 0.38);
      }
      return states.contains(WidgetState.selected)
          ? scheme.onSecondaryContainer
          : scheme.onSurfaceVariant;
    }),
    overlayColor: _glassButtonOverlay(scheme.primary),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    side: WidgetStatePropertyAll(BorderSide(color: outline)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
  final glassSwitchTheme = SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return scheme.onSurface.withValues(alpha: 0.38);
      }
      return states.contains(WidgetState.selected)
          ? scheme.onPrimary
          : scheme.outline;
    }),
    trackColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return scheme.onSurface.withValues(alpha: 0.12);
      }
      return states.contains(WidgetState.selected)
          ? scheme.primary.withValues(alpha: isDark ? 0.78 : 0.88)
          : scheme.surfaceContainerHighest.withValues(alpha: 0.78);
    }),
    trackOutlineColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return Colors.transparent;
      return scheme.outlineVariant.withValues(alpha: isDark ? 0.58 : 0.7);
    }),
    overlayColor: _glassButtonOverlay(scheme.primary),
  );

  RoundedRectangleBorder rounded(double radius) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: BorderSide(color: outline, width: 0.75),
  );

  return base.copyWith(
    // Legacy DropdownButton and DropdownButtonFormField paint their popup
    // from ThemeData.canvasColor. Keep those native selectors in the same
    // translucent palette as the shared app glass surfaces.
    canvasColor: elevatedSurface,
    appBarTheme: base.appBarTheme.copyWith(
      // Keep stock AppBars transparent and elevation-free. The shared
      // FloatingGlassTopBarBackground is supplied at each AppBar callsite
      // because AppBarTheme does not expose a flexibleSpace slot.
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: elevatedGlassStyle.merge(base.elevatedButtonTheme.style),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: filledGlassStyle.merge(base.filledButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: outlinedGlassStyle.merge(base.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: textGlassStyle.merge(base.textButtonTheme.style),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: iconGlassStyle.merge(base.iconButtonTheme.style),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: segmentedGlassStyle.merge(base.segmentedButtonTheme.style),
    ),
    switchTheme: base.switchTheme.copyWith(
      thumbColor: glassSwitchTheme.thumbColor,
      trackColor: glassSwitchTheme.trackColor,
      trackOutlineColor: glassSwitchTheme.trackOutlineColor,
      overlayColor: glassSwitchTheme.overlayColor,
    ),
    cardTheme: base.cardTheme.copyWith(
      color: quietSurface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      shadowColor: scheme.shadow.withValues(alpha: 0.1),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: rounded(20),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: elevatedSurface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      shadowColor: scheme.shadow.withValues(alpha: 0.22),
      barrierColor: scheme.scrim.withValues(alpha: 0.42),
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      shape: rounded(28),
    ),
    datePickerTheme: base.datePickerTheme.copyWith(
      backgroundColor: elevatedSurface,
      elevation: 8,
      shadowColor: scheme.shadow.withValues(alpha: 0.2),
      surfaceTintColor: Colors.transparent,
      shape: rounded(28),
      headerBackgroundColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.82),
      ),
      headerForegroundColor: scheme.onPrimaryContainer,
      dividerColor: outline,
      dayForegroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.onSurface.withValues(alpha: 0.38);
        }
        if (states.contains(WidgetState.selected)) {
          return scheme.onPrimaryContainer;
        }
        return scheme.onSurface;
      }),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primaryContainer.withValues(alpha: materialOpacity(0.82))
            : null,
      ),
      dayOverlayColor: WidgetStatePropertyAll(
        scheme.primary.withValues(alpha: 0.12),
      ),
      todayForegroundColor: WidgetStatePropertyAll(scheme.primary),
      todayBackgroundColor: WidgetStatePropertyAll(
        scheme.secondaryContainer.withValues(alpha: 0.42),
      ),
      todayBorder: BorderSide(color: scheme.primary.withValues(alpha: 0.62)),
      rangePickerBackgroundColor: elevatedSurface,
      rangePickerElevation: 8,
      rangePickerShadowColor: scheme.shadow.withValues(alpha: 0.2),
      rangePickerSurfaceTintColor: Colors.transparent,
      rangePickerShape: rounded(28),
      rangePickerHeaderBackgroundColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.82),
      ),
      rangePickerHeaderForegroundColor: scheme.onPrimaryContainer,
      rangeSelectionBackgroundColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.56),
      ),
    ),
    timePickerTheme: base.timePickerTheme.copyWith(
      backgroundColor: elevatedSurface,
      elevation: 8,
      shape: rounded(28),
      dialBackgroundColor: quietSurface,
      dialHandColor: scheme.primary,
      dialTextColor: scheme.onSurface,
      hourMinuteColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.82),
      ),
      hourMinuteTextColor: scheme.onPrimaryContainer,
      dayPeriodColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primaryContainer.withValues(alpha: materialOpacity(0.82))
            : Colors.transparent,
      ),
      dayPeriodTextColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimaryContainer
            : scheme.onSurfaceVariant,
      ),
      dayPeriodBorderSide: BorderSide(color: outline),
      dayPeriodShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      timeSelectorSeparatorColor: WidgetStatePropertyAll(outline),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: elevatedSurface,
      modalBackgroundColor: elevatedSurface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      shadowColor: scheme.shadow.withValues(alpha: 0.2),
      elevation: 4,
      modalElevation: 8,
      clipBehavior: Clip.antiAlias,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    drawerTheme: base.drawerTheme.copyWith(
      backgroundColor: elevatedSurface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      elevation: 4,
    ),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      backgroundColor: surface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      indicatorColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.76),
      ),
      shadowColor: scheme.shadow.withValues(alpha: 0.12),
      elevation: 1,
    ),
    bottomNavigationBarTheme: base.bottomNavigationBarTheme.copyWith(
      backgroundColor: surface,
      elevation: 1,
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: elevatedSurface,
      surfaceTintColor: scheme.primary.withValues(alpha: 0.08),
      elevation: 4,
      shape: rounded(18),
    ),
    dropdownMenuTheme: base.dropdownMenuTheme.copyWith(
      textStyle: base.textTheme.bodyLarge?.copyWith(color: scheme.onSurface),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(elevatedSurface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(4),
        shape: WidgetStatePropertyAll(rounded(18)),
      ),
    ),
    tabBarTheme: base.tabBarTheme.copyWith(
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: outline,
    ),
    snackBarTheme: base.snackBarTheme.copyWith(
      backgroundColor: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.1),
        scheme.inverseSurface,
      ).withValues(alpha: materialOpacity(0.94)),
      elevation: 4,
      behavior: SnackBarBehavior.floating,
      shape: rounded(18),
    ),
    floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
      backgroundColor: scheme.primaryContainer.withValues(
        alpha: materialOpacity(0.88),
      ),
      foregroundColor: scheme.onPrimaryContainer,
      elevation: 2,
      focusElevation: 3,
      hoverElevation: 3,
      highlightElevation: 1,
      shape: rounded(20),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: quietSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: quietSurface,
      selectedColor: scheme.secondaryContainer.withValues(
        alpha: materialOpacity(0.82),
      ),
      side: BorderSide(color: outline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
