import 'dart:async';

import 'package:flutter/material.dart';

import 'package:countdown_todo/widgets/app_motion.dart';

import '../../../services/api_service.dart';
import '../../../utils/app_dialogs.dart';
import '../../../utils/calendar_date_math.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/floating_bottom_bar.dart';
import '../huawei/htc_credentials.dart';
import '../huawei/htc_credentials_store.dart';
import '../huawei/huawei_autofill_dialog.dart';
import '../huawei/huawei_health_sync_service.dart';
import '../huawei/huawei_login_screen.dart';
import '../models/wearbar_health_dataset.dart';
import '../models/wearbar_health_status.dart';
import '../services/wearbar_health_service.dart';
import '../widgets/health_activities_tab.dart';
import '../widgets/health_analytics_tab.dart';
import '../widgets/health_calendar_tab.dart';
import '../widgets/health_charts.dart';
import '../widgets/health_dashboard_tab.dart';

enum _HealthNavTab {
  dashboard('仪表盘', Icons.grid_view_rounded),
  analytics('数据分析', Icons.show_chart_rounded),
  activities('运动记录', Icons.directions_run_rounded),
  calendar('日历', Icons.calendar_today_rounded);

  final String label;
  final IconData icon;
  const _HealthNavTab(this.label, this.icon);
}

/// 对齐 macOS WearBar 原生 App 的 4-Tab 健康面板（仪表盘 / 数据分析 / 运动记录 / 日历）。
/// 宽屏采用左侧导航栏 + 右侧主内容区，窄屏采用顶部 Tab 胶囊切换。
class HealthDashboardScreen extends StatefulWidget {
  final String username;
  final WearBarHealthStatus? initialStatus;
  final WearBarHealthDataset? initialDataset;
  final bool isEmbedded;

  const HealthDashboardScreen({
    super.key,
    required this.username,
    this.initialStatus,
    this.initialDataset,
    this.isEmbedded = false,
  });

  @override
  State<HealthDashboardScreen> createState() => _HealthDashboardScreenState();
}

class _HealthDashboardScreenState extends State<HealthDashboardScreen> {
  _HealthNavTab _tab = _HealthNavTab.dashboard;
  WearBarHealthDataset? _dataset;
  HtcCredentials? _credentials;
  bool _needsLogin = false;
  bool _syncing = false;
  String? _selectedActivityId;
  late DateTime _selectedDashboardDate;
  String? _loadingMonthKey;

  @override
  void initState() {
    super.initState();
    _selectedDashboardDate = CalendarDateMath.dateOnly(DateTime.now());
    if (widget.initialDataset != null) {
      _dataset = widget.initialDataset;
    } else if (widget.initialStatus != null) {
      _dataset = _seedFromStatus(widget.initialStatus!);
    }
    WearBarHealthService.datasetRevision.addListener(_onDatasetRevisionChanged);
    unawaited(_initAndSync());
  }

  @override
  void dispose() {
    WearBarHealthService.datasetRevision.removeListener(
      _onDatasetRevisionChanged,
    );
    super.dispose();
  }

  void _onDatasetRevisionChanged() {
    if (!mounted || _syncing) return;
    unawaited(_reloadCachedDataset());
  }

  Future<void> _reloadCachedDataset() async {
    final cached = await WearBarHealthService.loadCachedDataset(
      widget.username,
    );
    if (!mounted || cached == null) return;
    setState(() => _dataset = cached);
  }

  Future<void> _loadConnectionState() async {
    final creds = await HtcCredentialsStore.load(widget.username);
    final needs = await HtcCredentialsStore.needsLogin(widget.username);
    if (!mounted) return;
    setState(() {
      _credentials = creds;
      _needsLogin = needs;
    });
  }

  Future<void> _initAndSync() async {
    await _loadConnectionState();
    if (!mounted) return;
    if (widget.initialDataset == null) {
      final cached = await WearBarHealthService.loadCachedDataset(
        widget.username,
      );
      if (mounted && cached != null) {
        setState(() => _dataset = cached);
      }
    }
    if (!mounted) return;
    final huaweiResult = await HuaweiHealthSyncService.sync(
      context,
      widget.username,
    );
    if (!mounted) return;
    if (huaweiResult.dataset != null) {
      setState(() => _dataset = huaweiResult.dataset);
    }
    if (huaweiResult.status == HuaweiSyncStatus.needsLogin) {
      setState(() => _needsLogin = true);
    } else if (huaweiResult.status == HuaweiSyncStatus.success) {
      await _loadConnectionState();
    }
    await _syncRemote();
  }

  Future<void> _handleRefresh() async {
    if (!mounted || _syncing) return;
    setState(() => _syncing = true);
    try {
      final res = await HuaweiHealthSyncService.sync(
        context,
        widget.username,
        force: true,
      );
      if (!mounted) return;
      if (res.status == HuaweiSyncStatus.success && res.dataset != null) {
        setState(() {
          _dataset = res.dataset;
          _needsLogin = false;
        });
        await _loadConnectionState();
        if (mounted) {
          AppSnackBars.show(
            context,
            '已同步最新华为健康数据',
            type: AppSnackBarType.success,
          );
        }
        return;
      }
      if (res.status == HuaweiSyncStatus.needsLogin) {
        setState(() => _needsLogin = true);
        AppSnackBars.show(
          context,
          res.message ?? '华为登录已过期，请重新登录',
          type: AppSnackBarType.warning,
        );
        return;
      }
      if (res.status == HuaweiSyncStatus.failed) {
        AppSnackBars.show(
          context,
          res.message ?? '抓取华为健康数据失败',
          type: AppSnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
    await _syncRemote();
  }

  Future<void> _openHuaweiLogin() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '连接华为账号'),
        builder: (_) => HuaweiLoginScreen(
          username: widget.username,
          initialUrl: _credentials?.pageUrl,
          isEmbedded: widget.isEmbedded,
        ),
      ),
    );
    if (!mounted || ok != true) return;
    await _loadConnectionState();
    await _handleRefresh();
  }

  Future<void> _openAutofillSettings() async {
    final res = await showHuaweiAutofillDialog(
      context,
      username: widget.username,
    );
    if (!mounted || res == null) return;
    AppSnackBars.show(
      context,
      res.isValid ? '已保存华为自动填充账号至本机钥匙串' : '已清除保存的华为账号',
      type: res.isValid ? AppSnackBarType.success : AppSnackBarType.info,
    );
  }

  Future<void> _disconnectHuawei() async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '断开华为运动健康？',
      message: '将清除本机保存的华为会话凭证，已同步到云端的健康数据不会被删除。',
      confirmLabel: '断开连接',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await HtcCredentialsStore.clear(widget.username);
    if (!mounted) return;
    setState(() {
      _credentials = null;
      _needsLogin = false;
    });
    AppSnackBars.show(context, '已断开华为运动健康连接');
  }

  Future<void> _syncRemote({bool fullSync = false}) async {
    if (!mounted || _syncing) return;
    setState(() => _syncing = true);
    try {
      final updated = await WearBarHealthService.syncDataset(
        widget.username,
        fullSync: fullSync,
      );
      if (mounted && updated != null) {
        setState(() => _dataset = updated);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _openActivity(WearBarActivityRecord activity) {
    setState(() {
      _selectedActivityId = activity.activityId;
      _tab = _HealthNavTab.activities;
    });
  }

  Future<void> _ensureMonthLoaded(DateTime month, {bool force = false}) async {
    final now = DateTime.now();
    final monthStart = DateTime(month.year, month.month, 1);
    if (monthStart.isAfter(now)) return;
    final monthKey = AppTimeFormats.yearMonth(monthStart);
    if (_loadingMonthKey == monthKey) return;
    if (!force && (_dataset?.fetchedMonths.contains(monthKey) ?? false)) {
      return;
    }
    final hasCloudToken = ApiService.getToken()?.isNotEmpty ?? false;
    final hasHuaweiCreds = _credentials?.isValid ?? false;
    if (!hasCloudToken && !hasHuaweiCreds) {
      return;
    }

    setState(() => _loadingMonthKey = monthKey);
    try {
      final updated = await HuaweiHealthSyncService.fetchMonthHistory(
        widget.username,
        monthStart,
        force: force,
      );
      if (mounted && updated != null) {
        setState(() => _dataset = updated);
      }
    } finally {
      if (mounted && _loadingMonthKey == monthKey) {
        setState(() => _loadingMonthKey = null);
      }
    }
  }

  void _selectDashboardDate(DateTime date) {
    final today = CalendarDateMath.dateOnly(DateTime.now());
    final normalized = CalendarDateMath.dateOnly(date);
    final clamped = normalized.isAfter(today) ? today : normalized;
    setState(() => _selectedDashboardDate = clamped);
    unawaited(_ensureMonthLoaded(clamped));
  }

  void _openDateInDashboard(DateTime date) {
    final today = CalendarDateMath.dateOnly(DateTime.now());
    final normalized = CalendarDateMath.dateOnly(date);
    final clamped = normalized.isAfter(today) ? today : normalized;
    setState(() {
      _selectedDashboardDate = clamped;
      _tab = _HealthNavTab.dashboard;
    });
    unawaited(_ensureMonthLoaded(clamped));
  }

  WearBarHealthDataset _seedFromStatus(WearBarHealthStatus status) =>
      WearBarHealthDataset(
        sleepRecords: status.latestSleep != null ? [status.latestSleep!] : [],
        dailyMetrics: [
          if (status.restingHrLatest?.day != null)
            WearBarDailyMetricRow(
              metricType: 'resting_hr',
              day: status.restingHrLatest!.day!,
              avg: status.restingHrLatest!.avg,
              min: status.restingHrLatest!.min,
              max: status.restingHrLatest!.max,
            ),
          if (status.hrvLatest?.day != null)
            WearBarDailyMetricRow(
              metricType: 'hrv',
              day: status.hrvLatest!.day!,
              avg: status.hrvLatest!.avg,
              min: status.hrvLatest!.min,
              max: status.hrvLatest!.max,
              baselineMin: status.hrvLatest!.baselineMin,
              baselineMax: status.hrvLatest!.baselineMax,
            ),
          if (status.trainingLoadLatest?.day != null)
            WearBarDailyMetricRow(
              metricType: 'training_load',
              day: status.trainingLoadLatest!.day!,
              avg: status.trainingLoadLatest!.avg,
              max: status.trainingLoadLatest!.max,
            ),
        ],
        athleticPerformance: status.athleticPerformance,
        bodySnapshot: status.bodySnapshot,
        lastSyncedAt: status.lastSync?.syncedAt,
      );

  Color _tabAccent(_HealthNavTab tab, HealthPalette palette) => switch (tab) {
    _HealthNavTab.dashboard => palette.loadRose,
    _HealthNavTab.analytics => palette.purple,
    _HealthNavTab.activities => palette.orange,
    _HealthNavTab.calendar => palette.teal,
  };

  Widget _buildFloatingBottomBar() => FloatingBottomNavigationBar(
    mobilePortraitOnly: false,
    selectedIndex: _tab.index,
    onTabSelected: (index) {
      if (index < 0 || index >= _HealthNavTab.values.length) return;
      setState(() => _tab = _HealthNavTab.values[index]);
    },
    items: [
      for (final item in _HealthNavTab.values)
        FloatingBottomNavigationItem(icon: item.icon, label: item.label),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final palette = HealthPalette.of(context);
    final ds = _dataset ?? const WearBarHealthDataset();
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final topBarHeight = floatingGlassTopBarHeight(context);

    final syncDt = ds.lastSyncedDateTime;
    final syncText = _syncing
        ? '同步中…'
        : (syncDt != null ? '已同步 ${AppTimeFormats.clock(syncDt)}' : '未同步');

    Widget buildTabBody({
      required double topPadding,
      required double bottomPadding,
    }) => AppEntrance(
      key: ValueKey(_tab),
      card: false,
      offset: const Offset(0, 6),
      child: switch (_tab) {
        _HealthNavTab.dashboard => HealthDashboardTab(
          dataset: ds,
          selectedDate: _selectedDashboardDate,
          isLoadingHistory: _loadingMonthKey != null,
          onSelectDate: _selectDashboardDate,
          topPadding: topPadding,
          bottomPadding: bottomPadding,
          onOpenActivities: () =>
              setState(() => _tab = _HealthNavTab.activities),
          onSelectActivity: _openActivity,
        ),
        _HealthNavTab.analytics => HealthAnalyticsTab(
          dataset: ds,
          topPadding: topPadding,
          bottomPadding: bottomPadding,
        ),
        _HealthNavTab.activities => HealthActivitiesTab(
          dataset: ds,
          topPadding: topPadding,
          bottomPadding: bottomPadding,
          initialActivityId: _selectedActivityId,
        ),
        _HealthNavTab.calendar => HealthCalendarTab(
          dataset: ds,
          loadingMonthKey: _loadingMonthKey,
          onMonthChanged: _ensureMonthLoaded,
          onOpenDayInDashboard: _openDateInDashboard,
          topPadding: topPadding,
          bottomPadding: bottomPadding,
          onSelectActivity: _openActivity,
        ),
      },
    );

    if (widget.isEmbedded) {
      const embeddedTopFadeHeight = 48.0;
      return Scaffold(
        extendBody: true,
        backgroundColor: cs.surface,
        bottomNavigationBar: _buildFloatingBottomBar(),
        body: Stack(
          children: [
            FloatingGlassTopBarContentFade(
              topBarHeight: embeddedTopFadeHeight,
              child: Align(
                alignment: Alignment.topLeft,
                child: buildTabBody(
                  topPadding: embeddedTopFadeHeight + 4,
                  bottomPadding: 108,
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.watch_outlined,
                      size: 20,
                      color: _needsLogin
                          ? cs.error
                          : (_credentials != null ? palette.green : cs.primary),
                    ),
                    tooltip: '华为运动健康连接',
                    onSelected: (value) {
                      if (value == 'relogin') _openHuaweiLogin();
                      if (value == 'autofill') _openAutofillSettings();
                      if (value == 'disconnect') _disconnectHuawei();
                    },
                    itemBuilder: (_) => [
                      if (_credentials != null && !_needsLogin)
                        PopupMenuItem(
                          enabled: false,
                          child: Text(
                            '已连接 · ${AppTimeFormats.compactDateTime(_credentials!.capturedAt)}',
                          ),
                        ),
                      PopupMenuItem(
                        value: 'relogin',
                        child: Text(_credentials != null ? '重新登录华为' : '连接华为账号'),
                      ),
                      const PopupMenuItem(
                        value: 'autofill',
                        child: Text('自动填充账号设置'),
                      ),
                      if (_credentials != null)
                        const PopupMenuItem(
                          value: 'disconnect',
                          child: Text('断开华为连接'),
                        ),
                    ],
                  ),
                  Text(
                    syncText,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  IconButton(
                    onPressed: _syncing ? null : _handleRefresh,
                    icon: _syncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: '刷新并同步',
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (wide) {
      return Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 左侧原生风格侧边栏
              Container(
                width: 216,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  border: Border(
                    right: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back_rounded),
                            tooltip: '返回',
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '健康',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: _syncing ? null : _handleRefresh,
                            icon: _syncing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 20),
                            tooltip: '刷新并同步',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final item in _HealthNavTab.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        child: _SidebarNavItem(
                          label: item.label,
                          icon: item.icon,
                          iconColor: _tabAccent(item, palette),
                          selected: _tab == item,
                          onTap: () => setState(() => _tab = item),
                        ),
                      ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: _HuaweiConnectionTile(
                        credentials: _credentials,
                        needsLogin: _needsLogin,
                        onConnect: _openHuaweiLogin,
                        onAutofill: _openAutofillSettings,
                        onDisconnect: _disconnectHuawei,
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: cs.outlineVariant.withValues(alpha: 0.4),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _syncing
                                  ? palette.orange
                                  : (syncDt != null
                                        ? palette.green
                                        : cs.outline),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              syncText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: buildTabBody(topPadding: 12, bottomPadding: 28),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      backgroundColor: cs.surface,
      appBar: FloatingGlassAppBar(
        title: const Text('身体健康'),
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: const FloatingGlassTopBarBackground(),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(
              child: Text(
                syncText,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          if (_credentials != null && !_needsLogin)
            PopupMenuButton<String>(
              icon: Icon(Icons.watch_outlined, color: palette.green),
              tooltip: '华为运动健康连接',
              onSelected: (value) {
                if (value == 'relogin') _openHuaweiLogin();
                if (value == 'autofill') _openAutofillSettings();
                if (value == 'disconnect') _disconnectHuawei();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  enabled: false,
                  child: Text(
                    '已连接 · ${AppTimeFormats.compactDateTime(_credentials!.capturedAt)}',
                  ),
                ),
                const PopupMenuItem(value: 'relogin', child: Text('重新登录华为')),
                const PopupMenuItem(value: 'autofill', child: Text('自动填充账号设置')),
                const PopupMenuItem(value: 'disconnect', child: Text('断开华为连接')),
              ],
            )
          else
            IconButton(
              onPressed: _openHuaweiLogin,
              icon: Icon(
                Icons.watch_outlined,
                color: _needsLogin ? cs.error : cs.primary,
              ),
              tooltip: _needsLogin ? '重新登录华为' : '连接华为',
            ),
          IconButton(
            onPressed: _syncing ? null : _handleRefresh,
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: '刷新数据',
          ),
        ],
      ),
      bottomNavigationBar: _buildFloatingBottomBar(),
      body: FloatingGlassTopBarContentFade(
        topBarHeight: topBarHeight,
        child: Align(
          alignment: Alignment.topLeft,
          child: buildTabBody(topPadding: topBarHeight + 8, bottomPadding: 108),
        ),
      ),
    );
  }
}

class _HuaweiConnectionTile extends StatelessWidget {
  final HtcCredentials? credentials;
  final bool needsLogin;
  final VoidCallback onConnect;
  final VoidCallback onAutofill;
  final VoidCallback onDisconnect;

  const _HuaweiConnectionTile({
    required this.credentials,
    required this.needsLogin,
    required this.onConnect,
    required this.onAutofill,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final palette = HealthPalette.of(context);
    final creds = credentials;
    final connected = creds != null && !needsLogin;
    final title = needsLogin ? '重新登录华为' : (connected ? '华为已连接' : '连接华为');
    final subtitle = needsLogin
        ? '会话已过期，点击重登'
        : (connected
              ? '凭证获取于 ${AppTimeFormats.compactDateTime(creds.capturedAt)}'
              : '登录训练营直连抓取');
    final accent = needsLogin
        ? cs.error
        : (connected ? palette.green : cs.primary);

    return AppHover(
      child: AppEntrance(
        key: ValueKey((connected, needsLogin)),
        card: false,
        offset: const Offset(0, 3),
        child: Material(
          color: accent.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onConnect,
            onLongPress: creds != null ? onDisconnect : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.watch_outlined, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (creds != null)
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: cs.onSurfaceVariant,
                      ),
                      onSelected: (v) {
                        if (v == 'relogin') onConnect();
                        if (v == 'autofill') onAutofill();
                        if (v == 'disconnect') onDisconnect();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'relogin', child: Text('重新登录华为')),
                        PopupMenuItem(
                          value: 'autofill',
                          child: Text('自动填充账号设置'),
                        ),
                        PopupMenuItem(
                          value: 'disconnect',
                          child: Text('断开华为连接'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppHover(
      child: AppEntrance(
        key: ValueKey(selected),
        card: false,
        offset: const Offset(0, 3),
        child: Material(
          color: selected ? cs.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: selected
                          ? cs.onPrimary.withValues(alpha: 0.2)
                          : iconColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      icon,
                      size: 15,
                      color: selected ? cs.onPrimary : iconColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: selected ? cs.onPrimary : cs.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
