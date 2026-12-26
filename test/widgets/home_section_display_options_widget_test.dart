import 'package:countdown_todo/features/habits/models/habit_goal.dart';
import 'package:countdown_todo/features/habits/models/habit_goal_rule.dart';
import 'package:countdown_todo/features/habits/models/habit_progress.dart';
import 'package:countdown_todo/features/habits/widgets/habit_card.dart';
import 'package:countdown_todo/features/habits/widgets/habit_stamp_badge.dart';
import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/models/home_section_display_options.dart';
import 'package:countdown_todo/models/todo_display_options.dart';
import 'package:countdown_todo/screens/settings/pages/home_display_customization_page.dart';
import 'package:countdown_todo/screens/settings/pages/home_layout_settings_page.dart';
import 'package:countdown_todo/services/api_service.dart';
import 'package:countdown_todo/services/daily_ai_suggestion_service.dart';
import 'package:countdown_todo/services/home_agenda_repository.dart';
import 'package:countdown_todo/services/home_display_settings_service.dart';
import 'package:countdown_todo/services/plan_review_repository.dart';
import 'package:countdown_todo/services/plan_todo_guard.dart';
import 'package:countdown_todo/widgets/ai_water_border.dart';
import 'package:countdown_todo/widgets/countdown_section_widget.dart';
import 'package:countdown_todo/widgets/daily_ai_suggestion_card.dart';
import 'package:countdown_todo/widgets/floating_glass_control.dart';
import 'package:countdown_todo/widgets/home_agenda_card.dart';
import 'package:countdown_todo/widgets/home_display_live_preview.dart';
import 'package:countdown_todo/widgets/home_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<RouteSettings> pushedSettings = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedSettings.add(route.settings);
    super.didPush(route, previousRoute);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ApiService.setBaseUrlOverride('http://127.0.0.1:1');
    await HomeDisplaySettingsService.resetAll();
  });

  tearDown(ApiService.clearBaseUrlOverride);

  testWidgets('Urgent countdown stops pulsing when reduced motion is enabled', (
    tester,
  ) async {
    final today = DateTime(2026, 12, 6);
    Widget card(bool reduced) => MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: SingleChildScrollView(
            child: CountdownSectionWidget(
              countdowns: [
                CountdownItem(id: 'near', title: '期末答辩', targetDate: today),
              ],
              isLight: false,
              username: 'cd-user',
              now: () => today,
              onDataChanged: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(card(false));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('期末答辩'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'CountdownSectionWidget keeps header clean without tune button and reacts live to HomeDisplaySettingsService',
    (tester) async {
      final now = DateTime(2026, 12, 6, 10, 0);
      final countdown = CountdownItem(
        id: 'cd-1',
        title: '期末答辩',
        targetDate: DateTime(2026, 12, 16),
        teamUuid: 'team-1',
        teamName: '毕业组',
        creatorName: '李四',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CountdownSectionWidget(
                countdowns: [countdown],
                username: 'cd-user',
                isLight: false,
                now: () => now,
                onDataChanged: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('section_display_options_countdowns')),
        findsNothing,
      );
      expect(find.text('期末答辩'), findsOneWidget);
      expect(find.text('毕业组 · 李四'), findsOneWidget);
      expect(find.text('目标日: 2026-12-16'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);

      await HomeDisplaySettingsService.save(
        HomeSectionDisplayOptions.standard.copyWith(
          countdowns: CountdownDisplayOptions.minimal,
        ),
        username: 'cd-user',
      );
      await tester.pumpAndSettle();

      expect(find.text('期末答辩'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('毕业组 · 李四'), findsNothing);
      expect(find.text('目标日: 2026-12-16'), findsNothing);
      expect(find.text('全部'), findsNothing);
    },
  );

  testWidgets(
    'HomeAgendaCard toggles source badge, detail, and footer actions',
    (tester) async {
      final day = DateTime(2026, 12, 6);
      final instant = DateTime(2026, 12, 6, 9, 30);
      final item = HomeAgendaItem(
        id: 'course-1',
        title: '高等数学',
        sourceLabel: '课程',
        detail: '教三 201',
        start: DateTime(2026, 12, 6, 9, 0),
        end: DateTime(2026, 12, 6, 10, 30),
      );
      final endedItem = HomeAgendaItem(
        id: 'course-0',
        title: '晨读打卡',
        sourceLabel: '规划',
        start: DateTime(2026, 12, 6, 7, 0),
        end: DateTime(2026, 12, 6, 8, 0),
        completed: true,
      );
      final missedPlan = HomeAgendaItem(
        id: 'plan-missed',
        title: '实验流程检查',
        sourceLabel: '规划',
        start: DateTime(2026, 12, 6, 8, 0),
        end: DateTime(2026, 12, 6, 9, 0),
        plan: PlanTodayRow({
          'id': 'plan-1',
          'kind': 'plan',
          'title': '实验流程检查',
          'start': DateTime(2026, 12, 6, 8, 0).millisecondsSinceEpoch,
          'end': DateTime(2026, 12, 6, 9, 0).millisecondsSinceEpoch,
          'seconds': 3600,
          'status': TodoPlanStatus.missed.index,
          'focusSeconds': 0,
        }),
      );
      final projection = PlanAgendaProjection(
        PlanTodayCard(
          PlanReviewOverview(
            identity: const PlanTodoIdentity('agenda-test', 1),
            start: day,
            end: day.add(const Duration(days: 1)),
            plans: const {'n': 1, 'seconds': 3600},
            focus: const {'seconds': 1800},
            logs: const {},
            issues: 0,
            nextBoundary: instant,
          ),
          const [],
          instant,
        ),
        const {2: 1},
        const {},
      );
      final snapshot = HomeAgendaSnapshot(
        identity: const PlanTodoIdentity('agenda-test', 1),
        day: day,
        instant: instant,
        sources: {
          HomeAgendaSource.courses: [item, endedItem],
          HomeAgendaSource.plans: [missedPlan],
        },
        errors: const {},
        plans: projection,
        todos: const [],
        includeSchedules: true,
      );

      Widget buildAgenda(AgendaDisplayOptions options) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeAgendaCard(
              snapshot: snapshot,
              collapsed: false,
              loading: false,
              enabled: true,
              retryEnabled: true,
              showPlans: true,
              duration: const Duration(milliseconds: 150),
              displayOptions: options,
              onCollapse: () {},
              onStats: ([_]) {},
              onAll: ([_]) {},
              onTomorrow: ([_]) {},
              onAdd: ([_]) {},
              onItem: (_, [_]) {},
              onRetry: (_) {},
              planActions: (_, [_]) => const SizedBox.shrink(),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildAgenda(AgendaDisplayOptions.standard));
      await tester.pumpAndSettle();

      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('课程'), findsOneWidget);
      expect(find.text('教三 201'), findsOneWidget);
      expect(find.text('全部安排'), findsOneWidget);
      expect(find.textContaining('有效专注'), findsOneWidget);
      expect(find.textContaining('需处理 1'), findsOneWidget);
      expect(find.text('已结束 / 已完成 1 项'), findsOneWidget);

      await tester.pumpWidget(buildAgenda(AgendaDisplayOptions.minimal));
      await tester.pumpAndSettle();

      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('课程'), findsNothing);
      expect(find.text('教三 201'), findsNothing);
      expect(find.text('全部安排'), findsNothing);
      expect(find.textContaining('有效专注'), findsNothing);
      expect(find.textContaining('需处理 1'), findsNothing);
      expect(find.text('已结束 / 已完成 1 项'), findsNothing);
    },
  );

  testWidgets(
    'ScreenTimeCard and MathStatsCard support minimal display options',
    (tester) async {
      final stats = [
        {'device_name': 'Phone', 'app_name': '阅读', 'duration': 3600},
      ];
      final syncTime = DateTime(2026, 12, 6, 15, 20);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  ScreenTimeCard(
                    stats: stats,
                    hasPermission: true,
                    lastSyncTime: syncTime,
                    displayOptions: ScreenTimeDisplayOptions.minimal,
                    onOpenSettings: () {},
                    onViewDetail: () {},
                  ),
                  MathStatsCard(
                    stats: const {
                      'todayCount': 2,
                      'bestTime': 18,
                      'accuracy': 0.95,
                    },
                    displayOptions: MathDisplayOptions.minimal,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今日总计'), findsOneWidget);
      expect(find.text('更新: 15:20'), findsNothing);
      expect(find.text('设备分布'), findsNothing);
      expect(find.text('Top 应用'), findsNothing);

      expect(find.text('今日已完成 2 次测验'), findsOneWidget);
      expect(find.text('最佳战绩'), findsNothing);
      expect(find.text('总正确率'), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    },
  );

  testWidgets(
    'HomeLayoutSettingsPage opens HomeDisplayCustomizationPage with pinned live preview on narrow viewport',
    (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final observer = _RecordingNavigatorObserver();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: const HomeLayoutSettingsPage(isEmbedded: true),
        ),
      );
      await tester.pumpAndSettle();

      final openEntry = find.byKey(
        const ValueKey('home_layout_open_display_customization'),
      );
      await tester.scrollUntilVisible(
        openEntry,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(openEntry);
      await tester.pumpAndSettle();

      expect(observer.pushedSettings.last.name, '首页简洁与显示自定义');
      final customPageFinder = find.byType(HomeDisplayCustomizationPage);
      expect(customPageFinder, findsOneWidget);
      expect(
        tester
            .widget<HomeDisplayCustomizationPage>(customPageFinder)
            .isEmbedded,
        isTrue,
      );
      expect(find.byType(FloatingGlassAppBar), findsNothing);
      final previewFinder = find.byKey(
        const ValueKey('home_layout_live_preview'),
      );
      expect(previewFinder, findsOneWidget);
      final initialPreviewTop = tester.getTopLeft(previewFinder).dy;

      // Scroll the bottom switch list to the last todo toggle; preview stays pinned.
      final overdueToggle = find.byKey(
        const ValueKey('todo_display_option_showOverdueBanner'),
      );
      await tester.scrollUntilVisible(
        overdueToggle,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(previewFinder).dy, initialPreviewTop);
      expect(find.text('1 条逾期任务待整理'), findsOneWidget);

      await tester.tap(overdueToggle);
      await tester.pumpAndSettle();
      expect(find.text('1 条逾期任务待整理'), findsNothing);
    },
  );

  testWidgets(
    'HomeDisplayCustomizationPage shows side-by-side pinned preview on wide viewport',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: HomeDisplayCustomizationPage()),
      );
      await tester.pumpAndSettle();

      final previewFinder = find.byKey(
        const ValueKey('home_layout_live_preview'),
      );
      final panelFinder = find.byKey(
        const ValueKey('home_layout_custom_panel_todos'),
      );
      expect(previewFinder, findsOneWidget);
      expect(panelFinder, findsOneWidget);
      expect(
        tester.getTopLeft(previewFinder).dx,
        lessThan(tester.getTopLeft(panelFinder).dx),
      );

      final globalSwitch = find.byKey(
        const ValueKey('home_layout_global_minimal_switch'),
      );
      await tester.tap(globalSwitch);
      await tester.pumpAndSettle();

      expect(find.text('准备期末汇报材料'), findsOneWidget);
      expect(find.text('项目组 · 张三'), findsNothing);

      final financeChip = find.byKey(
        const ValueKey('home_layout_preview_chip_finance'),
      );
      await tester.tap(financeChip);
      await tester.pumpAndSettle();

      expect(find.text('实时预览 · 本月记账'), findsOneWidget);
      expect(find.text('收入'), findsNothing);

      await tester.tap(globalSwitch);
      await tester.pumpAndSettle();
      expect(find.text('收入'), findsOneWidget);
      expect(find.text('校园食堂 · 最近一笔'), findsOneWidget);
    },
  );

  testWidgets('HomeDisplayLivePreview reflects todos custom switches', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeDisplayLivePreview(
            section: HomeDisplayPreviewSection.todos,
            todoOptions: TodoDisplayOptions.standard.copyWith(
              showRemark: false,
              showDueDate: false,
            ),
            sectionOptions: HomeSectionDisplayOptions.standard,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('准备期末汇报材料'), findsOneWidget);
    expect(find.text('项目组 · 张三'), findsOneWidget);
    expect(find.text('12/06 20:00前完成'), findsNothing);
    expect(find.text('补充 Q4 数据图表'), findsNothing);
  });

  testWidgets(
    'HabitCard hides optional elements and quick actions in minimal mode',
    (tester) async {
      final goal = HabitGoal(
        uuid: 'habit-minimal-test',
        name: '晨间阅读',
        icon: '📖',
        sourceType: HabitSourceType.quantityCheckIn,
      );
      final rule = HabitGoalRuleRevision(
        habitUuid: goal.uuid,
        targetValue: 1,
        unit: '次',
      );
      final progress = HabitProgress(
        period: DateTime(2026, 12, 6),
        currentValue: 1,
        targetValue: 1,
        completionRatio: 1,
        hasRecord: true,
        goalMet: true,
        isPlanned: true,
        isFinished: false,
      );
      final dayProgress = HabitDayProgress(
        habit: goal,
        logicalDate: DateTime(2026, 12, 6),
        status: HabitDayStatus.met,
        progress: progress,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HabitCard(
              goal: goal,
              rule: rule,
              dayProgress: dayProgress,
              onChanged: () {},
              displayOptions: HabitDisplayOptions.standard,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('晨间阅读'), findsOneWidget);
      expect(find.text('📖'), findsOneWidget);
      expect(find.textContaining('1 / 1 次'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byType(HabitStampBadge), findsOneWidget);
      expect(find.text('已完成'), findsOneWidget);
      expect(find.byType(TextButton), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HabitCard(
              goal: goal,
              rule: rule,
              dayProgress: dayProgress,
              onChanged: () {},
              displayOptions: HabitDisplayOptions.minimal,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('晨间阅读'), findsOneWidget);
      expect(find.text('📖'), findsNothing);
      expect(find.textContaining('1 / 1 次'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(HabitStampBadge), findsNothing);
      expect(find.text('已完成'), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    },
  );

  testWidgets(
    'DailyAiSuggestionCard hides decorative and detail elements in minimal mode',
    (tester) async {
      final previousInterval =
          VisibilityDetectorController.instance.updateInterval;
      VisibilityDetectorController.instance.updateInterval = Duration.zero;
      addTearDown(
        () => VisibilityDetectorController.instance.updateInterval =
            previousInterval,
      );

      final snapshot = DailyAiSuggestionSnapshot(
        enabled: true,
        suggestion: DailyAiSuggestion(
          dateKey: '2026-12-06',
          summary: '专注节奏很好，记得留出喘息时间。',
          generatedAtMs: 1,
          items: const [
            DailyAiSuggestionItem(
              title: '上午推进实验环境与基础调试',
              reason: '规划进行中，先跑通基础',
              priority: DailyAiSuggestionPriority.high,
            ),
            DailyAiSuggestionItem(
              title: '12:00-14:00 吃饭午休留白',
              reason: '空档120分钟',
              priority: DailyAiSuggestionPriority.medium,
            ),
          ],
        ),
      );

      Widget buildSuggestion(DailyAiSuggestionDisplayOptions options) =>
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DailyAiSuggestionCard(
                  snapshot: snapshot,
                  isLight: false,
                  todos: const [],
                  displayOptionsOverride: options,
                  onRefresh: () {},
                  onToggleExpanded: (_) {},
                  onDismiss: () {},
                  onOpenModelConfig: () {},
                  onOpenTodo: (_) {},
                  onOpenAiChat: (_) {},
                  onAskAiOnce: () {},
                  onEnableDaily: () {},
                  onKeepManualSection: () {},
                  onDeclinePrompt: () {},
                ),
              ),
            ),
          );

      await tester.pumpWidget(
        buildSuggestion(DailyAiSuggestionDisplayOptions.standard),
      );
      await tester.pump();

      expect(find.text('今日 AI 建议'), findsOneWidget);
      expect(find.text('2 项'), findsOneWidget);
      expect(find.byType(AiWaterRippleBorder), findsOneWidget);
      expect(find.text('专注节奏很好，记得留出喘息时间。'), findsOneWidget);
      expect(find.text('上午推进实验环境与基础调试'), findsOneWidget);
      expect(find.text('优先'), findsOneWidget);
      expect(find.text('规划进行中，先跑通基础'), findsOneWidget);
      expect(find.text('重新生成'), findsOneWidget);
      expect(find.text('和 AI 细聊今日安排 →'), findsOneWidget);

      await tester.pumpWidget(
        buildSuggestion(DailyAiSuggestionDisplayOptions.minimal),
      );
      await tester.pump();

      expect(find.text('今日 AI 建议'), findsOneWidget);
      expect(find.text('上午推进实验环境与基础调试'), findsOneWidget);
      expect(find.text('12:00-14:00 吃饭午休留白'), findsOneWidget);
      expect(find.text('2 项'), findsNothing);
      expect(find.byType(AiWaterRippleBorder), findsNothing);
      expect(find.text('专注节奏很好，记得留出喘息时间。'), findsNothing);
      expect(find.text('优先'), findsNothing);
      expect(find.text('规划进行中，先跑通基础'), findsNothing);
      expect(find.text('重新生成'), findsNothing);
      expect(find.text('和 AI 细聊今日安排 →'), findsNothing);
    },
  );
}
