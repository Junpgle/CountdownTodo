import 'package:countdown_todo/services/macos_pomodoro_status_bar_service_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled', () {
    test('defaults to true when neither key is set (island defaults true)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isTrue);
    });

    test('returns false when both island and live activities are disabled', () async {
      SharedPreferences.setMockInitialValues({
        'macos_island_enabled': false,
        'macos_live_activities_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isFalse);
    });

    test('returns true when only island is enabled', () async {
      SharedPreferences.setMockInitialValues({
        'macos_island_enabled': true,
        'macos_live_activities_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isTrue);
    });

    test('returns true when only live activities are enabled', () async {
      SharedPreferences.setMockInitialValues({
        'macos_island_enabled': false,
        'macos_live_activities_enabled': true,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isTrue);
    });

    test('returns true when both island and live activities are enabled', () async {
      SharedPreferences.setMockInitialValues({
        'macos_island_enabled': true,
        'macos_live_activities_enabled': true,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isTrue);
    });

    test('falls back to legacy macos_status_bar_enabled when island key missing', () async {
      SharedPreferences.setMockInitialValues({
        'macos_status_bar_enabled': false,
        'macos_live_activities_enabled': false,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isFalse);

      SharedPreferences.setMockInitialValues({
        'macos_status_bar_enabled': false,
        'macos_live_activities_enabled': true,
      });
      final prefs2 = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs2), isTrue);
    });

    test('returns true when auto-switch with island is enabled even if both toggles are false', () async {
      SharedPreferences.setMockInitialValues({
        'macos_island_enabled': false,
        'macos_live_activities_enabled': false,
        'macos_live_activities_auto_switch_with_island': true,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(MacPomodoroStatusBarService.isAnyLiveSurfaceEnabled(prefs), isTrue);
    });
  });
}
