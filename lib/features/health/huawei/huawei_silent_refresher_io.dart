import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../../utils/app_platform.dart';
import 'htc_capture_script.dart';
import 'htc_credentials.dart';
import 'huawei_login_screen_io.dart';

/// 尝试复用 WebView 持久化 Cookie 静默重新捕获华为训练营请求头。
///
/// - 仅在 Android / iOS / macOS 上启用（Windows `webview_win_floating` 为独立浮动窗口，跳过）。
/// - 超时 25s 或无有效 Cookie 时返回 null，不会提交任何账号密码。
Future<HtcCredentials?> silentlyRecaptureHuaweiCredentials(
  BuildContext context, {
  String? pageUrl,
  Duration timeout = const Duration(seconds: 25),
}) async {
  if (!context.mounted) return null;
  if (!(AppPlatform.isAndroid || AppPlatform.isIOS || AppPlatform.isMacOS)) {
    return null;
  }

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return null;

  final completer = Completer<HtcCredentials?>();
  final PlatformWebViewControllerCreationParams params =
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
            )
          : const PlatformWebViewControllerCreationParams();

  final controller = WebViewController.fromPlatformCreationParams(params);
  controller
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel(
      htcCaptureChannelName,
      onMessageReceived: (message) {
        if (completer.isCompleted) return;
        final creds = parseHtcCapturePayload(message.message);
        if (creds != null) {
          debugPrint('[HuaweiSilentRefresher] silent recapture ok: true');
          completer.complete(creds);
        }
      },
    )
    ..setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (_) =>
            controller.runJavaScript(htcCaptureScript).ignore(),
        onProgress: (_) => controller.runJavaScript(htcCaptureScript).ignore(),
        onPageFinished: (_) =>
            controller.runJavaScript(htcCaptureScript).ignore(),
      ),
    );

  final targetUrl = (pageUrl != null && pageUrl.trim().isNotEmpty)
      ? pageUrl.trim()
      : defaultHuaweiTrainingCampUrl;
  final uri = Uri.tryParse(targetUrl);
  if (uri == null) return null;

  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: 0,
      top: 0,
      width: 2,
      height: 2,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.01,
          child: WebViewWidget(controller: controller),
        ),
      ),
    ),
  );

  overlay.insert(entry);
  try {
    await controller.loadRequest(uri);
    return await completer.future.timeout(timeout, onTimeout: () => null);
  } catch (_) {
    return null;
  } finally {
    entry.remove();
  }
}
