import 'dart:async';
import 'dart:convert';

import 'package:countdown_todo/widgets/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/database_helper.dart';
import '../../../services/mcp/cloud_mcp_service.dart';
import '../../../services/mcp/mcp_config.dart';
import '../../../services/mcp_service.dart';
import '../../../storage_service.dart';
import '../../../utils/app_dialogs.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/app_settings_widgets.dart';
import '../../../widgets/floating_glass_control.dart';
import '../../../widgets/settings_toggle_card.dart';

part 'mcp_cloud_section.dart';

class McpIntroductionPage extends StatefulWidget {
  final bool isEmbedded;

  const McpIntroductionPage({super.key, this.isEmbedded = false});

  @override
  State<McpIntroductionPage> createState() => _McpIntroductionPageState();
}

class _McpIntroductionPageState extends State<McpIntroductionPage> {
  final McpService _mcp = McpService.instance;

  bool _showToken = false;
  String _selectedMcpEnvironment = McpService.isSupportedPlatform
      ? 'local'
      : 'cloud';
  String _selectedConfigMode = 'prompt';
  String _username = 'default';
  late Future<List<Map<String, dynamic>>> _auditLogsFuture;
  late Future<CloudMcpOverview> _cloudOverviewFuture;

  @override
  void initState() {
    super.initState();
    _auditLogsFuture = _loadAuditLogs();
    _cloudOverviewFuture = _loadCloudOverview();
    unawaited(_initMcp());
  }

  Future<CloudMcpOverview> _loadCloudOverview() async {
    if (!CloudMcpService.isSignedIn) {
      return const CloudMcpOverview(tokens: <CloudMcpToken>[]);
    }
    return CloudMcpService.fetchOverview();
  }

  void _refreshCloudTokens() {
    setState(() {
      _cloudOverviewFuture = _loadCloudOverview();
    });
  }

  Future<void> _initMcp() async {
    final session = (await StorageService.getLoginSession())?.trim();
    if (mounted && session != null && session.isNotEmpty) {
      setState(() => _username = session);
    }
    await _mcp.initFromPreferences();
    if (mounted) {
      _refreshAuditLogs();
    }
  }

  Future<List<Map<String, dynamic>>> _loadAuditLogs() async {
    try {
      final session = (await StorageService.getLoginSession())?.trim();
      final username = (session != null && session.isNotEmpty)
          ? session
          : 'default';
      return await DatabaseHelper.instance.getRecentAuditLogsByOperator(
        'AI (MCP)',
        username: username,
        limit: 10,
      );
    } catch (_) {
      return const [];
    }
  }

  void _refreshAuditLogs() {
    setState(() {
      _auditLogsFuture = _loadAuditLogs();
    });
  }

  Future<void> _updateSettings(McpSettings next) async {
    await _mcp.updateSettings(next);
  }

  Future<void> _toggleAllowDelete(McpSettings settings, bool value) async {
    if (value) {
      final confirmed = await AppDialogs.confirm(
        context,
        title: '允许 MCP 删除与整系列修改？',
        message: '开启后，外部 MCP 客户端将可以软删除待办、日程、倒计时、习惯或账单，并修改整个循环系列。虽然删除会进入回收站并保留 AI (MCP) 审计日志，仍建议仅在信任的客户端中临时开启。',
        cancelLabel: '保持禁用',
        confirmLabel: '确认开启',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    await _updateSettings(settings.copyWith(allowDelete: value));
  }

  Future<void> _editPortDialog(McpSettings settings) async {
    final controller = TextEditingController(text: settings.port.toString());
    String? errorText;
    final nextPort = await showAppDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('设置本地监听端口'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              labelText: '端口号 (${McpSettings.minPort}-${McpSettings.maxPort})',
              hintText: '${McpSettings.defaultPort}',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(controller.text.trim());
                if (parsed == null ||
                    parsed < McpSettings.minPort ||
                    parsed > McpSettings.maxPort) {
                  setDialogState(() {
                    errorText =
                        '请输入 ${McpSettings.minPort} 至 ${McpSettings.maxPort} 之间的端口';
                  });
                  return;
                }
                Navigator.pop(ctx, parsed);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (nextPort == null || nextPort == settings.port || !mounted) return;
    await _updateSettings(settings.copyWith(port: nextPort));
    if (mounted) {
      AppSnackBars.success(context, '已更新 MCP 监听端口为 $nextPort');
    }
  }

  Future<void> _regenerateToken() async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '重新生成访问令牌？',
      message: '生成新 Token 后，之前已配置在 Claude、Cursor 或 VS Code 中的旧 Token 将立即失效。',
      cancelLabel: '取消',
      confirmLabel: '重新生成',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _mcp.regenerateToken();
    if (mounted) {
      setState(() => _showToken = true);
      AppSnackBars.success(context, '已生成新的 Bearer Token');
    }
  }

  Future<void> _copyText(String text, String successMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      AppSnackBars.success(context, successMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: !widget.isEmbedded,
      appBar: widget.isEmbedded
          ? null
          : FloatingGlassAppBar(
              flexibleSpace: const FloatingGlassTopBarBackground(),
              title: const Text('MCP 接入与权限'),
            ),
      body: floatingGlassSettingsBody(
        context,
        standalone: !widget.isEmbedded,
        child: ValueListenableBuilder<McpSettings>(
          valueListenable: _mcp.settingsNotifier,
          builder: (context, settings, _) {
            return ValueListenableBuilder<McpRuntimeStatus>(
              valueListenable: _mcp.statusNotifier,
              builder: (context, status, _) {
                final cloud =
                    _selectedMcpEnvironment == 'cloud' ||
                    !status.isSupportedPlatform;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    widget.isEmbedded
                        ? 16
                        : floatingGlassSettingsContentTopInset(context),
                    16,
                    32,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 780),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (status.isSupportedPlatform) ...[
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'local',
                                  icon: Icon(Icons.computer_rounded),
                                  label: Text('本地 MCP（桌面端）'),
                                ),
                                ButtonSegment(
                                  value: 'cloud',
                                  icon: Icon(Icons.cloud_outlined),
                                  label: Text('云端 MCP（24h 在线）'),
                                ),
                              ],
                              selected: {_selectedMcpEnvironment},
                              onSelectionChanged: (selection) {
                                if (selection.isNotEmpty) {
                                  setState(
                                    () => _selectedMcpEnvironment =
                                        selection.first,
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                          ],
                          AppEntrance(
                            key: ValueKey(cloud),
                            card: false,
                            child: cloud
                                ? _buildCloudMcpBody(
                                    context,
                                    isDesktop: status.isSupportedPlatform,
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildHeroCard(context, settings, status),
                                      const SizedBox(height: 16),
                                      _buildServiceControls(
                                        context,
                                        settings,
                                        status,
                                      ),
                                      const SizedBox(height: 8),
                                      _buildSecuritySection(context, settings),
                                      const SizedBox(height: 8),
                                      _buildDomainPermissionsSection(
                                        context,
                                        settings,
                                      ),
                                      const SizedBox(height: 8),
                                      _buildClientConfigSection(
                                        context,
                                        settings,
                                      ),
                                      const SizedBox(height: 8),
                                      _buildAuditLogSection(context),
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            cloud
                                ? '云端 MCP 访问已同步到服务器的数据，写入操作会记录至服务端 audit_logs，各端客户端下次同步时自动拉取。'
                                : '桌面端 MCP 直接复用应用内 AI 助手的查询与执行服务，所有变更会自动写入同步队列与 AI (MCP) 审计日志，并实时刷新应用界面与提醒计划。',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    McpSettings settings,
    McpRuntimeStatus status,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final running = status.isSupportedPlatform && status.isRunning;

    final badgeColor = !status.isSupportedPlatform
        ? colorScheme.surfaceContainerHighest
        : running
        ? colorScheme.primary
        : colorScheme.outlineVariant;
    final badgeTextColor = !status.isSupportedPlatform
        ? colorScheme.onSurfaceVariant
        : running
        ? colorScheme.onPrimary
        : colorScheme.onSurface;
    final badgeLabel = !status.isSupportedPlatform
        ? '仅桌面端可运行'
        : running
        ? '运行中 · ${status.activeToolCount} 个工具'
        : '已停止';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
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
                  Icons.hub_outlined,
                  color: colorScheme.primary,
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
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'CountdownTodo 本地 MCP 服务',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '直接复用内置 AI 助手的工具层，让 Claude、Cursor、VS Code、Codex 在你授权的范围内读写当前账号（$_username）的数据。服务仅监听 127.0.0.1 回环地址，并通过 Bearer Token 鉴权。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onPrimaryContainer,
              height: 1.5,
            ),
          ),
          if (status.isSupportedPlatform) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoPill(
                  icon: Icons.link_rounded,
                  label: settings.endpointUrl,
                ),
                _InfoPill(
                  icon: settings.readOnly
                      ? Icons.visibility_outlined
                      : Icons.edit_note_rounded,
                  label: settings.readOnly
                      ? '只读模式'
                      : settings.effectiveAllowDelete
                      ? '可读写 + 允许删除'
                      : '可读写（禁删除）',
                ),
              ],
            ),
          ],
          if (status.lastError != null && status.lastError!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                status.lastError!,
                style: TextStyle(
                  color: colorScheme.onErrorContainer,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildServiceControls(
    BuildContext context,
    McpSettings settings,
    McpRuntimeStatus status,
  ) {
    final allowDeleteCard = SettingsToggleCard(
      isDesktop: true,
      icon: Icons.delete_sweep_outlined,
      title: '允许删除与整系列修改',
      subtitle: settings.readOnly
          ? '需先关闭只读模式才可开启'
          : '控制 delete_* 与整系列修改权限，删除项仍会进入回收站',
      value: settings.effectiveAllowDelete,
      onChanged: settings.readOnly
          ? null
          : (value) => unawaited(_toggleAllowDelete(settings, value)),
    );
    return Column(
      children: [
        SettingsToggleCard(
          isDesktop: true,
          icon: Icons.power_settings_new_rounded,
          title: '启用本地 MCP 服务',
          subtitle: status.isRunning
              ? '正在监听 ${settings.endpointUrl}'
              : '开启后允许本机 MCP 客户端通过 HTTP 或 stdio 桥接连接',
          value: settings.enabled,
          onChanged: (value) =>
              unawaited(_updateSettings(settings.copyWith(enabled: value))),
        ),
        const SizedBox(height: 10),
        SettingsToggleCard(
          isDesktop: true,
          icon: Icons.lock_outline_rounded,
          title: '只读模式（推荐）',
          subtitle: settings.readOnly
              ? '当前仅暴露查询工具，不会向外部 AI 注册任何写入工具'
              : '已允许写入，请配合下方业务域开关控制范围',
          value: settings.readOnly,
          onChanged: (value) => unawaited(
            _updateSettings(
              settings.copyWith(
                readOnly: value,
                allowDelete: value ? false : settings.allowDelete,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (settings.readOnly)
          Opacity(opacity: 0.5, child: allowDeleteCard)
        else
          allowDeleteCard,
      ],
    );
  }

  Widget _buildSecuritySection(BuildContext context, McpSettings settings) {
    final colorScheme = Theme.of(context).colorScheme;
    final maskedToken = settings.token.isEmpty
        ? '生成中...'
        : _showToken
        ? settings.token
        : '${settings.token.substring(0, settings.token.length.clamp(0, 8))}••••••••••••••••';

    return AppSettingsSection(
      title: '连接与安全凭证',
      children: [
        ListTile(
          leading: Icon(Icons.lan_outlined, color: colorScheme.primary),
          title: const Text('监听地址与端口'),
          subtitle: Text('127.0.0.1:${settings.port}（仅本机回环）'),
          trailing: TextButton(
            onPressed: () => unawaited(_editPortDialog(settings)),
            child: const Text('修改端口'),
          ),
        ),
        const AppSettingsDivider(),
        ListTile(
          leading: Icon(Icons.vpn_key_outlined, color: colorScheme.primary),
          title: const Text('Bearer 访问令牌'),
          subtitle: SelectableText(
            maskedToken,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                tooltip: _showToken ? '隐藏令牌' : '显示令牌',
                icon: Icon(
                  _showToken
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () => setState(() => _showToken = !_showToken),
              ),
              IconButton(
                tooltip: '复制令牌',
                icon: const Icon(Icons.copy_rounded),
                onPressed: settings.token.isEmpty
                    ? null
                    : () => unawaited(
                        _copyText(settings.token, '已复制 Bearer Token'),
                      ),
              ),
              IconButton(
                tooltip: '重新生成令牌',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => unawaited(_regenerateToken()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDomainPermissionsSection(
    BuildContext context,
    McpSettings settings,
  ) {
    return AppSettingsSection(
      title: '业务域权限控制',
      children: [
        _buildScopeTile(
          icon: Icons.checklist_rounded,
          title: '待办与日程',
          subtitle: '个人待办、分类、课程表、固定日程、时间规划块、倒计时、日程冲突',
          value: settings.allowTodosAndSchedules,
          onChanged: (v) => unawaited(
            _updateSettings(settings.copyWith(allowTodosAndSchedules: v)),
          ),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.repeat_rounded,
          title: '习惯目标与进度',
          subtitle: '习惯周期完成情况、规则读取与习惯管理',
          value: settings.allowHabits,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowHabits: v))),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.timer_outlined,
          title: '番茄钟与时间日志',
          subtitle: '专注会话记录、手动时间日志、专注标签与计时启停',
          value: settings.allowFocusAndTimeLogs,
          onChanged: (v) => unawaited(
            _updateSettings(settings.copyWith(allowFocusAndTimeLogs: v)),
          ),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.account_balance_wallet_outlined,
          title: '记账财务（敏感）',
          subtitle: '收支统计、账单明细、账户余额、预算与记账写入',
          value: settings.allowFinance,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowFinance: v))),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.smartphone_outlined,
          title: '屏幕时间（敏感）',
          subtitle: '跨设备已保存的应用使用时长历史统计',
          value: settings.allowScreenTime,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowScreenTime: v))),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.monitor_heart_outlined,
          title: '运动健康（敏感）',
          subtitle: '华为运动健康睡眠、静息心率、HRV、跑力与运动记录（只读）',
          value: settings.allowHealth,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowHealth: v))),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.groups_outlined,
          title: '团队数据（敏感）',
          subtitle: '允许读取团队列表及操作关联团队的任务/倒计时',
          value: settings.allowTeamData,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowTeamData: v))),
        ),
        const AppSettingsDivider(),
        _buildScopeTile(
          icon: Icons.psychology_outlined,
          title: 'AI 长期偏好记忆',
          subtitle: '允许读取或维护应用内 AI 记忆条目',
          value: settings.allowMemory,
          onChanged: (v) =>
              unawaited(_updateSettings(settings.copyWith(allowMemory: v))),
        ),
      ],
    );
  }

  Widget _buildScopeTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return SwitchListTile(
      secondary: Icon(
        icon,
        color: value ? colorScheme.primary : colorScheme.onSurfaceVariant,
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _buildClientConfigSection(BuildContext context, McpSettings settings) {
    final colorScheme = Theme.of(context).colorScheme;
    final configs = _mcp.buildClientConfigs();
    final activeConfig =
        configs[_selectedConfigMode] ?? configs['prompt'] ?? '';
    final hintText = switch (_selectedConfigMode) {
      'prompt' => '最省事的方式：复制后直接发给 Claude Code、Cursor、Codex 或其他 AI 助手，它会自动检测连通性、写入本地配置并验证 mcp_status。',
      'http' => '适用于支持远程/Streamable HTTP MCP 的客户端，无需 Node.js。',
      _ => '适用于仅支持 stdio 命令行的客户端（如 Claude Desktop），请将 args 中的路径替换为本机仓库内 mcp-server/src/index.js 的绝对路径。',
    };
    final copyLabel = _selectedConfigMode == 'prompt'
        ? '一键复制接入提示词'
        : '一键复制配置 JSON';
    final copyMessage = switch (_selectedConfigMode) {
      'prompt' => '已复制接入提示词，直接发送给 AI 即可自动配置',
      'http' => '已复制 HTTP MCP 配置',
      _ => '已复制 Stdio 桥接配置',
    };

    return AppSettingsSection(
      title: '客户端快速接入',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'prompt',
                    icon: Icon(Icons.auto_awesome_outlined),
                    label: Text('AI 自动接入'),
                  ),
                  ButtonSegment(
                    value: 'http',
                    icon: Icon(Icons.http_rounded),
                    label: Text('HTTP 直连'),
                  ),
                  ButtonSegment(
                    value: 'stdioBridge',
                    icon: Icon(Icons.terminal_rounded),
                    label: Text('Stdio 桥接'),
                  ),
                ],
                selected: {_selectedConfigMode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    setState(() => _selectedConfigMode = selection.first);
                  }
                },
              ),
              const SizedBox(height: 10),
              Text(
                hintText,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                alignment: Alignment.topLeft,
                curve: Curves.easeOutCubic,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: SingleChildScrollView(
                      key: ValueKey(_selectedConfigMode),
                      child: SelectableText(
                        activeConfig,
                        style: TextStyle(
                          fontFamily: _selectedConfigMode == 'prompt'
                              ? null
                              : 'monospace',
                          fontSize: 12,
                          color: colorScheme.onSurface,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: settings.token.isEmpty
                      ? null
                      : () => unawaited(_copyText(activeConfig, copyMessage)),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(copyLabel),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAuditLogSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppSettingsSection(
      title: '最近 AI (MCP) 操作记录',
      trailing: IconButton(
        tooltip: '刷新记录',
        icon: const Icon(Icons.refresh_rounded, size: 20),
        onPressed: _refreshAuditLogs,
      ),
      children: [
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _auditLogsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final rows = snapshot.data ?? const [];
            if (rows.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  '暂无 AI (MCP) 写入记录。只读查询不会写入审计表。',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const AppSettingsDivider(),
                  _buildAuditRow(context, rows[i]),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAuditRow(BuildContext context, Map<String, dynamic> row) {
    final colorScheme = Theme.of(context).colorScheme;
    final opType = row['op_type']?.toString() ?? 'UPDATE';
    final table = row['target_table']?.toString() ?? '';
    final uuid = row['target_uuid']?.toString() ?? '';
    final shortUuid = uuid.length > 8 ? '${uuid.substring(0, 8)}…' : uuid;
    final ts = (row['timestamp'] as num?)?.toInt();
    final timeText = ts == null
        ? ''
        : AppTimeFormats.compactDateTime(
            DateTime.fromMillisecondsSinceEpoch(ts),
          );

    final (icon, iconColor) = switch (opType) {
      'INSERT' => (Icons.add_circle_outline_rounded, colorScheme.primary),
      'DELETE' => (Icons.delete_outline_rounded, colorScheme.error),
      _ => (Icons.edit_outlined, colorScheme.secondary),
    };

    return ListTile(
      dense: true,
      leading: Icon(icon, color: iconColor, size: 20),
      title: Text('$opType · $table ($shortUuid)'),
      subtitle: Text(timeText),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurface,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
