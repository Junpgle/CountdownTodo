part of '../finance_widgets.dart';

class FinanceOverviewPanel extends StatefulWidget {
  final double topPadding;
  final DateTime Function() clock;
  final DateTime month;
  final FinanceSummary summary;
  final List<FinanceTransaction> transactions;
  final List<FinanceCumulativeBalanceEvent> cumulativeBalanceEvents;
  final int openingBalanceMinor;
  final String? openingBalanceStartDate;
  final Map<String, FinanceCategory> categories;
  final VoidCallback onAdd;
  final Future<void> Function(DateTime date, GlobalKey sourceKey)? onAddForDate;
  final VoidCallback? onEditOpeningBalance;
  final GlobalKey addActionKey;
  final bool categoryTapOpensLedger;
  final Future<void> Function() onRefresh;
  final ValueChanged<DateTime>? onMonthChanged;
  final FinanceCategorySelectionCallback? onCategorySelected;
  final FinanceCategoryRangeSelectionCallback? onCategorySelectedWithRange;
  final FinanceMonthLedgerCallback? onOpenMonthLedger;
  final List<FinancePaymentMethod> paymentMethods;
  final List<FinanceBudget> budgets;
  final List<FinanceEntryTemplate> templates;
  final List<FinanceRecurringRule> recurringRules;
  final VoidCallback? onOpenBudgets;
  final VoidCallback? onOpenFutureCommitments;
  final VoidCallback? onOpenTextRecognition;
  final ValueChanged<FinanceEntryTemplate>? onOpenTemplate;
  final ValueChanged<FinancePaymentMethod>? onSelectPaymentMethod;
  final Future<void> Function(
    FinanceTransaction transaction,
    GlobalKey sourceKey,
  )?
  onOpenTransaction;

  const FinanceOverviewPanel({
    super.key,
    this.topPadding = 0,
    this.clock = DateTime.now,
    required this.month,
    required this.summary,
    required this.transactions,
    this.cumulativeBalanceEvents = const [],
    this.openingBalanceMinor = 0,
    this.openingBalanceStartDate,
    required this.categories,
    this.paymentMethods = const [],
    this.budgets = const [],
    this.templates = const [],
    this.recurringRules = const [],
    this.onOpenBudgets,
    this.onOpenFutureCommitments,
    this.onOpenTextRecognition,
    this.onOpenTemplate,
    this.onSelectPaymentMethod,
    required this.onAdd,
    this.onAddForDate,
    this.onEditOpeningBalance,
    required this.addActionKey,
    this.categoryTapOpensLedger = true,
    required this.onRefresh,
    this.onMonthChanged,
    this.onCategorySelected,
    this.onCategorySelectedWithRange,
    this.onOpenMonthLedger,
    this.onOpenTransaction,
  });

  @override
  State<FinanceOverviewPanel> createState() => _FinanceOverviewPanelState();
}

class _FinanceOverviewPanelState extends State<FinanceOverviewPanel> {
  _FinanceOverviewMode _mode = _FinanceOverviewMode.report;
  _FinanceOverviewView _view = _FinanceOverviewView.month;
  FinanceCategoryType _categoryChartType = FinanceCategoryType.expense;
  late DateTime _focusedDate;
  int? _cumulativeBalanceMinor;
  String? _selectedCumulativeTrendMonthKey;
  final GlobalKey _selectedTrendLedgerActionKey = GlobalKey(
    debugLabel: 'finance-cumulative-trend-open-ledger',
  );
  final Map<String, GlobalKey> _categorySourceKeys = {};
  Map<String, FinanceCategory>? _categoryDisplayNamesSource;
  final Map<String, String> _categoryDisplayNames = {};
  Map<String, FinanceCategory>? _categoryRootCacheSource;
  Map<String, FinanceCategory> _categoryRootsByUuid = const {};
  _FinanceOverviewPeriodCacheKey? _periodCacheKey;
  _FinanceOverviewPeriod? _cachedPeriod;
  _FinanceOverviewPeriod? _analyticsSourcePeriod;
  _FinanceOverviewAnalytics? _cachedAnalytics;

  DateTime get month => widget.month;
  FinanceSummary get summary => widget.summary;
  List<FinanceTransaction> get transactions => widget.transactions;
  Map<String, FinanceCategory> get categories => widget.categories;
  VoidCallback get onAdd => widget.onAdd;
  GlobalKey get addActionKey => widget.addActionKey;
  Future<void> Function() get onRefresh => widget.onRefresh;
  DateTime Function() get clock => widget.clock;
  ValueChanged<DateTime>? get onMonthChanged => widget.onMonthChanged;
  FinanceCategorySelectionCallback? get onCategorySelected =>
      widget.onCategorySelected;
  FinanceCategoryRangeSelectionCallback? get onCategorySelectedWithRange =>
      widget.onCategorySelectedWithRange;
  List<FinancePaymentMethod> get paymentMethods => widget.paymentMethods;
  List<FinanceBudget> get budgets => widget.budgets;
  List<FinanceEntryTemplate> get templates => widget.templates;
  List<FinanceRecurringRule> get recurringRules => widget.recurringRules;

  String _categoryDisplayName(String? categoryUuid) {
    if (!identical(_categoryDisplayNamesSource, categories)) {
      _categoryDisplayNamesSource = categories;
      _categoryDisplayNames.clear();
    }
    return _categoryDisplayNames.putIfAbsent(
      categoryUuid ?? '',
      () =>
          financeCategoryReferenceDisplayName(categoryUuid, categories.values),
    );
  }

  @override
  void initState() {
    super.initState();
    _focusedDate = _initialFocusDate(month);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshCumulativeBalance();
    });
  }

  @override
  void didUpdateWidget(covariant FinanceOverviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    var refreshBalance = false;
    if (oldWidget.month.year != month.year ||
        oldWidget.month.month != month.month) {
      if (_focusedDate.year != month.year ||
          _focusedDate.month != month.month) {
        _focusedDate = _initialFocusDate(month);
      }
      _selectedCumulativeTrendMonthKey = null;
      refreshBalance = true;
    }
    if (!identical(
          oldWidget.cumulativeBalanceEvents,
          widget.cumulativeBalanceEvents,
        ) ||
        oldWidget.openingBalanceMinor != widget.openingBalanceMinor ||
        oldWidget.openingBalanceStartDate != widget.openingBalanceStartDate) {
      refreshBalance = true;
    }
    if (refreshBalance) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshCumulativeBalance();
      });
    }
  }

  DateTime _initialFocusDate(DateTime selectedMonth) {
    final today = clock();
    if (today.year == selectedMonth.year &&
        today.month == selectedMonth.month) {
      return CalendarDateMath.dateOnly(today);
    }
    return DateTime(selectedMonth.year, selectedMonth.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bottomPadding = financeBottomContentPaddingFor(context);
    final reduced = MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 640;
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, widget.topPadding + 4, 16, 4),
              child: isWide
                  ? Row(
                      children: [
                        SizedBox(
                          width: 140,
                          child: _buildOverviewModeSelector(height: 36),
                        ),
                        const SizedBox(width: 8),
                        if (_mode == _FinanceOverviewMode.report) ...[
                          Expanded(
                            flex: 5,
                            child: _buildViewSelector(context, height: 36),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 5,
                            child: _buildPeriodNavigator(context, height: 36),
                          ),
                        ] else
                          Expanded(
                            child: _buildCalendarMonthNavigator(
                              context,
                              height: 36,
                            ),
                          ),
                      ],
                    )
                  : Row(
                      children: [
                        SizedBox(
                          width: 112,
                          child: _buildOverviewModeSelector(height: 36),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _mode == _FinanceOverviewMode.report
                              ? _buildPeriodNavigator(context, height: 36)
                              : _buildCalendarMonthNavigator(
                                  context,
                                  height: 36,
                                ),
                        ),
                      ],
                    ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                // Only the latest outgoing mode can coexist with the current
                // report. Older copies reuse the same action GlobalKeys.
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!reduced && previous.isNotEmpty) previous.last,
                    ?current,
                  ],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    child: RepaintBoundary(child: child),
                  ),
                ),
                child: _mode == _FinanceOverviewMode.calendar
                    ? KeyedSubtree(
                        key: const ValueKey('finance-overview-calendar-view'),
                        child: FinanceCalendarPanel(
                          topPadding: 0,
                          clock: clock,
                          month: month,
                          transactions: transactions,
                          cumulativeBalanceEvents:
                              widget.cumulativeBalanceEvents,
                          openingBalanceMinor: widget.openingBalanceMinor,
                          openingBalanceStartDate:
                              widget.openingBalanceStartDate,
                          categories: categories,
                          onRefresh: onRefresh,
                          onMonthChanged: (value) =>
                              onMonthChanged?.call(value),
                          onShowReport: () => setState(
                            () => _mode = _FinanceOverviewMode.report,
                          ),
                          onAdd: widget.onAddForDate == null
                              ? null
                              : (date, sourceKey) =>
                                    widget.onAddForDate!(date, sourceKey),
                          onOpenTransaction: widget.onOpenTransaction,
                          showModeSelector: false,
                          showMonthNavigator: false,
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('finance-overview-report-view'),
                        child: _buildReportBody(
                          context,
                          colorScheme,
                          bottomPadding,
                          isWide: isWide,
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildReportBody(
    BuildContext context,
    ColorScheme colorScheme,
    double bottomPadding, {
    required bool isWide,
  }) {
    final period = _currentPeriod;
    final analytics = _overviewAnalytics(period);
    final isIncomeChart = _categoryChartType == FinanceCategoryType.income;
    final topCategories = isIncomeChart
        ? analytics.topIncomeCategories
        : analytics.topExpenseCategories;
    final categoryShares = isIncomeChart
        ? analytics.topIncomeCategories
        : analytics.categoryExpenseShares;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: OptionalLiquidGlassScrollOptimizer(
        child: ListView(
          scrollCacheExtent: AppPlatform.isWindows
              ? const ScrollCacheExtent.viewport(0.5)
              : ScrollCacheExtent.pixels(AppMemoryMonitor.listCacheExtent),
          padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
          children: [
            if (!isWide) ...[
              _buildViewSelector(context, height: 32),
              const SizedBox(height: 8),
            ],
            _buildQuickActionsRow(context, colorScheme),
            const SizedBox(height: 8),
            _buildSummaryCard(context, colorScheme, period),
            const SizedBox(height: 8),
            _buildBudgetCard(context, colorScheme, period),
            const SizedBox(height: 16),
            _buildCategoryChartHeader(context, period),
            const SizedBox(height: 8),
            if (topCategories.isEmpty)
              _buildEmptyCard(
                context,
                icon: Icons.pie_chart_outline,
                message: isIncomeChart
                    ? (period.isPlanned
                          ? '${period.shortTitle}没有可展示的计划收入分类'
                          : '${period.shortTitle}没有可展示的收入分类')
                    : (period.isPlanned
                          ? '${period.shortTitle}没有可展示的计划净支出分类'
                          : '${period.shortTitle}没有可展示的净支出分类'),
              )
            else
              _buildUnifiedCategoryCard(
                context,
                colorScheme,
                topCategories,
                categoryShares,
                period,
                categoryType: _categoryChartType,
              ),
            _buildEnhancedInsightCard(context, colorScheme, period, analytics),
            _buildPaymentMethodSpendingCard(
              context,
              colorScheme,
              period,
              analytics,
            ),
            _buildUpcomingCommitmentsCard(context, colorScheme),
            const SizedBox(height: 16),
            Text(
              _spendingChartTitle(period),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                child: _buildSpendingChart(
                  context,
                  colorScheme,
                  period,
                  analytics,
                ),
              ),
            ),
            const SizedBox(height: 24),
            _buildCumulativeBalanceTrendCard(context, colorScheme),
            const SizedBox(height: 12),
            _buildCumulativeBalanceCard(context, colorScheme),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChartHeader(
    BuildContext context,
    _FinanceOverviewPeriod period,
  ) {
    final isIncome = _categoryChartType == FinanceCategoryType.income;
    final title = isIncome
        ? (period.isPlanned ? '计划收入分类' : '收入分类')
        : (period.isPlanned ? '计划支出分类' : '支出分类');
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 132,
          child: FinanceGlassSegmentSelector<FinanceCategoryType>(
            keyPrefix: 'finance-overview-category-type-selector',
            height: 34,
            borderRadius: 11,
            trackPadding: 3,
            fontSize: 12.5,
            showSelectedCheck: false,
            segments: const [
              FinanceGlassSegment(
                id: 'expense',
                label: '支出',
                value: FinanceCategoryType.expense,
              ),
              FinanceGlassSegment(
                id: 'income',
                label: '收入',
                value: FinanceCategoryType.income,
              ),
            ],
            selected: _categoryChartType,
            onSelected: (value) {
              if (_categoryChartType == value) return;
              setState(() => _categoryChartType = value);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewModeSelector({double height = 36}) {
    return FinanceGlassSegmentSelector<_FinanceOverviewMode>(
      keyPrefix: 'finance-overview-mode-selector',
      alternateKeyPrefixes: const ['finance-calendar-mode-selector'],
      height: height,
      borderRadius: 12,
      trackPadding: 3,
      fontSize: 12.5,
      showSelectedCheck: true,
      segments: const [
        FinanceGlassSegment(
          id: 'report',
          label: '报表',
          value: _FinanceOverviewMode.report,
        ),
        FinanceGlassSegment(
          id: 'calendar',
          label: '日历',
          value: _FinanceOverviewMode.calendar,
        ),
      ],
      selected: _mode,
      onSelected: (value) => setState(() => _mode = value),
    );
  }

  _FinanceOverviewPeriod get _currentPeriod {
    final range = _periodRange;
    final now = clock();
    final includesNow = !now.isBefore(range.from) && now.isBefore(range.to);
    final selectedMonthIsCurrent =
        now.year == month.year && now.month == month.month;
    final selectedYearIsCurrent = now.year == month.year;
    final selectedMonthIsFuture =
        month.year > now.year ||
        (month.year == now.year && month.month > now.month);
    final isPlanned = range.from.isAfter(now) || selectedMonthIsFuture;
    final focusedDateIsToday = dateKey(now) == dateKey(_focusedDate);
    final cacheKey = (
      transactions: transactions,
      summary: summary,
      categories: categories,
      from: range.from,
      to: range.to,
      view: _view,
      clock: clock,
      includesNow: includesNow,
      isPlanned: isPlanned,
      selectedMonthIsCurrent: selectedMonthIsCurrent,
      focusedDateIsToday: focusedDateIsToday,
    );
    final cachedPeriod = _cachedPeriod;
    if (cachedPeriod != null && _periodCacheKey == cacheKey) {
      return cachedPeriod;
    }

    final periodTransactions = _transactionsInRange(
      range,
      includedThrough: includesNow ? now.millisecondsSinceEpoch : null,
    );
    final periodSummary = _view == _FinanceOverviewView.month && !includesNow
        ? summary
        : FinanceRepository.summarizeTransactions(periodTransactions);
    final title = switch (_view) {
      _FinanceOverviewView.year => '${month.year} 年',
      _FinanceOverviewView.month => '${month.year} 年 ${month.month} 月',
      _FinanceOverviewView.week => _formatFinanceDateRange(
        range.from,
        range.to,
      ),
      _FinanceOverviewView.day => _formatFinanceDayLabel(dateKey(_focusedDate)),
    };
    final shortTitle = switch (_view) {
      _FinanceOverviewView.year =>
        selectedYearIsCurrent ? '本年' : '${month.year}年',
      _FinanceOverviewView.month =>
        selectedMonthIsCurrent ? '本月' : '${month.year}年${month.month}月',
      _FinanceOverviewView.week =>
        includesNow ? '本周' : _formatFinanceDateRange(range.from, range.to),
      _FinanceOverviewView.day =>
        focusedDateIsToday
            ? '今天'
            : _formatFinanceDayLabel(dateKey(_focusedDate)),
    };
    final period = _FinanceOverviewPeriod(
      from: range.from,
      to: range.to,
      title: title,
      shortTitle: shortTitle,
      summary: periodSummary,
      transactions: periodTransactions,
      isPlanned: isPlanned,
    );
    _periodCacheKey = cacheKey;
    return _cachedPeriod = period;
  }

  String _spendingChartTitle(_FinanceOverviewPeriod period) {
    if (period.isPlanned) {
      return switch (_view) {
        _FinanceOverviewView.year => '计划每月净支出',
        _FinanceOverviewView.month => '计划每日净支出',
        _FinanceOverviewView.week =>
          '计划${_formatFinanceDateRange(period.from, period.to)}每日净支出',
        _FinanceOverviewView.day =>
          '计划${_formatFinanceDayLabel(dateKey(_focusedDate))}时段净支出',
      };
    }
    final now = clock();
    return switch (_view) {
      _FinanceOverviewView.year =>
        now.year == month.year ? '本年每月净支出' : '${month.year}年每月净支出',
      _FinanceOverviewView.month => '每日净支出',
      _FinanceOverviewView.week =>
        !now.isBefore(_periodRange.from) && now.isBefore(_periodRange.to)
            ? '本周每日净支出'
            : '${_formatFinanceDateRange(_periodRange.from, _periodRange.to)}每日净支出',
      _FinanceOverviewView.day =>
        dateKey(now) == dateKey(_focusedDate)
            ? '当天时段净支出'
            : '${_formatFinanceDayLabel(dateKey(_focusedDate))}时段净支出',
    };
  }

  _FinanceDateRange get _periodRange {
    switch (_view) {
      case _FinanceOverviewView.year:
        return _FinanceDateRange(
          DateTime(month.year),
          DateTime(month.year + 1),
        );
      case _FinanceOverviewView.month:
        return _FinanceDateRange(
          DateTime(month.year, month.month),
          DateTime(month.year, month.month + 1),
        );
      case _FinanceOverviewView.week:
        final weekStart = _startOfWeek(_focusedDate);
        return _FinanceDateRange(
          weekStart,
          financeCalendarDayOffset(weekStart, 7),
        );
      case _FinanceOverviewView.day:
        final day = CalendarDateMath.dateOnly(_focusedDate);
        return _FinanceDateRange(day, financeCalendarDayOffset(day, 1));
    }
  }

  DateTime _startOfWeek(DateTime value) {
    final day = CalendarDateMath.dateOnly(value);
    return financeCalendarDayOffset(day, DateTime.monday - day.weekday);
  }

  List<FinanceTransaction> _transactionsInRange(
    _FinanceDateRange range, {
    int? includedThrough,
  }) {
    final fromKey = dateKey(range.from);
    final toKey = dateKey(range.to);
    return transactions
        .where((transaction) {
          if (transaction.transactionDate.compareTo(fromKey) < 0 ||
              transaction.transactionDate.compareTo(toKey) >= 0) {
            return false;
          }
          return includedThrough == null ||
              transaction.balanceEventAt() <= includedThrough;
        })
        .toList(growable: includedThrough == null);
  }

  Widget _buildViewSelector(BuildContext context, {double height = 32}) {
    return FinanceGlassSegmentSelector<_FinanceOverviewView>(
      keyPrefix: 'finance-overview-view-selector',
      height: height,
      borderRadius: 11,
      trackPadding: 3,
      fontSize: 12.5,
      showSelectedCheck: false,
      segments: const [
        FinanceGlassSegment(
          id: 'year',
          label: '年视图',
          value: _FinanceOverviewView.year,
        ),
        FinanceGlassSegment(
          id: 'month',
          label: '月视图',
          value: _FinanceOverviewView.month,
        ),
        FinanceGlassSegment(
          id: 'week',
          label: '周视图',
          value: _FinanceOverviewView.week,
        ),
        FinanceGlassSegment(
          id: 'day',
          label: '日视图',
          value: _FinanceOverviewView.day,
        ),
      ],
      selected: _view,
      onSelected: (value) {
        setState(() => _view = value);
        _refreshCumulativeBalance();
      },
    );
  }

  Widget _buildCompactNavigator(
    BuildContext context, {
    required double height,
    required Key previousKey,
    required String previousTooltip,
    required VoidCallback? onPrevious,
    required Key pickerKey,
    required String title,
    required VoidCallback onPick,
    required Key nextKey,
    required String nextTooltip,
    required VoidCallback? onNext,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttonStyle = IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(30, 30),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          IconButton(
            key: previousKey,
            tooltip: previousTooltip,
            style: buttonStyle,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
          ),
          Expanded(
            child: InkWell(
              key: pickerKey,
              borderRadius: BorderRadius.circular(10),
              onTap: onPick,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: nextKey,
            tooltip: nextTooltip,
            style: buttonStyle,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarMonthNavigator(
    BuildContext context, {
    double height = 36,
  }) {
    final firstMonth = DateTime(2000);
    final lastDate = clock().add(const Duration(days: 3650));
    final lastMonth = DateTime(lastDate.year, lastDate.month);
    final previous = DateTime(month.year, month.month - 1);
    final next = DateTime(month.year, month.month + 1);
    return _buildCompactNavigator(
      context,
      height: height,
      previousKey: const ValueKey('finance-calendar-month-previous'),
      previousTooltip: '上个月',
      onPrevious: previous.isBefore(firstMonth)
          ? null
          : () => onMonthChanged?.call(previous),
      pickerKey: const ValueKey('finance-calendar-month-picker'),
      title: '${month.year}年${month.month}月',
      onPick: _pickMonth,
      nextKey: const ValueKey('finance-calendar-month-next'),
      nextTooltip: '下个月',
      onNext: next.isAfter(lastMonth) ? null : () => onMonthChanged?.call(next),
    );
  }

  Widget _buildPeriodNavigator(BuildContext context, {double height = 36}) {
    final period = _periodRange;
    final canShiftPrevious = _canShiftFocusedPeriod(-1);
    final canShiftNext = _canShiftFocusedPeriod(1);
    final VoidCallback? previousAction = canShiftPrevious
        ? switch (_view) {
            _FinanceOverviewView.year => () => _shiftYear(-1),
            _FinanceOverviewView.month => () => _shiftMonth(-1),
            _FinanceOverviewView.week ||
            _FinanceOverviewView.day => () => _shiftFocusedPeriod(-1),
          }
        : null;
    final VoidCallback? nextAction = canShiftNext
        ? switch (_view) {
            _FinanceOverviewView.year => () => _shiftYear(1),
            _FinanceOverviewView.month => () => _shiftMonth(1),
            _FinanceOverviewView.week ||
            _FinanceOverviewView.day => () => _shiftFocusedPeriod(1),
          }
        : null;
    final title = switch (_view) {
      _FinanceOverviewView.year => '${month.year}年',
      _FinanceOverviewView.month => '${month.year}年${month.month}月',
      _FinanceOverviewView.week => _formatFinanceWeekLabel(
        period.from,
        clock(),
      ),
      _FinanceOverviewView.day => _formatFinanceDayLabel(dateKey(_focusedDate)),
    };
    return _buildCompactNavigator(
      context,
      height: height,
      previousKey: const ValueKey('finance-overview-period-previous'),
      previousTooltip: _previousPeriodTooltip,
      onPrevious: previousAction,
      pickerKey: const ValueKey('finance-overview-period-picker'),
      title: title,
      onPick: _pickPeriod,
      nextKey: const ValueKey('finance-overview-period-next'),
      nextTooltip: _nextPeriodTooltip,
      onNext: nextAction,
    );
  }

  String _formatFinanceWeekLabel(DateTime weekStart, DateTime now) {
    final thursday = financeCalendarDayOffset(weekStart, 3);
    final thursdayUtc = DateTime.utc(
      thursday.year,
      thursday.month,
      thursday.day,
    );
    final firstJanUtc = DateTime.utc(thursday.year, 1, 1);
    final weekNumber = (thursdayUtc.difference(firstJanUtc).inDays ~/ 7) + 1;
    return thursday.year == now.year
        ? '第$weekNumber周'
        : '${thursday.year}年第$weekNumber周';
  }

  String get _previousPeriodTooltip => switch (_view) {
    _FinanceOverviewView.year => '上一年',
    _FinanceOverviewView.month => '上个月',
    _FinanceOverviewView.week => '上一周',
    _FinanceOverviewView.day => '前一天',
  };

  String get _nextPeriodTooltip => switch (_view) {
    _FinanceOverviewView.year => '下一年',
    _FinanceOverviewView.month => '下个月',
    _FinanceOverviewView.week => '下一周',
    _FinanceOverviewView.day => '后一天',
  };

  void _shiftYear(int delta) {
    if (!_canShiftFocusedPeriod(delta)) return;
    onMonthChanged?.call(DateTime(month.year + delta, month.month));
  }

  void _shiftMonth(int delta) {
    if (!_canShiftFocusedPeriod(delta)) return;
    onMonthChanged?.call(DateTime(month.year, month.month + delta));
  }

  Future<void> _pickPeriod() {
    return switch (_view) {
      _FinanceOverviewView.year => _pickYear(),
      _FinanceOverviewView.month => _pickMonth(),
      _FinanceOverviewView.week ||
      _FinanceOverviewView.day => _pickFocusedDate(),
    };
  }

  Future<void> _pickYear() async {
    final picked = await showAppDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('选择年份'),
        content: SizedBox(
          width: 300,
          height: 320,
          child: YearPicker(
            firstDate: DateTime(2000),
            lastDate: clock().add(const Duration(days: 3650)),
            selectedDate: DateTime(month.year),
            onChanged: (value) => Navigator.pop(dialogContext, value.year),
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      onMonthChanged?.call(DateTime(picked, month.month));
    }
  }

  Future<void> _pickMonth() async {
    final picked = await showAppDatePicker(
      context: context,
      initialDate: month,
      firstDate: DateTime(2000),
      lastDate: clock().add(const Duration(days: 3650)),
      helpText: '选择月份',
    );
    if (picked != null && mounted) {
      onMonthChanged?.call(DateTime(picked.year, picked.month));
    }
  }

  Future<void> _pickFocusedDate() async {
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _focusedDate,
      firstDate: DateTime(2000),
      lastDate: clock().add(const Duration(days: 3650)),
      helpText: _view == _FinanceOverviewView.week ? '选择周视图日期' : '选择日视图日期',
    );
    if (picked != null && mounted) {
      final pickedDate = CalendarDateMath.dateOnly(picked);
      setState(() => _focusedDate = pickedDate);
      if (pickedDate.year != month.year || pickedDate.month != month.month) {
        onMonthChanged?.call(DateTime(pickedDate.year, pickedDate.month));
      }
      _refreshCumulativeBalance();
    }
  }

  void _shiftFocusedPeriod(int delta) {
    if (!_canShiftFocusedPeriod(delta)) return;
    final next = _view == _FinanceOverviewView.week
        ? financeCalendarDayOffset(_focusedDate, delta * 7)
        : financeCalendarDayOffset(_focusedDate, delta);
    setState(() => _focusedDate = next);
    if (next.year != month.year || next.month != month.month) {
      onMonthChanged?.call(DateTime(next.year, next.month));
    }
    _refreshCumulativeBalance();
  }

  bool _canShiftFocusedPeriod(int delta) {
    final firstAllowedDate = DateTime(2000);
    final lastAllowedDate = clock().add(const Duration(days: 3650));
    if (_view == _FinanceOverviewView.year) {
      final nextYear = month.year + delta;
      return nextYear >= firstAllowedDate.year &&
          nextYear <= lastAllowedDate.year;
    }
    if (_view == _FinanceOverviewView.month) {
      final nextMonth = DateTime(month.year, month.month + delta);
      final lastAllowedMonth = DateTime(
        lastAllowedDate.year,
        lastAllowedDate.month,
      );
      return !nextMonth.isBefore(firstAllowedDate) &&
          !nextMonth.isAfter(lastAllowedMonth);
    }
    final days = _view == _FinanceOverviewView.week ? delta * 7 : delta;
    final next = financeCalendarDayOffset(_focusedDate, days);
    return !next.isBefore(firstAllowedDate) && !next.isAfter(lastAllowedDate);
  }

  DateTime get _cumulativeBalanceAsOf {
    final now = clock();
    final range = _periodRange;
    if (range.from.isAfter(now)) return now;
    if (!range.to.isAfter(now)) {
      return range.to.subtract(const Duration(milliseconds: 1));
    }
    return now;
  }

  void _refreshCumulativeBalance() {
    final asOf = _cumulativeBalanceAsOf;
    final balance = FinanceRepository.cumulativeBalanceAt(
      events: widget.cumulativeBalanceEvents,
      asOfAt: asOf.millisecondsSinceEpoch,
      openingBalanceMinor: widget.openingBalanceMinor,
      openingBalanceStartDate: widget.openingBalanceStartDate,
    );
    if (!mounted) return;
    setState(() => _cumulativeBalanceMinor = balance);
  }

  void _mutateState(VoidCallback fn) => setState(fn);
}
