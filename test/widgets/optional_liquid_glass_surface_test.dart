import 'dart:ui';

import 'package:countdown_todo/services/liquid_glass_effect_service.dart';
import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/screens/animation_settings_page.dart';
import 'package:countdown_todo/theme/app_liquid_glass_theme.dart';
import 'package:countdown_todo/widgets/app_detail_widgets.dart';
import 'package:countdown_todo/widgets/app_settings_widgets.dart';
import 'package:countdown_todo/widgets/course_section_widget.dart';
import 'package:countdown_todo/widgets/floating_glass_control.dart';
import 'package:countdown_todo/widgets/home_sections.dart';
import 'package:countdown_todo/widgets/optional_liquid_glass_surface.dart';
import 'package:countdown_todo/widgets/platform_backdrop_filter.dart';
import 'package:countdown_todo/widgets/todo_group_widget.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setPowerSaveMode(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
  });

  tearDown(GlassPerformanceMonitor.stop);

  testWidgets('keeps the existing surface when Liquid Glass is disabled', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassSurface(
            height: 64,
            margin: EdgeInsets.zero,
            borderRadius: 32,
            tint: Colors.blue.withValues(alpha: 0.1),
            isDark: false,
            fallback: const SizedBox(key: Key('fallback')),
            child: const SizedBox(key: Key('glass-child')),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('fallback')), findsOneWidget);
    expect(find.byKey(const Key('glass-child')), findsNothing);
  });

  testWidgets('offers Liquid Glass as an optional effect', (tester) async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AnimationSettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Liquid Glass'), findsOneWidget);
    expect(find.text('全应用玻璃材质、折射与半透明层次 (可选)'), findsOneWidget);
    expect(find.text('Liquid Glass 模式', skipOffstage: false), findsOneWidget);
    expect(find.text('标准', skipOffstage: false), findsOneWidget);
    expect(find.text('增强', skipOffstage: false), findsOneWidget);
    expect(find.text('性能预设'), findsOneWidget);
    expect(find.text('极致流畅'), findsOneWidget);
    expect(find.text('均衡模式'), findsOneWidget);
    expect(find.text('完整动效'), findsOneWidget);
    expect(find.byType(Switch), findsWidgets);
  });

  testWidgets(
    'power saver shows effective core effects without losing preferences',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'enable_animations': true,
        'enable_lazy_load': true,
        'enable_screen_radius': true,
        'enable_predictive_back': true,
        'enable_motion_blur': true,
        'enable_layer_blur': true,
      });
      await LiquidGlassEffectService.setPowerSaveMode(true);
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
      addTearDown(() async {
        await LiquidGlassEffectService.setEnabled(false);
        await LiquidGlassEffectService.setPowerSaveMode(false);
        await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
      });
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AnimationSettingsPage(powerSaveModeOverride: true),
        ),
      );
      await tester.pumpAndSettle();

      LiquidGlassSwitch effectSwitch(String key) {
        return tester.widget<LiquidGlassSwitch>(
          find.byKey(ValueKey<String>(key)),
        );
      }

      for (final key in const [
        'animation-settings-page-animation-switch',
        'animation-settings-screen-radius-switch',
        'animation-settings-predictive-back-switch',
        'animation-settings-motion-blur-switch',
        'animation-settings-layer-blur-switch',
        'animation-settings-liquid-glass-switch',
      ]) {
        final widget = effectSwitch(key);
        expect(widget.value, isFalse, reason: key);
        expect(widget.onChanged, isNull, reason: key);
      }

      final lazyLoad = effectSwitch('animation-settings-lazy-load-switch');
      expect(lazyLoad.value, isTrue);
      expect(lazyLoad.onChanged, isNotNull);
      expect(
        find.byKey(
          const ValueKey<String>(
            'animation-settings-power-save-effective-note',
          ),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('省电模式下已暂停；退出后恢复增强模式'), findsOneWidget);

      expect(LiquidGlassEffectService.preferredConfiguration.enabled, isTrue);
      expect(
        LiquidGlassEffectService.preferredConfiguration.mode,
        LiquidGlassEffectMode.enhanced,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('enable_liquid_glass'), isTrue);
    },
  );

  testWidgets('does not add safe-area gaps inside animation grids', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AnimationSettingsPage()));
    await tester.pumpAndSettle();

    final presetHeading = tester.getTopLeft(find.text('性能预设')).dy;
    final presetCard = tester
        .getTopLeft(
          find.ancestor(of: find.text('极致流畅'), matching: find.byType(Card)),
        )
        .dy;
    final toggleHeading = tester.getTopLeft(find.text('核心特效开关')).dy;
    final toggleCard = tester
        .getTopLeft(
          find.ancestor(
            of: find.text('启用页面动画'),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .dy;

    expect(presetCard - presetHeading, lessThan(40));
    expect(toggleCard - toggleHeading, lessThan(40));
  });

  testWidgets('uses static glass material for repeated settings surfaces', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [
              AppSettingsCard(child: Text('Shared settings content')),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(OptionalLiquidGlassPanel), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('optional-liquid-glass-static-panel')),
      findsOneWidget,
    );
    expect(find.byType(GlassContainer), findsNothing);
    expect(find.text('Shared settings content'), findsOneWidget);
  });

  testWidgets('staticMaterial panel avoids BackdropFilter without any scope', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              OptionalLiquidGlassPanel(
                mode: OptionalLiquidGlassPanelMode.staticMaterial,
                fallback: SizedBox(),
                child: Text('Unscoped static panel'),
              ),
              OptionalLiquidGlassBackdropScope(
                isSolidBackground: true,
                child: AppSettingsCard(child: Text('Solid scoped settings')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      find.byKey(const ValueKey<String>('optional-liquid-glass-static-panel')),
      findsNWidgets(2),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Unscoped static panel'), findsOneWidget);
    expect(find.text('Solid scoped settings'), findsOneWidget);
  });

  testWidgets(
    'staticMaterial mode inside overlay avoids redundant BackdropFilter',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OptionalLiquidGlassOverlayScope(
              child: OptionalLiquidGlassPanel(
                mode: OptionalLiquidGlassPanelMode.staticMaterial,
                fallback: SizedBox(),
                child: Text('Pure static panel'),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(OptionalLiquidGlassPanel), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('optional-liquid-glass-static-panel'),
        ),
        findsOneWidget,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Pure static panel'), findsOneWidget);
    },
  );

  testWidgets(
    'adaptive cards maintain BackdropFilter blur effect on scrollables',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionalLiquidGlassScrollOptimizer(
              child: ListView(
                children: const [
                  OptionalLiquidGlassCard(
                    fallbackDecoration: BoxDecoration(),
                    child: Text('Card with live blur'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(BackdropFilter), findsWidgets);
      expect(find.text('Card with live blur'), findsOneWidget);
    },
  );

  testWidgets('scroll optimizer keeps descendants mounted during a gesture', (
    tester,
  ) async {
    const glassChild = Key('glass-scroll-child');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassScrollOptimizer(
            child: ListView(
              children: const [
                SizedBox(height: 300),
                Text('Glass stays live', key: glassChild),
                SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropGroup), findsOneWidget);
    expect(find.byKey(glassChild), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(200, 500));
    await gesture.moveBy(const Offset(0, -180));
    await tester.pump();

    expect(find.byKey(glassChild), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
  });
  testWidgets('enhanced cards keep their live grouped glass while scrolling', (
    tester,
  ) async {
    // Premium warm-up loads real shader assets that the test asset bundle
    // does not ship; silence those environment-only reports.
    final previousErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {};
    try {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
    } finally {
      FlutterError.onError = previousErrorHandler;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassScrollOptimizer(
            child: ListView(
              children: [
                OptionalLiquidGlassCard(
                  height: 300,
                  fallbackDecoration: const BoxDecoration(),
                  child: const Text('Live glass card'),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    const groupedKey = ValueKey<String>('optional-liquid-glass-grouped-panel');
    const staticKey = ValueKey<String>('optional-liquid-glass-static-panel');

    expect(find.byKey(groupedKey), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();

    // Mid-gesture the card must still render real glass — the grouped live
    // blur is never swapped for a flat material while scrolling.
    expect(find.byKey(groupedKey), findsOneWidget);
    expect(find.byKey(staticKey), findsNothing);
    expect(find.text('Live glass card'), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(groupedKey), findsOneWidget);
    expect(find.byKey(staticKey), findsNothing);
  });

  testWidgets('enhanced bottom bar renders one consistent frosted glass', (
    tester,
  ) async {
    // Premium warm-up loads real shader assets that the test asset bundle
    // does not ship; silence those environment-only reports.
    final previousErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {};
    try {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
    } finally {
      FlutterError.onError = previousErrorHandler;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassSurface(
            height: 72,
            margin: EdgeInsets.zero,
            borderRadius: 34,
            tint: Colors.blue.withValues(alpha: 0.1),
            isDark: false,
            fallback: const SizedBox(key: Key('fallback')),
            child: const Text('Bottom bar'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    // Enhanced mode pins the bar to a single live frosted-glass treatment:
    // one real backdrop blur, no premium container, no tier swapping.
    expect(find.byType(GlassContainer), findsNothing);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(ClipRSuperellipse), findsOneWidget);
    expect(find.text('Bottom bar'), findsOneWidget);

    // The specular white rim wraps the whole surface.
    final decorated = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(BackdropFilter),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = decorated.decoration as BoxDecoration;
    final border = decoration.border! as Border;
    expect(border.top.width, 1);
    expect(border.top.color, Colors.white.withValues(alpha: 0.62));
  });

  testWidgets('standard bottom bar keeps the lightweight shader container', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassSurface(
            height: 72,
            margin: EdgeInsets.zero,
            borderRadius: 34,
            tint: Colors.blue.withValues(alpha: 0.1),
            isDark: false,
            fallback: const SizedBox(key: Key('fallback')),
            child: const Text('Bottom bar'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    final container = tester.widget<GlassContainer>(
      find.byType(GlassContainer),
    );
    expect(container.quality, GlassQuality.standard);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Bottom bar'), findsOneWidget);
  });

  testWidgets('bottom bar can paint elevated controls above its glass shell', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    const elevatedChild = Key('elevated-bottom-bar-child');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalLiquidGlassSurface(
            height: 72,
            margin: EdgeInsets.zero,
            borderRadius: 34,
            tint: Colors.blue.withValues(alpha: 0.1),
            isDark: false,
            allowChildOverflow: true,
            fallback: const SizedBox(),
            child: const SizedBox(key: elevatedChild),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byKey(elevatedChild), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(GlassContainer),
        matching: find.byKey(elevatedChild),
      ),
      findsNothing,
    );
    final overflowStack = tester
        .widgetList<Stack>(find.byType(Stack))
        .firstWhere((stack) => stack.clipBehavior == Clip.none);
    expect(overflowStack.fit, StackFit.expand);
  });

  testWidgets(
    'wallpaper cards use a translucent dark material in standard mode',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
      final colorScheme = ColorScheme.fromSeed(seedColor: Colors.indigo);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colorScheme, useMaterial3: true),
          home: Scaffold(
            body: OptionalLiquidGlassCard(
              isDark: true,
              tint: colorScheme.scrim.withValues(alpha: 0.16),
              fallbackDecoration: const BoxDecoration(),
              child: const Text('Wallpaper card'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      final container = tester.widget<Container>(
        find.byKey(
          const ValueKey<String>('optional-liquid-glass-static-panel'),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      final gradient = decoration.gradient! as LinearGradient;

      expect(gradient.colors, hasLength(2));
      for (final color in gradient.colors) {
        expect(color.computeLuminance(), lessThan(0.08));
        expect(color.a, lessThan(0.6));
      }
    },
  );

  testWidgets(
    'wallpaper dashboard cards adapt harmoniously to light UI and dark mode',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
      final colorScheme = ColorScheme.fromSeed(seedColor: Colors.green);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colorScheme, useMaterial3: true),
          home: Scaffold(
            body: Column(
              children: [
                ScreenTimeCard(
                  stats: const [],
                  hasPermission: false,
                  isLight: true,
                  onOpenSettings: () {},
                  onViewDetail: () {},
                ),
                MathStatsCard(stats: const {}, isLight: true, onTap: () {}),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      final cards = tester
          .widgetList<Container>(
            find.byKey(
              const ValueKey<String>('optional-liquid-glass-static-panel'),
            ),
          )
          .toList();
      expect(cards, hasLength(2));
      for (final card in cards) {
        final decoration = card.decoration! as BoxDecoration;
        final gradient = decoration.gradient! as LinearGradient;
        expect(decoration.borderRadius, BorderRadius.circular(24));
        // In light theme, cards use light frosted glass treatment (> 0.8 luminance)
        expect(gradient.colors.first.computeLuminance(), greaterThan(0.8));
      }

      final screenTimeTitle = tester.widget<Text>(find.text('未开启屏幕时间统计'));
      final mathTitle = tester.widget<Text>(find.text('今日还未完成测验'));
      expect(screenTimeTitle.style?.color, colorScheme.onSurface);
      expect(mathTitle.style?.color, colorScheme.onSurface);
    },
  );

  testWidgets('folder header taps keep toggling expand and collapse', (
    tester,
  ) async {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;

    Future<void> verifyToggling(LiquidGlassEffectMode mode) async {
      // Premium warm-up loads real shader assets that the test asset bundle
      // does not ship; silence those environment-only reports.
      final previousErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {};
      try {
        await LiquidGlassEffectService.setEnabled(true);
        await LiquidGlassEffectService.setMode(mode);
      } finally {
        FlutterError.onError = previousErrorHandler;
      }

      var toggles = 0;
      final group = TodoGroup(id: 'folder-toggle-${mode.name}', name: '工作');
      Widget buildFolder() => MaterialApp(
        home: Scaffold(
          body: TodoGroupWidget(
            group: group,
            groupTodos: const [],
            isLight: false,
            teamRoles: const {},
            onToggle: () => toggles++,
            onTodoToggle: (_) {},
            onTodoDropped: (_) {},
            onDelete: () {},
            onTodoTap: (_) {},
            onTodoDelete: (_) {},
          ),
        ),
      );

      await tester.pumpWidget(buildFolder());
      await tester.pump(const Duration(milliseconds: 16));

      // Collapse -> expand.
      await tester.tap(find.text('工作'));
      await tester.pump();
      expect(toggles, 1, reason: '${mode.name}: expand tap lost');

      // Expand -> collapse (the regression the user reported).
      group.isExpanded = true;
      await tester.pumpWidget(buildFolder());
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tap(find.text('工作'));
      await tester.pump();
      expect(toggles, 2, reason: '${mode.name}: collapse tap lost');
    }

    await verifyToggling(LiquidGlassEffectMode.standard);
    await verifyToggling(LiquidGlassEffectMode.enhanced);

    // Flush VisibilityDetector's internal throttle timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('folder cards use the shared glass shell', (tester) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
    // Disable VisibilityDetector's internal throttle timer so nothing is left
    // pending when the test ends.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;

    Widget buildFolder({required bool expanded}) => MaterialApp(
      home: Scaffold(
        body: TodoGroupWidget(
          group: TodoGroup(id: 'folder-glass', name: '工作')
            ..isExpanded = expanded,
          groupTodos: const [],
          isLight: false,
          teamRoles: const {},
          onToggle: () {},
          onTodoToggle: (_) {},
          onTodoDropped: (_) {},
          onDelete: () {},
          onTodoTap: (_) {},
          onTodoDelete: (_) {},
        ),
      ),
    );

    BoxDecoration folderDecoration() {
      final container = tester.widget<Container>(
        find.byKey(
          const ValueKey<String>('optional-liquid-glass-static-panel'),
        ),
      );
      return container.decoration! as BoxDecoration;
    }

    // Collapsed: rounded on every corner, with the high-contrast glass fill
    // that keeps dense folder text legible.
    await tester.pumpWidget(buildFolder(expanded: false));
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(OptionalLiquidGlassCard), findsOneWidget);
    expect(folderDecoration().borderRadius, BorderRadius.circular(20));
    expect(
      (folderDecoration().gradient! as LinearGradient).colors.last.a,
      liquidGlassBackerOpacity(
        liquidGlassHighContrastStaticOpacityFor(isDark: false),
        LiquidGlassEffectService.configuration,
      ),
    );
    expect(find.text('工作'), findsOneWidget);

    // Expanded: the header and todo list share ONE continuous glass surface
    // with rounded top corners and a softer rounded bottom.
    await tester.pumpWidget(buildFolder(expanded: true));
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      folderDecoration().borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(20),
        topRight: Radius.circular(20),
        bottomLeft: Radius.circular(24),
        bottomRight: Radius.circular(24),
      ),
    );
    expect(find.text('工作'), findsOneWidget);
  });

  testWidgets(
    'date-only folder todo stays due today with partial-day progress',
    (tester) async {
      VisibilityDetectorController.instance.updateInterval = Duration.zero;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todo = TodoItem(
        id: 'date-only-today',
        title: '当天完成',
        createdDate: today
            .subtract(const Duration(days: 1))
            .millisecondsSinceEpoch,
        dueDate: today,
        isAllDay: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TodoGroupWidget(
                group: TodoGroup(
                  id: 'date-only-folder',
                  name: '今日',
                  isExpanded: true,
                ),
                groupTodos: [todo],
                isLight: false,
                teamRoles: const {},
                onToggle: () {},
                onTodoToggle: (_) {},
                onTodoDropped: (_) {},
                onDelete: () {},
                onTodoTap: (_) {},
                onTodoDelete: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1300));

      expect(find.text('今天截止'), findsOneWidget);
      expect(find.text('已逾期'), findsNothing);
      final progressWidths = tester
          .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .map((bar) => bar.widthFactor)
          .whereType<double>();
      expect(progressWidths.any((width) => width > 0 && width < 1), isTrue);
    },
  );

  testWidgets('wallpaper cards keep fallback foregrounds when glass is off', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
    final colorScheme = ColorScheme.fromSeed(seedColor: Colors.green);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: colorScheme, useMaterial3: true),
        home: Scaffold(
          body: Column(
            children: [
              ScreenTimeCard(
                stats: const [],
                hasPermission: false,
                isLight: true,
                onOpenSettings: () {},
                onViewDetail: () {},
              ),
              MathStatsCard(stats: const {}, isLight: true, onTap: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(GlassContainer), findsNothing);
    final screenTimeTitle = tester.widget<Text>(find.text('未开启屏幕时间统计'));
    final mathTitle = tester.widget<Text>(find.text('今日还未完成测验'));
    expect(screenTimeTitle.style?.color, colorScheme.onSurface);
    expect(mathTitle.style?.color, colorScheme.onSurface);
  });

  testWidgets('math fallback keeps its rounded outline in dark mode', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(false);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: Colors.green,
      brightness: Brightness.dark,
    );
    final theme = ThemeData(colorScheme: colorScheme, useMaterial3: true);

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: MathStatsCard(stats: const {}, onTap: () {}),
        ),
      ),
    );

    final card = tester.widget<OptionalLiquidGlassCard>(
      find.byType(OptionalLiquidGlassCard),
    );
    final decoration = card.fallbackDecoration as BoxDecoration;
    final border = decoration.border! as Border;
    expect(decoration.borderRadius, BorderRadius.circular(24));
    expect(border.top.width, 1);
    expect(border.top.color, theme.dividerColor.withValues(alpha: 0.5));
  });

  testWidgets('course cards use the shared optional glass shell', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    final course = CourseItem(
      uuid: 'liquid-glass-course',
      courseName: '高等数学',
      teacherName: '测试教师',
      date: '2026-08-25',
      weekday: 2,
      startTime: 800,
      endTime: 950,
      weekIndex: 1,
      roomName: '测试教室',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CourseSectionWidget(
            dashboardCourseData: {
              'title': '今日课程',
              'courses': [course],
            },
            isLight: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(OptionalLiquidGlassCard), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('optional-liquid-glass-static-panel')),
      findsOneWidget,
    );
    expect(find.text('高等数学'), findsOneWidget);
  });

  testWidgets('detail header avoids the black first-frame glass layer', (
    tester,
  ) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppDetailHeader(icon: Icons.class_rounded, title: '高等数学'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      find.byKey(const ValueKey<String>('optional-liquid-glass-static-panel')),
      findsOneWidget,
    );
    expect(find.byType(GlassContainer), findsNothing);
    expect(find.text('高等数学'), findsOneWidget);
  });

  testWidgets('detail screen fades content beneath its top bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AppDetailScreen(
          appBarTitle: '详情',
          icon: Icons.info_outline,
          title: '示例详情',
          sections: [
            AppDetailSection(title: '信息', children: [SizedBox(height: 700)]),
          ],
        ),
      ),
    );
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    final listView = tester.widget<ListView>(find.byType(ListView));
    final listPadding = listView.padding! as EdgeInsets;

    expect(scaffold.extendBodyBehindAppBar, isTrue);
    expect(find.byType(FloatingGlassTopBarContentFade), findsOneWidget);
    expect(listPadding.top, greaterThan(kToolbarHeight));
  });

  test('glass theme changes stock Material surfaces only while enabled', () {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      useMaterial3: true,
    );

    expect(
      identical(
        applyAppLiquidGlassTheme(
          base,
          enabled: false,
          mode: LiquidGlassEffectMode.standard,
        ),
        base,
      ),
      isTrue,
    );

    final glass = applyAppLiquidGlassTheme(
      base,
      enabled: true,
      mode: LiquidGlassEffectMode.enhanced,
    );
    expect(glass.cardTheme.color, isNotNull);
    expect(glass.cardTheme.color!.a, lessThan(1));
    expect(glass.dialogTheme.backgroundColor, isNotNull);
    expect(glass.bottomSheetTheme.showDragHandle, isTrue);
    expect(glass.inputDecorationTheme.filled, isTrue);

    for (final style in [
      glass.elevatedButtonTheme.style,
      glass.filledButtonTheme.style,
      glass.outlinedButtonTheme.style,
      glass.textButtonTheme.style,
      glass.iconButtonTheme.style,
    ]) {
      expect(style?.backgroundBuilder, isNotNull);
      expect(style?.side?.resolve(const <WidgetState>{}), BorderSide.none);
    }

    final segStyle = glass.segmentedButtonTheme.style;
    expect(segStyle?.backgroundBuilder, isNotNull);
    expect(
      segStyle?.side?.resolve(const <WidgetState>{}),
      isNot(BorderSide.none),
    );
    expect(
      segStyle?.backgroundColor?.resolve(
        const <WidgetState>{WidgetState.selected},
      ),
      isNot(Colors.transparent),
    );
  });

  test('maps standard and enhanced modes to distinct renderer tiers', () {
    expect(
      liquidGlassPanelQualityFor(LiquidGlassEffectMode.standard),
      GlassQuality.minimal,
    );
    expect(
      liquidGlassPanelQualityFor(LiquidGlassEffectMode.enhanced),
      GlassQuality.standard,
    );
    expect(
      liquidGlassSurfaceQualityFor(LiquidGlassEffectMode.standard),
      GlassQuality.standard,
    );
    expect(
      liquidGlassSurfaceQualityFor(LiquidGlassEffectMode.enhanced),
      GlassQuality.premium,
    );
    expect(
      liquidGlassUsesGroupedBackdropFor(
        LiquidGlassEffectMode.enhanced,
        OptionalLiquidGlassPanelMode.adaptiveRepeated,
      ),
      isTrue,
    );
    expect(
      liquidGlassUsesGroupedBackdropFor(
        LiquidGlassEffectMode.standard,
        OptionalLiquidGlassPanelMode.adaptiveRepeated,
      ),
      isFalse,
    );
    expect(
      liquidGlassPanelBackerOpacityFor(
        LiquidGlassEffectMode.enhanced,
        isDark: false,
      ),
      greaterThan(
        liquidGlassPanelBackerOpacityFor(
          LiquidGlassEffectMode.standard,
          isDark: false,
        ),
      ),
    );
    expect(
      liquidGlassPanelBackerOpacityFor(
        LiquidGlassEffectMode.standard,
        isDark: true,
      ),
      lessThan(0.35),
    );
    expect(
      liquidGlassAdaptiveStaticOpacityFor(isDark: true),
      lessThan(liquidGlassAdaptiveStaticOpacityFor(isDark: false)),
    );
    expect(
      liquidGlassHighContrastStaticOpacityFor(isDark: true),
      greaterThan(0.7),
    );
    expect(
      liquidGlassHighContrastStaticOpacityFor(isDark: false),
      greaterThan(liquidGlassHighContrastStaticOpacityFor(isDark: true)),
    );
    expect(
      liquidGlassSurfaceBackerOpacityFor(
        LiquidGlassEffectMode.enhanced,
        isDark: true,
      ),
      greaterThan(
        liquidGlassSurfaceBackerOpacityFor(
          LiquidGlassEffectMode.standard,
          isDark: true,
        ),
      ),
    );
  });

  test('persists the user-selected Liquid Glass mode', () async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('liquid_glass_effect_mode'),
      LiquidGlassEffectMode.enhanced.name,
    );
    expect(
      LiquidGlassEffectService.configuration.mode,
      LiquidGlassEffectMode.enhanced,
    );
  });

  test('latest rapid preference changes win without stale writes', () async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    final enabling = LiquidGlassEffectService.setEnabled(true);
    final disabling = LiquidGlassEffectService.setEnabled(false);
    await Future.wait([enabling, disabling]);

    var prefs = await SharedPreferences.getInstance();
    expect(LiquidGlassEffectService.configuration.enabled, isFalse);
    expect(prefs.getBool('enable_liquid_glass'), isFalse);

    final enhancing = LiquidGlassEffectService.setMode(
      LiquidGlassEffectMode.enhanced,
    );
    final standardizing = LiquidGlassEffectService.setMode(
      LiquidGlassEffectMode.standard,
    );
    await Future.wait([enhancing, standardizing]);

    prefs = await SharedPreferences.getInstance();
    expect(
      LiquidGlassEffectService.configuration.mode,
      LiquidGlassEffectMode.standard,
    );
    expect(
      prefs.getString('liquid_glass_effect_mode'),
      LiquidGlassEffectMode.standard.name,
    );
  });

  test('enhanced mode is published after Premium preloading', () async {
    await LiquidGlassEffectService.setEnabled(false);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);

    expect(LiquidGlassEffectService.configuration.enabled, isTrue);
    expect(
      LiquidGlassEffectService.configuration.mode,
      LiquidGlassEffectMode.enhanced,
    );
  });

  testWidgets(
    'PlatformBackdropFilter wraps child with BackdropFilter and clips',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlatformBackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: const Text('Test Child'),
            ),
          ),
        ),
      );

      expect(find.text('Test Child'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(ClipRect), findsOneWidget);
    },
  );

  testWidgets(
    'PlatformBackdropFilter clips with ClipRRect when radius provided',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlatformBackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              clipBorderRadius: BorderRadius.circular(16),
              child: const Text('Test Child Rounded'),
            ),
          ),
        ),
      );

      expect(find.text('Test Child Rounded'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(ClipRRect), findsOneWidget);
    },
  );

  test('liquidGlassPrefersStaticChromeFor limits static chrome to wide Android standard scopes', () {
    expect(
      liquidGlassPrefersStaticChromeFor(
        isAndroid: true,
        viewportWidth: 800,
        mode: LiquidGlassEffectMode.standard,
        hasBackdropScope: true,
      ),
      isTrue,
    );
    expect(
      liquidGlassPrefersStaticChromeFor(
        isAndroid: true,
        viewportWidth: 412,
        mode: LiquidGlassEffectMode.standard,
        hasBackdropScope: true,
      ),
      isFalse,
    );
    expect(
      liquidGlassPrefersStaticChromeFor(
        isAndroid: true,
        viewportWidth: 800,
        mode: LiquidGlassEffectMode.enhanced,
        hasBackdropScope: true,
      ),
      isFalse,
    );
    expect(
      liquidGlassPrefersStaticChromeFor(
        isAndroid: false,
        viewportWidth: 800,
        mode: LiquidGlassEffectMode.standard,
        hasBackdropScope: true,
      ),
      isFalse,
    );
    expect(
      liquidGlassPrefersStaticChromeFor(
        isAndroid: true,
        viewportWidth: 800,
        mode: LiquidGlassEffectMode.standard,
        hasBackdropScope: false,
      ),
      isFalse,
    );
  });

  testWidgets(
    'Standard OptionalLiquidGlassSurface avoids extra saturation filter pass and modulates shellOpacity without Opacity wrapper',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                OptionalLiquidGlassSurface(
                  height: 60,
                  margin: EdgeInsets.zero,
                  borderRadius: 30,
                  tint: Colors.blue,
                  isDark: false,
                  shellOpacity: 0.5,
                  fallback: const SizedBox(),
                  child: const Text('Bottom shell'),
                ),
                OptionalLiquidGlassSurface(
                  height: 44,
                  margin: EdgeInsets.zero,
                  borderRadius: 22,
                  tint: Colors.blue,
                  isDark: false,
                  shellOpacity: 0.5,
                  useTopBarGlass: true,
                  fallback: const SizedBox(),
                  child: const Text('Top pill shell'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      final containers = tester
          .widgetList<GlassContainer>(find.byType(GlassContainer))
          .toList();
      expect(containers, hasLength(2));
      for (final container in containers) {
        expect(container.settings?.saturation, 1.0);
        expect(container.settings?.standardOpacityMultiplier, 0.5);
      }
      expect(find.byType(Opacity), findsNothing);
    },
  );

  test('liquidGlassPrefersGroupedFrostedChromeFor covers wide Android scopes in both modes', () {
    expect(
      liquidGlassPrefersGroupedFrostedChromeFor(
        isAndroid: true,
        viewportWidth: 800,
        hasBackdropScope: true,
      ),
      isTrue,
    );
    expect(
      liquidGlassPrefersGroupedFrostedChromeFor(
        isAndroid: true,
        viewportWidth: 412,
        hasBackdropScope: true,
      ),
      isFalse,
    );
    expect(
      liquidGlassPrefersGroupedFrostedChromeFor(
        isAndroid: false,
        viewportWidth: 800,
        hasBackdropScope: true,
      ),
      isFalse,
    );
    expect(
      liquidGlassPrefersGroupedFrostedChromeFor(
        isAndroid: true,
        viewportWidth: 800,
        hasBackdropScope: false,
      ),
      isFalse,
    );
  });

  testWidgets(
    'nested OptionalLiquidGlassCard inside an outer card shares backdrop without double PreblurredWallpaperFill',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 64, 64),
        Paint()..color = const Color(0xFF335577),
      );
      final picture = recorder.endRecording();
      final image = await tester.runAsync(() => picture.toImage(64, 64));
      picture.dispose();
      addTearDown(image!.dispose);

      final notifier = ValueNotifier<PreblurredWallpaperSnapshot?>(
        PreblurredWallpaperSnapshot(
          image: image,
          viewportSize: const Size(800, 600),
          blurSigma: 3.0,
        ),
      );
      addTearDown(notifier.dispose);
      final viewportKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionalLiquidGlassBackdropScope(
              key: viewportKey,
              isSolidBackground: false,
              blurredWallpaperListenable: notifier,
              viewportKey: viewportKey,
              child: OptionalLiquidGlassCard(
                fallbackDecoration: const BoxDecoration(),
                child: Column(
                  children: const [
                    OptionalLiquidGlassCard(
                      fallbackDecoration: BoxDecoration(),
                      child: Text('Nested row 1'),
                    ),
                    OptionalLiquidGlassCard(
                      fallbackDecoration: BoxDecoration(),
                      child: Text('Nested row 2'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(PreblurredWallpaperFill), findsOneWidget);
      expect(find.text('Nested row 1'), findsOneWidget);
      expect(find.text('Nested row 2'), findsOneWidget);
    },
  );

  testWidgets(
    'EmptyState and SectionHeader respect solid backdrop scope and trim icon semantics',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OptionalLiquidGlassBackdropScope(
              isSolidBackground: true,
              child: Column(
                children: [
                  SectionHeader(
                    title: '待办事项',
                    icon: Icons.check_circle_outline,
                  ),
                  EmptyState(text: '暂无内容'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('待办事项'), findsOneWidget);
      expect(find.text('暂无内容'), findsOneWidget);
    },
  );
}
