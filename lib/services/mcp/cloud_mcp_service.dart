import 'package:flutter/foundation.dart';

import '../api_service.dart';
import 'mcp_config.dart';

/// Metadata for a user-issued Cloud MCP Bearer Token (never contains plaintext).
@immutable
class CloudMcpToken {
  const CloudMcpToken({
    required this.uuid,
    required this.name,
    required this.tokenPrefix,
    required this.readOnly,
    required this.allowDelete,
    required this.scopes,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
    this.expiresAt,
  });

  final String uuid;
  final String name;
  final String tokenPrefix;
  final bool readOnly;
  final bool allowDelete;
  final Map<String, bool> scopes;
  final int createdAt;
  final int updatedAt;
  final int? lastUsedAt;
  final int? expiresAt;

  bool get effectiveAllowDelete => !readOnly && allowDelete;

  factory CloudMcpToken.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'];
    final scopes = <String, bool>{
      'todosAndSchedules': true,
      'habits': true,
      'focusAndTimeLogs': true,
      'finance': false,
      'screenTime': false,
      'teamData': false,
      'health': true,
    };
    if (rawScopes is Map) {
      for (final key in scopes.keys) {
        if (rawScopes.containsKey(key)) {
          scopes[key] = rawScopes[key] == true;
        }
      }
    }
    return CloudMcpToken(
      uuid: json['uuid']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Cloud MCP Token',
      tokenPrefix: json['tokenPrefix']?.toString() ?? 'cdt_mcp_',
      readOnly: json['readOnly'] != false,
      allowDelete: json['allowDelete'] == true,
      scopes: Map.unmodifiable(scopes),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      lastUsedAt: (json['lastUsedAt'] as num?)?.toInt(),
      expiresAt: (json['expiresAt'] as num?)?.toInt(),
    );
  }
}

class CloudMcpCreateResult {
  const CloudMcpCreateResult({required this.token, required this.record});

  final String token;
  final CloudMcpToken record;
}

@immutable
class CloudMcpQuota {
  const CloudMcpQuota({
    required this.tier,
    required this.used,
    required this.limit,
    required this.remaining,
    required this.date,
    this.isBanned = false,
  });

  final String tier;
  final int used;
  final int limit;
  final int remaining;
  final String date;
  final bool isBanned;

  double get progress => limit <= 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);

  bool get isExhausted => isBanned || (limit > 0 && used >= limit);

  factory CloudMcpQuota.fromJson(Map<String, dynamic> json) {
    final used = (json['used'] as num?)?.toInt() ?? 0;
    final limit = (json['limit'] as num?)?.toInt() ?? 100;
    final remaining =
        (json['remaining'] as num?)?.toInt() ?? (limit - used).clamp(0, limit);
    return CloudMcpQuota(
      tier: json['tier']?.toString() ?? 'free',
      used: used,
      limit: limit,
      remaining: remaining,
      date: json['date']?.toString() ?? '',
      isBanned: json['isBanned'] == true,
    );
  }
}

@immutable
class CloudMcpActivityLog {
  const CloudMcpActivityLog({
    required this.id,
    required this.tokenName,
    required this.actionType,
    required this.toolName,
    required this.summary,
    required this.params,
    required this.status,
    required this.durationMs,
    required this.createdAt,
    this.tokenUuid,
    this.tokenPrefix,
    this.targetDomain,
    this.resultSummary,
  });

  final int id;
  final String? tokenUuid;
  final String tokenName;
  final String? tokenPrefix;
  final String actionType;
  final String toolName;
  final String? targetDomain;
  final String summary;
  final Map<String, dynamic> params;
  final String? resultSummary;
  final String status;
  final int durationMs;
  final int createdAt;

  factory CloudMcpActivityLog.fromJson(Map<String, dynamic> json) {
    final rawParams = json['params'];
    final params = rawParams is Map
        ? Map<String, dynamic>.unmodifiable(Map<String, dynamic>.from(rawParams))
        : const <String, dynamic>{};

    return CloudMcpActivityLog(
      id: (json['id'] as num?)?.toInt() ?? 0,
      tokenUuid: json['tokenUuid']?.toString(),
      tokenName: json['tokenName']?.toString() ?? 'Cloud MCP Token',
      tokenPrefix: json['tokenPrefix']?.toString(),
      actionType: json['actionType']?.toString() ?? 'read',
      toolName: json['toolName']?.toString() ?? '',
      targetDomain: json['targetDomain']?.toString(),
      summary: json['summary']?.toString() ?? '',
      params: params,
      resultSummary: json['resultSummary']?.toString(),
      status: json['status']?.toString() ?? 'success',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class CloudMcpOverview {
  const CloudMcpOverview({
    required this.tokens,
    this.quota,
    this.recentLogs = const <CloudMcpActivityLog>[],
  });

  final List<CloudMcpToken> tokens;
  final CloudMcpQuota? quota;
  final List<CloudMcpActivityLog> recentLogs;
}

class CloudMcpService {
  const CloudMcpService._();

  static String get endpointUrl {
    final base = ApiService.aliyunCloudflareUrl;
    return '$base/mcp';
  }

  static bool get isSignedIn {
    final token = ApiService.getToken();
    return token != null && token.trim().isNotEmpty;
  }

  static Future<CloudMcpOverview> fetchOverview() async {
    final res = await ApiService.fetchCloudMcpTokens();
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? '获取云端 Token 失败');
    }
    final list = res['tokens'] as List<Map<String, dynamic>>? ?? const [];
    final rawQuota = res['quota'];
    final rawLogs =
        res['recentLogs'] as List<Map<String, dynamic>>? ?? const [];
    return CloudMcpOverview(
      tokens: list.map(CloudMcpToken.fromJson).toList(growable: false),
      quota: rawQuota is Map<String, dynamic>
          ? CloudMcpQuota.fromJson(rawQuota)
          : null,
      recentLogs: rawLogs
          .map(CloudMcpActivityLog.fromJson)
          .toList(growable: false),
    );
  }

  static Future<List<CloudMcpActivityLog>> fetchRecentLogs({
    int limit = 15,
  }) async {
    final res = await ApiService.fetchCloudMcpLogs(limit: limit);
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? '获取云端 MCP 操作记录失败');
    }
    final list = res['logs'] as List<Map<String, dynamic>>? ?? const [];
    return list.map(CloudMcpActivityLog.fromJson).toList(growable: false);
  }

  static Future<List<CloudMcpToken>> listTokens() async {
    final overview = await fetchOverview();
    return overview.tokens;
  }

  static Future<CloudMcpCreateResult> createToken({
    required String name,
    required bool readOnly,
    required bool allowDelete,
    required Map<String, bool> scopes,
    int? expiresInDays,
  }) async {
    final res = await ApiService.createCloudMcpToken(
      name: name,
      readOnly: readOnly,
      allowDelete: allowDelete,
      scopes: scopes,
      expiresInDays: expiresInDays,
    );
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? '创建云端 Token 失败');
    }
    return CloudMcpCreateResult(
      token: res['token']?.toString() ?? '',
      record: CloudMcpToken.fromJson(res['record'] as Map<String, dynamic>),
    );
  }

  static Future<CloudMcpToken> updateToken(
    String uuid, {
    String? name,
    bool? readOnly,
    bool? allowDelete,
    Map<String, bool>? scopes,
  }) async {
    final res = await ApiService.updateCloudMcpToken(
      uuid,
      name: name,
      readOnly: readOnly,
      allowDelete: allowDelete,
      scopes: scopes,
    );
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? '更新云端 Token 失败');
    }
    return CloudMcpToken.fromJson(res['record'] as Map<String, dynamic>);
  }

  static Future<void> revokeToken(String uuid) async {
    final res = await ApiService.revokeCloudMcpToken(uuid);
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? '吊销云端 Token 失败');
    }
  }

  static String buildAiSetupPrompt({
    required String token,
    required CloudMcpToken record,
  }) => McpClientConfigBuilder.buildCloudAiSetupPrompt(
    endpointUrl: endpointUrl,
    token: token,
    readOnly: record.readOnly,
    allowDelete: record.effectiveAllowDelete,
    scopes: record.scopes,
  );

  static String buildHttpConfigJson(String token) =>
      McpClientConfigBuilder.buildCloudHttpConfigJson(
        endpointUrl: endpointUrl,
        token: token,
      );
}
