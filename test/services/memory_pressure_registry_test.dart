import 'package:countdown_todo/services/app_memory_monitor.dart';
import 'package:countdown_todo/services/memory_pressure_registry.dart';
import 'package:countdown_todo/utils/app_platform.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MemoryPressureRegistry.resetForTesting();
    await AppMemoryMonitor.init();
    AppMemoryMonitor.setPowerSaveMode(false);
  });

  tearDown(() async {
    AppMemoryMonitor.setPowerSaveMode(false);
    await AppMemoryMonitor.setPolicyMode(MemoryPolicyMode.balanced);
    MemoryPressureRegistry.resetForTesting();
  });

  test('MemoryPressureRegistry registers, trims across levels, and isolates errors', () {
    final receivedLevels = <MemoryTrimLevel>[];
    MemoryPressureRegistry.register('cache_a', (level) {
      receivedLevels.add(level);
    });
    MemoryPressureRegistry.register('failing_cache', (_) {
      throw StateError('boom');
    });
    MemoryPressureRegistry.register('self_unregister', (_) {
      MemoryPressureRegistry.unregister('self_unregister');
    });

    expect(MemoryPressureRegistry.registeredCount, 3);

    final firstCount = MemoryPressureRegistry.trim(MemoryTrimLevel.background);
    expect(firstCount, 2);
    expect(receivedLevels, [MemoryTrimLevel.background]);
    expect(MemoryPressureRegistry.registeredCount, 2);

    MemoryPressureRegistry.unregister('failing_cache');
    expect(MemoryPressureRegistry.registeredCount, 1);

    final secondCount = MemoryPressureRegistry.trim(MemoryTrimLevel.pressure);
    expect(secondCount, 1);
    expect(receivedLevels, [
      MemoryTrimLevel.background,
      MemoryTrimLevel.pressure,
    ]);
  });

  test('AppMemoryMonitor.cleanCache triggers manualClean on registered caches', () async {
    final levels = <MemoryTrimLevel>[];
    MemoryPressureRegistry.register('test_cache', levels.add);

    await AppMemoryMonitor.cleanCache();

    expect(levels, [MemoryTrimLevel.manualClean]);
  });

  test('AppMemoryMonitor.setPowerSaveMode clamps runtime limits without losing policyMode', () async {
    await AppMemoryMonitor.setPolicyMode(MemoryPolicyMode.performance);
    final imageCache = PaintingBinding.instance.imageCache;
    final expectedPerfCount = AppPlatform.isMobile ? 150 : 260;
    final expectedPerfBytes = (AppPlatform.isMobile ? 144 : 320) << 20;
    final expectedPowerSaveCount = AppPlatform.isMobile ? 64 : 90;
    final expectedPowerSaveBytes = (AppPlatform.isMobile ? 64 : 96) << 20;

    expect(imageCache.maximumSize, expectedPerfCount);
    expect(imageCache.maximumSizeBytes, expectedPerfBytes);

    AppMemoryMonitor.setPowerSaveMode(true);
    expect(AppMemoryMonitor.isPowerSaveMode, isTrue);
    expect(AppMemoryMonitor.policyMode.value, MemoryPolicyMode.performance);
    expect(imageCache.maximumSize, expectedPowerSaveCount);
    expect(imageCache.maximumSizeBytes, expectedPowerSaveBytes);

    AppMemoryMonitor.setPowerSaveMode(false);
    expect(imageCache.maximumSize, expectedPerfCount);
    expect(imageCache.maximumSizeBytes, expectedPerfBytes);
  });
}
