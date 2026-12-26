import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/screens/historical_todos_screen.dart';
import 'package:countdown_todo/screens/screen_time_detail_screen.dart';
import 'package:countdown_todo/services/memory_pressure_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MemoryPressureRegistry.resetForTesting();
  });

  tearDown(() {
    MemoryPressureRegistry.resetForTesting();
  });

  testWidgets(
    'ScreenTimeDetailScreen and HistoricalTodosScreen register and unregister MemoryPressureRegistry callbacks',
    (tester) async {
      final baselineCount = MemoryPressureRegistry.registeredCount;

      await tester.pumpWidget(
        MaterialApp(
          home: HistoricalTodosScreen(
            username: 'test_user',
            loadTodos: () async => <TodoItem>[],
            loadGroups: () async => <TodoGroup>[],
          ),
        ),
      );
      await tester.pump();
      expect(MemoryPressureRegistry.registeredCount, baselineCount + 1);

      expect(
        MemoryPressureRegistry.trim(MemoryTrimLevel.background),
        greaterThanOrEqualTo(1),
      );
      expect(
        MemoryPressureRegistry.trim(MemoryTrimLevel.pressure),
        greaterThanOrEqualTo(1),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ScreenTimeDetailScreen(todayStats: <dynamic>[]),
        ),
      );
      await tester.pump();
      // HistoricalTodosScreen disposed (-1) and ScreenTimeDetailScreen mounted (+1)
      expect(MemoryPressureRegistry.registeredCount, baselineCount + 1);

      expect(
        MemoryPressureRegistry.trim(MemoryTrimLevel.background),
        greaterThanOrEqualTo(1),
      );
      expect(
        MemoryPressureRegistry.trim(MemoryTrimLevel.pressure),
        greaterThanOrEqualTo(1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      expect(MemoryPressureRegistry.registeredCount, baselineCount);
    },
  );
}
