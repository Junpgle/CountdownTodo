import 'package:countdown_todo/features/finance/models/finance_models.dart';
import 'package:countdown_todo/features/finance/widgets/finance_widgets.dart';
import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> showReport(WidgetTester tester, {bool reduced = false}) async {
    final month = DateTime(2026, 10);
    final transactions = [
      FinanceTransaction(
        uuid: 'food',
        type: FinanceTransactionType.expense,
        categoryUuid: 'cat',
        amountMinor: 4200,
        transactionDate: '2026-10-01',
        occurredAt: month.millisecondsSinceEpoch,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: FinanceOverviewPanel(
              month: month,
              clock: () => DateTime(2026, 10, 15),
              transactions: transactions,
              categories: {
                'cat': FinanceCategory(
                  uuid: 'cat',
                  name: '餐饮',
                  icon: '🍜',
                  type: FinanceCategoryType.expense,
                ),
              },
              openingBalanceMinor: 10000,
              summary: FinanceSummary.fromTransactions(transactions),
              onAdd: () {},
              addActionKey: GlobalKey(),
              onRefresh: () async {},
            ),
          ),
        ),
      ),
    );
  }

  Finder mode(String name) =>
      find.byKey(ValueKey('finance-overview-mode-selector-$name'));
  Finder view(String name) =>
      find.byKey(ValueKey('finance-overview-$name-view'));

  testWidgets(
    'Switching calendar and report preserves the incoming subtree through fade completion',
    (tester) async {
      await showReport(tester);
      await tester.pumpAndSettle();
      await tester.tap(mode('calendar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final calendar = tester.element(view('calendar'));
      await tester.pumpAndSettle();
      expect(tester.element(view('calendar')), same(calendar));
      for (final name in ['report', 'calendar', 'report']) {
        await tester.tap(mode(name));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(view('report'), findsOneWidget);
    },
  );

  testWidgets('Reduced motion renders the category donut immediately', (
    tester,
  ) async {
    await showReport(tester, reduced: true);
    final paints = tester.widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(FinanceCategoryDonutChart),
        matching: find.byType(CustomPaint),
      ),
    );
    final painter = paints
        .map((widget) => widget.painter)
        .whereType<FinanceDonutPainter>()
        .single;
    expect(painter.sweepAnimation?.value ?? painter.sweepProgress, 1);
    await tester.pumpAndSettle();
    await tester.tap(mode('calendar'));
    await tester.pump();
    expect(view('calendar'), findsOneWidget);
    expect(view('report'), findsNothing);
  });

  test('Tapping the hidden part of a donut does not select a slice', () {
    FinanceDonutTapHit hit(double sweep) => hitTestFinanceDonutSlice(
      chartSize: 200,
      localPosition: const Offset(18, 100),
      slices: const [
        FinanceDonutSlice(
          categoryUuid: 'food',
          value: 100,
          color: Colors.teal,
          label: '餐饮',
        ),
      ],
      total: 100,
      sweepProgress: sweep,
    );
    expect(hit(.5).isHit, isFalse);
    expect(hit(1).categoryUuid, 'food');
  });

  testWidgets('No animation controllers for days without transactions', (
    tester,
  ) async {
    await showReport(tester);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(AppColumnGrowth),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppColumnGrowth), findsOneWidget);
  });

  testWidgets('Trend grid and month labels stay outside the reveal clip', (
    tester,
  ) async {
    await showReport(tester);
    await tester.pumpAndSettle();
    final chart = find.byKey(
      const ValueKey('finance-cumulative-balance-trend-chart'),
    );
    await tester.scrollUntilVisible(
      chart,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final plot = find.descendant(
      of: chart,
      matching: find.byType(AppTrendReveal),
    );
    final grid = find.ancestor(of: plot, matching: find.byType(CustomPaint));
    expect(find.descendant(of: chart, matching: grid), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(20, 30));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
  });
}
