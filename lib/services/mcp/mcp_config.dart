import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai_query_tool_service.dart';
import '../secure_storage_service.dart';

/// Persistent configuration for the app-embedded local MCP server.
@immutable
class McpSettings {
  const McpSettings({
    this.enabled = false,
    this.port = defaultPort,
    this.token = '',
    this.readOnly = true,
    this.allowDelete = false,
    this.allowTodosAndSchedules = true,
    this.allowHabits = true,
    this.allowFocusAndTimeLogs = true,
    this.allowFinance = false,
    this.allowScreenTime = false,
    this.allowTeamData = false,
    this.allowMemory = false,
  });

  static const int defaultPort = 23456;
  static const int minPort = 1024;
  static const int maxPort = 65535;

  final bool enabled;
  final int port;
  final String token;
  final bool readOnly;
  final bool allowDelete;
  final bool allowTodosAndSchedules;
  final bool allowHabits;
  final bool allowFocusAndTimeLogs;
  final bool allowFinance;
  final bool allowScreenTime;
  final bool allowTeamData;
  final bool allowMemory;

  bool get effectiveAllowDelete => !readOnly && allowDelete;

  String get endpointUrl => 'http://127.0.0.1:$port/mcp';
  String get healthUrl => 'http://127.0.0.1:$port/health';

  List<String> allowedAppDataDomains() {
    final domains = <String>[];
    if (allowTodosAndSchedules) {
      domains.addAll(const [
        'todos',
        'todo_groups',
        'courses',
        'fixed_schedules',
        'plan_blocks',
        'countdowns',
        'conflicts',
      ]);
    }
    if (allowFocusAndTimeLogs) {
      domains.addAll(const ['time_logs', 'pomodoro_records', 'pomodoro_tags']);
    }
    if (allowScreenTime) {
      domains.add('screen_time');
    }
    if (allowTeamData) {
      domains.add('teams');
    }
    return List.unmodifiable(
      AiQueryToolService.domains.where(domains.contains),
    );
  }

  McpSettings copyWith({
    bool? enabled,
    int? port,
    String? token,
    bool? readOnly,
    bool? allowDelete,
    bool? allowTodosAndSchedules,
    bool? allowHabits,
    bool? allowFocusAndTimeLogs,
    bool? allowFinance,
    bool? allowScreenTime,
    bool? allowTeamData,
    bool? allowMemory,
  }) {
    return McpSettings(
      enabled: enabled ?? this.enabled,
      port: clampPort(port ?? this.port),
      token: token ?? this.token,
      readOnly: readOnly ?? this.readOnly,
      allowDelete: allowDelete ?? this.allowDelete,
      allowTodosAndSchedules:
          allowTodosAndSchedules ?? this.allowTodosAndSchedules,
      allowHabits: allowHabits ?? this.allowHabits,
      allowFocusAndTimeLogs:
          allowFocusAndTimeLogs ?? this.allowFocusAndTimeLogs,
      allowFinance: allowFinance ?? this.allowFinance,
      allowScreenTime: allowScreenTime ?? this.allowScreenTime,
      allowTeamData: allowTeamData ?? this.allowTeamData,
      allowMemory: allowMemory ?? this.allowMemory,
    );
  }

  Map<String, dynamic> toPrefsJson() => {
    'enabled': enabled,
    'port': clampPort(port),
    'readOnly': readOnly,
    'allowDelete': allowDelete,
    'allowTodosAndSchedules': allowTodosAndSchedules,
    'allowHabits': allowHabits,
    'allowFocusAndTimeLogs': allowFocusAndTimeLogs,
    'allowFinance': allowFinance,
    'allowScreenTime': allowScreenTime,
    'allowTeamData': allowTeamData,
    'allowMemory': allowMemory,
  };

  factory McpSettings.fromPrefsJson(
    Map<String, dynamic> json, {
    required String token,
  }) {
    return McpSettings(
      enabled: json['enabled'] == true,
      port: clampPort((json['port'] as num?)?.toInt() ?? defaultPort),
      token: token,
      readOnly: json['readOnly'] != false,
      allowDelete: json['allowDelete'] == true,
      allowTodosAndSchedules: json['allowTodosAndSchedules'] != false,
      allowHabits: json['allowHabits'] != false,
      allowFocusAndTimeLogs: json['allowFocusAndTimeLogs'] != false,
      allowFinance: json['allowFinance'] == true,
      allowScreenTime: json['allowScreenTime'] == true,
      allowTeamData: json['allowTeamData'] == true,
      allowMemory: json['allowMemory'] == true,
    );
  }

  static int clampPort(int port) {
    if (port < minPort || port > maxPort) return defaultPort;
    return port;
  }

  @override
  bool operator ==(Object other) {
    return other is McpSettings &&
        other.enabled == enabled &&
        other.port == port &&
        other.token == token &&
        other.readOnly == readOnly &&
        other.allowDelete == allowDelete &&
        other.allowTodosAndSchedules == allowTodosAndSchedules &&
        other.allowHabits == allowHabits &&
        other.allowFocusAndTimeLogs == allowFocusAndTimeLogs &&
        other.allowFinance == allowFinance &&
        other.allowScreenTime == allowScreenTime &&
        other.allowTeamData == allowTeamData &&
        other.allowMemory == allowMemory;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    port,
    token,
    readOnly,
    allowDelete,
    allowTodosAndSchedules,
    allowHabits,
    allowFocusAndTimeLogs,
    allowFinance,
    allowScreenTime,
    allowTeamData,
    allowMemory,
  );
}

/// Live runtime state of the desktop local MCP server.
@immutable
class McpRuntimeStatus {
  const McpRuntimeStatus({
    required this.isSupportedPlatform,
    this.isRunning = false,
    this.port = McpSettings.defaultPort,
    this.activeToolCount = 0,
    this.lastError,
  });

  final bool isSupportedPlatform;
  final bool isRunning;
  final int port;
  final int activeToolCount;
  final String? lastError;

  McpRuntimeStatus copyWith({
    bool? isSupportedPlatform,
    bool? isRunning,
    int? port,
    int? activeToolCount,
    String? lastError,
    bool clearError = false,
  }) {
    return McpRuntimeStatus(
      isSupportedPlatform: isSupportedPlatform ?? this.isSupportedPlatform,
      isRunning: isRunning ?? this.isRunning,
      port: port ?? this.port,
      activeToolCount: activeToolCount ?? this.activeToolCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Persists [McpSettings] across [SharedPreferences] and [SecureStorageService].
class McpSettingsStorage {
  const McpSettingsStorage._();

  static const String _prefsKey = 'mcp_local_server_settings_v1';
  static const String _tokenKey = 'mcp_local_server_bearer_token_v1';

  static String generateToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<McpSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    var token = (await SecureStorageService.read(_tokenKey))?.trim() ?? '';
    if (token.isEmpty) {
      token = generateToken();
      await SecureStorageService.write(_tokenKey, token);
    }
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.trim().isEmpty) {
      return McpSettings(token: token);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return McpSettings.fromPrefsJson(
          Map<String, dynamic>.from(decoded),
          token: token,
        );
      }
    } catch (_) {
      // Fall back to safe defaults if stored JSON is corrupted.
    }
    return McpSettings(token: token);
  }

  static Future<void> save(McpSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(settings.toPrefsJson()));
    if (settings.token.trim().isNotEmpty) {
      await SecureStorageService.write(_tokenKey, settings.token.trim());
    }
  }

  static Future<String> regenerateToken() async {
    final nextToken = generateToken();
    await SecureStorageService.write(_tokenKey, nextToken);
    return nextToken;
  }
}
