import 'package:flutter/material.dart';

import '../../../utils/app_dialogs.dart';
import 'htc_credentials_store.dart';

/// 弹出华为账号密码自动填充设置对话框（仅保存到本机 Keychain/Keystore）。
Future<HtcSavedAccount?> showHuaweiAutofillDialog(
  BuildContext context, {
  required String username,
}) async {
  final existing = await HtcCredentialsStore.loadSavedAccount(username);
  if (!context.mounted) return null;

  final accountCtrl = TextEditingController(text: existing?.account ?? '');
  final passwordCtrl = TextEditingController(text: existing?.password ?? '');
  var obscure = true;
  var isSubmitting = false;
  String? errorText;

  return showAppDialog<HtcSavedAccount?>(
    context: context,
    builder: (ctx) => AppDialogDisposer(
      disposables: [accountCtrl, passwordCtrl],
      child: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: const Text('自动填充账号设置'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '仅加密保存于本机系统钥匙串/Keystore，仅在华为登录页用于自动填充，不会上传服务器或自动绕过验证。',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: accountCtrl,
                    decoration: const InputDecoration(
                      labelText: '华为账号（手机号 / 邮箱）',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: '密码',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    autofillHints: const [AutofillHints.password],
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: cs.error),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setDialogState(() => isSubmitting = true);
                          try {
                            await HtcCredentialsStore.clearSavedAccount(
                              username,
                            );
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop(
                                const HtcSavedAccount(
                                  account: '',
                                  password: '',
                                ),
                              );
                            }
                          } finally {
                            if (ctx.mounted) {
                              setDialogState(() => isSubmitting = false);
                            }
                          }
                        },
                  style: TextButton.styleFrom(foregroundColor: cs.error),
                  child: const Text('清除'),
                ),
              TextButton(
                onPressed: isSubmitting
                    ? null
                    : () => Navigator.of(ctx).pop(null),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final acc = accountCtrl.text.trim();
                        final pwd = passwordCtrl.text;
                        if (acc.isEmpty || pwd.isEmpty) {
                          setDialogState(() => errorText = '请输入账号和密码');
                          return;
                        }
                        final saved = HtcSavedAccount(
                          account: acc,
                          password: pwd,
                        );
                        setDialogState(() => isSubmitting = true);
                        try {
                          await HtcCredentialsStore.saveSavedAccount(
                            username,
                            saved,
                          );
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop(saved);
                          }
                        } finally {
                          if (ctx.mounted) {
                            setDialogState(() => isSubmitting = false);
                          }
                        }
                      },
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    ),
  );
}
