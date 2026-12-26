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
    this.allowHealth = false,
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
  final bool allowHealth;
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
      domains.addAll(const [
        'time_logs',
        'pomodoro_records',
        'pomodoro_tags',
        'active_focus',
      ]);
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
    bool? allowHealth,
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
      allowHealth: allowHealth ?? this.allowHealth,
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
    'allowHealth': allowHealth,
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
      allowHealth: json['allowHealth'] == true,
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
        other.allowHealth == allowHealth &&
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
    allowHealth,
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

/// Builds copyable MCP client configuration snippets and an AI self-onboarding
/// prompt from the active [McpSettings].
abstract final class McpClientConfigBuilder {
  static final RegExp _trailingSlashPattern = RegExp(r'/$');
  static const String defaultBridgeScriptPlaceholder =
      '/absolute/path/to/CountdownTodo/mcp-server/src/index.js';
  static const String defaultCloudEndpointUrl =
      'https://api-cdt.junpgle.dev/mcp';

  static String buildHttpConfigJson(McpSettings settings) =>
      buildCloudHttpConfigJson(
        endpointUrl: settings.endpointUrl,
        token: settings.token,
      );

  static String buildCloudHttpConfigJson({
    required String endpointUrl,
    required String token,
  }) {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'mcpServers': {
        'countdown-todo': {
          'type': 'http',
          'url': endpointUrl,
          'headers': {'Authorization': 'Bearer $token'},
        },
      },
    });
  }

  static String buildCloudAiSetupPrompt({
    required String endpointUrl,
    required String token,
    required bool readOnly,
    required bool allowDelete,
    required Map<String, bool> scopes,
  }) {
    final normalizedUrl = endpointUrl.trim().replaceAll(
      _trailingSlashPattern,
      '',
    );
    final healthUrl = '$normalizedUrl/health';
    final permissionMode = readOnly
        ? '只读模式（仅可查询，不可写入）'
        : allowDelete
        ? '可读写 + 允许删除'
        : '可读写（禁止删除）';
    final enabledScopes = <String>[
      if (scopes['todosAndSchedules'] == true) '待办与日程',
      if (scopes['habits'] == true) '习惯',
      if (scopes['focusAndTimeLogs'] == true) '番茄钟与时间日志',
      if (scopes['finance'] == true) '记账财务',
      if (scopes['screenTime'] == true) '屏幕时间',
      if (scopes['teamData'] == true) '团队数据',
      if (scopes['health'] == true) '运动健康（WearBar）',
    ];
    final scopeSummary = enabledScopes.isEmpty
        ? '仅 mcp_status'
        : enabledScopes.join('、');
    final httpConfig = buildCloudHttpConfigJson(
      endpointUrl: normalizedUrl,
      token: token,
    );

    return '''请帮我把你（当前 AI 客户端/助手）自动接入到 CountdownTodo 云端 MCP 服务（24 小时在线，无需打开桌面端）。

当前云端服务信息：
- MCP Endpoint: $normalizedUrl
- 健康检查地址: $healthUrl
- Bearer Token: $token
- 权限模式: $permissionMode
- 已开放业务域: $scopeSummary

请按以下步骤自动完成接入：
1. 先检查云端 MCP 是否可达且 Token 有效：
   curl -sS -H "Authorization: Bearer $token" $healthUrl
   如果返回 401，请提醒我确认 Token 是否被吊销。
2. 将名为 `countdown-todo` 的 HTTP MCP 服务写入你当前客户端的**用户级（全局）MCP 配置文件**（不要写入项目仓库目录）：
```json
$httpConfig
```
3. 配置完成后，请刷新或连接 `countdown-todo` MCP，调用 `mcp_status` 验证连接，并告诉我当前连接的账号名和可用工具列表。

安全提示：切勿把 Bearer Token 写入任何 Git 仓库文件或提交到远程；不需要时可在 App「设置 → 互联与服务 → MCP 接入 → 云端 MCP」随时吊销该 Token。''';
  }

  static String buildStdioBridgeConfigJson(
    McpSettings settings, {
    String? mcpServerScriptPath,
  }) {
    final scriptPath = mcpServerScriptPath ?? defaultBridgeScriptPlaceholder;
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'mcpServers': {
        'countdown-todo': {
          'command': 'node',
          'args': [scriptPath],
          'env': {
            'COUNTDOWN_TODO_MCP_URL': settings.endpointUrl,
            'COUNTDOWN_TODO_MCP_TOKEN': settings.token,
          },
        },
      },
    });
  }

  static String buildAiSetupPrompt(
    McpSettings settings, {
    String? mcpServerScriptPath,
  }) {
    final permissionMode = settings.readOnly
        ? '只读模式（仅可查询，不可写入）'
        : settings.effectiveAllowDelete
        ? '可读写 + 允许删除'
        : '可读写（禁止删除）';
    final scopes = <String>[
      if (settings.allowTodosAndSchedules) '待办与日程',
      if (settings.allowHabits) '习惯',
      if (settings.allowFocusAndTimeLogs) '番茄钟与时间日志',
      if (settings.allowFinance) '记账财务',
      if (settings.allowScreenTime) '屏幕时间',
      if (settings.allowHealth) '运动健康（华为健康）',
      if (settings.allowTeamData) '团队数据',
      if (settings.allowMemory) 'AI 记忆',
    ];
    final scopeSummary = scopes.isEmpty
        ? '仅 mcp_status 与设备环境'
        : scopes.join('、');
    final httpConfig = buildHttpConfigJson(settings);
    final stdioConfig = buildStdioBridgeConfigJson(
      settings,
      mcpServerScriptPath: mcpServerScriptPath,
    );

    return '''请帮我把你（当前 AI 客户端/助手）自动接入到本地正在运行的 CountdownTodo 桌面端 MCP 服务。

当前服务信息：
- MCP Endpoint: ${settings.endpointUrl}
- 健康检查地址: ${settings.healthUrl}
- Bearer Token: ${settings.token}
- 权限模式: $permissionMode
- 已开放业务域: $scopeSummary

请按以下步骤自动完成接入：
1. 先检查服务是否在线：
   curl -sS -H "Authorization: Bearer ${settings.token}" ${settings.healthUrl}
   如果连接失败，请提醒我在 CountdownTodo「设置 → 互联与服务 → MCP 接入」开启本地 MCP 服务。
2. 将名为 `countdown-todo` 的 MCP 服务写入你当前客户端的**用户级（全局）MCP 配置文件**（例如 Claude Code、Cursor、VS Code、Codex、Claude Desktop 等，注意不要写入项目仓库目录）：
   - 若当前客户端支持 Streamable HTTP MCP，优先使用以下 HTTP 配置（无需 Node.js）：
```json
$httpConfig
```
   - 若当前客户端仅支持 stdio MCP，请定位本机 CountdownTodo 仓库里的 `mcp-server/src/index.js` 真实绝对路径（先确认已安装依赖），使用以下 Stdio 桥接配置：
```json
$stdioConfig
```
3. 配置完成后，请刷新或连接 `countdown-todo` MCP，调用 `mcp_status` 验证连接，并告诉我当前连接的账号名和可用工具列表。

安全提示：切勿把 Bearer Token 写入任何 Git 仓库文件或提交到远程。''';
  }

  static Map<String, String> buildAll(
    McpSettings settings, {
    String? mcpServerScriptPath,
  }) => {
    'prompt': buildAiSetupPrompt(
      settings,
      mcpServerScriptPath: mcpServerScriptPath,
    ),
    'http': buildHttpConfigJson(settings),
    'stdioBridge': buildStdioBridgeConfigJson(
      settings,
      mcpServerScriptPath: mcpServerScriptPath,
    ),
  };
}
