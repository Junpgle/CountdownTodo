import 'package:countdown_todo/features/finance/models/finance_models.dart';
import 'package:countdown_todo/features/finance/widgets/finance_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 25, 12);

  List<FinanceTransaction> buildSampleTransactions() => [
    FinanceTransaction(
      uuid: 'tx-expense',
      type: FinanceTransactionType.expense,
      amountMinor: 3500,
      categoryUuid: 'cat-food',
      transactionDate: '2026-11-25',
      occurredAt: DateTime(2026, 11, 25, 9).millisecondsSinceEpoch,
      merchant: '早餐店',
    ),
    FinanceTransaction(
      uuid: 'tx-income',
      type: FinanceTransactionType.income,
      amountMinor: 50000,
      categoryUuid: 'cat-salary',
      transactionDate: '2026-11-25',
      occurredAt: DateTime(2026, 11, 25, 10).millisecondsSinceEpoch,
      merchant: '公司发薪',
    ),
  ];

  final categories = {
    'cat-food': FinanceCategory(uuid: 'cat-food', name: '餐饮', icon: '🍜'),
    'cat-salary': FinanceCategory(
      uuid: 'cat-salary',
      name: '工资',
      icon: '💼',
      type: FinanceCategoryType.income,
    ),
  };

  Future<void> pumpPanel(
    WidgetTester tester, {
    required Size size,
    DateTimeRange? dateRange,
    FinanceTransactionType? filterType,
    String keyword = '',
    Set<String>? categoryUuids,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var currentKeyword = keyword;
    var currentFilterType = filterType;
    var currentCategoryUuids = categoryUuids ?? <String>{};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FinanceLedgerPanel(
              month: DateTime(2026, 11),
              clock: () => now,
              transactions: buildSampleTransactions(),
              categories: categories,
              paymentMethods: const {},
              keyword: currentKeyword,
              filterType: currentFilterType,
              categoryUuids: currentCategoryUuids,
              dateRange: dateRange,
              onOpenDetail: (_, _) {},
              onKeywordChanged: (value) =>
                  setState(() => currentKeyword = value),
              onFilterChanged: (value) =>
                  setState(() => currentFilterType = value),
              onCategoryUuidsChanged: (value) =>
                  setState(() => currentCategoryUuids = value),
              onDateRangeChanged: (_) {},
              onEdit: (_) {},
              onDelete: (_) {},
              onRefund: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('narrow layout collapses search and filters by default', (
    tester,
  ) async {
    await pumpPanel(tester, size: const Size(390, 844));

    expect(
      find.byKey(const ValueKey('finance-ledger-period-picker')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('finance-ledger-search-toggle')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('finance-ledger-filter-toggle')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('早餐店'), findsOneWidget);
    expect(find.text('公司发薪'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search toggle expands, filters, and clears on collapse', (
    tester,
  ) async {
    await pumpPanel(tester, size: const Size(390, 844));

    await tester.tap(
      find.byKey(const ValueKey('finance-ledger-search-toggle')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '早餐');
    await tester.pumpAndSettle();

    expect(find.text('早餐店'), findsOneWidget);
    expect(find.text('公司发薪'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('finance-ledger-search-toggle')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('早餐店'), findsOneWidget);
    expect(find.text('公司发薪'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filter toggle expands strip and stays visible when active', (
    tester,
  ) async {
    await pumpPanel(tester, size: const Size(390, 844));

    await tester.tap(
      find.byKey(const ValueKey('finance-ledger-filter-toggle')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNWidgets(5));
    expect(
      find.byKey(const ValueKey('finance-ledger-category-filter')),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ChoiceChip, '支出'));
    await tester.pumpAndSettle();

    expect(find.text('早餐店'), findsOneWidget);
    expect(find.text('公司发薪'), findsNothing);

    // Toggling filter button while a type filter is active keeps the strip visible.
    await tester.tap(
      find.byKey(const ValueKey('finance-ledger-filter-toggle')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(5));

    // Resetting to 全部 collapses the strip cleanly when filter toggle is off.
    await tester.tap(find.widgetWithText(ChoiceChip, '全部'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320px narrow screen with custom range and active filters has no overflow', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      size: const Size(320, 740),
      dateRange: DateTimeRange(
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 25),
      ),
      filterType: FinanceTransactionType.expense,
      keyword: '早餐',
      categoryUuids: const {'cat-food'},
    );

    expect(find.text('11/1–11/25'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('finance-ledger-period-reset')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    expect(find.text('早餐店'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
