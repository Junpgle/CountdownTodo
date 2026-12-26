import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'package:webview_win_floating/webview_win_floating.dart';

import '../../../utils/app_dialogs.dart';
import '../../../utils/app_platform.dart';
import 'htc_capture_script.dart';
import 'htc_credentials.dart';
import 'htc_credentials_store.dart';
import 'huawei_autofill_dialog.dart';

const String defaultHuaweiTrainingCampUrl =
    'https://health.cloud.huawei.com/TrainingCamp#/dashboard';

/// 华为运动健康训练营 App 内登录页（支持 Android / iOS / macOS / Windows）。
/// 支持可选的本机钥匙串账号密码自动填充；登录验证仍由用户本人完成。
class HuaweiLoginScreen extends StatefulWidget {
  final String username;
  final String? initialUrl;
  final bool isEmbedded;

  const HuaweiLoginScreen({
    super.key,
    required this.username,
    this.initialUrl,
    this.isEmbedded = false,
  });

  @override
  State<HuaweiLoginScreen> createState() => _HuaweiLoginScreenState();
}

class _HuaweiLoginScreenState extends State<HuaweiLoginScreen> {
  WebViewController? _controller;
  HtcSavedAccount? _savedAccount;
  double _progress = 0;
  bool _captured = false;
  String _statusMessage =
      '请登录华为账号，进入训练营后打开仪表盘或运动记录，系统会自动获取访问凭证。';

  bool get _isSupported =>
      AppPlatform.isAndroid ||
      AppPlatform.isIOS ||
      AppPlatform.isMacOS ||
      AppPlatform.isWindows;

  @override
  void initState() {
    super.initState();
    _loadSavedAccount();
    if (_isSupported) {
      _initController();
    }
  }

  Future<void> _loadSavedAccount() async {
    final acc = await HtcCredentialsStore.loadSavedAccount(widget.username);
    if (!mounted) return;
    setState(() => _savedAccount = acc);
    if (acc != null && _controller != null && _progress >= 0.99) {
      await _applyAutofill(overwrite: false);
    }
  }

  Future<void> _applyAutofill({bool overwrite = false}) async {
    final acc = _savedAccount;
    final controller = _controller;
    if (acc == null || !acc.isValid || controller == null) return;
    try {
      final script = buildHtcAutofillScript(
        account: acc.account,
        password: acc.password,
        overwrite: overwrite,
        autoSubmit: true,
      );
      await controller.runJavaScript(script);
    } catch (_) {
      // 页面尚未就绪时静默忽略
    }
  }

  Future<void> _openAutofillSettings() async {
    final result = await showHuaweiAutofillDialog(
      context,
      username: widget.username,
    );
    if (!mounted || result == null) return;
    setState(() {
      _savedAccount = result.isValid ? result : null;
    });
    if (result.isValid) {
      await _applyAutofill(overwrite: true);
      if (mounted) {
        AppSnackBars.show(
          context,
          '已保存到本机钥匙串并尝试填充',
          type: AppSnackBarType.success,
        );
      }
    } else {
      AppSnackBars.show(context, '已清除保存的华为账号');
    }
  }

  void _initController() {
    final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
      );
    } else if (AppPlatform.isWindows) {
      params = const WindowsWebViewControllerCreationParams();
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params);
    final startUrl = (widget.initialUrl != null &&
            widget.initialUrl!.trim().isNotEmpty)
        ? widget.initialUrl!.trim()
        : defaultHuaweiTrainingCampUrl;

    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        htcCaptureChannelName,
        onMessageReceived: (message) => _handleCaptureMessage(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() => _progress = 0.05);
            controller.runJavaScript(htcCaptureScript).ignore();
          },
          onProgress: (p) {
            if (!mounted) return;
            setState(() => _progress = (p / 100.0).clamp(0.0, 1.0));
            controller.runJavaScript(htcCaptureScript).ignore();
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _progress = 1.0);
            controller.runJavaScript(htcCaptureScript).ignore();
            _applyAutofill(overwrite: false);
          },
        ),
      );

    final uri = Uri.tryParse(startUrl);
    if (uri != null) {
      controller.loadRequest(uri);
    }
    _controller = controller;
  }

  Future<void> _handleCaptureMessage(String raw) async {
    if (_captured) return;
    final creds = parseHtcCapturePayload(raw);
    if (creds == null) return;

    _captured = true;
    debugPrint('[HuaweiLoginScreen] HTC credentials captured: true');
    if (mounted) {
      setState(() => _statusMessage = '已获取访问凭证，正在安全保存…');
    }
    await HtcCredentialsStore.save(widget.username, creds);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final controller = _controller;

    if (!_isSupported || controller == null) {
      return Scaffold(
        appBar: widget.isEmbedded
            ? null
            : AppBar(title: const Text('连接华为运动健康')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.devices_outlined, size: 48, color: cs.primary),
                const SizedBox(height: 12),
                Text(
                  '当前平台不支持内嵌登录华为训练营',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '请在 Android、iOS、macOS 或 Windows 客户端中连接华为运动健康。',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('返回'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasSaved = _savedAccount != null && _savedAccount!.isValid;

    return Scaffold(
      appBar: widget.isEmbedded
          ? null
          : AppBar(
              title: const Text('连接华为运动健康'),
              actions: [
                if (hasSaved)
                  TextButton.icon(
                    onPressed: () => _applyAutofill(overwrite: true),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: const Text('填充账号'),
                  ),
                IconButton(
                  onPressed: _openAutofillSettings,
                  icon: Icon(
                    hasSaved
                        ? Icons.key_rounded
                        : Icons.key_off_outlined,
                  ),
                  tooltip: '自动填充账号设置',
                ),
                IconButton(
                  onPressed: () => controller.reload(),
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: '刷新页面',
                ),
              ],
              bottom: _progress < 0.99
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(2),
                      child: LinearProgressIndicator(
                        value: _progress,
                        minHeight: 2,
                      ),
                    )
                  : null,
            ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: cs.surfaceContainerLow,
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: cs.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _statusMessage,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                if (widget.isEmbedded) ...[
                  const SizedBox(width: 8),
                  if (hasSaved)
                    TextButton.icon(
                      onPressed: () => _applyAutofill(overwrite: true),
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('填充'),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _openAutofillSettings,
                    icon: Icon(
                      hasSaved ? Icons.key_rounded : Icons.key_off_outlined,
                      size: 18,
                    ),
                    tooltip: '自动填充账号设置',
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => controller.reload(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    tooltip: '刷新页面',
                  ),
                ],
              ],
            ),
          ),
          if (widget.isEmbedded && _progress < 0.99)
            LinearProgressIndicator(value: _progress, minHeight: 2),
          const Divider(height: 1),
          Expanded(child: WebViewWidget(controller: controller)),
        ],
      ),
    );
  }
}

/// 解析来自注入 JS 的凭证 JSON。仅提取允许的请求头字段，绝不打印值。
HtcCredentials? parseHtcCapturePayload(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final rawHeaders = decoded['headers'];
    if (rawHeaders is! Map) return null;

    final mapped = <String, String>{};
    for (final entry in rawHeaders.entries) {
      final k = entry.key?.toString().toLowerCase().trim() ?? '';
      final v = entry.value?.toString().trim() ?? '';
      if (v.isEmpty) continue;
      if (k == 'authorization') {
        mapped['Authorization'] = v;
      } else if (k == 'x-client-id') {
        mapped['x-client-id'] = v;
      } else if (k == 'x-version') {
        mapped['x-version'] = v;
      }
    }
    if (!mapped.containsKey('Authorization') ||
        !mapped.containsKey('x-client-id')) {
      return null;
    }

    final pageUrl = decoded['pageURL']?.toString().trim();
    return HtcCredentials(
      headers: mapped,
      pageUrl: (pageUrl != null && pageUrl.isNotEmpty) ? pageUrl : null,
      capturedAt: DateTime.now(),
    );
  } catch (_) {
    return null;
  }
}
