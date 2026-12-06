import 'dart:convert';

import 'package:countdown_todo/models/home_section_display_options.dart';
import 'package:countdown_todo/models/todo_display_options.dart';
import 'package:countdown_todo/services/home_display_settings_service.dart';
import 'package:countdown_todo/services/todo_display_settings_service.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TodoDisplaySettingsService.notifier.value = TodoDisplayOptions.standard;
    HomeDisplaySettingsService.notifier.value =
        HomeSectionDisplayOptions.standard;
  });

  group('HomeSectionDisplayOptions', () {
    test('standard and minimal presets report expected states', () {
      const standard = HomeSectionDisplayOptions.standard;
      const minimal = HomeSectionDisplayOptions.minimal;

      expect(standard.isStandard, isTrue);
      expect(standard.isMinimal, isFalse);
      expect(standard.isSimplified, isFalse);
      expect(standard.simplifiedItemCount, 0);

      expect(minimal.isStandard, isFalse);
      expect(minimal.isMinimal, isTrue);
      expect(minimal.isSimplified, isTrue);
      expect(minimal.simplifiedItemCount, greaterThan(0));
      expect(minimal.countdowns.isMinimal, isTrue);
      expect(minimal.agenda.isMinimal, isTrue);
      expect(minimal.agenda.showOverviewBar, isFalse);
      expect(minimal.agenda.showAttentionBanner, isFalse);
      expect(minimal.agenda.showEndedSummary, isFalse);
      expect(minimal.timeline.isMinimal, isTrue);
      expect(minimal.pomodoro.isMinimal, isTrue);
      expect(minimal.finance.isMinimal, isTrue);
      expect(minimal.habits.isMinimal, isTrue);
      expect(minimal.habits.showIconBadge, isFalse);
      expect(minimal.habits.showSubtitle, isFalse);
      expect(minimal.habits.showQuickActions, isFalse);
      expect(minimal.screenTime.isMinimal, isTrue);
      expect(minimal.math.isMinimal, isTrue);
      expect(minimal.aiSuggestion.isMinimal, isTrue);
    });

    test('toJson and fromJson round-trip all sections with safe fallbacks', () {
      final custom = HomeSectionDisplayOptions.standard.copyWith(
        countdowns: CountdownDisplayOptions.minimal,
        agenda: const AgendaDisplayOptions(
          showOverviewBar: false,
          showAttentionBanner: false,
          showEndedSummary: false,
          showSourceBadge: false,
          showDetail: false,
        ),
        timeline: const TimelineDisplayOptions(showCategoryBadge: false),
        pomodoro: const PomodoroDisplayOptions(showHourlyChart: false),
        finance: const FinanceDisplayOptions(showLatestTransaction: false),
        habits: const HabitDisplayOptions(
          showIconBadge: false,
          showSubtitle: false,
          showStampWatermark: false,
          showQuickActions: false,
        ),
        screenTime: const ScreenTimeDisplayOptions(showAppChart: false),
        math: const MathDisplayOptions(showBestTime: false),
        aiSuggestion: const DailyAiSuggestionDisplayOptions(
          showRippleBorder: false,
          showSummary: false,
          showFooterActions: false,
        ),
      );

      final roundTripped = HomeSectionDisplayOptions.fromJson(custom.toJson());
      expect(roundTripped, custom);

      final fallback = HomeSectionDisplayOptions.fromJson(const {
        'countdowns': {'showTargetDate': 'bad-type', 'useMutedColors': true},
        'screenTime': 'not-a-map',
      });
      expect(fallback.countdowns.showTargetDate, isTrue);
      expect(fallback.countdowns.useMutedColors, isTrue);
      expect(fallback.screenTime, ScreenTimeDisplayOptions.standard);
    });
  });

  group('HomeDisplaySettingsService', () {
    test('persists options per account, handles corrupt JSON, and coordinates global presets', () async {
      SharedPreferences.setMockInitialValues({
        StorageService.keyCurrentUser: 'alice',
        'home_section_display_options_bob': jsonEncode(
          HomeSectionDisplayOptions.minimal.toJson(),
        ),
        'home_section_display_options_alice': '{bad-json',
      });

      final aliceLoaded = await HomeDisplaySettingsService.load();
      expect(aliceLoaded, HomeSectionDisplayOptions.standard);

      final bobLoaded = await HomeDisplaySettingsService.load(username: 'bob');
      expect(bobLoaded, HomeSectionDisplayOptions.minimal);

      await HomeDisplaySettingsService.update(
        (current) => current.copyWith(
          screenTime: const ScreenTimeDisplayOptions(showDeviceChart: false),
        ),
        username: 'alice',
      );
      expect(
        HomeDisplaySettingsService.notifier.value.screenTime.showDeviceChart,
        isFalse,
      );
      expect(
        (await HomeDisplaySettingsService.load(username: 'alice'))
            .screenTime
            .showDeviceChart,
        isFalse,
      );

      await HomeDisplaySettingsService.applyGlobalMinimal(username: 'alice');
      expect(TodoDisplaySettingsService.notifier.value.isMinimal, isTrue);
      expect(HomeDisplaySettingsService.notifier.value.isMinimal, isTrue);
      expect(HomeDisplaySettingsService.isAnySimplified, isTrue);

      await HomeDisplaySettingsService.resetAll(username: 'alice');
      expect(TodoDisplaySettingsService.notifier.value.isStandard, isTrue);
      expect(HomeDisplaySettingsService.notifier.value.isStandard, isTrue);
      expect(HomeDisplaySettingsService.isAnySimplified, isFalse);
    });
  });
}
