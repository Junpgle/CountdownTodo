import 'package:flutter/foundation.dart';

class WindowService {
  static Future<bool> Function()? onShowCloseConfirm;
  static final ValueNotifier<bool> windowIsActiveListenable = ValueNotifier(
    true,
  );

  static Future<void> init() async {}

  static Future<void> restoreStartupBoundsAndRepairViewport() async {}

  static void schedulePostShowViewportRepair() {}

  static const String macLiveActivitiesPrefKey =
      'macos_live_activities_enabled';
  static const String macLiveActivitiesAutoSwitchPrefKey =
      'macos_live_activities_auto_switch_with_island';

  static Future<void> configureMacIsland() async {}

  static Future<void> configureMacLiveActivities() async {}

  static Future<Map<String, dynamic>> getMacLiveActivitiesStatus() async =>
      <String, dynamic>{
        'supported': false,
        'systemEnabled': false,
        'enabled': false,
        'focusActive': false,
        'ongoingActive': false,
      };

  static Future<bool> triggerMacLiveActivityDemo(String kind) async => false;

  static Future<Map<String, dynamic>> getMacIslandBrowserSettings() async =>
      <String, dynamic>{'browsers': <Map<String, String>>[], 'selectedId': ''};

  static Future<bool> setMacIslandDefaultBrowser(String browserId) async =>
      false;

  static Future<bool> setMacIslandVisibilityShortcut({
    required String key,
    required bool command,
    required bool option,
    required bool control,
    required bool shift,
  }) async => false;
}
