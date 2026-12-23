import 'package:countdown_todo/theme/app_liquid_glass_theme.dart';
import 'package:countdown_todo/services/liquid_glass_effect_service.dart';
import 'package:countdown_todo/widgets/optional_liquid_glass_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(GlassPerformanceMonitor.stop);

  test('installs a glass layer for every Material button family', () {
    final theme = applyAppLiquidGlassTheme(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      enabled: true,
    );

    final styles = <ButtonStyle?>[
      theme.elevatedButtonTheme.style,
      theme.filledButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.textButtonTheme.style,
      theme.iconButtonTheme.style,
      theme.segmentedButtonTheme.style,
    ];

    for (final style in styles) {
      expect(style, isNotNull);
      expect(style!.backgroundBuilder, isNotNull);
      expect(
        style.backgroundColor!.resolve(const <WidgetState>{}),
        Colors.transparent,
      );
    }

    final segStyle = theme.segmentedButtonTheme.style!;
    final selectedBg = segStyle.backgroundColor!.resolve(
      const <WidgetState>{WidgetState.selected},
    );
    expect(selectedBg, isNotNull);
    expect(selectedBg, isNot(Colors.transparent));
    expect(segStyle.side?.resolve(const <WidgetState>{}), isNot(BorderSide.none));
  });

  testWidgets('SegmentedButton shows distinct selected fill under glass theme', (
    tester,
  ) async {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
      useMaterial3: true,
    );
    final theme = applyAppLiquidGlassTheme(base, enabled: true);

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'w', label: Text('周')),
              ButtonSegment(value: 'm', label: Text('月')),
            ],
            selected: const {'m'},
            onSelectionChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    final segStyle = theme.segmentedButtonTheme.style!;
    final selectedColor = segStyle.backgroundColor!.resolve(
      const <WidgetState>{WidgetState.selected},
    );
    final unselectedColor = segStyle.backgroundColor!.resolve(
      const <WidgetState>{},
    );
    expect(selectedColor, isNot(equals(unselectedColor)));
    expect(selectedColor!.a, greaterThan(0.8));
    expect(find.byType(SegmentedButton<String>), findsOneWidget);
  });

  test('leaves the stock Material theme untouched when disabled', () {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      useMaterial3: true,
    );

    final theme = applyAppLiquidGlassTheme(base, enabled: false);

    expect(theme, same(base));
  });

  testWidgets('renders a glass layer behind themed buttons', (tester) async {
    await LiquidGlassEffectService.setEnabled(true);
    await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

    final theme = applyAppLiquidGlassTheme(
      ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      enabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Row(
            children: [
              FilledButton(onPressed: () {}, child: const Text('Save')),
              IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GlassContainer), findsNWidgets(2));
  });

  testWidgets(
    'skips per-button backdrop blur unless enhanced over non-solid backdrop',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.standard);

      Widget buildThemed({
        required LiquidGlassEffectMode mode,
        bool? isSolidBackground,
      }) {
        final theme = applyAppLiquidGlassTheme(
          ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
            useMaterial3: true,
          ),
          enabled: true,
          mode: mode,
        );
        Widget body = Center(
          child: FilledButton(onPressed: () {}, child: const Text('Save')),
        );
        if (isSolidBackground != null) {
          body = OptionalLiquidGlassBackdropScope(
            isSolidBackground: isSolidBackground,
            child: body,
          );
        }
        return MaterialApp(
          theme: theme,
          home: Scaffold(body: body),
        );
      }

      await tester.pumpWidget(
        buildThemed(mode: LiquidGlassEffectMode.standard),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GlassContainer>(find.byType(GlassContainer))
            .settings
            ?.blur,
        0.0,
      );

      final previousErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {};
      try {
        await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
      } finally {
        FlutterError.onError = previousErrorHandler;
      }

      await tester.pumpWidget(
        buildThemed(
          mode: LiquidGlassEffectMode.enhanced,
          isSolidBackground: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GlassContainer>(find.byType(GlassContainer))
            .settings
            ?.blur,
        0.0,
      );

      await tester.pumpWidget(
        buildThemed(
          mode: LiquidGlassEffectMode.enhanced,
          isSolidBackground: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GlassContainer>(find.byType(GlassContainer))
            .settings
            ?.blur,
        greaterThan(0.0),
      );
    },
  );

  test('liquidGlassUsesLightweightButtonSurfaceFor targets overlay and Android scopes', () {
    expect(
      liquidGlassUsesLightweightButtonSurfaceFor(
        inOverlayScope: true,
        hasBackdropScope: false,
        isAndroid: false,
      ),
      isTrue,
    );
    expect(
      liquidGlassUsesLightweightButtonSurfaceFor(
        inOverlayScope: true,
        hasBackdropScope: true,
        isAndroid: true,
      ),
      isTrue,
    );
    expect(
      liquidGlassUsesLightweightButtonSurfaceFor(
        inOverlayScope: false,
        hasBackdropScope: true,
        isAndroid: true,
      ),
      isTrue,
    );
    expect(
      liquidGlassUsesLightweightButtonSurfaceFor(
        inOverlayScope: false,
        hasBackdropScope: true,
        isAndroid: false,
      ),
      isFalse,
    );
    expect(
      liquidGlassUsesLightweightButtonSurfaceFor(
        inOverlayScope: false,
        hasBackdropScope: false,
        isAndroid: true,
      ),
      isFalse,
    );
  });

  testWidgets(
    'buttons inside OptionalLiquidGlassOverlayScope skip GlassContainer even in enhanced mode',
    (tester) async {
      await LiquidGlassEffectService.setEnabled(true);
      final previousErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {};
      try {
        await LiquidGlassEffectService.setMode(LiquidGlassEffectMode.enhanced);
      } finally {
        FlutterError.onError = previousErrorHandler;
      }

      final theme = applyAppLiquidGlassTheme(
        ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        enabled: true,
        mode: LiquidGlassEffectMode.enhanced,
      );

      var filledTapped = 0;
      var iconTapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: OptionalLiquidGlassBackdropScope(
              isSolidBackground: false,
              child: OptionalLiquidGlassOverlayScope(
                hasOuterSurface: false,
                child: Row(
                  children: [
                    FilledButton(
                      onPressed: () => filledTapped++,
                      child: const Text('Apply'),
                    ),
                    IconButton(
                      onPressed: () => iconTapped++,
                      icon: const Icon(Icons.check),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlassContainer), findsNothing);
      expect(find.text('Apply'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.tap(find.text('Apply'));
      await tester.tap(find.byIcon(Icons.check));
      expect(filledTapped, 1);
      expect(iconTapped, 1);
    },
  );
}
