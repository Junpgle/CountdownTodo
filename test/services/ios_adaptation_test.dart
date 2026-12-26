import 'package:countdown_todo/screens/settings/handlers/permission_handler.dart';
import 'package:countdown_todo/services/native_ios_liquid_glass_service.dart';
import 'package:countdown_todo/services/notification_service_io.dart';
import 'package:countdown_todo/utils/system_ui_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationService.selectRemindersForLocalSchedule', () {
    test('filters out past/invalid reminders and sorts ascending', () {
      final now = DateTime(2026, 12, 8, 20, 0);
      final nowMs = now.millisecondsSinceEpoch;

      final selected = NotificationService.selectRemindersForLocalSchedule([
        {'notifId': 1, 'triggerAtMs': nowMs - 1000},
        {'notifId': 2, 'triggerAtMs': nowMs},
        {'notifId': 3, 'triggerAtMs': null},
        {'notifId': 4, 'triggerAtMs': nowMs + 30000},
        {'notifId': 5, 'triggerAtMs': nowMs + 10000},
        {'notifId': 6, 'triggerAtMs': nowMs + 20000},
      ], now: now);

      expect(selected.map((r) => r['notifId']), [5, 6, 4]);
    });

    test('caps scheduled reminders at maxCount 60 for iOS', () {
      final now = DateTime(2026, 12, 8, 20, 0);
      final nowMs = now.millisecondsSinceEpoch;

      final reminders = List<Map<String, dynamic>>.generate(
        80,
        (index) => {
          'notifId': 80 - index,
          'triggerAtMs': nowMs + (80 - index) * 60000,
        },
      );

      final selected = NotificationService.selectRemindersForLocalSchedule(
        reminders,
        now: now,
        maxCount: 60,
      );

      expect(selected.length, 60);
      expect(selected.first['notifId'], 1);
      expect(selected.last['notifId'], 60);
    });
  });

  group('PermissionHandler.defsForPlatform (iOS)', () {
    test('returns only notification, calendar, and location for iOS', () {
      final defs = PermissionHandler.defsForPlatform(
        isWeb: false,
        isAndroid: false,
        isIOS: true,
        isMacOS: false,
        isWindows: false,
      );

      expect(defs.map((def) => def['key']), [
        'notification',
        'calendar',
        'location',
      ]);
    });
  });

  group('AppSystemUiStyle.forBrightness', () {
    test('maps dark and light background brightness to contrasting icons', () {
      final lightStyle = AppSystemUiStyle.forBrightness(Brightness.light);
      expect(lightStyle.statusBarColor, Colors.transparent);
      expect(lightStyle.statusBarBrightness, Brightness.light);
      expect(lightStyle.statusBarIconBrightness, Brightness.dark);

      final darkStyle = AppSystemUiStyle.forBrightness(Brightness.dark);
      expect(darkStyle.statusBarColor, Colors.transparent);
      expect(darkStyle.statusBarBrightness, Brightness.dark);
      expect(darkStyle.statusBarIconBrightness, Brightness.light);
    });
  });

  group('NativeIosLiquidGlassService', () {
    tearDown(() {
      NativeIosLiquidGlassService.setSupportedForTesting(null);
    });

    test('defaults to false on non-iOS and responds to testing override', () {
      expect(NativeIosLiquidGlassService.isSupported, isFalse);

      NativeIosLiquidGlassService.setSupportedForTesting(true);
      expect(NativeIosLiquidGlassService.isSupported, isTrue);
      expect(NativeIosLiquidGlassService.supportedListenable.value, isTrue);

      NativeIosLiquidGlassService.setSupportedForTesting(false);
      expect(NativeIosLiquidGlassService.isSupported, isFalse);
      expect(NativeIosLiquidGlassService.supportedListenable.value, isFalse);
    });
  });
}
