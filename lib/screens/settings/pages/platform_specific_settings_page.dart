import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';

import '../../../utils/app_platform.dart';
import '../../../utils/settings_navigation.dart';
import '../../../services/tai_service.dart';
import '../../../storage_service.dart';
import '../../../services/float_window_service.dart';
import '../../../services/island_manager_bridge.dart';
import '../../../services/island_data_provider.dart';
import '../../../services/macos_pomodoro_status_bar_service.dart';
import '../../../services/notification_service.dart';
import '../../../services/window_service.dart';
import '../../../services/desktop_renderer_preference.dart';
import '../../../services/permission_request_coordinator.dart';
import '../../../utils/app_dialogs.dart';
import '../../../utils/theme_color_tokens.dart';
import '../../../widgets/app_settings_widgets.dart';
import '../../../widgets/app_sheet_widgets.dart';
import '../../../widgets/app_state_views.dart';
import '../../../widgets/settings_toggle_card.dart';
import '../../../widgets/floating_glass_control.dart';
import '../dialogs/island_priority_dialog.dart';

class PlatformSpecificSettingsPage extends StatefulWidget {
  final String? initialTarget;
  final bool isEmbedded;
  const PlatformSpecificSettingsPage({
    super.key,
    this.initialTarget,
    this.isEmbedded = false,
  });

  @override
  State<PlatformSpecificSettingsPage> createState() =>
      _PlatformSpecificSettingsPageState();
}

class _PlatformSpecificSettingsPageState
    extends State<PlatformSpecificSettingsPage>
    with SettingsTargetHighlightMixin<PlatformSpecificSettingsPage> {
  static const platform = MethodChannel(
    'com.math_quiz.junpgle.com.math_quiz_app/notifications',
  );

  final Map<String, GlobalKey> _itemKeys = {
    'float_window_style': GlobalKey(),
    'windows_renderer': GlobalKey(),
    'macos_renderer': GlobalKey(),
    'force_refresh': GlobalKey(),
    'island_priority': GlobalKey(),
    'tai_db': GlobalKey(),
    'live_updates': GlobalKey(),
    'island_support': GlobalKey(),
    'test_notification': GlobalKey(),
    'mac_status_bar': GlobalKey(),
    'mac_island_shortcut': GlobalKey(),
    'mac_island_reminders': GlobalKey(),
    'mac_island_clipboard_links': GlobalKey(),
    'mac_island_clipboard_browser': GlobalKey(),
    'mac_island_without_notch': GlobalKey(),
    'mac_island_test': GlobalKey(),
    'mac_live_activities': GlobalKey(),
    'mac_live_activities_auto_switch': GlobalKey(),
    'mac_live_activities_demo': GlobalKey(),
  };

  Timer? _priorityRefreshTimer;

  @override
  GlobalKey? resolveSettingsTargetKey(String target) => _itemKeys[target];

  // Desktop Renderer (Windows & macOS)
  DesktopFlutterRenderer _desktopRenderer =
      DesktopRendererPreference.defaultRenderer;
  bool _desktopRendererLoaded = false;
  bool _desktopRendererSaving = false;

  // Windows Specific
  int _floatWindowStyle = 0;
  String _taiDbPath = '';

  // Android Specific
  String _islandStatus = "点击检测设备是否支持";
  String _liveUpdatesStatus = "点击检测或去开启 (Android 16+)";
  late final PermissionRequestCoordinator _permissionCoordinator;

  // macOS Specific
  bool _macIslandEnabled = true;
  bool _macLiveActivitiesEnabled = false;
  bool _macLiveActivitiesAutoSwitch = false;
  bool _macLiveActivitiesSupported = false;
  bool _macLiveActivitiesSystemEnabled = true;
  bool _macIslandRemindersEnabled = true;
  bool _macIslandClipboardLinksEnabled = true;
  bool _macIslandShowWithoutNotch = true;
  List<Map<String, String>> _macIslandBrowsers = [];
  String _macIslandDefaultBrowserId = '';
  String _macIslandShortcutKey = '';
  bool _macIslandShortcutCommand = false;
  bool _macIslandShortcutOption = false;
  bool _macIslandShortcutControl = false;
  bool _macIslandShortcutShift = false;

  @override
  void initState() {
    super.initState();
    _permissionCoordinator = PermissionRequestCoordinator(
      context: context,
      platformChannel: platform,
    );
    _loadSettings();
    scheduleInitialSettingsTarget(widget.initialTarget);
  }

  @override
  void dispose() {
    _priorityRefreshTimer?.cancel();
    _permissionCoordinator.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (DesktopRendererPreference.isSupported) {
      var renderer = DesktopRendererPreference.defaultRenderer;
      try {
        renderer = await DesktopRendererPreference.load();
      } catch (error) {
        debugPrint('[DesktopRendererPreference] Failed to load: $error');
      }
      if (mounted) {
        setState(() {
          _desktopRenderer = renderer;
          _desktopRendererLoaded = true;
        });
      }
    }
    if (AppPlatform.isWindows) {
      String? username = prefs.getString(StorageService.keyCurrentUser);
      int style = 0;
      if (username != null && username.isNotEmpty) {
        style = prefs.getInt('float_window_style_$username') ?? 0;
      }
      style = style == 0 ? (prefs.getInt('float_window_style') ?? 0) : style;

      final taiPath =
          await TaiService.getSavedDbPath() ??
          await TaiService.detectDefaultPath();
      if (taiPath != null) await TaiService.saveDbPath(taiPath);

      if (mounted) {
        setState(() {
          _floatWindowStyle = style;
          _taiDbPath = taiPath ?? '';
        });
      }
    }
    if (AppPlatform.isMacOS) {
      final browserSettings = await WindowService.getMacIslandBrowserSettings();
      final liveActivityStatus =
          await WindowService.getMacLiveActivitiesStatus();
      final rawBrowsers = browserSettings['browsers'];
      final browsers = <Map<String, String>>[];
      if (rawBrowsers is List) {
        for (final item in rawBrowsers) {
          if (item is! Map) continue;
          final id = item['id']?.toString() ?? '';
          final name = item['name']?.toString() ?? '';
          if (id.isNotEmpty && name.isNotEmpty) {
            browsers.add({'id': id, 'name': name});
          }
        }
      }
      final nativeSelectedId = browserSettings['selectedId']?.toString() ?? '';
      final selectedBrowserId = nativeSelectedId.isNotEmpty
          ? nativeSelectedId
          : (prefs.getString('macos_island_clipboard_selected_browser') ?? '');
      if (mounted) {
        setState(() {
          _macIslandEnabled =
              prefs.getBool('macos_island_enabled') ??
              prefs.getBool('macos_status_bar_enabled') ??
              true;
          _macLiveActivitiesEnabled =
              prefs.getBool(WindowService.macLiveActivitiesPrefKey) ?? false;
          _macLiveActivitiesAutoSwitch =
              prefs.getBool(WindowService.macLiveActivitiesAutoSwitchPrefKey) ??
              false;
          _macLiveActivitiesSupported = liveActivityStatus['supported'] == true;
          _macLiveActivitiesSystemEnabled =
              liveActivityStatus['systemEnabled'] != false;
          _macIslandShowWithoutNotch =
              prefs.getBool('macos_island_show_without_notch') ?? true;
          _macIslandRemindersEnabled =
              prefs.getBool('macos_island_reminders_enabled') ?? true;
          _macIslandClipboardLinksEnabled =
              prefs.getBool('macos_island_clipboard_links_enabled') ?? true;
          _macIslandBrowsers = browsers;
          _macIslandDefaultBrowserId = selectedBrowserId;
          _macIslandShortcutKey =
              prefs.getString('macos_island_shortcut_key') ?? '';
          _macIslandShortcutCommand =
              prefs.getBool('macos_island_shortcut_command') ?? false;
          _macIslandShortcutOption =
              prefs.getBool('macos_island_shortcut_option') ?? false;
          _macIslandShortcutControl =
              prefs.getBool('macos_island_shortcut_control') ?? false;
          _macIslandShortcutShift =
              prefs.getBool('macos_island_shortcut_shift') ?? false;
        });
      }
    }
  }

  String _macIslandBrowserName(String browserId) {
    for (final browser in _macIslandBrowsers) {
      if (browser['id'] == browserId) return browser['name'] ?? browserId;
    }
    return '未选择';
  }

  Future<void> _selectMacIslandDefaultBrowser(String? browserId) async {
    if (browserId == null || browserId == _macIslandDefaultBrowserId) return;
    final browserName = _macIslandBrowserName(browserId);
    final changed = await WindowService.setMacIslandDefaultBrowser(browserId);
    if (!changed || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('macos_island_clipboard_selected_browser', browserId);
    if (!mounted) return;
    setState(() => _macIslandDefaultBrowserId = browserId);
    AppSnackBars.success(context, '剪贴板网址默认浏览器已设为 $browserName');
  }

  _MacIslandShortcut get _macIslandShortcut => _MacIslandShortcut(
    key: _macIslandShortcutKey,
    command: _macIslandShortcutCommand,
    option: _macIslandShortcutOption,
    control: _macIslandShortcutControl,
    shift: _macIslandShortcutShift,
  );

  Future<void> _editMacIslandShortcut() async {
    final shortcut = await showAppDialog<_MacIslandShortcut>(
      context: context,
      builder: (context) =>
          _MacIslandShortcutDialog(initialShortcut: _macIslandShortcut),
    );
    if (shortcut == null || !mounted) return;

    final registered = await WindowService.setMacIslandVisibilityShortcut(
      key: shortcut.key,
      command: shortcut.command,
      option: shortcut.option,
      control: shortcut.control,
      shift: shortcut.shift,
    );
    if (!registered) {
      if (mounted) {
        AppSnackBars.error(context, '快捷键已被其他应用占用，请换一个组合');
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString('macos_island_shortcut_key', shortcut.key),
      prefs.setBool('macos_island_shortcut_command', shortcut.command),
      prefs.setBool('macos_island_shortcut_option', shortcut.option),
      prefs.setBool('macos_island_shortcut_control', shortcut.control),
      prefs.setBool('macos_island_shortcut_shift', shortcut.shift),
    ]);
    if (!mounted) return;
    setState(() {
      _macIslandShortcutKey = shortcut.key;
      _macIslandShortcutCommand = shortcut.command;
      _macIslandShortcutOption = shortcut.option;
      _macIslandShortcutControl = shortcut.control;
      _macIslandShortcutShift = shortcut.shift;
    });
    AppSnackBars.success(
      context,
      shortcut.isEmpty ? '已清除灵动岛隐藏快捷键' : '快捷键已设为 ${shortcut.displayText}',
    );
  }

  Future<void> _showMacLiveActivityDemoSheet() async {
    const items =
        <({String kind, String title, String subtitle, IconData icon})>[
          (
            kind: 'focus_countdown',
            title: '倒计时番茄专注',
            subtitle: '绑定任务、#标签、备注、进度条与 2/4 轮次',
            icon: Icons.timer_outlined,
          ),
          (
            kind: 'ongoing_course',
            title: '进行中课程',
            subtitle: '课程名、教室地点、下一节课程与开始专注按钮',
            icon: Icons.menu_book_outlined,
          ),
          (
            kind: 'ongoing_todo',
            title: '进行中待办',
            subtitle: '分组信息、开始专注与完成待办两个按钮',
            icon: Icons.checklist_rounded,
          ),
          (
            kind: 'reminder',
            title: '到点提醒弹窗',
            subtitle: '提前提醒内容与「稍后 10 分钟 / 好的」按钮',
            icon: Icons.notifications_active_outlined,
          ),
          (
            kind: 'clipboard',
            title: '剪贴板网址',
            subtitle: '域名预览与「打开 / 忽略」按钮（20 秒自动消失）',
            icon: Icons.link_rounded,
          ),
          (
            kind: 'clear',
            title: '清除全部实时活动',
            subtitle: '立即结束当前所有菜单栏实时活动',
            icon: Icons.clear_all_rounded,
          ),
        ];

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSheetDragHandle(),
              const AppSheetHeader(
                icon: Icons.science_outlined,
                title: '测试菜单栏实时活动',
                subtitle: '点击任一场景即可在顶部菜单栏预览样式与交互按钮',
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (_, index) {
                    final item = items[index];
                    final isClear = item.kind == 'clear';
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: Icon(
                        item.icon,
                        color: isClear
                            ? colorScheme.error
                            : colorScheme.primary,
                      ),
                      title: Text(
                        item.title,
                        style: isClear
                            ? TextStyle(color: colorScheme.error)
                            : null,
                      ),
                      subtitle: Text(item.subtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        final ok =
                            await WindowService.triggerMacLiveActivityDemo(
                              item.kind,
                            );
                        if (!mounted) return;
                        if (ok) {
                          AppSnackBars.success(
                            context,
                            isClear ? '已清除所有菜单栏实时活动' : '已发送「${item.title}」示例',
                          );
                        } else {
                          AppSnackBars.error(context, '触发失败，请确认已开启菜单栏实时活动');
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTile({required String targetId, required Widget child}) {
    return AppSettingsHighlightedTile(
      targetId: targetId,
      highlightTarget: highlightTarget,
      itemKeys: _itemKeys,
      borderRadius: BorderRadius.zero,
      child: child,
    );
  }

  Widget _buildToggleCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool?>? onChanged,
  }) {
    return SettingsToggleCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      value: value,
      onChanged: onChanged == null ? null : (value) => onChanged(value),
    );
  }

  // --- Desktop Renderer Methods ---
  Future<void> _selectDesktopRenderer(DesktopFlutterRenderer renderer) async {
    if (_desktopRendererSaving || !_desktopRendererLoaded) return;
    if (renderer == _desktopRenderer) return;

    setState(() => _desktopRendererSaving = true);
    try {
      await DesktopRendererPreference.save(renderer);
      if (!mounted) return;
      setState(() => _desktopRenderer = renderer);
      AppSnackBars.showSnackBar(
        context,
        SnackBar(
          content: Text(
            AppPlatform.isMacOS
                ? '已保存。完全退出应用并重新启动后生效。'
                : '已保存。完全退出应用并重新启动后，主窗口和灵动岛会使用新引擎。',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      AppSnackBars.showSnackBar(
        context,
        SnackBar(content: Text('保存渲染引擎失败：$error')),
      );
    } finally {
      if (mounted) setState(() => _desktopRendererSaving = false);
    }
  }

  Widget _buildDesktopRendererSection(
    ColorScheme colorScheme, {
    required String targetId,
    required bool isMacOS,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AppSettingsSection(
        title: '图形渲染',
        headerPadding: const EdgeInsets.only(left: 8, bottom: 8, top: 0),
        children: [
          _buildTile(
            targetId: targetId,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.memory_outlined,
                    color: colorScheme.primary,
                  ),
                  title: const Text('Flutter 渲染引擎'),
                  subtitle: Text(
                    DesktopRendererPreference.labelFor(
                      _desktopRenderer,
                      isMacOS: isMacOS,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<DesktopFlutterRenderer>(
                      segments: const [
                        ButtonSegment(
                          value: DesktopFlutterRenderer.skia,
                          label: Text('Skia'),
                        ),
                        ButtonSegment(
                          value: DesktopFlutterRenderer.impeller,
                          label: Text('Impeller'),
                        ),
                      ],
                      selected: {_desktopRenderer},
                      onSelectionChanged:
                          !_desktopRendererLoaded || _desktopRendererSaving
                          ? null
                          : (selection) {
                              if (selection.isNotEmpty) {
                                _selectDesktopRenderer(selection.first);
                              }
                            },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isMacOS
                          ? '切换后需完全退出并重新启动应用生效；如开启 Impeller 后遇卡死或显示异常可切回 Skia。'
                          : '切换后需完全退出并重新启动应用；新引擎也会应用到灵动岛。',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTaiDatabase() async {
    final pickedFile = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['db', 'sqlite'],
      dialogTitle: '选择 Tai 数据库文件',
    );
    if (pickedFile?.path == null) return;

    final path = pickedFile!.path!;
    final valid = await TaiService.validateDb(path);

    if (!valid) {
      if (mounted) {
        AppSnackBars.error(context, '❌ 无效的 Tai 数据库文件');
      }
      return;
    }

    await TaiService.saveDbPath(path);
    if (!mounted) return;
    setState(() => _taiDbPath = path);

    AppSnackBars.success(context, '✅ 数据库路径已保存');
  }

  void _showIslandPriorityDialog() async {
    final changed = await showAppDialog<bool>(
      context: context,
      builder: (context) => const IslandPriorityDialog(),
    );
    if (changed == true) {
      if (mounted) {
        AppSnackBars.success(context, '✅ 灵动岛优先级已更新');
      }
      FloatWindowService.invalidateCache();
      _priorityRefreshTimer?.cancel();
      _priorityRefreshTimer = Timer(
        const Duration(milliseconds: 300),
        () async {
          _priorityRefreshTimer = null;
          if (!mounted) return;
          try {
            await FloatWindowService.update();
          } catch (e) {
            debugPrint('[Settings] Island priority refresh failed: $e');
          }
        },
      );
    }
  }

  // --- Android Methods ---
  Future<void> _checkAndOpenLiveUpdates() async {
    try {
      final result = await _permissionCoordinator.request(
        AppPermissionKind.liveUpdates,
      );
      if (!mounted) return;
      if (result.cancelledByUser) {
        setState(() => _liveUpdatesStatus = "用户暂未允许实时通知权限");
      } else if (result.granted) {
        setState(() => _liveUpdatesStatus = "✅ 已拥有实时通知权限");
      } else {
        setState(() => _liveUpdatesStatus = "权限仍未开启");
        AppSnackBars.warning(context, '尚未开启"推广的通知/实时更新"权限');
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _liveUpdatesStatus = "检测失败: '${e.message}'.");
      }
    }
  }

  Future<void> _checkIslandSupport() async {
    try {
      final bool result = await platform.invokeMethod('checkIslandSupport');
      if (!mounted) return;
      setState(() {
        if (result) {
          _islandStatus = "✅ 设备已支持超级岛！";
        } else {
          _islandStatus = "❌ 不支持，或未开启状态栏显示权限";
        }
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _islandStatus = "检测失败: '${e.message}'.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final String pageTitle = AppPlatform.isWindows
        ? 'Windows 专属设置'
        : (AppPlatform.isAndroid
              ? 'Android 专属整合'
              : (AppPlatform.isMacOS ? 'macOS 专属设置' : '平台专属设置'));

    return Scaffold(
      extendBodyBehindAppBar: !widget.isEmbedded,
      appBar: widget.isEmbedded
          ? null
          : FloatingGlassAppBar(
              flexibleSpace: const FloatingGlassTopBarBackground(),
              title: Text(pageTitle),
            ),
      body: floatingGlassSettingsBody(
        context,
        standalone: !widget.isEmbedded,
        child: ListView(
          padding: EdgeInsets.only(
            top: widget.isEmbedded
                ? 0
                : floatingGlassSettingsContentTopInset(context),
          ),
          children: [
            if (!AppPlatform.isWindows &&
                !AppPlatform.isAndroid &&
                !AppPlatform.isMacOS) ...[
              const AppEmptyState(
                icon: Icons.stars_rounded,
                title: '当前平台无专属设置',
                message: '您的设备正在以最佳状态运行该应用，无需任何额外配置即可享受全部核心功能。',
                padding: EdgeInsets.only(top: 100, left: 32, right: 32),
              ),
            ],
            if (AppPlatform.isWindows) ...[
              _buildDesktopRendererSection(
                colorScheme,
                targetId: 'windows_renderer',
                isMacOS: false,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppSettingsSection(
                  title: '屏幕时间统计',
                  headerPadding: const EdgeInsets.only(
                    left: 8,
                    bottom: 8,
                    top: 0,
                  ),
                  children: [
                    _buildTile(
                      targetId: 'tai_db',
                      child: ListTile(
                        leading: Icon(
                          Icons.timer_outlined,
                          color: colorScheme.primary,
                        ),
                        title: const Text('Tai 屏幕时间数据库'),
                        subtitle: Text(
                          _taiDbPath.isEmpty
                              ? '未设置，点击选择 data.db 文件'
                              : _taiDbPath,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: _taiDbPath.isEmpty
                                ? colorScheme.cdtWarning
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: const Icon(Icons.folder_open_outlined),
                        onTap: _pickTaiDatabase,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppSettingsSection(
                  title: '桌面挂件设置',
                  headerPadding: const EdgeInsets.only(
                    left: 8,
                    bottom: 8,
                    top: 0,
                  ),
                  children: [
                    _buildTile(
                      targetId: 'float_window_style',
                      child: _buildToggleCard(
                        title: '桌面灵动岛',
                        subtitle: '开启灵动岛式浮动窗口',
                        icon: Icons.layers_outlined,
                        value: _floatWindowStyle != 2,
                        onChanged: (val) async {
                          int newStyle = (val ?? false) ? 1 : 2;
                          if (!mounted) return;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              setState(() => _floatWindowStyle = newStyle);
                            }
                          });
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setInt('float_window_style', newStyle);
                          if (newStyle == 2) {
                            try {
                              IslandDataProvider().invalidateCache();
                              IslandManagerBridge.clearIslandCache('island-1');
                            } catch (_) {
                              // Ignore cleanup failures; the setting value was saved.
                            }
                          } else {
                            try {
                              IslandDataProvider().invalidateCache();
                              IslandManagerBridge.clearIslandCache('island-1');
                              await IslandManagerBridge.createIsland(
                                'island-1',
                              );
                            } catch (_) {
                              // Ignore stale island window errors during style changes.
                            }
                            try {
                              await FloatWindowService.update(forceReset: true);
                            } catch (_) {
                              // The next island refresh will retry if this update fails.
                            }
                          }
                        },
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'force_refresh',
                      child: ListTile(
                        leading: Icon(
                          Icons.refresh,
                          color: colorScheme.primary,
                        ),
                        title: const Text('强制刷新悬浮窗位置'),
                        subtitle: const Text('将灵动岛悬浮窗重置到屏幕中央'),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await StorageService.saveIslandBounds(
                                'island-1',
                                {},
                              );
                            } catch (_) {}
                            try {
                              IslandDataProvider().invalidateCache();
                            } catch (_) {}
                            try {
                              IslandManagerBridge.clearIslandCache('island-1');
                            } catch (_) {}
                            try {
                              await FloatWindowService.update(forceReset: true);
                            } catch (_) {}
                          },
                          child: const Text('强制刷新'),
                        ),
                      ),
                    ),
                    if (_floatWindowStyle != 2) ...[
                      const AppSettingsDivider(),
                      _buildTile(
                        targetId: 'island_priority',
                        child: ListTile(
                          leading: Icon(
                            Icons.priority_high,
                            color: colorScheme.primary,
                          ),
                          title: const Text('灵动岛优先级设置'),
                          subtitle: const Text('配置哪些应用可以抢占灵动岛显示'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _showIslandPriorityDialog,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (AppPlatform.isAndroid) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppSettingsSection(
                  title: 'Android 系统特性',
                  headerPadding: const EdgeInsets.only(
                    left: 8,
                    bottom: 8,
                    top: 0,
                  ),
                  children: [
                    _buildTile(
                      targetId: 'live_updates',
                      child: ListTile(
                        leading: Icon(
                          Icons.update,
                          color: colorScheme.cdtSuccess,
                        ),
                        title: const Text('Android 16 实时活动 (Live Updates)'),
                        subtitle: Text(
                          _liveUpdatesStatus,
                          style: TextStyle(
                            color: _liveUpdatesStatus.contains('✅')
                                ? colorScheme.cdtSuccess
                                : colorScheme.cdtWarning,
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _checkAndOpenLiveUpdates,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'island_support',
                      child: ListTile(
                        leading: Icon(
                          Icons.phone_android,
                          color: colorScheme.primary,
                        ),
                        title: const Text('检测状态栏超级岛支持 (OriginOS/ColorOS等)'),
                        subtitle: Text(
                          _islandStatus,
                          style: TextStyle(
                            color: _islandStatus.contains('✅')
                                ? colorScheme.cdtSuccess
                                : colorScheme.cdtWarning,
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _checkIslandSupport,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (AppPlatform.isMacOS) ...[
              _buildDesktopRendererSection(
                colorScheme,
                targetId: 'macos_renderer',
                isMacOS: true,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppSettingsSection(
                  title: 'Mac 灵动岛',
                  headerPadding: const EdgeInsets.only(
                    left: 8,
                    bottom: 8,
                    top: 0,
                  ),
                  children: [
                    _buildTile(
                      targetId: 'mac_status_bar',
                      child: _buildToggleCard(
                        title: '启用刘海灵动岛',
                        subtitle: '专注时在屏幕顶部显示倒计时，菜单栏不再显示应用图标',
                        icon: Icons.call_to_action_rounded,
                        value: _macIslandEnabled,
                        onChanged: (val) async {
                          final isEnabled = val ?? false;
                          if (!mounted) return;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              setState(() => _macIslandEnabled = isEnabled);
                            }
                          });
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool(
                            'macos_island_enabled',
                            isEnabled,
                          );
                          await prefs.setBool('macos_tray_icon_enabled', false);
                          final autoSwitchLive =
                              _macLiveActivitiesAutoSwitch &&
                              _macLiveActivitiesSupported;
                          if (autoSwitchLive) {
                            final nextLive = !isEnabled;
                            await prefs.setBool(
                              WindowService.macLiveActivitiesPrefKey,
                              nextLive,
                            );
                            if (mounted) {
                              setState(
                                () => _macLiveActivitiesEnabled = nextLive,
                              );
                            }
                          }
                          await WindowService.configureMacIsland();
                          if (autoSwitchLive) {
                            await WindowService.configureMacLiveActivities();
                          }
                          if (!isEnabled &&
                              !_macLiveActivitiesEnabled &&
                              !_macLiveActivitiesAutoSwitch) {
                            MacPomodoroStatusBarService.clearNative();
                          } else {
                            await MacPomodoroStatusBarService.syncCurrentStatus();
                            await MacPomodoroStatusBarService.syncOngoingActivity();
                          }
                          if (!context.mounted) return;
                          AppSnackBars.success(
                            context,
                            isEnabled ? 'Mac 灵动岛已开启' : 'Mac 灵动岛已关闭',
                          );
                        },
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_shortcut',
                      child: ListTile(
                        enabled: _macIslandEnabled,
                        leading: Icon(
                          Icons.keyboard_command_key_rounded,
                          color: _macIslandEnabled
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        title: const Text('隐藏/恢复灵动岛快捷键'),
                        subtitle: Text(
                          _macIslandShortcut.isEmpty
                              ? '未设置；设置全局快捷键后可临时让出菜单栏空间'
                              : '按 ${_macIslandShortcut.displayText} 隐藏，再按一次恢复',
                        ),
                        trailing: OutlinedButton(
                          onPressed: _macIslandEnabled
                              ? _editMacIslandShortcut
                              : null,
                          child: Text(_macIslandShortcut.isEmpty ? '设置' : '修改'),
                        ),
                        onTap: _macIslandEnabled
                            ? _editMacIslandShortcut
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_reminders',
                      child: _buildToggleCard(
                        title: '在灵动岛显示提醒',
                        subtitle: '待办、课程和计划到点时自动展开，支持稍后提醒',
                        icon: Icons.notifications_active_outlined,
                        value: _macIslandRemindersEnabled,
                        onChanged: _macIslandEnabled
                            ? (val) async {
                                final isEnabled = val ?? false;
                                if (!mounted) return;
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(
                                      () => _macIslandRemindersEnabled =
                                          isEnabled,
                                    );
                                  }
                                });
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setBool(
                                  'macos_island_reminders_enabled',
                                  isEnabled,
                                );
                                await WindowService.configureMacIsland();
                                if (isEnabled) {
                                  final reminders =
                                      await NotificationService.getScheduledReminders();
                                  await MacPomodoroStatusBarService.scheduleIslandReminders(
                                    reminders,
                                    clearFirst: true,
                                    restoring: true,
                                  );
                                } else {
                                  MacPomodoroStatusBarService.clearIslandReminders();
                                }
                              }
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_clipboard_links',
                      child: _buildToggleCard(
                        title: '检测剪贴板网址',
                        subtitle: '复制网页链接时短暂展开灵动岛，可确认后用浏览器打开',
                        icon: Icons.link_rounded,
                        value: _macIslandClipboardLinksEnabled,
                        onChanged: _macIslandEnabled
                            ? (val) async {
                                final isEnabled = val ?? false;
                                if (!mounted) return;
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(
                                      () => _macIslandClipboardLinksEnabled =
                                          isEnabled,
                                    );
                                  }
                                });
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setBool(
                                  'macos_island_clipboard_links_enabled',
                                  isEnabled,
                                );
                                await WindowService.configureMacIsland();
                              }
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_clipboard_browser',
                      child: ListTile(
                        enabled: _macIslandEnabled,
                        leading: Icon(
                          Icons.language_rounded,
                          color: _macIslandEnabled
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        title: const Text('剪贴板网址默认浏览器'),
                        subtitle: Text(
                          _macIslandBrowsers.isEmpty
                              ? '未检测到可用浏览器'
                              : '复制网址时默认使用 ${_macIslandBrowserName(_macIslandDefaultBrowserId)}，展开灵动岛后仍可临时切换',
                        ),
                        trailing: SizedBox(
                          width: 170,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value:
                                  _macIslandBrowsers.any(
                                    (browser) =>
                                        browser['id'] ==
                                        _macIslandDefaultBrowserId,
                                  )
                                  ? _macIslandDefaultBrowserId
                                  : null,
                              hint: const Text('选择浏览器'),
                              items: _macIslandBrowsers.map((browser) {
                                final id = browser['id'];
                                return DropdownMenuItem<String>(
                                  value: id,
                                  child: Text(
                                    browser['name'] ?? '',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged:
                                  _macIslandEnabled &&
                                      _macIslandBrowsers.isNotEmpty
                                  ? _selectMacIslandDefaultBrowser
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_test',
                      child: ListTile(
                        enabled:
                            _macIslandEnabled && _macIslandRemindersEnabled,
                        leading: Icon(
                          Icons.play_circle_outline_rounded,
                          color: _macIslandEnabled && _macIslandRemindersEnabled
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        title: const Text('测试灵动岛提醒'),
                        subtitle: const Text('立即显示一条测试提醒，用于检查位置和交互'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _macIslandEnabled && _macIslandRemindersEnabled
                            ? () async {
                                await MacPomodoroStatusBarService.showTestReminder();
                              }
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_island_without_notch',
                      child: _buildToggleCard(
                        title: '无刘海屏幕也显示',
                        subtitle: '在外接显示器或无刘海 Mac 顶部显示居中胶囊',
                        icon: Icons.desktop_mac_rounded,
                        value: _macIslandShowWithoutNotch,
                        onChanged: _macIslandEnabled
                            ? (val) async {
                                final isEnabled = val ?? false;
                                if (!mounted) return;
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(
                                      () => _macIslandShowWithoutNotch =
                                          isEnabled,
                                    );
                                  }
                                });
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setBool(
                                  'macos_island_show_without_notch',
                                  isEnabled,
                                );
                                await WindowService.configureMacIsland();
                              }
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppSettingsSection(
                  title: 'macOS 系统实时活动',
                  headerPadding: const EdgeInsets.only(
                    left: 8,
                    bottom: 8,
                    top: 0,
                  ),
                  children: [
                    _buildTile(
                      targetId: 'mac_live_activities',
                      child: _buildToggleCard(
                        title: '启用菜单栏实时活动',
                        subtitle: !_macLiveActivitiesSupported
                            ? '需要 macOS 27.3 及以上版本才支持系统顶部实时活动'
                            : (_macLiveActivitiesEnabled &&
                                      !_macLiveActivitiesSystemEnabled
                                  ? '系统权限未开启，请前往「系统设置 → 菜单栏 → 实时活动」允许本应用'
                                  : '在顶部菜单栏原生显示专注、进行中日程/课程、到点提醒与剪贴板网址，与刘海灵动岛独立控制'),
                        icon: Icons.bolt_rounded,
                        value:
                            _macLiveActivitiesSupported &&
                            _macLiveActivitiesEnabled,
                        onChanged: _macLiveActivitiesSupported
                            ? (val) async {
                                final isEnabled = val ?? false;
                                if (!mounted) return;
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(
                                      () =>
                                          _macLiveActivitiesEnabled = isEnabled,
                                    );
                                  }
                                });
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setBool(
                                  WindowService.macLiveActivitiesPrefKey,
                                  isEnabled,
                                );
                                if (_macLiveActivitiesAutoSwitch) {
                                  final nextIsland = !isEnabled;
                                  await prefs.setBool(
                                    'macos_island_enabled',
                                    nextIsland,
                                  );
                                  if (mounted) {
                                    setState(
                                      () => _macIslandEnabled = nextIsland,
                                    );
                                  }
                                  await WindowService.configureMacIsland();
                                }
                                await WindowService.configureMacLiveActivities();
                                if (isEnabled || _macIslandEnabled) {
                                  await MacPomodoroStatusBarService.syncCurrentStatus();
                                  await MacPomodoroStatusBarService.syncOngoingActivity();
                                } else {
                                  MacPomodoroStatusBarService.clearNative();
                                }
                                final status =
                                    await WindowService.getMacLiveActivitiesStatus();
                                if (mounted) {
                                  setState(() {
                                    _macLiveActivitiesSupported =
                                        status['supported'] == true;
                                    _macLiveActivitiesSystemEnabled =
                                        status['systemEnabled'] != false;
                                  });
                                }
                                if (!context.mounted) return;
                                AppSnackBars.success(
                                  context,
                                  isEnabled ? '菜单栏实时活动已开启' : '菜单栏实时活动已关闭',
                                );
                              }
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_live_activities_auto_switch',
                      child: _buildToggleCard(
                        title: '关闭灵动岛时自动切换至菜单栏',
                        subtitle: '关闭或用快捷键隐藏刘海灵动岛时自动开启菜单栏实时活动，恢复灵动岛时自动关闭',
                        icon: Icons.swap_horiz_rounded,
                        value:
                            _macLiveActivitiesSupported &&
                            _macLiveActivitiesAutoSwitch,
                        onChanged: _macLiveActivitiesSupported
                            ? (val) async {
                                final enabled = val ?? false;
                                final nextLive = enabled
                                    ? !_macIslandEnabled
                                    : _macLiveActivitiesEnabled;
                                if (!mounted) return;
                                setState(() {
                                  _macLiveActivitiesAutoSwitch = enabled;
                                  _macLiveActivitiesEnabled = nextLive;
                                });
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setBool(
                                  WindowService
                                      .macLiveActivitiesAutoSwitchPrefKey,
                                  enabled,
                                );
                                if (enabled) {
                                  await prefs.setBool(
                                    WindowService.macLiveActivitiesPrefKey,
                                    nextLive,
                                  );
                                }
                                await WindowService.configureMacLiveActivities();
                                if (enabled) {
                                  await MacPomodoroStatusBarService.syncCurrentStatus();
                                  await MacPomodoroStatusBarService.syncOngoingActivity();
                                }
                                if (!context.mounted) return;
                                AppSnackBars.success(
                                  context,
                                  enabled ? '已开启自动切换' : '已关闭自动切换',
                                );
                              }
                            : null,
                      ),
                    ),
                    const AppSettingsDivider(),
                    _buildTile(
                      targetId: 'mac_live_activities_demo',
                      child: ListTile(
                        enabled:
                            _macLiveActivitiesSupported &&
                            _macLiveActivitiesEnabled,
                        leading: Icon(
                          Icons.science_outlined,
                          color:
                              _macLiveActivitiesSupported &&
                                  _macLiveActivitiesEnabled
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        title: const Text('测试菜单栏实时活动'),
                        subtitle: const Text('一键预览专注、课程、待办、到点提醒、剪贴板网址样式与按钮'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap:
                            _macLiveActivitiesSupported &&
                                _macLiveActivitiesEnabled
                            ? _showMacLiveActivityDemoSheet
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MacIslandShortcut {
  const _MacIslandShortcut({
    required this.key,
    required this.command,
    required this.option,
    required this.control,
    required this.shift,
  });

  const _MacIslandShortcut.empty()
    : key = '',
      command = false,
      option = false,
      control = false,
      shift = false;

  final String key;
  final bool command;
  final bool option;
  final bool control;
  final bool shift;

  bool get isEmpty => key.isEmpty;
  bool get hasGlobalModifier => command || option || control;

  String get displayText {
    if (isEmpty) return '未设置';
    final buffer = StringBuffer();
    if (control) buffer.write('⌃');
    if (option) buffer.write('⌥');
    if (shift) buffer.write('⇧');
    if (command) buffer.write('⌘');
    buffer.write(key);
    return buffer.toString();
  }
}

class _MacIslandShortcutDialog extends StatefulWidget {
  const _MacIslandShortcutDialog({required this.initialShortcut});

  final _MacIslandShortcut initialShortcut;

  @override
  State<_MacIslandShortcutDialog> createState() =>
      _MacIslandShortcutDialogState();
}

class _MacIslandShortcutDialogState extends State<_MacIslandShortcutDialog> {
  static final RegExp _singleCharacterKeyPattern = RegExp(r'^[A-Z0-9]$');
  static final RegExp _functionKeyPattern = RegExp(r'^F(?:[1-9]|1[0-2])$');

  late final FocusNode _focusNode;
  late _MacIslandShortcut _shortcut;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'macIslandShortcutRecorder');
    _shortcut = widget.initialShortcut;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  String? _normalizedKey(LogicalKeyboardKey logicalKey) {
    final label = logicalKey.keyLabel.toUpperCase();
    if (_singleCharacterKeyPattern.hasMatch(label)) return label;
    if (_functionKeyPattern.hasMatch(label)) return label;
    return null;
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final key = _normalizedKey(event.logicalKey);
    if (key == null) return;

    final keyboard = HardwareKeyboard.instance;
    final shortcut = _MacIslandShortcut(
      key: key,
      command: keyboard.isMetaPressed,
      option: keyboard.isAltPressed,
      control: keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
    );
    if (!shortcut.hasGlobalModifier) {
      setState(() => _validationMessage = '请至少同时按住 ⌘、⌥ 或 ⌃ 中的一个；⇧ 不能单独使用');
      return;
    }
    setState(() {
      _shortcut = shortcut;
      _validationMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('设置灵动岛快捷键'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('按下“修饰键 + 字母、数字或 F1–F12”。快捷键在其他 App 中也能使用。'),
            const SizedBox(height: 16),
            KeyboardListener(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: _handleKeyEvent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _focusNode.requestFocus,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _focusNode.hasFocus
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                      width: 2,
                    ),
                  ),
                  child: Text(
                    _shortcut.isEmpty ? '请按快捷键' : _shortcut.displayText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: _shortcut.isEmpty
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
            if (_validationMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _validationMessage!,
                style: TextStyle(color: colorScheme.error, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!widget.initialShortcut.isEmpty)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _MacIslandShortcut.empty()),
            child: const Text('清除'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _shortcut.isEmpty
              ? null
              : () => Navigator.pop(context, _shortcut),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
