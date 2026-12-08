import 'package:flutter/material.dart';

import '../../../services/api_service.dart';
import '../../../services/lan_sync_service.dart';
import '../../../services/pomodoro_sync_service.dart';
import '../../../services/storage/app_settings_storage.dart';
import '../../../storage_service.dart';
import '../../../utils/app_platform.dart';
import '../../../utils/settings_navigation.dart';
import '../../../widgets/app_settings_widgets.dart';
import '../../../widgets/app_skeleton.dart';
import '../../../widgets/settings_toggle_card.dart';
import '../server_choice_page.dart';
import '../../../utils/app_dialogs.dart';
import '../pages/sync_health_page.dart';

class SyncSettingsSection extends StatefulWidget {
  final String username;
  final String? initialTarget;
  final bool isEmbedded;
  const SyncSettingsSection({
    super.key,
    required this.username,
    this.initialTarget,
    this.isEmbedded = false,
  });

  @override
  State<SyncSettingsSection> createState() => _SyncSettingsSectionState();
}

class _SyncSettingsSectionState extends State<SyncSettingsSection>
    with SettingsTargetHighlightMixin<SyncSettingsSection> {
  final Map<String, GlobalKey> _itemKeys = {
    'sync_interval': GlobalKey(),
    'offline_mode': GlobalKey(),
    'sync_health': GlobalKey(),
    'conflict_detection': GlobalKey(),
    'server_choice': GlobalKey(),
    'llm_retry': GlobalKey(),
  };

  @override
  GlobalKey? resolveSettingsTargetKey(String target) => _itemKeys[target];

  bool _isLoading = true;
  int _syncInterval = 0;
  bool _offlineModeEnabled = false;
  bool _conflictDetectionEnabled = false;
  String _serverChoice = ApiService.serverChoiceAliyunDirect;
  int _llmRetryCount = 3;

  @override
  void initState() {
    super.initState();
    AppSettingsStorage.offlineModeNotifier.addListener(_onOfflineModeChanged);
    _loadSettings();
  }

  @override
  void dispose() {
    AppSettingsStorage.offlineModeNotifier.removeListener(
      _onOfflineModeChanged,
    );
    super.dispose();
  }

  void _onOfflineModeChanged() {
    if (!mounted) return;
    final latest = AppSettingsStorage.offlineModeNotifier.value;
    if (_offlineModeEnabled != latest) {
      setState(() => _offlineModeEnabled = latest);
    }
  }

  Future<void> _loadSettings() async {
    int interval = await StorageService.getSyncInterval();
    bool offlineMode = await AppSettingsStorage.isOfflineModeEnabled();
    bool conflict = await StorageService.getConflictDetectionEnabled();
    String server = await StorageService.getServerChoice();
    int llmRetryCount = await StorageService.getLLMRetryCount();

    if (mounted) {
      setState(() {
        _syncInterval = interval;
        _offlineModeEnabled = offlineMode;
        _conflictDetectionEnabled = conflict;
        _serverChoice = server;
        _llmRetryCount = llmRetryCount;
        _isLoading = false;
      });
      scheduleInitialSettingsTarget(
        widget.initialTarget,
        highlight: false,
        scrollDuration: const Duration(milliseconds: 450),
        alignment: 0.12,
      );
    }
  }

  Future<void> _setConflictDetectionEnabled(bool enabled) async {
    setState(() => _conflictDetectionEnabled = enabled);
    await StorageService.saveAppSetting(
      StorageService.keyConflictDetectionEnabled,
      enabled,
    );
    if (!enabled && widget.username.isNotEmpty && widget.username != '加载中...') {
      await StorageService.clearLocalTodoScheduleConflicts(widget.username);
    }
  }

  Future<void> _setOfflineModeEnabled(bool enabled) async {
    if (enabled) {
      final confirmed = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final colorScheme = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            icon: Icon(
              Icons.cloud_off_outlined,
              color: colorScheme.error,
              size: 28,
            ),
            title: const Text('确认开启离线模式？'),
            content: const SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '开启后将立即生效，具体影响如下：',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 10),
                  Text(
                    '• 将关闭/断开：',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text('  - 主动断开 WebSocket 实时同步通道'),
                  Text('  - 暂停待办、习惯、专注、课程表、计划、记账等数据的云端服务器同步'),
                  Text('  - 禁用手动同步中的云端服务器同步入口'),
                  SizedBox(height: 8),
                  Text(
                    '• 以下功能将无法使用：',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text('  - 跨公网的多设备实时同步与云端数据备份/恢复'),
                  Text('  - 团队协作、共享空间及在线番茄钟多端实时状态同步'),
                  SizedBox(height: 8),
                  Text(
                    '• 仍保留的功能：',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text('  - 账号登录态、版本更新检查与系统公告'),
                  Text('  - 同一局域网下的设备互传与局域网同步（遵循上方自动同步频率）'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('确认开启'),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _offlineModeEnabled = enabled);
    await AppSettingsStorage.setOfflineModeEnabled(enabled);
    if (enabled) {
      await PomodoroSyncService.instance.disconnectForOfflineMode();
    }
    await LanSyncService.instance.onOfflineModeChanged(enabled);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppSkeletonSwitcher(
      isLoading: _isLoading,
      expand: false,
      slideOffset: 6.0,
      skeletonBuilder: (_) => const Padding(
        padding: EdgeInsets.only(top: 16),
        child: AppSkeletonSettingsSection(rows: 3),
      ),
      childBuilder: (_) => AppSettingsSection(
        title: '同步与数据策略',
        headerPadding: const EdgeInsets.only(left: 8, bottom: 8, top: 24),
        children: [
          KeyedSubtree(
            key: _itemKeys['sync_health'],
            child: ListTile(
              leading: Icon(
                Icons.cloud_sync_outlined,
                color: colorScheme.primary,
              ),
              title: const Text('同步状态'),
              subtitle: const Text('查看各模块待上传数据、失败原因并安全重试'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                SettingsNavigation.push(
                  context: context,
                  page: SyncHealthPage(
                    username: widget.username,
                    isEmbedded: widget.isEmbedded,
                  ),
                  sourceKey: _itemKeys['sync_health']!,
                  isEmbedded: widget.isEmbedded,
                  settings: const RouteSettings(name: '同步状态'),
                );
              },
            ),
          ),
          const AppSettingsDivider(),
          KeyedSubtree(
            key: _itemKeys['sync_interval'],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 16.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.sync, color: colorScheme.primary, size: 22),
                      const SizedBox(width: 12),
                      const Text(
                        '自动同步频率',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildFrequencyCard(5, '5 分钟', Icons.timer_outlined),
                      const SizedBox(width: 8),
                      _buildFrequencyCard(10, '10 分钟', Icons.timer),
                      const SizedBox(width: 8),
                      _buildFrequencyCard(60, '1 小时', Icons.hourglass_bottom),
                      const SizedBox(width: 8),
                      _buildFrequencyCard(0, '仅启动时', Icons.power_settings_new),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const AppSettingsDivider(),
          KeyedSubtree(
            key: _itemKeys['offline_mode'],
            child: _buildToggleCard(
              title: '离线模式（不走服务器同步）',
              subtitle: '保留登录、更新检查与公告；其余同步仅走本地与局域网，并遵循上方自动同步频率',
              icon: Icons.cloud_off_outlined,
              value: _offlineModeEnabled,
              onChanged: (val) {
                _setOfflineModeEnabled(val ?? false);
              },
            ),
          ),
          const AppSettingsDivider(),
          KeyedSubtree(
            key: _itemKeys['conflict_detection'],
            child: _buildToggleCard(
              title: '冲突检测',
              subtitle: '检测待办时间重叠；关闭后首页不弹冲突提醒',
              icon: Icons.warning_amber_outlined,
              value: _conflictDetectionEnabled,
              onChanged: (val) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _setConflictDetectionEnabled(val ?? false);
                });
              },
            ),
          ),
          const AppSettingsDivider(),
          KeyedSubtree(
            key: _itemKeys['server_choice'],
            child: AppPlatform.isWeb
                ? ListTile(
                    leading: Icon(
                      Icons.cloud_queue,
                      color: colorScheme.secondary,
                    ),
                    title: const Text('云端数据接口线路'),
                    subtitle: const Text(
                      '网页版固定通过 Cloudflare HTTPS 中转访问 API',
                      style: TextStyle(fontSize: 12),
                    ),
                  )
                : ListTile(
                    leading: Icon(
                      Icons.cloud_queue,
                      color: colorScheme.secondary,
                    ),
                    title: const Text('云端数据接口线路'),
                    subtitle: Text(
                      _serverChoice == ApiService.serverChoiceCloudflare
                          ? '当前：Cloudflare 中转（HTTPS）'
                          : '当前：阿里云直连（HTTP）',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      SettingsNavigation.push(
                        context: context,
                        page: ServerChoicePage(
                          initialServerChoice: _serverChoice,
                          isEmbedded: false,
                        ),
                        sourceKey: _itemKeys['server_choice']!,
                        isEmbedded: widget.isEmbedded,
                        settings: const RouteSettings(name: '云端数据接口线路'),
                      ).then((_) {
                        if (mounted) _loadSettings();
                      });
                    },
                  ),
          ),
          const AppSettingsDivider(),
          KeyedSubtree(
            key: _itemKeys['llm_retry'],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 16.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.refresh_outlined,
                        color: colorScheme.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '图片识别重试次数',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '识别超时后自动重试的次数（后台异步执行）',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildRetryCard(0, '不重试'),
                      const SizedBox(width: 8),
                      _buildRetryCard(1, '1 次'),
                      const SizedBox(width: 8),
                      _buildRetryCard(2, '2 次'),
                      const SizedBox(width: 8),
                      _buildRetryCard(3, '3 次'),
                      const SizedBox(width: 8),
                      _buildRetryCard(5, '5 次'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrequencyCard(int value, String title, IconData icon) {
    return Expanded(
      child: AppSettingsChoiceCard<int>(
        value: value,
        groupValue: _syncInterval,
        title: title,
        icon: icon,
        onSelected: (selected) {
          setState(() => _syncInterval = selected);
          StorageService.saveAppSetting(
            StorageService.keySyncInterval,
            selected,
          );
        },
      ),
    );
  }

  Widget _buildRetryCard(int value, String title) {
    return Expanded(
      child: AppSettingsChoiceCard<int>(
        value: value,
        groupValue: _llmRetryCount,
        title: title,
        padding: const EdgeInsets.symmetric(vertical: 8),
        onSelected: (selected) {
          setState(() => _llmRetryCount = selected);
          StorageService.setLLMRetryCount(selected);
        },
      ),
    );
  }

  Widget _buildToggleCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return SettingsToggleCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      value: value,
      onChanged: (value) => onChanged(value),
    );
  }
}
