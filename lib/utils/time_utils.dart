import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'calendar_date_math.dart';

// ── 时间格式化工具函数 ──────────────────────────────────────

/// 中文时长格式（输入秒）：1小时30分 / 5分20秒 / 30秒
String formatDurationChinese(int totalSeconds) {
  if (totalSeconds <= 0) return '0秒';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  if (h > 0) return '$h小时${m > 0 ? "$m分" : ""}';
  if (m > 0) return '$m分${s > 0 ? "$s秒" : ""}';
  return '$s秒';
}

/// 中文时长格式（输入分钟）：1小时30分钟 / 45分钟
String formatMinutesChinese(int minutes) {
  if (minutes <= 0) return '0分钟';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '$h小时$m分钟';
  if (h > 0) return '$h小时';
  return '$m分钟';
}

/// 时钟格式 MM:SS（输入秒）
String formatTimerMMSS(int totalSeconds) {
  if (totalSeconds < 0) totalSeconds = 0;
  final mm = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final ss = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$mm:$ss';
}

/// 紧凑中文格式（输入秒）：2时30分 / 1时 / 45分 / 30秒
String formatDurationCompact(int totalSeconds) {
  if (totalSeconds <= 0) return '0分';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  if (h > 0 && m > 0) return '$h时$m分';
  if (h > 0) return '$h时';
  if (m > 0) return '$m分';
  return '$s秒';
}

/// 英文缩写格式（输入秒）：2h 30m / 5m 20s
String formatDurationEnglish(int totalSeconds) {
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  if (h > 0) return '${h}h ${m}m';
  return '${m}m ${totalSeconds % 60}s';
}

/// 简写时长格式（输入秒）：1h30min / 1h / 25min / 45s / 0min
String formatDurationHMin(int totalSeconds) {
  if (totalSeconds <= 0) return '0min';
  if (totalSeconds < 60) return '${totalSeconds}s';
  final minutes = (totalSeconds / 60).round();
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '${h}h${m}min';
  if (h > 0) return '${h}h';
  return '${m}min';
}

/// 倒计时显示格式（输入秒）：>60s 显示 25'，<=60s 显示 MM:SS
String formatCountdown(int totalSeconds) {
  if (totalSeconds > 60) {
    return "${((totalSeconds / 60).ceil())}'";
  }
  return formatTimerMMSS(totalSeconds);
}

// ── 日期时间格式化 ──────────────────────────────────────────

class AppTimeFormats {
  static const int _maximumCachedDateFormats = 128;
  static final Map<(String?, String), DateFormat> _dateFormatters = {};
  static const List<String> weekdayShortLabelsZh = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];
  static const List<String> weekdayLabelsZh = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  const AppTimeFormats._();

  static DateFormat _dateFormatter(String pattern, String? locale) {
    final effectiveLocale = locale ?? Intl.defaultLocale;
    final key = (effectiveLocale, pattern);
    final cached = _dateFormatters[key];
    if (cached != null) return cached;

    if (_dateFormatters.length >= _maximumCachedDateFormats) {
      _dateFormatters.clear();
    }
    return _dateFormatters[key] = DateFormat(pattern, locale);
  }

  static String _twoDigits(int value) {
    if (value >= 0 && value < 10) return '0$value';
    if (value >= 10) return '$value';
    return value.toString().padLeft(2, '0');
  }

  static String _fourDigits(int value) {
    if (value >= 1000) return '$value';
    if (value >= 100) return '0$value';
    if (value >= 10) return '00$value';
    if (value >= 0) return '000$value';
    return value.toString().padLeft(4, '0');
  }

  static bool _usesAsciiDigitsLocale(String? locale) {
    return locale == null ||
        locale.isEmpty ||
        locale.startsWith('zh') ||
        locale.startsWith('en');
  }

  /// Returns a cached formatter for callers that format many dates at once.
  static DateFormat dateFormatter(String pattern, {String? locale}) {
    return _dateFormatter(pattern, locale);
  }

  static String format(DateTime time, String pattern, {String? locale}) {
    if (time.year >= 0 &&
        locale == null &&
        _usesAsciiDigitsLocale(Intl.defaultLocale)) {
      switch (pattern) {
        case 'yyyyMMdd':
          return dayKey(time);
        case 'yyyy-MM-dd':
          return date(time);
        case 'yyyy年MM月dd日':
          return dateCn(time);
        case 'MM月dd日':
          return monthDayCn(time);
        case 'MM/dd':
          return monthDaySlash(time);
        case 'MM-dd HH:mm':
          return compactDateTime(time);
        case 'yyyy-MM-dd HH:mm':
          return fullDateTime(time);
        case 'HH:mm':
          return clock(time);
        case 'yyyyMMdd_HHmmss':
          return fileTimestamp(time);
      }
    }
    return _dateFormatter(pattern, locale).format(time);
  }

  static String safeFormat(
    DateTime time,
    String pattern, {
    String? locale,
    String fallbackPattern = 'yyyy-MM-dd',
  }) {
    try {
      return format(time, pattern, locale: locale);
    } catch (_) {
      return format(time, fallbackPattern, locale: locale);
    }
  }

  static DateTime dayStart(DateTime time) {
    if (!time.isUtc &&
        time.hour == 0 &&
        time.minute == 0 &&
        time.second == 0 &&
        time.millisecond == 0 &&
        time.microsecond == 0) {
      return time;
    }
    return DateTime(time.year, time.month, time.day);
  }

  /// Returns a local midnight offset by calendar days, including DST changes.
  static DateTime localDayStartOffset(DateTime time, int days) {
    if (days == 0) return dayStart(time);
    return DateTime(time.year, time.month, time.day + days);
  }

  static bool isSameDay(DateTime left, DateTime right) {
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  static String dayKey(DateTime time) =>
      '${_fourDigits(time.year)}${_twoDigits(time.month)}${_twoDigits(time.day)}';

  static String yearMonth(DateTime time) =>
      '${_fourDigits(time.year)}-${_twoDigits(time.month)}';

  static String date(DateTime time) =>
      '${_fourDigits(time.year)}-${_twoDigits(time.month)}-${_twoDigits(time.day)}';

  static String dateCn(DateTime time) =>
      '${_fourDigits(time.year)}年${_twoDigits(time.month)}月${_twoDigits(time.day)}日';

  static String monthDayCn(DateTime time) =>
      '${_twoDigits(time.month)}月${_twoDigits(time.day)}日';

  static String monthDaySlash(DateTime time) =>
      '${_twoDigits(time.month)}/${_twoDigits(time.day)}';

  static String compactDateTime(DateTime time) =>
      '${_twoDigits(time.month)}-${_twoDigits(time.day)} ${_twoDigits(time.hour)}:${_twoDigits(time.minute)}';

  static String fullDateTime(DateTime time) =>
      '${_fourDigits(time.year)}-${_twoDigits(time.month)}-${_twoDigits(time.day)} ${_twoDigits(time.hour)}:${_twoDigits(time.minute)}';

  static String clock(DateTime time) =>
      '${_twoDigits(time.hour)}:${_twoDigits(time.minute)}';

  static String weekdayShortZh(int weekday) =>
      weekdayShortLabelsZh[(weekday - 1).clamp(0, 6)];

  static String weekdayZh(int weekday) =>
      weekdayLabelsZh[(weekday - 1).clamp(0, 6)];

  static String weekdayLabel(DateTime time) => weekdayZh(time.weekday);

  static String fileTimestamp(DateTime time) =>
      '${_fourDigits(time.year)}${_twoDigits(time.month)}${_twoDigits(time.day)}_${_twoDigits(time.hour)}${_twoDigits(time.minute)}${_twoDigits(time.second)}';

  static String hourMinute(int hour, int minute) =>
      '${_twoDigits(hour)}:${_twoDigits(minute)}';

  static String minuteOfDay(int minute) =>
      hourMinute(minute ~/ 60, minute % 60);

  static String range(
    DateTime start,
    DateTime end, {
    String pattern = 'HH:mm',
    String separator = ' - ',
  }) {
    return '${format(start, pattern)}$separator${format(end, pattern)}';
  }

  static DateTime localFromTimestamp(int timestamp, {bool isUtc = false}) {
    return DateTime.fromMillisecondsSinceEpoch(
      timestamp,
      isUtc: isUtc,
    ).toLocal();
  }

  static DateTime localFromServerTimestamp(int timestamp) {
    return localFromTimestamp(timestamp, isUtc: true);
  }

  static int toServerTimestamp(DateTime local) {
    return local.toUtc().millisecondsSinceEpoch;
  }

  static int? toNullableServerTimestamp(DateTime? local) =>
      local == null ? null : toServerTimestamp(local);

  static String formatServerTimestamp(
    int? timestamp, {
    String pattern = 'MM-dd HH:mm',
  }) {
    if (timestamp == null) return '';
    return format(localFromServerTimestamp(timestamp), pattern);
  }

  static String relativeFromServerTimestamp(int timestamp, {DateTime? now}) {
    final instant = now ?? DateTime.now();
    final date = localFromServerTimestamp(timestamp);
    final days = CalendarDateMath.daysBetween(instant, date);

    if (days == 0) return '今天 ${clock(date)}';
    if (days == 1) return '明天 ${clock(date)}';
    if (days == -1) return '昨天 ${clock(date)}';

    return formatServerTimestamp(timestamp);
  }
}

// ── 时区工具 ────────────────────────────────────────────────

class TimezoneUtils {
  static bool _initialized = false;

  static void init() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  /// 将服务器 UTC 时间戳转换为设备本地显示时间
  static String formatToLocal(
    int? timestamp, {
    String pattern = 'MM-dd HH:mm',
  }) {
    return AppTimeFormats.formatServerTimestamp(timestamp, pattern: pattern);
  }

  /// 计算物理时差提示
  static String getTimeZoneLabel() {
    final now = DateTime.now();
    final offset = now.timeZoneOffset.inHours;
    final sign = offset >= 0 ? '+' : '';
    return 'GMT$sign$offset';
  }

  /// 将本地 DateTime 转换为准 UTC 时间戳供上传
  static int toServerTimestamp(DateTime local) {
    return AppTimeFormats.toServerTimestamp(local);
  }

  /// 获取更易读的相对时间（今天/明天/昨天）并进行时区对齐
  static String getRelativeTime(int timestamp) {
    init();
    return AppTimeFormats.relativeFromServerTimestamp(timestamp);
  }
}
