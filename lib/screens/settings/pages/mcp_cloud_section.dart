part of 'mcp_introduction_page.dart';

extension _McpCloudSection on _McpIntroductionPageState {
  static const Map<String, String> _scopeLabels = {
    'todosAndSchedules': '待办与日程',
    'habits': '习惯目标',
    'focusAndTimeLogs': '番茄钟与时间日志',
    'finance': '记账财务（敏感）',
    'screenTime': '屏幕时间（敏感）',
    'teamData': '团队数据（敏感）',
    'health': '运动健康（WearBar）',
  };

  Widget _buildCloudMcpBody(BuildContext context, {required bool isDesktop}) {
    final colorScheme = Theme.of(context).colorScheme;
    final signedIn = CloudMcpService.isSignedIn;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCloudHeroCard(context, signedIn: signedIn, isDesktop: isDesktop),
        const SizedBox(height: 16),
        if (!signedIn)
          AppSettingsSection(
            title: '账号未登录',
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  '云端 MCP 需要绑定当前在线账号以签发和吊销个人 Token。请先登录后再创建云端 MCP Token。',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          )
        else
          FutureBuilder<CloudMcpOverview>(
            future: _cloudOverviewFuture,
            builder: (context, snapshot) {
              final isWaiting =
                  snapshot.connectionState == ConnectionState.waiting;
              final hasError = snapshot.hasError;
              final overview =
                  snapshot.data ??
                  const CloudMcpOverview(tokens: <CloudMcpToken>[]);
              final tokens = overview.tokens;
              final quota = overview.quota;
              final recentLogs = overview.recentLogs;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSettingsSection(
                    title: '云端 MCP Token 管理',
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: '刷新列表',
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                          onPressed: _refreshCloudTokens,
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              unawaited(_showCreateCloudTokenDialog()),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('新建 Token'),
                        ),
                      ],
                    ),
                    children: [
                      if (isWaiting)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (hasError)
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '加载失败：${snapshot.error.toString().replaceFirst('Bad state: ', '')}',
                                style: TextStyle(
                                  color: colorScheme.error,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: _refreshCloudTokens,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('重试'),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        if (quota != null) ...[
                          _buildCloudQuotaBanner(context, quota),
                          const AppSettingsDivider(),
                        ],
                        if (tokens.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              '还没有云端 MCP Token。点击右上角「新建 Token」，创建后可直接一键复制给 AI 的接入提示词。',
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onSurfaceVariant,
                                height: 1.5,
                              ),
                            ),
                          )
                        else ...[
                          for (var i = 0; i < tokens.length; i++) ...[
                            if (i > 0) const AppSettingsDivider(),
                            _buildCloudTokenTile(context, tokens[i]),
                          ],
                        ],
                      ],
                    ],
                  ),
                  if (!hasError) ...[
                    const SizedBox(height: 8),
                    _buildCloudRecentLogsSection(
                      context,
                      isWaiting: isWaiting,
                      logs: recentLogs,
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildCloudQuotaBanner(BuildContext context, CloudMcpQuota quota) {
    final colorScheme = Theme.of(context).colorScheme;
    final exhausted = quota.isExhausted;
    final accentColor = exhausted ? colorScheme.error : colorScheme.primary;
    final tierLabel = switch (quota.tier.toLowerCase()) {
      'promax' => 'ProMax',
      'pro' => 'Pro',
      'admin' => 'Admin',
      _ => 'Free',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '当前等级：$tierLabel',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                quota.isBanned
                    ? '今日已临时受限'
                    : '今日调用 ${quota.used} / ${quota.limit} 次',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: AppAnimatedBar(
              value: quota.progress,
              builder: (animatedValue) => LinearProgressIndicator(
                value: animatedValue,
                minHeight: 6,
                backgroundColor: colorScheme.surfaceContainerHighest,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '分档额度（每日 0 点重置）：Free 100 次 · Pro 500 次 · ProMax 2000 次',
            style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildCloudHeroCard(
    BuildContext context, {
    required bool signedIn,
    required bool isDesktop,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.surface.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.cloud_done_outlined,
                  color: colorScheme.secondary,
                  size: 28,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: signedIn
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  signedIn ? '24h 云端在线' : '需先登录',
                  style: TextStyle(
                    color: signedIn
                        ? colorScheme.onPrimary
                        : colorScheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'CountdownTodo 云端 MCP 服务',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '无需保持桌面端开机，兼容任何支持远程 HTTP MCP 的手机/网页/云端 AI 客户端。访问已同步到云端的待办、分类、日程、规划块、时间日志、番茄钟、习惯、记账、课程、屏幕时间与运动健康。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSecondaryContainer,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoPill(
                icon: Icons.public_rounded,
                label: CloudMcpService.endpointUrl,
              ),
              if (!isDesktop)
                const _InfoPill(
                  icon: Icons.info_outline_rounded,
                  label: '本地回环 MCP 仅桌面端可用',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCloudTokenTile(BuildContext context, CloudMcpToken token) {
    final colorScheme = Theme.of(context).colorScheme;
    final modeText = token.readOnly
        ? '只读'
        : token.effectiveAllowDelete
        ? '可读写 + 允许删除'
        : '可读写（禁删除）';
    final enabledScopes = _scopeLabels.entries
        .where((e) => token.scopes[e.key] == true)
        .map((e) => e.value.replaceAll('（敏感）', ''))
        .join('、');
    final lastUsed = token.lastUsedAt == null
        ? '未使用'
        : '最近使用 ${AppTimeFormats.compactDateTime(DateTime.fromMillisecondsSinceEpoch(token.lastUsedAt!))}';
    final expiryText = token.expiresAt == null
        ? '永不过期'
        : token.expiresAt! < DateTime.now().millisecondsSinceEpoch
        ? '已过期 (${AppTimeFormats.date(DateTime.fromMillisecondsSinceEpoch(token.expiresAt!))})'
        : '有效期至 ${AppTimeFormats.date(DateTime.fromMillisecondsSinceEpoch(token.expiresAt!))}';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Icon(
        token.readOnly ? Icons.lock_outline_rounded : Icons.vpn_key_outlined,
        color: token.readOnly ? colorScheme.primary : colorScheme.secondary,
      ),
      title: Text('${token.name}  (${token.tokenPrefix}…)'),
      subtitle: Text(
        '$modeText · $lastUsed · $expiryText\n权限域：${enabledScopes.isEmpty ? '仅状态' : enabledScopes}',
        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
      ),
      isThreeLine: true,
      trailing: Wrap(
        spacing: 2,
        children: [
          IconButton(
            tooltip: '编辑权限',
            icon: const Icon(Icons.tune_rounded, size: 20),
            onPressed: () => unawaited(_showEditCloudTokenDialog(token)),
          ),
          IconButton(
            tooltip: '吊销 Token',
            icon: Icon(
              Icons.delete_outline_rounded,
              color: colorScheme.error,
              size: 20,
            ),
            onPressed: () => unawaited(_confirmRevokeCloudToken(token)),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateCloudTokenDialog() async {
    final nameController = TextEditingController(text: '我的云端 AI 助手');
    var readOnly = true;
    var allowDelete = false;
    int? expiresInDays = 90;
    const expiryOptions = <(String, int?)>[
      ('7 天', 7),
      ('30 天', 30),
      ('90 天', 90),
      ('永不过期', null),
    ];
    final scopes = <String, bool>{
      'todosAndSchedules': true,
      'habits': true,
      'focusAndTimeLogs': true,
      'finance': false,
      'screenTime': false,
      'teamData': false,
      'health': true,
    };

    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('新建云端 MCP Token'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Token 备注名',
                    hintText: '例如：Claude Web / 手机快捷助手',
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('只读模式（推荐）'),
                  subtitle: const Text('仅查询，不可新建、修改或删除'),
                  value: readOnly,
                  onChanged: (v) => setDialogState(() {
                    readOnly = v;
                    if (v) allowDelete = false;
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('允许删除'),
                  subtitle: const Text('需关闭只读模式后才可启用'),
                  value: !readOnly && allowDelete,
                  onChanged: readOnly
                      ? null
                      : (v) => setDialogState(() => allowDelete = v),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Token 有效期',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final option in expiryOptions)
                      ChoiceChip(
                        label: Text(option.$1),
                        selected: expiresInDays == option.$2,
                        onSelected: (_) =>
                            setDialogState(() => expiresInDays = option.$2),
                      ),
                  ],
                ),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '开放业务域',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                for (final entry in _scopeLabels.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(entry.value),
                    value: scopes[entry.key] ?? false,
                    onChanged: (v) =>
                        setDialogState(() => scopes[entry.key] = v ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('生成 Token'),
            ),
          ],
        ),
      ),
    );
    final tokenName = nameController.text.trim().isEmpty
        ? '云端 AI 助手'
        : nameController.text.trim();
    nameController.dispose();
    if (confirmed != true || !mounted) return;

    try {
      final created = await CloudMcpService.createToken(
        name: tokenName,
        readOnly: readOnly,
        allowDelete: !readOnly && allowDelete,
        scopes: scopes,
        expiresInDays: expiresInDays,
      );
      if (!mounted) return;
      _refreshCloudTokens();
      await _showCreatedCloudCredentialsDialog(created);
    } catch (error) {
      if (mounted) {
        AppSnackBars.error(
          context,
          error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    }
  }

  Future<void> _showCreatedCloudCredentialsDialog(
    CloudMcpCreateResult created,
  ) async {
    final prompt = CloudMcpService.buildAiSetupPrompt(
      token: created.token,
      record: created.record,
    );
    final httpConfig = CloudMcpService.buildHttpConfigJson(created.token);

    await showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('云端 Token 已生成（仅展示一次）'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '为保证安全，服务端只保存哈希，关闭此窗口后将无法再次查看完整 Token。推荐直接复制下方「给 AI 的接入提示词」发给你的 AI 助手。',
                  style: TextStyle(fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.errorContainer
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '安全提醒：接入提示词中包含完整明文 Token，发送后会留存在对应 AI 的对话记录中。建议仅粘贴给可信客户端、按需控制有效期，不再使用时在本页面及时吊销。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: Theme.of(ctx).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    created.token,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => unawaited(
                    _copyText(prompt, '已复制云端 MCP 接入提示词，直接发给 AI 即可'),
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: const Text('一键复制给 AI 的接入提示词（推荐）'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () =>
                      unawaited(_copyText(httpConfig, '已复制云端 HTTP MCP 配置')),
                  icon: const Icon(Icons.http_rounded, size: 18),
                  label: const Text('复制 HTTP 配置 JSON'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () =>
                      unawaited(_copyText(created.token, '已复制云端 Bearer Token')),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('仅复制 Bearer Token'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('我已保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditCloudTokenDialog(CloudMcpToken token) async {
    var readOnly = token.readOnly;
    var allowDelete = token.effectiveAllowDelete;
    final scopes = Map<String, bool>.from(token.scopes);

    final saved = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('编辑权限 · ${token.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('只读模式（推荐）'),
                  value: readOnly,
                  onChanged: (v) => setDialogState(() {
                    readOnly = v;
                    if (v) allowDelete = false;
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('允许删除'),
                  value: !readOnly && allowDelete,
                  onChanged: readOnly
                      ? null
                      : (v) => setDialogState(() => allowDelete = v),
                ),
                const Divider(),
                for (final entry in _scopeLabels.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(entry.value),
                    value: scopes[entry.key] ?? false,
                    onChanged: (v) =>
                        setDialogState(() => scopes[entry.key] = v ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;

    try {
      await CloudMcpService.updateToken(
        token.uuid,
        readOnly: readOnly,
        allowDelete: !readOnly && allowDelete,
        scopes: scopes,
      );
      if (mounted) {
        _refreshCloudTokens();
        AppSnackBars.success(context, '已更新云端 Token 权限');
      }
    } catch (error) {
      if (mounted) {
        AppSnackBars.error(
          context,
          error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    }
  }

  Future<void> _confirmRevokeCloudToken(CloudMcpToken token) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '吊销云端 MCP Token？',
      message:
          '吊销「${token.name} (${token.tokenPrefix}…)」后，使用该 Token 的云端 AI 客户端将立即无法访问你的数据。',
      cancelLabel: '取消',
      confirmLabel: '确认吊销',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await CloudMcpService.revokeToken(token.uuid);
      if (mounted) {
        _refreshCloudTokens();
        AppSnackBars.success(context, '已吊销云端 Token');
      }
    } catch (error) {
      if (mounted) {
        AppSnackBars.error(
          context,
          error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    }
  }

  Widget _buildCloudRecentLogsSection(
    BuildContext context, {
    required bool isWaiting,
    required List<CloudMcpActivityLog> logs,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppSettingsSection(
      title: '最近云端 MCP 操作记录',
      trailing: IconButton(
        tooltip: '刷新记录',
        icon: const Icon(Icons.refresh_rounded, size: 20),
        onPressed: _refreshCloudTokens,
      ),
      children: [
        if (isWaiting)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (logs.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              '暂无云端 MCP 操作记录。外部 AI 通过云端 MCP 读取或操作数据后，这里会自动保留最近 15 条记录。',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '仅保留最近 15 次工具调用记录（含读取与写入），点击可查看详情',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const AppSettingsDivider(),
          for (var i = 0; i < logs.length; i++) ...[
            if (i > 0) const AppSettingsDivider(),
            _buildCloudActivityLogTile(context, logs[i]),
          ],
        ],
      ],
    );
  }

  (IconData, Color, String) _cloudLogVisualMeta(
    ColorScheme colorScheme,
    CloudMcpActivityLog log,
  ) {
    if (log.status == 'error') {
      return (Icons.error_outline_rounded, colorScheme.error, '失败');
    }
    return switch (log.actionType) {
      'read' => (Icons.visibility_outlined, colorScheme.primary, '读取'),
      'write' => (Icons.edit_outlined, colorScheme.secondary, '写入'),
      'delete' => (Icons.delete_outline_rounded, colorScheme.error, '删除'),
      'preview' => (Icons.fact_check_outlined, colorScheme.tertiary, '待确认'),
      'status' => (Icons.monitor_heart_outlined, colorScheme.outline, '状态'),
      _ => (Icons.code_rounded, colorScheme.secondary, '操作'),
    };
  }

  Widget _buildCloudActivityLogTile(
    BuildContext context,
    CloudMcpActivityLog log,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final (icon, iconColor, actionLabel) = _cloudLogVisualMeta(
      colorScheme,
      log,
    );
    final timeText = log.createdAt > 0
        ? AppTimeFormats.compactDateTime(
            DateTime.fromMillisecondsSinceEpoch(log.createdAt),
          )
        : '';
    final subtitleParts = <String>[
      actionLabel,
      if (log.resultSummary != null && log.resultSummary!.isNotEmpty)
        log.resultSummary!,
      log.tokenName,
      if (timeText.isNotEmpty) timeText,
    ];

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Icon(icon, color: iconColor, size: 22),
      title: Text(
        log.summary,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          subtitleParts.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: colorScheme.onSurfaceVariant,
      ),
      onTap: () => unawaited(_showCloudActivityLogDetailDialog(log)),
    );
  }

  Future<void> _showCloudActivityLogDetailDialog(
    CloudMcpActivityLog log,
  ) async {
    final colorScheme = Theme.of(context).colorScheme;
    final (_, statusColor, actionLabel) = _cloudLogVisualMeta(colorScheme, log);
    final timeText = log.createdAt > 0
        ? AppTimeFormats.fullDateTime(
            DateTime.fromMillisecondsSinceEpoch(log.createdAt),
          )
        : '未知';
    final statusText = switch (log.status) {
      'error' => '执行失败',
      'preview' => '等待二次确认',
      _ => '成功',
    };
    final tokenLabel = log.tokenPrefix != null && log.tokenPrefix!.isNotEmpty
        ? '${log.tokenName} (${log.tokenPrefix}…)'
        : log.tokenName;
    final formattedParams = log.params.isEmpty
        ? null
        : const JsonEncoder.withIndent('  ').convert(log.params);

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Expanded(
              child: Text(
                '云端 MCP 操作详情',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$actionLabel · $statusText',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLogDetailRow(ctx, '操作摘要', log.summary),
                if (log.resultSummary != null && log.resultSummary!.isNotEmpty)
                  _buildLogDetailRow(ctx, '返回结果', log.resultSummary!),
                _buildLogDetailRow(ctx, '调用工具', log.toolName, monospace: true),
                if (log.targetDomain != null && log.targetDomain!.isNotEmpty)
                  _buildLogDetailRow(
                    ctx,
                    '业务域',
                    log.targetDomain!,
                    monospace: true,
                  ),
                _buildLogDetailRow(ctx, '使用 Token', tokenLabel),
                _buildLogDetailRow(
                  ctx,
                  '执行时间',
                  '$timeText（耗时 ${log.durationMs} ms）',
                ),
                if (formattedParams != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '请求参数',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      formattedParams,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildLogDetailRow(
    BuildContext context,
    String label,
    String value, {
    bool monospace = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                fontSize: 13,
                fontFamily: monospace ? 'monospace' : null,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
