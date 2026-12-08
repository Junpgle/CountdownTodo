import 'dart:convert';

import 'package:countdown_todo/models/todo_display_options.dart';
import 'package:countdown_todo/services/todo_display_settings_service.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TodoDisplaySettingsService.notifier.value = TodoDisplayOptions.standard;
  });

  group('TodoDisplayOptions', () {
    test('standard and minimal presets report expected states', () {
      const standard = TodoDisplayOptions.standard;
      const minimal = TodoDisplayOptions.minimal;

      expect(standard.isStandard, isTrue);
      expect(standard.isMinimal, isFalse);
      expect(standard.isSimplified, isFalse);
      expect(standard.simplifiedItemCount, 0);

      expect(minimal.isStandard, isFalse);
      expect(minimal.isMinimal, isTrue);
      expect(minimal.isSimplified, isTrue);
      expect(minimal.simplifiedItemCount, 11);
    });

    test('partial customization counts simplified items accurately', () {
      final custom = TodoDisplayOptions.standard.copyWith(
        showTeamAttribution: false,
        showRemark: false,
        useMutedColors: true,
      );

      expect(custom.isStandard, isFalse);
      expect(custom.isMinimal, isFalse);
      expect(custom.isSimplified, isTrue);
      expect(custom.simplifiedItemCount, 3);
    });

    test('toJson and fromJson round-trip all fields with safe defaults', () {
      const custom = TodoDisplayOptions(
        showProgressBar: false,
        showTeamAttribution: true,
        showDueDate: false,
        showStatusBadge: true,
        showRemark: false,
        showRecurrenceProgress: false,
        showAiHighlight: true,
        showDragHandle: false,
        showTeamFilterTabs: false,
        showOverdueBanner: true,
        useMutedColors: true,
      );

      final roundTripped = TodoDisplayOptions.fromJson(custom.toJson());
      expect(roundTripped, custom);

      final fallback = TodoDisplayOptions.fromJson(const {
        'showRemark': 'invalid-type',
        'showDueDate': false,
      });
      expect(fallback.showRemark, isTrue);
      expect(fallback.showDueDate, isFalse);
      expect(fallback.useMutedColors, isFalse);
    });
  });

  group('TodoDisplaySettingsService', () {
    test(
      'persists options per account and falls back on corrupt JSON',
      () async {
        SharedPreferences.setMockInitialValues({
          StorageService.keyCurrentUser: 'alice',
          'home_todo_display_options_bob': jsonEncode(
            TodoDisplayOptions.minimal.toJson(),
          ),
          'home_todo_display_options_alice': '{not-json',
        });

        final aliceInitial = await TodoDisplaySettingsService.load();
        expect(aliceInitial, TodoDisplayOptions.standard);
        expect(TodoDisplaySettingsService.notifier.value, aliceInitial);

        final bobLoaded = await TodoDisplaySettingsService.load(
          username: 'bob',
        );
        expect(bobLoaded, TodoDisplayOptions.minimal);
        expect(
          TodoDisplaySettingsService.notifier.value,
          TodoDisplayOptions.minimal,
        );

        final aliceCustom = TodoDisplayOptions.standard.copyWith(
          showProgressBar: false,
          showDueDate: false,
        );
        await TodoDisplaySettingsService.save(aliceCustom);
        expect(TodoDisplaySettingsService.notifier.value, aliceCustom);

        expect(await TodoDisplaySettingsService.load(), aliceCustom);
        expect(
          await TodoDisplaySettingsService.load(username: 'bob'),
          TodoDisplayOptions.minimal,
        );

        await TodoDisplaySettingsService.reset(username: 'alice');
        expect(
          TodoDisplaySettingsService.notifier.value,
          TodoDisplayOptions.standard,
        );
        expect(
          await TodoDisplaySettingsService.load(username: 'alice'),
          TodoDisplayOptions.standard,
        );
      },
    );
  });
}
