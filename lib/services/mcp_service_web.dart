import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'mcp/mcp_config.dart';

/// Web stub for [McpService]. Local HTTP MCP server is desktop-only.
class McpService {
  McpService._();

  static final McpService instance = McpService._();

  static bool get isSupportedPlatform => false;

  final ValueNotifier<McpSettings> settingsNotifier =
      ValueNotifier<McpSettings>(const McpSettings());
  final ValueNotifier<McpRuntimeStatus> statusNotifier =
      ValueNotifier<McpRuntimeStatus>(
        const McpRuntimeStatus(isSupportedPlatform: false),
      );

  McpSettings get settings => settingsNotifier.value;
  McpRuntimeStatus get status => statusNotifier.value;

  Future<void> initFromPreferences() async {}

  Future<void> updateSettings(McpSettings nextSettings) async {
    await McpSettingsStorage.save(nextSettings);
    settingsNotifier.value = nextSettings;
  }

  Future<String> regenerateToken() async {
    final token = await McpSettingsStorage.regenerateToken();
    settingsNotifier.value = settingsNotifier.value.copyWith(token: token);
    return token;
  }

  Future<void> start() async {}

  Future<void> stop() async {}

  Map<String, String> buildClientConfigs({String? mcpServerScriptPath}) {
    final encoder = const JsonEncoder.withIndent('  ');
    return {
      'http': encoder.convert(const <String, dynamic>{}),
      'stdioBridge': encoder.convert(const <String, dynamic>{}),
    };
  }
}
