import 'dart:convert';
import 'dart:io';

import 'package:countdown_todo/services/mcp/mcp_config.dart';
import 'package:countdown_todo/services/mcp/mcp_protocol_handler.dart';
import 'package:countdown_todo/services/mcp/mcp_tool_registry.dart';
import 'package:countdown_todo/services/mcp_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late McpLocalHttpServer server;
  late int port;
  const token = 'local-test-token-123456';

  setUp(() async {
    const settings = McpSettings(
      enabled: true,
      port: 0,
      token: token,
      readOnly: true,
    );
    final registry = McpToolRegistry(
      resolveUsername: () async => 'alice',
      queryExecutor: (call, _) async => {'ok': true, 'tool': call.name},
      appVersion: '7.22.6',
    );
    final handler = McpProtocolHandler(
      registry: registry,
      settingsProvider: () => settings,
      serverVersion: '7.22.6',
    );
    server = McpLocalHttpServer(
      handler: handler,
      settingsProvider: () => settings,
    );
    port = await server.start(port: 0);
  });

  tearDown(() async {
    await server.stop();
  });

  test('拒绝未授权请求与非回环 Host（DNS Rebinding 防护）', () async {
    final client = HttpClient();
    try {
      final unauthReq = await client.get('127.0.0.1', port, '/health');
      final unauthRes = await unauthReq.close();
      expect(unauthRes.statusCode, HttpStatus.unauthorized);

      final badTokenReq = await client.post('127.0.0.1', port, '/mcp');
      badTokenReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer wrong');
      badTokenReq.write('{}');
      final badTokenRes = await badTokenReq.close();
      expect(badTokenRes.statusCode, HttpStatus.unauthorized);

      final evilHostReq = await client.get('127.0.0.1', port, '/health');
      evilHostReq.headers.set(HttpHeaders.hostHeader, 'evil.example.com:$port');
      evilHostReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final evilHostRes = await evilHostReq.close();
      expect(evilHostRes.statusCode, HttpStatus.forbidden);

      final evilOriginReq = await client.get('127.0.0.1', port, '/health');
      evilOriginReq.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $token',
      );
      evilOriginReq.headers.set('origin', 'https://evil.example.com');
      final evilOriginRes = await evilOriginReq.close();
      expect(evilOriginRes.statusCode, HttpStatus.forbidden);

      final localOriginReq = await client.get('127.0.0.1', port, '/health');
      localOriginReq.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $token',
      );
      localOriginReq.headers.set('origin', 'http://localhost:3000');
      final localOriginRes = await localOriginReq.close();
      expect(localOriginRes.statusCode, HttpStatus.ok);
    } finally {
      client.close(force: true);
    }
  });

  test('通过 /health 与 /mcp 完成端到端 JSON-RPC 调用', () async {
    final client = HttpClient();
    try {
      final healthReq = await client.get('127.0.0.1', port, '/health');
      healthReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final healthRes = await healthReq.close();
      expect(healthRes.statusCode, HttpStatus.ok);
      final healthBody = jsonDecode(
        await healthRes.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      expect(healthBody['ok'], isTrue);
      expect(healthBody['app'], 'countdown-todo');
      expect(healthBody['readOnly'], isTrue);

      final notifyReq = await client.post('127.0.0.1', port, '/mcp');
      notifyReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      notifyReq.write(
        jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
      );
      final notifyRes = await notifyReq.close();
      expect(notifyRes.statusCode, HttpStatus.accepted);

      final callReq = await client.post('127.0.0.1', port, '/mcp');
      callReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      callReq.write(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {'name': 'mcp_status', 'arguments': {}},
        }),
      );
      final callRes = await callReq.close();
      expect(callRes.statusCode, HttpStatus.ok);
      final callBody = jsonDecode(
        await callRes.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      expect(callBody['result']['isError'], isFalse);
      expect(callBody['result']['structuredContent']['username'], 'alice');
    } finally {
      client.close(force: true);
    }
  });
}
