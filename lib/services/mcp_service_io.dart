import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/app_platform.dart';
import 'mcp/mcp_config.dart';
import 'mcp/mcp_protocol_handler.dart';
import 'mcp/mcp_tool_registry.dart';

/// Testable localhost-only Streamable HTTP server for MCP.
class McpLocalHttpServer {
  McpLocalHttpServer({required this.handler, required this.settingsProvider});

  static const int maxBodyBytes = 1024 * 1024; // 1 MiB

  final McpProtocolHandler handler;
  final McpSettings Function() settingsProvider;

  HttpServer? _server;

  bool get isRunning => _server != null;
  int? get boundPort => _server?.port;

  Future<int> start({required int port}) async {
    await stop();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server = server;
    unawaited(_serveLoop(server));
    return server.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }

  Future<void> _serveLoop(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handleRequest(request));
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (!_isLoopbackHost(request.headers.value(HttpHeaders.hostHeader))) {
        await _writeJson(request.response, HttpStatus.forbidden, const {
          'ok': false,
          'error': 'Forbidden host',
        });
        return;
      }
      if (!_isAllowedOrigin(request.headers.value('origin'))) {
        await _writeJson(request.response, HttpStatus.forbidden, const {
          'ok': false,
          'error': 'Forbidden origin',
        });
        return;
      }

      final settings = settingsProvider();
      if (!_isAuthorized(
        request.headers.value(HttpHeaders.authorizationHeader),
        settings.token,
      )) {
        await _writeJson(request.response, HttpStatus.unauthorized, const {
          'ok': false,
          'error': 'Unauthorized',
        });
        return;
      }

      final path = request.uri.path;
      if (request.method == 'GET' && path == '/health') {
        final tools = handler.registry.listTools(settings);
        await _writeJson(request.response, HttpStatus.ok, {
          'ok': true,
          'running': true,
          'app': 'countdown-todo',
          'readOnly': settings.readOnly,
          'allowDelete': settings.effectiveAllowDelete,
          'toolCount': tools.length,
          'port': boundPort ?? settings.port,
        });
        return;
      }

      if (request.method == 'POST' && path == '/mcp') {
        final body = await _readBodyWithLimit(request);
        if (body == null) {
          await _writeJson(
            request.response,
            HttpStatus.requestEntityTooLarge,
            const {'ok': false, 'error': 'Request body too large'},
          );
          return;
        }
        final result = await handler.handleRawJson(body);
        if (result == null) {
          request.response.statusCode = HttpStatus.accepted;
          await request.response.close();
          return;
        }
        await _writeJson(request.response, HttpStatus.ok, result);
        return;
      }

      if (path == '/mcp' || path == '/health') {
        await _writeJson(request.response, HttpStatus.methodNotAllowed, const {
          'ok': false,
          'error': 'Method not allowed',
        });
        return;
      }

      await _writeJson(request.response, HttpStatus.notFound, const {
        'ok': false,
        'error': 'Not found',
      });
    } catch (error) {
      try {
        await _writeJson(request.response, HttpStatus.internalServerError, {
          'ok': false,
          'error': error.toString(),
        });
      } catch (_) {
        // Response already closed.
      }
    }
  }

  static Future<String?> _readBodyWithLimit(HttpRequest request) async {
    final chunks = <int>[];
    await for (final chunk in request) {
      if (chunks.length + chunk.length > maxBodyBytes) {
        return null;
      }
      chunks.addAll(chunk);
    }
    return utf8.decode(chunks);
  }

  static Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Object body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.headers.set('Cache-Control', 'no-store');
    response.write(jsonEncode(body));
    await response.close();
  }

  static bool _isLoopbackHost(String? rawHost) {
    if (rawHost == null || rawHost.trim().isEmpty) return true;
    final host = rawHost.trim().toLowerCase();
    if (host.startsWith('[::1]')) {
      final rest = host.substring(5);
      return rest.isEmpty || rest.startsWith(':');
    }
    final colonIndex = host.indexOf(':');
    final name = colonIndex == -1 ? host : host.substring(0, colonIndex);
    return name == '127.0.0.1' || name == 'localhost';
  }

  static bool _isAllowedOrigin(String? rawOrigin) {
    if (rawOrigin == null || rawOrigin.trim().isEmpty) return true;
    final uri = Uri.tryParse(rawOrigin.trim());
    if (uri == null) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == '127.0.0.1' || host == 'localhost' || host == '::1';
  }

  static bool _isAuthorized(String? header, String expectedToken) {
    if (expectedToken.isEmpty || header == null) return false;
    final trimmed = header.trim();
    if (!trimmed.toLowerCase().startsWith('bearer ')) return false;
    final provided = trimmed.substring(7).trim();
    return _constantTimeEquals(provided, expectedToken);
  }

  static bool _constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length) return false;
    var diff = 0;
    for (var i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }
}

/// Singleton lifecycle manager for the desktop app-embedded MCP server.
class McpService {
  McpService._();

  static final McpService instance = McpService._();

  static bool get isSupportedPlatform =>
      AppPlatform.isMacOS || AppPlatform.isWindows || AppPlatform.isLinux;

  final ValueNotifier<McpSettings> settingsNotifier =
      ValueNotifier<McpSettings>(const McpSettings());
  final ValueNotifier<McpRuntimeStatus> statusNotifier =
      ValueNotifier<McpRuntimeStatus>(
        McpRuntimeStatus(isSupportedPlatform: isSupportedPlatform),
      );

  McpLocalHttpServer? _httpServer;
  McpToolRegistry? _registry;
  bool _initialized = false;
  Future<void>? _lifecycleLock;

  McpSettings get settings => settingsNotifier.value;
  McpRuntimeStatus get status => statusNotifier.value;

  Future<void> initFromPreferences() {
    return _enqueue(() async {
      final loaded = await McpSettingsStorage.load();
      settingsNotifier.value = loaded;
      await _ensureRegistry();
      _initialized = true;
      if (!isSupportedPlatform) {
        statusNotifier.value = McpRuntimeStatus(
          isSupportedPlatform: false,
          port: loaded.port,
          activeToolCount: _toolCount(loaded),
        );
        return;
      }
      if (loaded.enabled) {
        if (_httpServer?.isRunning == true &&
            _httpServer?.boundPort == loaded.port) {
          statusNotifier.value = statusNotifier.value.copyWith(
            isRunning: true,
            port: _httpServer!.boundPort!,
            activeToolCount: _toolCount(loaded),
            clearError: true,
          );
        } else {
          await _startUnlocked(loaded);
        }
      } else {
        await _stopUnlocked(loaded);
      }
    });
  }

  Future<void> updateSettings(McpSettings nextSettings) {
    return _enqueue(() async {
      final current = settingsNotifier.value;
      final normalized = nextSettings.token.trim().isEmpty
          ? nextSettings.copyWith(token: current.token)
          : nextSettings;
      await McpSettingsStorage.save(normalized);
      settingsNotifier.value = normalized;
      await _ensureRegistry();

      if (!isSupportedPlatform) {
        statusNotifier.value = McpRuntimeStatus(
          isSupportedPlatform: false,
          port: normalized.port,
          activeToolCount: _toolCount(normalized),
        );
        return;
      }

      if (!normalized.enabled) {
        await _stopUnlocked(normalized);
        return;
      }

      final needsRestart =
          _httpServer?.isRunning != true || current.port != normalized.port;
      if (needsRestart) {
        await _startUnlocked(normalized);
      } else {
        statusNotifier.value = statusNotifier.value.copyWith(
          isRunning: true,
          port: _httpServer?.boundPort ?? normalized.port,
          activeToolCount: _toolCount(normalized),
          clearError: true,
        );
      }
    });
  }

  Future<String> regenerateToken() async {
    late String nextToken;
    await _enqueue(() async {
      nextToken = await McpSettingsStorage.regenerateToken();
      final nextSettings = settingsNotifier.value.copyWith(token: nextToken);
      await McpSettingsStorage.save(nextSettings);
      settingsNotifier.value = nextSettings;
      if (_httpServer?.isRunning == true) {
        statusNotifier.value = statusNotifier.value.copyWith(
          activeToolCount: _toolCount(nextSettings),
          clearError: true,
        );
      }
    });
    return nextToken;
  }

  Future<void> start() {
    return _enqueue(() async {
      if (!_initialized) {
        final loaded = await McpSettingsStorage.load();
        settingsNotifier.value = loaded;
        await _ensureRegistry();
        _initialized = true;
      }
      final updated = settingsNotifier.value.copyWith(enabled: true);
      await McpSettingsStorage.save(updated);
      settingsNotifier.value = updated;
      await _startUnlocked(updated);
    });
  }

  Future<void> stop() {
    return _enqueue(() async {
      final updated = settingsNotifier.value.copyWith(enabled: false);
      await McpSettingsStorage.save(updated);
      settingsNotifier.value = updated;
      await _stopUnlocked(updated);
    });
  }

  /// Generates ready-to-paste client configuration snippets.
  Map<String, String> buildClientConfigs({String? mcpServerScriptPath}) {
    final s = settings;
    final scriptPath =
        mcpServerScriptPath ??
        '/absolute/path/to/CountdownTodo/mcp-server/src/index.js';
    final encoder = const JsonEncoder.withIndent('  ');

    final httpJson = encoder.convert({
      'mcpServers': {
        'countdown-todo': {
          'type': 'http',
          'url': s.endpointUrl,
          'headers': {'Authorization': 'Bearer ${s.token}'},
        },
      },
    });

    final stdioBridgeJson = encoder.convert({
      'mcpServers': {
        'countdown-todo': {
          'command': 'node',
          'args': [scriptPath],
          'env': {
            'COUNTDOWN_TODO_MCP_URL': s.endpointUrl,
            'COUNTDOWN_TODO_MCP_TOKEN': s.token,
          },
        },
      },
    });

    return {'http': httpJson, 'stdioBridge': stdioBridgeJson};
  }

  Future<void> _ensureRegistry() async {
    if (_registry != null) return;
    var version = '1.0.0';
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        version = info.version.trim();
      }
    } catch (_) {
      // Ignore in test environments without package info channel.
    }
    _registry = McpToolRegistry(appVersion: version);
  }

  int _toolCount(McpSettings s) => _registry?.listTools(s).length ?? 0;

  Future<void> _startUnlocked(McpSettings current) async {
    if (!isSupportedPlatform) return;
    await _ensureRegistry();
    _httpServer ??= McpLocalHttpServer(
      handler: McpProtocolHandler(
        registry: _registry!,
        settingsProvider: () => settingsNotifier.value,
        serverVersion: _registry!.appVersion,
      ),
      settingsProvider: () => settingsNotifier.value,
    );
    try {
      final boundPort = await _httpServer!.start(port: current.port);
      statusNotifier.value = McpRuntimeStatus(
        isSupportedPlatform: true,
        isRunning: true,
        port: boundPort,
        activeToolCount: _toolCount(current),
      );
    } catch (error) {
      statusNotifier.value = McpRuntimeStatus(
        isSupportedPlatform: true,
        isRunning: false,
        port: current.port,
        activeToolCount: _toolCount(current),
        lastError: '端口 ${current.port} 启动失败：$error',
      );
    }
  }

  Future<void> _stopUnlocked(McpSettings current) async {
    await _httpServer?.stop();
    statusNotifier.value = McpRuntimeStatus(
      isSupportedPlatform: isSupportedPlatform,
      isRunning: false,
      port: current.port,
      activeToolCount: _toolCount(current),
    );
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final previous = _lifecycleLock ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) => action());
    _lifecycleLock = next;
    return next;
  }
}
