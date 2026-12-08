import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/page_transitions.dart';
import 'liquid_glass_effect_service.dart';

enum AnimationPreset { performance, balanced, expressive }

enum AnimationSpeedPreset { elegant, balanced, fast }

extension AnimationSpeedPresetValues on AnimationSpeedPreset {
  int get duration {
    switch (this) {
      case AnimationSpeedPreset.elegant:
        return 500;
      case AnimationSpeedPreset.balanced:
        return 320;
      case AnimationSpeedPreset.fast:
        return 220;
    }
  }
}

class AnimationConfigService {
  static const String _keyPreset = 'animation_preset';
  static const String _customAnimationPreset = 'custom';
  static const String _keyAnimationSpeedPreset = 'animation_speed_preset';
  static const String _customAnimationSpeedPreset = 'custom';
  static const String _keyEnableAnimations = 'enable_animations';
  static const String _keyEnableMotionBlur = 'enable_motion_blur';
  static const String _keyEnableLayerBlur = 'enable_layer_blur';
  static const String _keyEnableLazyLoad = 'enable_lazy_load';
  static const String _keyEnableSkeletonScreen = 'enable_skeleton_screen';
  static const String _keyEnableScreenRadius = 'enable_screen_radius';

  static ValueListenable<bool> get skeletonScreenEnabledListenable =>
      PageTransitions.skeletonScreenEnabledNotifier;

  static bool get skeletonScreenEnabled =>
      PageTransitions.skeletonScreenEnabledNotifier.value;

  static bool get animationsEnabled => PageTransitions.animationsEnabled;
  static const String _keyEnablePredictiveBack = 'enable_predictive_back';
  static const String _keyAnimationDuration = 'animation_duration';
  static const String _keyPageLayerDepth = 'page_layer_depth';
  static const String _keyContainerContentStart = 'container_content_start';

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<AnimationPreset?> getPreset() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keyPreset);
    if (value == _customAnimationPreset) return null;
    for (final preset in AnimationPreset.values) {
      if (preset.name == value) return preset;
    }

    // 没有任何历史配置时使用均衡性能档；兼容旧版本已手动调整过设置、
    // 但尚未保存“自定义”标记的情况。
    if (_hasLegacyCustomSettings(prefs)) return null;
    return AnimationPreset.balanced;
  }

  static bool _hasLegacyCustomSettings(SharedPreferences prefs) {
    const keys = [
      _keyEnableAnimations,
      _keyEnableMotionBlur,
      _keyEnableLayerBlur,
      _keyEnableLazyLoad,
      _keyEnableSkeletonScreen,
      _keyEnableScreenRadius,
      _keyEnablePredictiveBack,
      _keyAnimationDuration,
      _keyPageLayerDepth,
      _keyContainerContentStart,
    ];
    return keys.any(prefs.containsKey);
  }

  static Future<bool> isAnimationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnableAnimations) ?? true;
  }

  static Future<bool> isMotionBlurEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnableMotionBlur) ?? false;
  }

  static Future<bool> isLayerBlurEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnableLayerBlur) ?? false;
  }

  static Future<bool> isLazyLoadEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnableLazyLoad) ?? true;
  }

  static Future<bool> isSkeletonScreenEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_keyEnableSkeletonScreen) ?? true;
    PageTransitions.skeletonScreenEnabledNotifier.value = enabled;
    return enabled;
  }

  static Future<bool> isScreenRadiusEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnableScreenRadius) ?? true;
  }

  static Future<bool> isPredictiveBackEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnablePredictiveBack) ?? true;
  }

  static Future<int> getAnimationDuration() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAnimationDuration) ??
        AnimationSpeedPreset.elegant.duration;
  }

  static Future<AnimationSpeedPreset?> getAnimationSpeedPreset() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keyAnimationSpeedPreset);
    if (value != null) {
      if (value == _customAnimationSpeedPreset) return null;
      for (final preset in AnimationSpeedPreset.values) {
        if (preset.name == value) return preset;
      }
      return null;
    }

    // 兼容旧版本：旧设置没有单独保存速度档位，根据已有时长恢复档位；
    // 没有任何历史时长时使用新的默认档位“优雅”。
    if (!prefs.containsKey(_keyAnimationDuration)) {
      return AnimationSpeedPreset.elegant;
    }
    final duration = prefs.getInt(_keyAnimationDuration);
    for (final preset in AnimationSpeedPreset.values) {
      if (preset.duration == duration) return preset;
    }
    return null;
  }

  static Future<int> getPageLayerDepth() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyPageLayerDepth) ?? (_isAndroid ? 18 : 60);
  }

  static Future<int> getContainerContentStart() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyContainerContentStart) ?? (_isAndroid ? 12 : 28);
  }

  /// Apply a complete visual/performance profile in one user action.
  ///
  /// The performance profile keeps useful motion but removes the expensive
  /// blur layers that most often block the raster thread on Android phones.
  static Future<void> setPreset(AnimationPreset preset) async {
    final prefs = await SharedPreferences.getInstance();
    late final Map<String, Object> values;
    late final AnimationSpeedPreset speedPreset;
    switch (preset) {
      case AnimationPreset.performance:
        speedPreset = AnimationSpeedPreset.fast;
        values = {
          _keyEnableAnimations: true,
          _keyEnableMotionBlur: false,
          _keyEnableLayerBlur: false,
          _keyEnableLazyLoad: true,
          _keyEnableSkeletonScreen: true,
          _keyEnableScreenRadius: true,
          _keyEnablePredictiveBack: true,
          _keyAnimationDuration: 220,
          _keyPageLayerDepth: 18,
          _keyContainerContentStart: 12,
        };
      case AnimationPreset.balanced:
        speedPreset = AnimationSpeedPreset.balanced;
        values = {
          _keyEnableAnimations: true,
          _keyEnableMotionBlur: false,
          _keyEnableLayerBlur: false,
          _keyEnableLazyLoad: true,
          _keyEnableSkeletonScreen: true,
          _keyEnableScreenRadius: true,
          _keyEnablePredictiveBack: true,
          _keyAnimationDuration: 320,
          _keyPageLayerDepth: 36,
          _keyContainerContentStart: 18,
        };
      case AnimationPreset.expressive:
        speedPreset = AnimationSpeedPreset.elegant;
        values = {
          _keyEnableAnimations: true,
          _keyEnableMotionBlur: true,
          _keyEnableLayerBlur: true,
          _keyEnableLazyLoad: false,
          _keyEnableSkeletonScreen: true,
          _keyEnableScreenRadius: true,
          _keyEnablePredictiveBack: true,
          _keyAnimationDuration: 500,
          _keyPageLayerDepth: 60,
          _keyContainerContentStart: 28,
        };
    }

    await prefs.setString(_keyPreset, preset.name);
    await prefs.setString(_keyAnimationSpeedPreset, speedPreset.name);
    for (final entry in values.entries) {
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(entry.key, value);
      } else if (value is int) {
        await prefs.setInt(entry.key, value);
      }
    }
    PageTransitions.skeletonScreenEnabledNotifier.value = true;

    // 液态玻璃跟随性能档位：性能档关闭；均衡档标准玻璃；完整动效档增强玻璃。
    switch (preset) {
      case AnimationPreset.performance:
        await LiquidGlassEffectService.setEnabled(false);
      case AnimationPreset.balanced:
        await LiquidGlassEffectService.setEnabled(true);
        await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
      case AnimationPreset.expressive:
        await LiquidGlassEffectService.setEnabled(true);
        await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
    }
    await PageTransitions.init();
  }

  static Future<void> setAnimationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableAnimations, value);
    await PageTransitions.init();
  }

  static Future<void> setMotionBlurEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableMotionBlur, value);
    await PageTransitions.init();
  }

  static Future<void> setLayerBlurEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableLayerBlur, value);
    await PageTransitions.init();
  }

  static Future<void> setLazyLoadEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableLazyLoad, value);
    await PageTransitions.init();
  }

  static Future<void> setSkeletonScreenEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableSkeletonScreen, value);
    PageTransitions.skeletonScreenEnabledNotifier.value = value;
    await PageTransitions.init();
  }

  static Future<void> setScreenRadiusEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnableScreenRadius, value);
    await PageTransitions.init();
  }

  static Future<void> setPredictiveBackEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setBool(_keyEnablePredictiveBack, value);
    await PageTransitions.init();
  }

  static Future<void> setAnimationDuration(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setString(
      _keyAnimationSpeedPreset,
      _customAnimationSpeedPreset,
    );
    await prefs.setInt(_keyAnimationDuration, value);
    await PageTransitions.init();
  }

  static Future<void> setAnimationSpeedPreset(
    AnimationSpeedPreset preset,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setString(_keyAnimationSpeedPreset, preset.name);
    await prefs.setInt(_keyAnimationDuration, preset.duration);
    await PageTransitions.init();
  }

  static Future<void> setPageLayerDepth(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setInt(_keyPageLayerDepth, value);
    await PageTransitions.init();
  }

  static Future<void> setContainerContentStart(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
    await prefs.setInt(_keyContainerContentStart, value);
    await PageTransitions.init();
  }

  /// 用户手动微调任一效果（含液态玻璃开关/模式）后调用，
  /// 取消当前性能预设的选中态。
  static Future<void> clearActivePreset() async {
    final prefs = await SharedPreferences.getInstance();
    await _clearPreset(prefs);
  }

  static Future<void> _clearPreset(SharedPreferences prefs) async {
    await prefs.setString(_keyPreset, _customAnimationPreset);
  }
}
