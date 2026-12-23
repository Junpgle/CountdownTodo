import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../services/http_client_factory.dart';
import 'htc_credentials.dart';
import 'htc_parser.dart';

class HtcUnauthorizedException implements Exception {
  final String message;
  const HtcUnauthorizedException([
    this.message = '华为会话凭证已过期 (HTTP 401)',
  ]);

  @override
  String toString() => message;
}

class HtcHttpException implements Exception {
  final int statusCode;
  final String detail;
  const HtcHttpException(this.statusCode, [this.detail = '']);

  @override
  String toString() =>
      detail.isEmpty
          ? '华为接口请求失败 (HTTP $statusCode)'
          : '华为接口请求失败 (HTTP $statusCode): $detail';
}

/// 华为训练营（HTC）HTTP 客户端（Dart 版，逻辑对齐 WearBar `HTCClient.swift`）。
class HtcClient {
  static const String baseUrl =
      'https://hihealthbase-drcn.things.dbankcloud.cn/healthrunninggroup/v1';
  static const String sleepRecordDataType = 'com.huawei.health.record.sleep';
  static const String sleepFragmentSubDataType =
      'com.huawei.continuous.sleep.fragment';
  static const String restingHrDataType =
      'com.huawei.instantaneous.resting_heart_rate';
  static const String vo2MaxDataType = 'com.huawei.vo2max';
  static const String bodyWeightDataType =
      'com.huawei.instantaneous.body_weight';
  static const String runningAbilityDataType = 'com.huawei.runningAbilityIndex';
  static const String trainingLoadDataType = 'com.huawei.trainingLoad';
  static const String trainingIndexDataType = 'com.huawei.trainingIndex';

  /// 注意：华为接口确实拼写为 `fintnessIndex`。
  static const String fitnessIndexDataType = 'com.huawei.fintnessIndex';
  static const String fatigueIndexDataType = 'com.huawei.fatigueIndex';

  static const List<String> _statsStrategy = ['MAX', 'MIN', 'AVG', 'SUM'];
  static const Duration _timeout = Duration(seconds: 30);

  final HtcCredentials credentials;
  final http.Client _client;
  final bool _ownsClient;

  HtcClient({required this.credentials, http.Client? client})
    : _client = client ?? createApiHttpClient(),
      _ownsClient = client == null;

  void close() {
    if (_ownsClient) _client.close();
  }

  /// 手动编码查询参数，确保 `+` 被编码为 `%2B`（华为 `timeZone=+0800` 必需）。
  static Uri makeUri(String base, List<(String, String)> queryItems) {
    final encoded = queryItems
        .map(
          (pair) =>
              '${Uri.encodeQueryComponent(pair.$1)}=${Uri.encodeQueryComponent(pair.$2)}',
        )
        .join('&');
    return Uri.parse(encoded.isEmpty ? base : '$base?$encoded');
  }

  static String localTimezoneOffset([DateTime? now]) {
    final offset = (now ?? DateTime.now()).timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hh = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final mm = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$sign$hh$mm';
  }

  static (DateTime, DateTime) dateRange(int days, {DateTime? now}) {
    final end = now ?? DateTime.now();
    final clamped = days.clamp(1, 366);
    final start = end.subtract(Duration(days: clamped - 1));
    return (start, end);
  }

  static (String, String) formatDayRange(DateTime start, DateTime end) {
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}'
        '${d.month.toString().padLeft(2, '0')}'
        '${d.day.toString().padLeft(2, '0')}';
    return (fmt(start), fmt(end));
  }

  // ── API 调用 ──────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> querySleepRecords({
    int days = 30,
    DateTime? now,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final end = endDate ?? now ?? DateTime.now();
    final start = startDate ?? end.subtract(Duration(days: days.clamp(1, 366)));
    final startNs = start.millisecondsSinceEpoch * 1000000;
    final endNs = end.millisecondsSinceEpoch * 1000000;
    final uri = makeUri('$baseUrl/healthRecords', [
      ('startTime', startNs.toString()),
      ('endTime', endNs.toString()),
      ('dataType', sleepRecordDataType),
      ('subDataType', sleepFragmentSubDataType),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parseSleepRecords(raw);
  }

  Future<List<Map<String, dynamic>>> queryRestingHeartRate({
    required DateTime startDate,
    required DateTime endDate,
    String? timezoneOffset,
  }) => querySampleSetStats(
    dataType: restingHrDataType,
    metricType: 'resting_hr',
    defaultFieldName: 'restBpm',
    startDate: startDate,
    endDate: endDate,
    timezoneOffset: timezoneOffset,
  );

  Future<List<Map<String, dynamic>>> queryHrvStats({
    required DateTime startDate,
    required DateTime endDate,
    String? timezoneOffset,
  }) async {
    final (startStr, endStr) = formatDayRange(startDate, endDate);
    final req = {
      'dataType': sleepRecordDataType,
      'fieldNames': ['avgHrv', 'minHrvBaseline', 'maxHrvBaseline'],
      'startDay': startStr,
      'endDay': endStr,
      'strategy': _statsStrategy,
      'groupOption': 'day',
      'timeZone': timezoneOffset ?? localTimezoneOffset(),
    };
    final raw = await _postJson(
      Uri.parse('$baseUrl/healthRecords/periodStatistics:calculate'),
      {'reqs': [req], 'groupReqs': [req]},
    );
    return HtcParser.parseHrvRowsWithBaseline(raw);
  }

  Future<List<Map<String, dynamic>>> querySampleSetStats({
    required String dataType,
    required String metricType,
    required String? defaultFieldName,
    required DateTime startDate,
    required DateTime endDate,
    String? timezoneOffset,
  }) async {
    final (startStr, endStr) = formatDayRange(startDate, endDate);
    final req = {
      'dataType': dataType,
      'startDay': int.tryParse(startStr) ?? 0,
      'endDay': int.tryParse(endStr) ?? 0,
      'strategy': _statsStrategy,
      'groupOption': 'day',
      'timeZone': timezoneOffset ?? localTimezoneOffset(),
    };
    final raw = await _postJson(
      Uri.parse('$baseUrl/sampleSet/periodStatistics:calculate'),
      {'reqs': [req], 'groupReqs': [req]},
    );
    return HtcParser.parseDailyMetricRows(
      raw,
      metricType: metricType,
      defaultFieldName: defaultFieldName,
    );
  }

  Future<Map<String, dynamic>?> queryAthleticPerformance({
    String? timezoneOffset,
  }) async {
    final uri = makeUri('$baseUrl/athleticPerformance/latest', [
      ('timeZone', timezoneOffset ?? localTimezoneOffset()),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parseAthleticPerformance(raw);
  }

  Future<({int? vo2Max, String? time})> queryLatestVO2Max() async {
    final uri = makeUri('$baseUrl/sampleSets/latestSamplePoint', [
      ('dataType', vo2MaxDataType),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parseLatestVO2Max(raw);
  }

  Future<({double? weightKg, double? bmi, String? time})>
  queryLatestBodyWeight() async {
    final uri = makeUri('$baseUrl/sampleSets/latestSamplePoint', [
      ('dataType', bodyWeightDataType),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parseLatestBodyWeight(raw);
  }

  Future<Map<String, dynamic>?> queryHeartRateZones() async {
    final uri = makeUri('$baseUrl/sampleConfigs', [
      ('type', '9002'),
      ('id', '900200028'),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parseHeartRateZones(raw);
  }

  Future<List<Map<String, dynamic>>> queryPersonalBests({
    String activityType = 'running',
  }) async {
    final uri = makeUri('$baseUrl/sportReports', [
      ('activityType', activityType),
    ]);
    final raw = await _getJson(uri);
    return HtcParser.parsePersonalBests(raw, activityType: activityType);
  }

  Future<List<Map<String, dynamic>>> queryActivityRecords({
    int lookbackDays = 90,
    int limit = 80,
    DateTime? now,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final end = endDate ?? now ?? DateTime.now();
    final start =
        startDate ?? end.subtract(Duration(days: lookbackDays.clamp(1, 730)));
    final body = {
      'startTime': start.millisecondsSinceEpoch.toString(),
      'endTime': end.millisecondsSinceEpoch.toString(),
      'limit': limit.clamp(1, 100),
      'order': 'endTimeDesc',
    };
    final raw = await _postJson(
      Uri.parse('$baseUrl/activityRecord:query'),
      body,
    );
    return HtcParser.parseActivityRecords(raw);
  }

  // ── 传输层 ────────────────────────────────────────────────────────────────

  Map<String, String> _requestHeaders({bool jsonBody = false}) => {
    ...credentials.headers,
    'Accept': 'application/json',
    if (jsonBody) 'Content-Type': 'application/json',
  };

  Future<dynamic> _getJson(Uri uri) async {
    final resp = await _client
        .get(uri, headers: _requestHeaders())
        .timeout(_timeout);
    return _decodeResponse(resp);
  }

  Future<dynamic> _postJson(Uri uri, Map<String, dynamic> body) async {
    final resp = await _client
        .post(
          uri,
          headers: _requestHeaders(jsonBody: true),
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    return _decodeResponse(resp);
  }

  dynamic _decodeResponse(http.Response resp) {
    if (resp.statusCode == 401) {
      throw const HtcUnauthorizedException();
    }
    if (resp.statusCode < 200 || resp.statusCode >= 400) {
      final snippet = resp.body.length > 200
          ? resp.body.substring(0, 200)
          : resp.body;
      throw HtcHttpException(resp.statusCode, snippet);
    }
    return jsonDecode(resp.body);
  }
}
