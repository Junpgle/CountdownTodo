part of '../finance_ai_context_service.dart';

bool _containsAny(String text, List<String> words) => words.any(text.contains);

bool _hasExplicitMonth(String text) =>
    FinanceAiContextService._chineseMonthPattern.hasMatch(text) ||
    FinanceAiContextService._numericYearMonthPattern.hasMatch(text);

bool _hasRollingMonthPeriod(String text) =>
    _containsAny(text, ['近半年', '最近半年', '过去半年']) ||
    FinanceAiContextService._rollingMonthPeriodPattern.hasMatch(text);

bool _hasRollingYearPeriod(String text) =>
    FinanceAiContextService._rollingYearPeriodPattern.hasMatch(text);

FinanceDateRange _rollingMonthRange(DateTime current, int months) {
  final targetMonth = DateTime(current.year, current.month - months, 1);
  final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
  final from = DateTime(
    targetMonth.year,
    targetMonth.month,
    current.day > lastDay ? lastDay : current.day,
  );
  return FinanceDateRange(from, financeCalendarDayOffset(current, 1));
}

bool _hasInvalidExplicitDateOrPeriod(String text) {
  final now = _day(DateTime.now());
  final explicitDateTokens = _explicitDateTokens(text, now: now);
  if (explicitDateTokens.any((token) => token.date == null)) return true;
  if (explicitDateTokens.length == 1) {
    final suffix = text.substring(explicitDateTokens.single.end);
    final abbreviatedEnd = FinanceAiContextService
        ._abbreviatedDateRangeEndPattern
        .firstMatch(suffix);
    if (FinanceAiContextService._explicitDateRangePrefix.hasMatch(suffix) &&
        abbreviatedEnd == null) {
      return true;
    }
    if (abbreviatedEnd != null &&
        _resolveExplicitDateRange(text, now) == null) {
      return true;
    }
  }
  if (explicitDateTokens.length > 1 &&
      _resolveExplicitDateRange(text, now) == null) {
    return true;
  }

  final numericYearMonth = FinanceAiContextService._numericYearMonthPattern
      .firstMatch(text);
  if (numericYearMonth != null) {
    final rawMonth = numericYearMonth.group(2)!;
    final month = int.tryParse(rawMonth);
    if (rawMonth.length > 2 || month == null || month < 1 || month > 12) {
      return true;
    }
  }
  final numericYearPeriod = FinanceAiContextService._numericYearPeriodPattern
      .firstMatch(text);
  if (numericYearPeriod != null &&
      (int.tryParse(numericYearPeriod.group(1)!) ?? 0) < 1) {
    return true;
  }

  for (final rollingMonth
      in FinanceAiContextService._rollingMonthPeriodPattern.allMatches(text)) {
    final count = _parseRollingPeriodCount(rollingMonth.group(1)!);
    if (count == null || count < 1 || count > 36) return true;
  }
  for (final rollingDays
      in FinanceAiContextService._rollingDayPeriodPattern.allMatches(text)) {
    if (_parseRollingDayCount(rollingDays) == null) return true;
  }
  for (final rollingYear
      in FinanceAiContextService._rollingYearPeriodPattern.allMatches(text)) {
    final count = _parseRollingPeriodCount(rollingYear.group(1)!);
    if (count == null || count < 1 || count > 10) return true;
  }
  for (final quarter
      in FinanceAiContextService._quarterPeriodPattern.allMatches(text)) {
    final number = _parseQuarterNumber(quarter.group(3)!);
    final year = int.tryParse(quarter.group(2) ?? '');
    if (number == null ||
        number < 1 ||
        number > 4 ||
        (year != null && year < 1)) {
      return true;
    }
  }
  final halfYear = FinanceAiContextService._halfYearPeriodPattern.firstMatch(
    text,
  );
  final halfYearNumber = int.tryParse(halfYear?.group(1) ?? '');
  if (halfYearNumber != null && halfYearNumber < 1) {
    return true;
  }

  for (final chineseMonth
      in FinanceAiContextService._chineseMonthPattern.allMatches(text)) {
    final month = _parseMonthNumber(chineseMonth.group(3)!);
    if (month != null && month >= 1 && month <= 12) continue;

    var isValidRollingPeriod = false;
    for (final rollingMonth
        in FinanceAiContextService._rollingMonthPeriodPattern.allMatches(
          text,
        )) {
      if (chineseMonth.start < rollingMonth.start ||
          chineseMonth.end > rollingMonth.end) {
        continue;
      }
      final rawCount = rollingMonth.group(1)!;
      final count = _parseRollingPeriodCount(rawCount);
      isValidRollingPeriod = count != null && count > 0 && count <= 36;
      break;
    }
    if (!isValidRollingPeriod) return true;
  }
  if (explicitDateTokens.isEmpty) {
    final explicitMonthTokens = _explicitMonthTokens(text, now.year);
    if (explicitMonthTokens.length > 1 &&
        _resolveExplicitMonthRange(text, now) == null) {
      return true;
    }
  }
  return false;
}

bool _hasMultipleRecognizedDatePeriods(String text) {
  final normalizedText = text.toLowerCase();
  final spans = <(int, int)>[];
  void addMatches(RegExp pattern) {
    spans.addAll(
      pattern
          .allMatches(normalizedText)
          .map((match) => (match.start, match.end)),
    );
  }

  for (final phrase in FinanceAiContextService._periodWords) {
    if (phrase == '最近') continue;
    var start = normalizedText.indexOf(phrase);
    while (start != -1) {
      spans.add((start, start + phrase.length));
      start = normalizedText.indexOf(phrase, start + phrase.length);
    }
  }
  addMatches(FinanceAiContextService._rollingMonthPeriodPattern);
  addMatches(FinanceAiContextService._rollingDayPeriodPattern);
  addMatches(FinanceAiContextService._rollingYearPeriodPattern);
  addMatches(FinanceAiContextService._quarterPeriodPattern);
  addMatches(FinanceAiContextService._halfYearPeriodPattern);
  addMatches(FinanceAiContextService._numericYearPeriodPattern);
  addMatches(FinanceAiContextService._samePeriodYearPattern);

  final now = _day(DateTime.now());
  final dateTokens = _explicitDateTokens(normalizedText, now: now);
  final explicitDateRange = _resolveExplicitDateRange(normalizedText, now);
  if (dateTokens.length > 1 && explicitDateRange != null) {
    spans.add((dateTokens.first.start, dateTokens.last.end));
  } else if (dateTokens.length == 1) {
    final token = dateTokens.single;
    final abbreviatedEnd = FinanceAiContextService
        ._abbreviatedDateRangeEndPattern
        .firstMatch(normalizedText.substring(token.end));
    if (abbreviatedEnd != null && explicitDateRange != null) {
      spans.add((token.start, token.end + abbreviatedEnd.end));
    } else {
      spans.add((token.start, token.end));
    }
  } else {
    spans.addAll(dateTokens.map((token) => (token.start, token.end)));
  }

  final monthTokens = _explicitMonthTokens(normalizedText, now.year);
  final explicitMonthRange = _resolveExplicitMonthRange(normalizedText, now);
  if (monthTokens.length > 1 && explicitMonthRange != null) {
    spans.add((monthTokens.first.start, monthTokens.last.end));
  } else {
    spans.addAll(monthTokens.map((token) => (token.start, token.end)));
  }

  spans.sort((first, second) {
    final startOrder = first.$1.compareTo(second.$1);
    return startOrder != 0 ? startOrder : second.$2.compareTo(first.$2);
  });
  var distinctPeriods = 0;
  var currentEnd = -1;
  for (final span in spans) {
    if (span.$1 >= currentEnd) {
      distinctPeriods++;
      currentEnd = span.$2;
    } else if (span.$2 > currentEnd) {
      currentEnd = span.$2;
    }
  }
  return distinctPeriods > 1;
}

List<_ExplicitFinanceDateToken> _explicitDateTokens(
  String text, {
  required DateTime now,
}) {
  final tokens = <_ExplicitFinanceDateToken>[];
  for (final match in FinanceAiContextService._calendarDatePattern.allMatches(
    text,
  )) {
    tokens.add((
      start: match.start + match.group(0)!.indexOf(match.group(1)!),
      end: match.end,
      date: _parseExplicitDateParts(
        yearText: match.group(1),
        monthText: match.group(2),
        dayText: match.group(3),
        isNumericMonth: true,
        now: now,
      ),
      hasExplicitYear: true,
    ));
  }
  for (final match
      in FinanceAiContextService._chineseCalendarDatePattern.allMatches(text)) {
    tokens.add((
      start: match.start,
      end: match.end,
      date: _parseExplicitDateParts(
        yearText: match.group(1),
        relativeYear: match.group(2),
        monthText: match.group(3),
        dayText: match.group(4),
        now: now,
      ),
      hasExplicitYear: match.group(1) != null || match.group(2) != null,
    ));
  }
  tokens.sort((left, right) => left.start.compareTo(right.start));
  return tokens;
}

FinanceDateRange? _resolveExplicitDateRange(String text, DateTime current) {
  final tokens = _explicitDateTokens(text, now: current);
  if (tokens.isEmpty || tokens.length > 2) return null;
  final first = tokens.first;
  final start = first.date;
  if (start == null) return null;
  if (tokens.length == 1) {
    final abbreviatedEnd = FinanceAiContextService
        ._abbreviatedDateRangeEndPattern
        .firstMatch(text.substring(first.end));
    if (abbreviatedEnd != null) {
      final endDay = _parseCalendarDayNumber(abbreviatedEnd.group(1)!);
      if (endDay == null || endDay < 1 || endDay > 31) return null;
      var endYear = start.year;
      var endMonth = start.month;
      if (endDay < start.day) {
        if (endMonth == 12) {
          endYear++;
          endMonth = 1;
        } else {
          endMonth++;
        }
      }
      final lastDayOfEndMonth = DateTime(endYear, endMonth + 1, 0).day;
      if (endDay > lastDayOfEndMonth) return null;
      final end = DateTime(endYear, endMonth, endDay);
      return FinanceDateRange(start, financeCalendarDayOffset(end, 1));
    }
    return FinanceDateRange(start, financeCalendarDayOffset(start, 1));
  }

  final endToken = tokens.last;
  if (!FinanceAiContextService._explicitDateRangeSeparator.hasMatch(
    text.substring(tokens.first.end, endToken.start),
  )) {
    return null;
  }
  var end = endToken.date;
  if (end == null) return null;
  if (!endToken.hasExplicitYear) {
    end = DateTime(start.year, end.month, end.day);
    if (end.isBefore(start)) {
      end = DateTime(start.year + 1, end.month, end.day);
    }
  }
  if (end.isBefore(start)) return null;
  return FinanceDateRange(start, financeCalendarDayOffset(end, 1));
}

DateTime? _parseExplicitDateParts({
  String? yearText,
  String? relativeYear,
  String? monthText,
  String? dayText,
  bool isNumericMonth = false,
  required DateTime now,
}) {
  final year = int.tryParse(yearText ?? '');
  final month = isNumericMonth
      ? int.tryParse(monthText ?? '')
      : _parseMonthNumber(monthText ?? '');
  final day = _parseCalendarDayNumber(dayText ?? '');
  if (_isOverlongNumericDatePart(monthText) ||
      _isOverlongNumericDatePart(dayText)) {
    return null;
  }
  if (month == null || day == null) return null;
  final resolvedYear = _resolveCalendarYear(year, relativeYear, now.year);
  if (resolvedYear < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  final value = DateTime(resolvedYear, month, day);
  if (value.year != resolvedYear || value.month != month || value.day != day) {
    return null;
  }
  return value;
}

FinanceDateRange? _resolveExplicitMonthRange(String text, DateTime current) {
  final tokens = _explicitMonthTokens(text, current.year);
  if (tokens.isEmpty || tokens.length > 2) return null;
  final first = tokens.first;
  if (first.month < 1 || first.month > 12) return null;
  final from = DateTime(first.year, first.month);
  if (tokens.length == 1) {
    return FinanceDateRange(from, DateTime(first.year, first.month + 1));
  }

  final last = tokens.last;
  if (last.month < 1 ||
      last.month > 12 ||
      !FinanceAiContextService._explicitDateRangeSeparator.hasMatch(
        text.substring(first.end, last.start),
      )) {
    return null;
  }
  var endYear = last.year;
  if (!last.hasExplicitYear) {
    endYear = first.year;
    if (last.month < first.month) endYear++;
  }
  if (endYear < first.year ||
      (endYear == first.year && last.month < first.month)) {
    return null;
  }
  return FinanceDateRange(from, DateTime(endYear, last.month + 1));
}

FinanceDateRange? _resolveExplicitQuarterRange(String text, DateTime current) {
  final match = FinanceAiContextService._quarterPeriodPattern.firstMatch(text);
  if (match == null) return null;
  final quarter = _parseQuarterNumber(match.group(3)!);
  if (quarter == null || quarter < 1 || quarter > 4) return null;
  final numericYear = int.tryParse(match.group(2) ?? '');
  final relativeYear = match.group(1);
  final year =
      numericYear ??
      switch (relativeYear) {
        '前年' => current.year - 2,
        '去年' || '上一年' || '前一年' => current.year - 1,
        '明年' || '下年' || '下一年' || '来年' => current.year + 1,
        _ => current.year,
      };
  final month = (quarter - 1) * 3 + 1;
  final from = DateTime(year, month);
  return FinanceDateRange(from, DateTime(year, month + 3));
}

FinanceDateRange? _resolveExplicitYearRange(String text) {
  final match = FinanceAiContextService._numericYearPeriodPattern.firstMatch(
    text,
  );
  if (match == null) return null;
  final year = int.tryParse(match.group(1) ?? '');
  if (year == null || year < 1) return null;
  return FinanceDateRange(DateTime(year), DateTime(year + 1));
}

List<_ExplicitFinanceMonthToken> _explicitMonthTokens(
  String text,
  int currentYear,
) {
  final tokens = <_ExplicitFinanceMonthToken>[];
  for (final match
      in FinanceAiContextService._numericYearMonthPattern.allMatches(text)) {
    tokens.add((
      start: match.start + match.group(0)!.indexOf(match.group(1)!),
      end: match.end,
      year: int.tryParse(match.group(1)!) ?? currentYear,
      month: int.tryParse(match.group(2)!) ?? 0,
      hasExplicitYear: true,
    ));
  }
  for (final match in FinanceAiContextService._chineseMonthPattern.allMatches(
    text,
  )) {
    final isRollingMonth = FinanceAiContextService._rollingMonthPeriodPattern
        .allMatches(text)
        .any(
          (rollingMonth) =>
              match.start >= rollingMonth.start &&
              match.end <= rollingMonth.end,
        );
    if (isRollingMonth) continue;
    final relativeYear = match.group(2);
    final explicitYear = int.tryParse(match.group(1) ?? '');
    tokens.add((
      start: match.start,
      end: match.end,
      year: _resolveCalendarYear(explicitYear, relativeYear, currentYear),
      month: _parseMonthNumber(match.group(3)!) ?? 0,
      hasExplicitYear: explicitYear != null || relativeYear != null,
    ));
  }
  tokens.sort((left, right) => left.start.compareTo(right.start));
  return tokens;
}

int _resolveCalendarYear(int? year, String? relativeYear, int currentYear) {
  if (year != null) return year;
  return switch (relativeYear) {
    '前年' => currentYear - 2,
    '去年' || '上一年' || '前一年' => currentYear - 1,
    _ => currentYear,
  };
}

bool _isOverlongNumericDatePart(String? value) =>
    value != null && value.length > 2 && _rxCached4_2.hasMatch(value);

int? _parseMonthNumber(String value) {
  final numeric = int.tryParse(value);
  if (numeric != null) return numeric;
  return const {
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '两': 2,
    '十': 10,
    '十一': 11,
    '十二': 12,
  }[value];
}

int? _parseQuarterNumber(String value) {
  final numeric = int.tryParse(value);
  if (numeric != null) return numeric;
  return const {
    '零': 0,
    '〇': 0,
    '○': 0,
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '十': 10,
  }[value];
}

int? _parseCalendarDayNumber(String value) {
  final numeric = int.tryParse(value);
  if (numeric != null) return numeric;
  if (value == '廿') return 20;
  if (value.startsWith('廿')) {
    final ones = _parseMonthNumber(value.substring(1));
    return ones == null ? null : 20 + ones;
  }
  if (value == '十') return 10;
  if (value.startsWith('十')) {
    final ones = _parseMonthNumber(value.substring(1));
    return ones == null ? null : 10 + ones;
  }
  if (value.endsWith('十')) {
    final tens = _parseMonthNumber(value.substring(0, value.length - 1));
    return tens == null ? null : tens * 10;
  }
  final tenIndex = value.indexOf('十');
  if (tenIndex >= 0) {
    final tens = tenIndex == 0
        ? 1
        : _parseMonthNumber(value.substring(0, tenIndex));
    final ones = tenIndex == value.length - 1
        ? 0
        : _parseMonthNumber(value.substring(tenIndex + 1));
    return tens == null || ones == null ? null : tens * 10 + ones;
  }
  return _parseMonthNumber(value);
}

int? _parseRollingPeriodCount(String value) =>
    int.tryParse(value) ?? _parseCalendarDayNumber(value);

int? _parseRollingDayCount(RegExpMatch match) {
  final count = _parseRollingPeriodCount(match.group(1)!);
  if (count == null || count < 1) return null;
  final unit = match.group(2)!;
  final multiplier = unit == '周' || unit == '星期' || unit == '礼拜' ? 7 : 1;
  if (count > 3650 ~/ multiplier) return null;
  return count * multiplier;
}

DateTime _day(DateTime value) => CalendarDateMath.dateOnly(value);

DateTime _mondayOf(DateTime value) {
  final day = _day(value);
  return financeCalendarDayOffset(day, DateTime.monday - day.weekday);
}

String _shorten(String text, int maxLength) {
  if (text.length <= maxLength) return text;
  return '${text.substring(0, maxLength - 1)}…';
}
