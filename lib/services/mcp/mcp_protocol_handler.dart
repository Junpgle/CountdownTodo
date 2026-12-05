import 'dart:convert';

import 'mcp_config.dart';
import 'mcp_tool_registry.dart';

/// Pure-Dart JSON-RPC 2.0 handler for the MCP Streamable HTTP endpoint.
class McpProtocolHandler {
  McpProtocolHandler({
    required this.registry,
    required this.settingsProvider,
    this.serverName = 'countdown-todo',
    this.serverVersion = '1.0.0',
  });

  static const String defaultProtocolVersion = '2025-03-26';

  final McpToolRegistry registry;
  final McpSettings Function() settingsProvider;
  final String serverName;
  final String serverVersion;

  /// Handles one raw JSON-RPC request body.
  ///
  /// Returns `null` for notifications (which the HTTP layer turns into 202
  /// Accepted with an empty body), or a JSON-serializable Map/List response.
  Future<Object?> handleRawJson(String rawBody) async {
    Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (_) {
      return _error(null, -32700, 'Parse error: invalid JSON');
    }

    if (decoded is List) {
      if (decoded.isEmpty) {
        return _error(null, -32600, 'Invalid Request: empty batch');
      }
      final responses = <Map<String, dynamic>>[];
      for (final item in decoded) {
        final response = await _handleMessage(item);
        if (response != null) responses.add(response);
      }
      return responses.isEmpty ? null : responses;
    }

    return _handleMessage(decoded);
  }

  Future<Map<String, dynamic>?> _handleMessage(Object? message) async {
    if (message is! Map) {
      return _error(null, -32600, 'Invalid Request: expected JSON object');
    }
    final payload = Map<String, dynamic>.from(message);
    final hasId = payload.containsKey('id');
    final id = payload['id'];
    if (payload['jsonrpc'] != '2.0' ||
        payload['method'] is! String ||
        (payload['method'] as String).trim().isEmpty) {
      return _error(id, -32600, 'Invalid Request');
    }

    final method = (payload['method'] as String).trim();
    final rawParams = payload['params'];
    if (rawParams != null && rawParams is! Map) {
      return hasId
          ? _error(id, -32602, 'Invalid params: expected object')
          : null;
    }
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};

    // Notifications (no id) do not receive a JSON-RPC response object.
    if (!hasId) {
      if (method == 'notifications/initialized' ||
          method == 'notifications/cancelled') {
        return null;
      }
      return null;
    }

    final settings = settingsProvider();
    switch (method) {
      case 'initialize':
        final requestedVersion = params['protocolVersion']?.toString().trim();
        final protocolVersion =
            requestedVersion != null && requestedVersion.isNotEmpty
            ? requestedVersion
            : defaultProtocolVersion;
        return _result(id, {
          'protocolVersion': protocolVersion,
          'capabilities': {
            'tools': {'listChanged': false},
          },
          'serverInfo': {'name': serverName, 'version': serverVersion},
          'instructions': 'CountdownTodo 桌面端本地 MCP 服务（复用应用内 AI 工具与写入管线）。写操作会直接保存并加入应用同步队列，同时记录 AI (MCP) 审计日志。',
        });

      case 'ping':
        return _result(id, const <String, dynamic>{});

      case 'tools/list':
        return _result(id, {'tools': registry.listTools(settings)});

      case 'tools/call':
        final toolName = params['name']?.toString().trim();
        if (toolName == null || toolName.isEmpty) {
          return _error(id, -32602, 'Invalid params: missing tool name');
        }
        final rawArguments = params['arguments'];
        if (rawArguments != null && rawArguments is! Map) {
          return _error(id, -32602, 'Invalid params: arguments must be object');
        }
        final arguments = rawArguments is Map
            ? Map<String, dynamic>.from(rawArguments)
            : const <String, dynamic>{};
        final outcome = await registry.callTool(toolName, arguments, settings);
        return _result(id, outcome);

      default:
        return _error(id, -32601, 'Method not found: $method');
    }
  }

  static Map<String, dynamic> _result(
    Object? id,
    Map<String, dynamic> result,
  ) => {'jsonrpc': '2.0', 'id': id, 'result': result};

  static Map<String, dynamic> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };
}
