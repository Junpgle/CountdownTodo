import 'package:flutter/material.dart';

import 'htc_credentials.dart';

const String defaultHuaweiTrainingCampUrl =
    'https://health.cloud.huawei.com/TrainingCamp#/dashboard';

/// Web 端占位实现（浏览器受限于跨域策略，不支持内嵌登录华为页面）。
class HuaweiLoginScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: isEmbedded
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
                '请在桌面或手机 App 中连接华为运动健康',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Web 版受浏览器跨域限制无法直接读取华为训练营接口，请使用 Android、iOS、macOS 或 Windows 客户端。',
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
}

HtcCredentials? parseHtcCapturePayload(String raw) => null;
