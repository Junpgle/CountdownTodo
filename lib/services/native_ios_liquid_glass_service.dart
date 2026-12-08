import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/app_platform.dart';

/// Queries and exposes whether the current device supports Apple's native
/// `UIGlassEffect` Liquid Glass API (iOS 26+).
abstract final class NativeIosLiquidGlassService {
  static const MethodChannel _channel = MethodChannel(
    'countdown_todo/native_liquid_glass_info',
  );

  static final ValueNotifier<bool> _supportedNotifier = ValueNotifier<bool>(
    false,
  );
  static bool? _debugSupportedOverride;
  static Future<void>? _initFuture;

  static ValueListenable<bool> get supportedListenable => _supportedNotifier;

  static bool get isSupported =>
      _debugSupportedOverride ??
      (AppPlatform.isIOS && _supportedNotifier.value);

  static Future<void> initialize() => _initFuture ??= _detectSupport();

  static Future<void> _detectSupport() async {
    if (!AppPlatform.isIOS) {
      _supportedNotifier.value = false;
      return;
    }
    try {
      final supported = await _channel.invokeMethod<bool>('isSupported');
      _supportedNotifier.value = supported ?? false;
    } on MissingPluginException {
      _supportedNotifier.value = false;
    } on PlatformException {
      _supportedNotifier.value = false;
    }
  }

  @visibleForTesting
  static void setSupportedForTesting(bool? value) {
    _debugSupportedOverride = value;
    _supportedNotifier.value = value ?? false;
  }
}
