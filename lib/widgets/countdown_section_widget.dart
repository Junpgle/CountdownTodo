import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'dart:ui';

import 'package:countdown_todo/models.dart';
import 'package:countdown_todo/models/home_section_display_options.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:countdown_todo/services/api_service.dart';
import 'package:countdown_todo/services/home_display_settings_service.dart';
import 'package:countdown_todo/screens/historical_countdowns_screen.dart';
import 'package:countdown_todo/screens/app_board_screen.dart';

import '../services/notification_service.dart';
import '../services/pomodoro_sync_service.dart';
import '../services/power_save_mode_service.dart';
import '../widgets/home_sections.dart';
import '../widgets/floating_glass_control.dart';
import '../utils/android_energy_policy.dart';
import '../utils/calendar_date_math.dart';
import '../utils/page_transitions.dart';
import 'optional_liquid_glass_surface.dart';
import 'version_history_sheet.dart';
import '../utils/app_dialogs.dart';
import '../utils/time_utils.dart';

class _CountdownDerivedInput {
  const _CountdownDerivedInput({
    required this.item,
    required this.id,
    required this.teamUuid,
    required this.teamName,
    required this.targetDateMicros,
    required this.targetDateIsUtc,
    required this.targetDateYear,
    required this.targetDateMonth,
    required this.targetDateDay,
    required this.targetDateHour,
    required this.targetDateMinute,
    required this.targetDateSecond,
    required this.targetDateMillisecond,
    required this.targetDateMicrosecond,
    required this.targetDateOffsetSeconds,
  });

  factory _CountdownDerivedInput.from(CountdownItem item) {
    final targetDate = item.targetDate;
    return _CountdownDerivedInput(
      item: item,
      id: item.id,
      teamUuid: item.teamUuid,
      teamName: item.teamName,
      targetDateMicros: targetDate.microsecondsSinceEpoch,
      targetDateIsUtc: targetDate.isUtc,
      targetDateYear: targetDate.year,
      targetDateMonth: targetDate.month,
      targetDateDay: targetDate.day,
      targetDateHour: targetDate.hour,
      targetDateMinute: targetDate.minute,
      targetDateSecond: targetDate.second,
      targetDateMillisecond: targetDate.millisecond,
      targetDateMicrosecond: targetDate.microsecond,
      targetDateOffsetSeconds: targetDate.timeZoneOffset.inSeconds,
    );
  }

  final CountdownItem item;
  final String id;
  final String? teamUuid;
  final String? teamName;
  final int targetDateMicros;
  final bool targetDateIsUtc;
  final int targetDateYear;
  final int targetDateMonth;
  final int targetDateDay;
  final int targetDateHour;
  final int targetDateMinute;
  final int targetDateSecond;
  final int targetDateMillisecond;
  final int targetDateMicrosecond;
  final int targetDateOffsetSeconds;

  bool matches(CountdownItem candidate) {
    final targetDate = candidate.targetDate;
    return identical(item, candidate) &&
        id == candidate.id &&
        teamUuid == candidate.teamUuid &&
        teamName == candidate.teamName &&
        targetDateMicros == targetDate.microsecondsSinceEpoch &&
        targetDateIsUtc == targetDate.isUtc &&
        targetDateYear == targetDate.year &&
        targetDateMonth == targetDate.month &&
        targetDateDay == targetDate.day &&
        targetDateHour == targetDate.hour &&
        targetDateMinute == targetDate.minute &&
        targetDateSecond == targetDate.second &&
        targetDateMillisecond == targetDate.millisecond &&
        targetDateMicrosecond == targetDate.microsecond &&
        targetDateOffsetSeconds == targetDate.timeZoneOffset.inSeconds;
  }
}

class _CountdownHolidayClassification {
  const _CountdownHolidayClassification({
    required this.title,
    required this.isHoliday,
  });

  final String title;
  final bool isHoliday;
}

class _CountdownSectionData {
  const _CountdownSectionData({
    required this.teamUuids,
    required this.teamNames,
    required this.activeCountdowns,
  });

  final List<String> teamUuids;
  final Map<String, String?> teamNames;
  final List<CountdownItem> activeCountdowns;
}

/// Opens the shared important-day editor from any home entry point.
///
/// Keeping the editor outside the section state lets the home bottom bar open
/// it even when the countdown section is hidden from the dashboard layout.
Future<void> showCountdownEditorDialog({
  required BuildContext context,
  required String username,
  required List<CountdownItem> countdowns,
  required VoidCallback onDataChanged,
  String? selectedTeamUuid,
  CountdownItem? item,
}) async {
  final bool isEditing = item != null;
  final editingItem = item;
  final teamData = await ApiService.fetchTeams();
  final teams = teamData.map((t) => Team.fromJson(t)).toList();

  final titleCtrl = TextEditingController(text: editingItem?.title);
  DateTime selectedDate =
      editingItem?.targetDate ?? DateTime.now().add(const Duration(days: 1));
  String? selectedTeamName = editingItem?.teamName;
  if (!isEditing && selectedTeamUuid != null && selectedTeamName == null) {
    selectedTeamName = teams
        .where((t) => t.uuid == selectedTeamUuid)
        .firstOrNull
        ?.name;
  }

  if (!context.mounted) {
    titleCtrl.dispose();
    return;
  }

  try {
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEditing ? "编辑重要日" : "添加重要日"),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: "事项名称",
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  title: Text(
                    "目标日期: ${AppTimeFormats.dateFormatter('yyyy-MM-dd').format(selectedDate)}",
                    style: const TextStyle(fontSize: 14),
                  ),
                  trailing: const Icon(Icons.calendar_today, size: 20),
                  onTap: () async {
                    final picked = await showAppDatePicker(
                      context: context,
                      firstDate: isEditing ? DateTime(2000) : DateTime.now(),
                      lastDate: DateTime(2100),
                      initialDate: selectedDate,
                    );
                    if (picked != null) {
                      setDialogState(() => selectedDate = picked);
                    }
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  initialValue: selectedTeamUuid,
                  decoration: InputDecoration(
                    labelText: '关联团队 (可选)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.groups_rounded),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text("仅自己可见")),
                    ...teams.map(
                      (t) =>
                          DropdownMenuItem(value: t.uuid, child: Text(t.name)),
                    ),
                  ],
                  onChanged: (val) {
                    setDialogState(() {
                      selectedTeamUuid = val;
                      selectedTeamName = val != null
                          ? teams.where((t) => t.uuid == val).firstOrNull?.name
                          : null;
                    });
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("取消"),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.isNotEmpty) {
                  final updatedList = List<CountdownItem>.from(countdowns);
                  if (editingItem != null) {
                    final dateChanged =
                        CalendarDateMath.dateOnly(selectedDate) !=
                        CalendarDateMath.dateOnly(editingItem.targetDate);
                    final idx = updatedList.indexWhere(
                      (countdown) => countdown.id == editingItem.id,
                    );
                    if (idx != -1) {
                      updatedList[idx] = CountdownItem(
                        id: editingItem.id,
                        title: titleCtrl.text,
                        targetDate: selectedDate,
                        isDeleted: editingItem.isDeleted,
                        isCompleted: dateChanged
                            ? false
                            : editingItem.isCompleted,
                        version: editingItem.version,
                        teamUuid: selectedTeamUuid,
                        teamName: selectedTeamName,
                        creatorId: editingItem.creatorId,
                        creatorName: editingItem.creatorName,
                        createdAt: editingItem.createdAt,
                        updatedAt: DateTime.now().millisecondsSinceEpoch,
                        hasConflict: editingItem.hasConflict,
                        conflictData: editingItem.conflictData,
                      );
                      updatedList[idx].markAsChanged();
                    }
                    if (dateChanged) {
                      await NotificationService.clearCountdownReminderState(
                        editingItem.id,
                      );
                    }
                  } else {
                    updatedList.add(
                      CountdownItem(
                        title: titleCtrl.text,
                        targetDate: selectedDate,
                        teamUuid: selectedTeamUuid,
                        teamName: selectedTeamName,
                        creatorName: username,
                      ),
                    );
                  }
                  await StorageService.saveCountdowns(username, updatedList);
                  if (!context.mounted || !ctx.mounted) return;
                  final syncUuid = editingItem?.teamUuid ?? selectedTeamUuid;
                  if (syncUuid != null) {
                    PomodoroSyncService.instance.sendTeamUpdateSignal(syncUuid);
                  }
                  onDataChanged();
                  Navigator.pop(ctx);
                }
              },
              child: Text(isEditing ? "保存" : "添加"),
            ),
          ],
        ),
      ),
    );
  } finally {
    titleCtrl.dispose();
  }
}

class CountdownSectionWidget extends StatefulWidget {
  final List<CountdownItem> countdowns;
  final String username;
  final bool isLight;
  final VoidCallback onDataChanged;
  final int? dataRevision;
  final Key? addKey; // 🚀 新增 addKey 用于高亮引导
  final GlobalKey? historyKey; // 用于历史页共享容器转场
  final DateTime Function()? now;
  final CountdownDisplayOptions? displayOptionsOverride;

  const CountdownSectionWidget({
    super.key,
    required this.countdowns,
    required this.username,
    required this.isLight,
    required this.onDataChanged,
    this.dataRevision,
    this.addKey,
    this.historyKey,
    this.now,
    this.displayOptionsOverride,
  });

  @override
  State<CountdownSectionWidget> createState() => _CountdownSectionWidgetState();
}

class _CountdownSectionWidgetState extends State<CountdownSectionWidget>
    with TickerProviderStateMixin {
  final Map<String, AnimationController> _pulseControllers = {};
  final Map<String, _CountdownHolidayClassification>
  _holidayClassificationsById = {};
  final GlobalKey _localHistoryKey = GlobalKey();
  String? _selectedTeamUuid; // 🚀 选中的团队视口
  List<CountdownItem>? _derivedSource;
  List<_CountdownDerivedInput>? _derivedInputs;
  DateTime? _derivedToday;
  String? _derivedTeamUuid;
  int? _derivedDataRevision;
  _CountdownSectionData? _cachedDerivedData;

  GlobalKey get _historySourceKey => widget.historyKey ?? _localHistoryKey;

  static const _holidayKeywords = [
    '假期',
    '放假',
    '休假',
    '春节',
    '国庆',
    '五一',
    '端午',
    '中秋',
    '元旦',
    '清明',
    '新年',
    '圣诞',
    'holiday',
    'vacation',
    'break',
  ];

  bool _isHolidayKeyword(String title) {
    final lower = title.toLowerCase();
    return _holidayKeywords.any((kw) => lower.contains(kw));
  }

  bool _isHolidayFor(CountdownItem item) {
    final cached = _holidayClassificationsById[item.id];
    if (cached != null && cached.title == item.title) {
      return cached.isHoliday;
    }
    final isHoliday = _isHolidayKeyword(item.title);
    _holidayClassificationsById[item.id] = _CountdownHolidayClassification(
      title: item.title,
      isHoliday: isHoliday,
    );
    return isHoliday;
  }

  // 🚀 桌面端滑动优化：增加控制器
  late final ScrollController _listScrollController = ScrollController();
  late final ScrollController _tabsScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    PowerSaveModeService.enabledListenable.addListener(_onPowerSaveModeChanged);
  }

  void _onPowerSaveModeChanged() {
    for (final controller in _pulseControllers.values) {
      controller.dispose();
    }
    _pulseControllers.clear();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PowerSaveModeService.enabledListenable.removeListener(
      _onPowerSaveModeChanged,
    );
    _listScrollController.dispose();
    _tabsScrollController.dispose();
    for (final controller in _pulseControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addCountdown() => _showCountdownDialog();

  void _editCountdown(CountdownItem item) => _showCountdownDialog(item: item);

  _CountdownSectionData _derivedDataFor(
    DateTime today,
    String? effectiveTeamUuid,
  ) {
    final cachedInputs = _derivedInputs;
    final cachedData = _cachedDerivedData;
    if (identical(_derivedSource, widget.countdowns) &&
        _derivedToday == today &&
        _derivedTeamUuid == effectiveTeamUuid &&
        cachedInputs != null &&
        cachedData != null &&
        cachedInputs.length == widget.countdowns.length) {
      final dataRevision = widget.dataRevision;
      if (dataRevision != null) {
        if (_derivedDataRevision == dataRevision) return cachedData;
      } else {
        var inputsUnchanged = true;
        for (var index = 0; index < widget.countdowns.length; index++) {
          if (!cachedInputs[index].matches(widget.countdowns[index])) {
            inputsUnchanged = false;
            break;
          }
        }
        if (inputsUnchanged) return cachedData;
      }
    }

    final inputs = <_CountdownDerivedInput>[];
    final teamUuids = <String>{};
    final teamNames = <String, String?>{};
    final activeCountdowns = <CountdownItem>[];
    for (final item in widget.countdowns) {
      inputs.add(_CountdownDerivedInput.from(item));
      final teamUuid = item.teamUuid;
      if (teamUuid != null) {
        teamUuids.add(teamUuid);
        teamNames.putIfAbsent(teamUuid, () => item.teamName);
      }
      if ((effectiveTeamUuid == null || teamUuid == effectiveTeamUuid) &&
          CalendarDateMath.daysBetween(today, item.targetDate) >= 0) {
        activeCountdowns.add(item);
      }
    }
    activeCountdowns.sort((a, b) => a.targetDate.compareTo(b.targetDate));

    final currentIds = activeCountdowns.map((item) => item.id).toSet();
    for (final id in _pulseControllers.keys.toList(growable: false)) {
      if (currentIds.contains(id)) continue;
      _pulseControllers.remove(id)?.dispose();
    }
    for (final id in _holidayClassificationsById.keys.toList(growable: false)) {
      if (currentIds.contains(id)) continue;
      _holidayClassificationsById.remove(id);
    }

    final data = _CountdownSectionData(
      teamUuids: teamUuids.toList(growable: false),
      teamNames: teamNames,
      activeCountdowns: activeCountdowns,
    );
    _derivedSource = widget.countdowns;
    _derivedInputs = inputs;
    _derivedToday = today;
    _derivedTeamUuid = effectiveTeamUuid;
    _derivedDataRevision = widget.dataRevision;
    _cachedDerivedData = data;
    return data;
  }

  Future<void> _showCountdownDialog({CountdownItem? item}) {
    final showTeamFilterTabs =
        (widget.displayOptionsOverride ??
                HomeDisplaySettingsService.notifier.value.countdowns)
            .showTeamFilterTabs;
    return showCountdownEditorDialog(
      context: context,
      username: widget.username,
      countdowns: widget.countdowns,
      onDataChanged: widget.onDataChanged,
      selectedTeamUuid:
          item?.teamUuid ?? (showTeamFilterTabs ? _selectedTeamUuid : null),
      item: item,
    );
  }

  Future<void> _deleteCountdown(CountdownItem itemToDelete) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '删除倒计时',
      message: '确定要删除这条倒计时吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;

    await NotificationService.clearCountdownReminderState(itemToDelete.id);
    await StorageService.deleteCountdownGlobally(
      widget.username,
      itemToDelete.id,
    );
    if (!mounted) return;
    widget.onDataChanged();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final bool useDarkUI = isDarkTheme || widget.isLight;
    final today = CalendarDateMath.dateOnly(
      widget.now?.call() ?? DateTime.now(),
    );

    return ValueListenableBuilder<HomeSectionDisplayOptions>(
      valueListenable: HomeDisplaySettingsService.notifier,
      builder: (context, sectionOptions, _) {
        final display =
            widget.displayOptionsOverride ?? sectionOptions.countdowns;
        final effectiveTeamUuid = display.showTeamFilterTabs
            ? _selectedTeamUuid
            : null;
        final derivedData = _derivedDataFor(today, effectiveTeamUuid);
        final teams = derivedData.teamUuids;

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: SectionHeader(
                      title: "重要日",
                      icon: Icons.timer,
                      onAdd: _addCountdown,
                      addKey: widget.addKey, // 🚀 传递 addKey
                      isLight: widget.isLight,
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width >= 600)
                    IconButton(
                      style: floatingGlassPlainIconButtonStyle(),
                      icon: Icon(
                        Icons.dashboard_rounded,
                        color: useDarkUI ? Colors.white70 : Colors.grey,
                      ),
                      tooltip: '看板',
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          PageTransitions.slideHorizontal(
                            AppBoardScreen(username: widget.username),
                          ),
                        );
                        widget.onDataChanged();
                      },
                    ),
                  SizedBox(
                    key: _historySourceKey,
                    child: IconButton(
                      style: floatingGlassPlainIconButtonStyle(),
                      icon: Icon(
                        Icons.history,
                        color: useDarkUI ? Colors.white70 : Colors.grey,
                      ),
                      onPressed: () async {
                        await PageTransitions.pushFromRect(
                          context: context,
                          page: HistoricalCountdownsScreen(
                            username: widget.username,
                          ),
                          sourceKey: _historySourceKey,
                          placeholderIcon: Icons.history_rounded,
                        );
                        widget.onDataChanged();
                      },
                    ),
                  ),
                ],
              ),
              if (display.showTeamFilterTabs && teams.isNotEmpty) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  controller: _tabsScrollController,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildTeamTab("全部", null, useDarkUI),
                      ...teams.map((uuid) {
                        final name = derivedData.teamNames[uuid] ?? "团队项目";
                        return _buildTeamTab(name, uuid, useDarkUI);
                      }),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _buildList(today, derivedData.activeCountdowns, display),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTeamTab(String label, String? uuid, bool useDarkUI) {
    bool isSelected = _selectedTeamUuid == uuid;
    final theme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => setState(() => _selectedTeamUuid = uuid),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.primary
              : (useDarkUI ? Colors.white10 : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected
                ? Colors.white
                : (useDarkUI ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    DateTime today,
    List<CountdownItem> activeCountdowns,
    CountdownDisplayOptions display,
  ) {
    if (activeCountdowns.isEmpty) {
      return EmptyState(text: "暂无有效倒计时", isLight: widget.isLight);
    }

    return SizedBox(
      height: 130, // 🚀 适度增加总高度，防止小屏幕溢出
      child: ClipRect(
        clipper: _HorizontalClipper(),
        child: ListView.builder(
          itemExtent: 142.0,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          addRepaintBoundaries: true,
          scrollCacheExtent: ScrollCacheExtent.pixels(1000),
          findChildIndexCallback: (Key key) {
            if (key is ValueKey<String>) {
              final id = key.value;
              final index = activeCountdowns.indexWhere((c) => c.id == id);
              return index != -1 ? index : null;
            }
            return null;
          },
          controller: _listScrollController,
          padding: const EdgeInsets.only(right: 12),
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          itemCount: activeCountdowns.length,
          itemBuilder: (context, index) {
            final item = activeCountdowns[index];
            final diff = CalendarDateMath.daysBetween(today, item.targetDate);

            final bool isUrgent = diff <= 3;
            final bool isHoliday = _isHolidayFor(item);
            final bool showUrgentGlow =
                isUrgent && !isHoliday && display.showUrgentPulse;
            final bool showUrgentColor = isUrgent && !display.useMutedColors;

            if (showUrgentGlow &&
                AndroidEnergyPolicy.shouldRunDecorativeMotion &&
                !_pulseControllers.containsKey(item.id)) {
              final controller =
                  AnimationController(
                    duration: const Duration(milliseconds: 800),
                    vsync: this,
                  )..repeat(
                    reverse: true,
                    count: AndroidEnergyPolicy.decorativeRepeatCount(),
                  );
              _pulseControllers[item.id] = controller;
            } else if (!showUrgentGlow &&
                _pulseControllers.containsKey(item.id)) {
              _pulseControllers[item.id]?.dispose();
              _pulseControllers.remove(item.id);
            }

            // 核心修复：增加系统级别的深色模式检测
            final bool isDarkTheme =
                Theme.of(context).brightness == Brightness.dark;
            final bool useDarkUI = isDarkTheme;

            final Color bgColor = useDarkUI
                ? (showUrgentColor && isHoliday
                      ? Colors.greenAccent.withAlpha((0.18 * 255).round())
                      : showUrgentColor
                      ? Colors.redAccent.withAlpha((0.25 * 255).round())
                      : (widget.isLight
                            ? Colors.white.withAlpha((0.1 * 255).round())
                            : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withAlpha((0.5 * 255).round())))
                : (showUrgentColor && isHoliday
                      ? Colors.green.shade50
                      : showUrgentColor
                      ? Colors.red.shade50
                      : Theme.of(context).colorScheme.surface);

            final borderColor = useDarkUI
                ? (showUrgentColor && isHoliday
                      ? Colors.greenAccent.withAlpha((0.5 * 255).round())
                      : showUrgentColor
                      ? Colors.redAccent.withAlpha((0.5 * 255).round())
                      : Colors.white.withAlpha((0.15 * 255).round()))
                : (showUrgentColor && isHoliday
                      ? Colors.green.withAlpha((0.3 * 255).round())
                      : showUrgentColor
                      ? Colors.redAccent.withAlpha((0.3 * 255).round())
                      : Colors.black.withAlpha((0.05 * 255).round()));

            final textColor = useDarkUI
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface;

            final subTextColor = useDarkUI
                ? Colors.white70
                : Theme.of(context).colorScheme.onSurfaceVariant;

            final accentColor = useDarkUI
                ? (showUrgentColor && isHoliday
                      ? Colors.greenAccent.shade100
                      : showUrgentColor
                      ? Colors.redAccent.shade100
                      : Colors.white)
                : (showUrgentColor && isHoliday
                      ? Colors.green
                      : showUrgentColor
                      ? Colors.redAccent
                      : Theme.of(context).colorScheme.primary);

            final closeBgColor = useDarkUI
                ? Colors.white.withAlpha((0.15 * 255).round())
                : Theme.of(context).colorScheme.onSurface
                      .withAlpha((0.05 * 255).round());

            final countdownItem = AnimatedBuilder(
              animation:
                  _pulseControllers[item.id] ??
                  const AlwaysStoppedAnimation(0.0),
              builder: (context, child) {
                if (!showUrgentGlow) return child!;
                final pulse = _pulseControllers[item.id]?.value ?? 0.0;
                final glowOpacity = 0.3 + (pulse * 0.4);
                final glowSpread = 4.0 + (pulse * 8.0);
                final glowColor = display.useMutedColors
                    ? Theme.of(context).colorScheme.primary
                    : Colors.redAccent;
                return Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: glowColor.withAlpha((glowOpacity * 255).round()),
                        blurRadius: glowSpread,
                        spreadRadius: glowSpread * 0.3,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: OptionalLiquidGlassCard(
                width: 130,
                margin: const EdgeInsets.only(right: 12, bottom: 8),
                borderRadius: 20,
                tint: accentColor.withValues(alpha: 0.18),
                isDark: useDarkUI,
                // 🚀 微调边距
                fallbackDecoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                  boxShadow: useDarkUI
                      ? []
                      : [
                          BoxShadow(
                            color: Colors.black.withAlpha((0.04 * 255).round()),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _editCountdown(item),
                    onLongPress: () => VersionHistorySheet.show(
                      context,
                      item.id,
                      'countdowns',
                      item.title,
                    ),
                    child: RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: textColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                                if (display.showDeleteButton) ...[
                                  const SizedBox(width: 8),
                                  Semantics(
                                    button: true,
                                    label: '删除 ${item.title}',
                                    excludeSemantics: true,
                                    child: InkWell(
                                      onTap: () => _deleteCountdown(item),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: closeBgColor,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          Icons.close,
                                          size: 12,
                                          color: subTextColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            MergeSemantics(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (display.showTeamAttribution) ...[
                                    if (item.teamUuid != null) ...[
                                      const SizedBox(height: 2), // 🚀 紧凑化
                                      Row(
                                        children: [
                                          ExcludeSemantics(
                                            child: Icon(
                                              Icons.groups_rounded,
                                              size: 10,
                                              color: accentColor.withValues(
                                                alpha: 0.6,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              "${item.teamName ?? '团队'} · ${item.creatorName ?? '成员'}",
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 8,
                                                color: subTextColor.withValues(
                                                  alpha: 0.8,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 12),
                                      // 填补未绑定团队时的空白，保持与其他卡片高度一致 (2 + 10)
                                    ],
                                  ],
                                  const SizedBox(height: 6),
                                  // 🚀 取代 Spacer()，提供稳定间距
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        "$diff",
                                        style: TextStyle(
                                          fontSize: 28, // 🚀 稍微缩小，防止垂直挤压
                                          height: 1.0,
                                          fontWeight: FontWeight.bold,
                                          color: accentColor,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 4.0,
                                        ),
                                        child: Text(
                                          "天",
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: subTextColor,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (display.showTargetDate) ...[
                                    const SizedBox(height: 2),
                                    // 🚀 紧凑化
                                    Text(
                                      "目标日: ${AppTimeFormats.dateFormatter('yyyy-MM-dd').format(item.targetDate)}",
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: subTextColor,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            final rootItem = (widget.isLight || !showUrgentGlow)
                ? countdownItem
                : RepaintBoundary(child: countdownItem);
            return KeyedSubtree(
              key: ValueKey<String>(item.id),
              child: rootItem,
            );
          },
        ),
      ),
    );
  }
}

class _HorizontalClipper extends CustomClipper<Rect> {
  @override
  Rect getClip(Size size) {
    // 允许上下溢出 50 像素（为了保留红色发光阴影），但左右严格裁剪（防止溢出到右侧日程列）
    return Rect.fromLTRB(0, -50, size.width, size.height + 50);
  }

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}
