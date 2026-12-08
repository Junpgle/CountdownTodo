part of '../home_settings_screen.dart';

extension _SettingsPageStateLayout on _SettingsPageState {
  Widget _buildSidebarAccountSummary(ThemeData theme) {
    final minorModeService = MinorModeService.instance;
    return ValueListenableBuilder<MinorModeState>(
      valueListenable: minorModeService.stateNotifier,
      builder: (context, _, _) {
        return ValueListenableBuilder<MinorAgeSignalState>(
          valueListenable: minorModeService.googleAgeSignalNotifier,
          builder: (context, _, _) {
            final minorModeEnabled =
                minorModeService.policyState.effectiveMinorMode;
            final colorScheme = theme.colorScheme;
            return Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: colorScheme.primary.withValues(
                        alpha: 0.2,
                      ),
                      child: Text(
                        _username.isNotEmpty ? _username[0].toUpperCase() : '?',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (minorModeEnabled)
                      Positioned(
                        right: -6,
                        bottom: -3,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.surface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.shield_rounded,
                            size: 16,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '你好，$_username',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _userTier,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (minorModeEnabled) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '未成年人模式',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ===== macOS 风格双栏布局 =====
  Widget _buildWideLayout() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 左侧导航栏 (模仿 macOS 系统设置侧边栏)
        Container(
          width: 280,
          color: isDark
              ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 12.0,
              vertical: 20.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSettingsSearchField(),
                if (_settingsSearchQuery.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildSettingsSearchResults(),
                ],
                const SizedBox(height: 12),
                // 账号与公告栏 (可点击)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (_selectedPaneId != 'account') {
                        _updateSettingsState(() {
                          _selectedPaneId = 'account';
                          _selectedRightPaneBuilder =
                              _buildAccountAndAnnouncementsPane;
                          _nestedRouteNames.clear();
                          _nestedNavigatorKey = GlobalKey<NavigatorState>();
                          _embeddedUpdateSettingsSectionKey = GlobalKey();
                          _embeddedManageDevicesKey = GlobalKey(
                            debugLabel: 'settings-account_devices_embedded',
                          );
                          _breadcrumbObserver = _createObserver();
                        });
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _selectedPaneId == 'account'
                            ? theme.colorScheme.primary.withValues(alpha: 0.1)
                            : (isDark ? Colors.white10 : Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: _selectedPaneId == 'account'
                            ? Border.all(
                                color: theme.colorScheme.primary,
                                width: 2,
                              )
                            : Border.all(color: Colors.transparent, width: 2),
                      ),
                      child: _buildSidebarAccountSummary(theme),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                _buildMacSidebarItem(
                  id: 'minor_mode',
                  icon: Icons.shield_outlined,
                  color: theme.colorScheme.primary,
                  title: '未成年人模式',
                  widgetBuilder: () =>
                      const MinorModeSettingsPage(isEmbedded: true),
                ),

                // 导航菜单
                _buildMacSidebarItem(
                  id: 'preference',
                  icon: Icons.palette,
                  color: Colors.indigo,
                  title: '系统与外观',
                  widgetBuilder: () =>
                      const PreferenceSettingsPage(isEmbedded: true),
                ),
                _buildMacSidebarItem(
                  id: 'animation',
                  icon: Icons.animation,
                  color: Colors.pinkAccent,
                  title: '动画与特效',
                  widgetBuilder: () =>
                      const AnimationSettingsPage(isEmbedded: true),
                ),
                _buildMacSidebarItem(
                  id: 'course',
                  icon: Icons.school,
                  color: Colors.teal,
                  title: '课表与学期',
                  widgetBuilder: () =>
                      const CourseSettingsPage(isEmbedded: true),
                ),
                _buildMacSidebarItem(
                  id: 'interconnect',
                  icon: Icons.devices,
                  color: Colors.blue,
                  title: '数据与互联',
                  widgetBuilder: () => InterconnectSettingsPage(
                    isEmbedded: true,
                    username: _username,
                  ),
                ),
                _buildMacSidebarItem(
                  id: 'llm_config',
                  icon: Icons.psychology_outlined,
                  color: Colors.deepPurple,
                  title: '模型与 API 配置',
                  widgetBuilder: () => const LLMConfigPage(isEmbedded: true),
                ),
                _buildMacSidebarItem(
                  id: 'ai_assistant',
                  icon: Icons.auto_awesome_rounded,
                  color: theme.colorScheme.tertiary,
                  title: 'AI 助手设置',
                  widgetBuilder: () =>
                      const AiAssistantSettingsPage(isEmbedded: true),
                ),

                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                if (AppPlatform.isWindows ||
                    AppPlatform.isAndroid ||
                    AppPlatform.isMacOS)
                  _buildMacSidebarItem(
                    id: 'platform',
                    icon: Icons.stars_rounded,
                    color: Colors.deepPurple,
                    title: AppPlatform.isWindows
                        ? 'Windows 专属'
                        : (AppPlatform.isAndroid ? 'Android 专属' : '平台专属'),
                    widgetBuilder: () =>
                        const PlatformSpecificSettingsPage(isEmbedded: true),
                  ),
                _buildMacSidebarItem(
                  id: 'notifications',
                  icon: Icons.notifications,
                  color: Colors.amber,
                  title: AppPlatform.isWeb ? '浏览器通知' : '通知管理',
                  widgetBuilder: () =>
                      const NotificationSettingsPage(isEmbedded: true),
                ),
                if (AppPlatform.isWindows ||
                    AppPlatform.isAndroid ||
                    AppPlatform.isMacOS)
                  _buildMacSidebarItem(
                    id: 'permissions',
                    icon: Icons.security,
                    color: Colors.red,
                    title: '权限管理',
                    widgetBuilder: () =>
                        const PermissionSettingsPage(isEmbedded: true),
                  ),
                _buildMacSidebarItem(
                  id: 'help',
                  icon: Icons.help_outline,
                  color: Colors.blueGrey,
                  title: '帮助与反馈',
                  widgetBuilder: () =>
                      HelpCenterScreen(username: _username, isEmbedded: true),
                ),
                _buildMacSidebarItem(
                  id: 'about',
                  icon: Icons.info,
                  color: Colors.grey,
                  title: '关于此应用',
                  widgetBuilder: () => const AboutScreen(isEmbedded: true),
                ),
              ],
            ),
          ),
        ),

        const VerticalDivider(width: 1, thickness: 1),

        // 右侧详情页
        Expanded(
          child: Container(
            color: theme.colorScheme.surface,
            child: ClipRRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeInOut,
                switchOutCurve: Curves.easeInOut,
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (context, child) {
                      if (animation.value <= 0.001) {
                        return const SizedBox.shrink();
                      }
                      if (animation.value >= 0.999) {
                        return child!;
                      }
                      return FadeTransition(opacity: animation, child: child);
                    },
                  );
                },
                child: _NestedSettingsPaneNavigator(
                  key: ValueKey(_nestedNavigatorKey),
                  navigatorKey: _nestedNavigatorKey,
                  observer: _breadcrumbObserver,
                  paneBuilder: _selectedRightPaneBuilder,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMacSidebarItem({
    required String id,
    required IconData icon,
    required Color color,
    required String title,
    required Widget Function() widgetBuilder,
  }) {
    final bool isSelected = _selectedPaneId == id;
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isSelected ? theme.colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (_selectedPaneId != id) {
              unawaited(FeatureTipService.recordWidgetOpened(widgetBuilder()));
              _updateSettingsState(() {
                _selectedPaneId = id;
                _selectedRightPaneBuilder = widgetBuilder;
                _nestedRouteNames.clear();
                _nestedNavigatorKey = GlobalKey<NavigatorState>();
                _breadcrumbObserver = _createObserver();
              });
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.transparent
                        : color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: isSelected ? theme.colorScheme.onPrimary : color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected ? theme.colorScheme.onPrimary : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===== 窄屏单栏布局 (原版) =====
  Widget _buildNarrowLayout() {
    final padding = EdgeInsets.fromLTRB(
      16.0,
      floatingGlassTopBarHeight(context) + 16.0,
      16.0,
      16.0,
    );
    if (_settingsSearchQuery.isNotEmpty) {
      return SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSettingsSearchField(horizontalInset: 4),
            const SizedBox(height: 12),
            _buildSettingsSearchResults(),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSettingsSearchField(horizontalInset: 4),
          const SizedBox(height: 16),
          _buildAnnouncementPanel(),
          const SizedBox(height: 16),
          AccountSection(
            username: _username,
            userId: _userId,
            userTier: _userTier,
            syncProgress: _syncProgress,
            isLoadingStatus: _isLoadingStatus,
            onRefreshStatus: _fetchAccountStatus,
            onForceFullSync: _forceFullSync,
            onLogout: () => _handleLogout(force: false),
            onChangePassword: _showChangePasswordDialog,
            manageDevicesKey: settingsNavigationKey('account_devices'),
            onManageDevices: () => _openAccountDevicesPage(isEmbedded: false),
          ),
          UpdateSettingsSection(key: _updateSettingsSectionKey),
          SyncSettingsSection(
            username: _username,
            initialTarget: _accountSyncTarget,
          ),
          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.only(left: 8.0, bottom: 8.0),
            child: Text(
              '核心设置',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                ListTile(
                  key: settingsNavigationKey('minor_mode'),
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('未成年人模式'),
                  subtitle: const Text('守护未成年人身心健康'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'minor_mode',
                    const MinorModeSettingsPage(),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('preference'),
                  leading: const Icon(
                    Icons.palette_outlined,
                    color: Colors.indigo,
                  ),
                  title: const Text('系统与外观'),
                  subtitle: const Text('主题、动画、存储清理、数据迁移与高级选项'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'preference',
                    const PreferenceSettingsPage(),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('animation'),
                  leading: const Icon(
                    Icons.animation_outlined,
                    color: Colors.pinkAccent,
                  ),
                  title: const Text('动画与特效'),
                  subtitle: const Text('页面切换动画、过渡效果及性能选项'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'animation',
                    const AnimationSettingsPage(),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('course'),
                  leading: const Icon(
                    Icons.school_outlined,
                    color: Colors.teal,
                  ),
                  title: const Text('课表与学期'),
                  subtitle: const Text('教务导入、上课时间、学期进度条等'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openSettingsPage('course', const CourseSettingsPage()),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('interconnect'),
                  leading: const Icon(
                    Icons.devices_outlined,
                    color: Colors.blue,
                  ),
                  title: const Text('数据与互联'),
                  subtitle: Text(
                    AppPlatform.isWeb
                        ? '浏览器导入导出、MCP 说明与 ICS 日历文件'
                        : AppPlatform.isAndroid
                        ? '局域网同步、MCP、手环与日历同步'
                        : '局域网同步、MCP 与数据备份迁移',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'interconnect',
                    InterconnectSettingsPage(username: _username),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('llm_config'),
                  leading: const Icon(
                    Icons.psychology_outlined,
                    color: Colors.deepPurple,
                  ),
                  title: const Text('模型与 API 配置'),
                  subtitle: const Text('服务商、密钥、对话模型与多模态模型'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openSettingsPage('llm_config', const LLMConfigPage()),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('ai_assistant'),
                  leading: Icon(
                    Icons.auto_awesome_rounded,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                  title: const Text('AI 助手设置'),
                  subtitle: const Text('工具查询、智能注入、提示词与深度思考'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'ai_assistant',
                    const AiAssistantSettingsPage(),
                  ),
                ),
              ],
            ),
          ),
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                if (AppPlatform.isWindows ||
                    AppPlatform.isAndroid ||
                    AppPlatform.isMacOS) ...[
                  ListTile(
                    key: settingsNavigationKey('platform'),
                    leading: const Icon(
                      Icons.stars_rounded,
                      color: Colors.deepPurple,
                    ),
                    title: Text(
                      AppPlatform.isWindows
                          ? 'Windows 专属设置'
                          : (AppPlatform.isAndroid ? 'Android 专属设置' : '平台专属设置'),
                    ),
                    subtitle: Text(
                      AppPlatform.isWindows ? '悬浮窗、屏幕时间、灵动岛' : '活动提醒、权限优化等',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openSettingsPage(
                      'platform',
                      const PlatformSpecificSettingsPage(),
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                ],
                ListTile(
                  key: settingsNavigationKey('notifications'),
                  leading: const Icon(
                    Icons.notifications_outlined,
                    color: Colors.amber,
                  ),
                  title: Text(AppPlatform.isWeb ? '浏览器通知' : '通知管理'),
                  subtitle: Text(
                    AppPlatform.isWeb ? '权限授权、番茄钟结束、待办和课程提醒' : '实时活动、定时闹钟与通知偏好',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'notifications',
                    const NotificationSettingsPage(),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                if (AppPlatform.isWindows ||
                    AppPlatform.isAndroid ||
                    AppPlatform.isMacOS) ...[
                  ListTile(
                    key: settingsNavigationKey('permissions'),
                    leading: const Icon(
                      Icons.security_outlined,
                      color: Colors.red,
                    ),
                    title: const Text('权限管理'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openSettingsPage(
                      'permissions',
                      const PermissionSettingsPage(),
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                ],
                ListTile(
                  key: settingsNavigationKey('help'),
                  leading: const Icon(
                    Icons.help_outline,
                    color: Colors.blueGrey,
                  ),
                  title: const Text('帮助与反馈'),
                  subtitle: const Text('使用指南、快速上手、常见问题'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage(
                    'help',
                    HelpCenterScreen(username: _username),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: settingsNavigationKey('about'),
                  leading: const Icon(Icons.info_outline, color: Colors.grey),
                  title: const Text('关于此应用'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openSettingsPage('about', const AboutScreen()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _BreadcrumbObserver extends NavigatorObserver {
  final Function(List<String>) onRoutesChanged;
  final List<String> _routeNames = [];

  _BreadcrumbObserver({required this.onRoutesChanged});

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name != null && route.settings.name != '/') {
      _routeNames.add(route.settings.name!);
      onRoutesChanged(List.from(_routeNames));
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name != null && route.settings.name != '/') {
      if (_routeNames.isNotEmpty) {
        _routeNames.removeLast();
      }
      onRoutesChanged(List.from(_routeNames));
    }
  }
}

class _NestedSettingsPaneNavigator extends StatelessWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final NavigatorObserver observer;
  final Widget Function()? paneBuilder;

  const _NestedSettingsPaneNavigator({
    super.key,
    required this.navigatorKey,
    required this.observer,
    required this.paneBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final builder = paneBuilder;
    return Navigator(
      key: navigatorKey,
      observers: [observer],
      onGenerateRoute: (settings) {
        return PageTransitions.material(
          settings: const RouteSettings(name: '/'),
          builder: (context) {
            return builder?.call() ?? const Center(child: Text('请在左侧选择设置项'));
          },
        );
      },
    );
  }
}
