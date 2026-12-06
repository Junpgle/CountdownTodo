import 'package:flutter/material.dart';

import '../models/home_section_display_options.dart';

enum HomeDisplaySectionKind {
  aiSuggestion,
  countdowns,
  agenda,
  timeline,
  pomodoro,
  finance,
  habits,
  screenTime,
  math,
}

extension HomeDisplaySectionKindX on HomeDisplaySectionKind {
  String get label => switch (this) {
    HomeDisplaySectionKind.aiSuggestion => '今日 AI 建议',
    HomeDisplaySectionKind.countdowns => '重要日 / 倒数日',
    HomeDisplaySectionKind.agenda => '今日安排',
    HomeDisplaySectionKind.timeline => '个人时间轴',
    HomeDisplaySectionKind.pomodoro => '今日专注',
    HomeDisplaySectionKind.finance => '记账',
    HomeDisplaySectionKind.habits => '今日习惯',
    HomeDisplaySectionKind.screenTime => '屏幕时间',
    HomeDisplaySectionKind.math => '数学测验',
  };

  IconData get icon => switch (this) {
    HomeDisplaySectionKind.aiSuggestion => Icons.auto_awesome_rounded,
    HomeDisplaySectionKind.countdowns => Icons.event_outlined,
    HomeDisplaySectionKind.agenda => Icons.event_note_rounded,
    HomeDisplaySectionKind.timeline => Icons.timeline_rounded,
    HomeDisplaySectionKind.pomodoro => Icons.adjust_rounded,
    HomeDisplaySectionKind.finance => Icons.account_balance_wallet_outlined,
    HomeDisplaySectionKind.habits => Icons.auto_awesome_outlined,
    HomeDisplaySectionKind.screenTime => Icons.timer_outlined,
    HomeDisplaySectionKind.math => Icons.functions,
  };

  bool isStandard(HomeSectionDisplayOptions options) => switch (this) {
    HomeDisplaySectionKind.aiSuggestion => options.aiSuggestion.isStandard,
    HomeDisplaySectionKind.countdowns => options.countdowns.isStandard,
    HomeDisplaySectionKind.agenda => options.agenda.isStandard,
    HomeDisplaySectionKind.timeline => options.timeline.isStandard,
    HomeDisplaySectionKind.pomodoro => options.pomodoro.isStandard,
    HomeDisplaySectionKind.finance => options.finance.isStandard,
    HomeDisplaySectionKind.habits => options.habits.isStandard,
    HomeDisplaySectionKind.screenTime => options.screenTime.isStandard,
    HomeDisplaySectionKind.math => options.math.isStandard,
  };

  bool isMinimal(HomeSectionDisplayOptions options) => switch (this) {
    HomeDisplaySectionKind.aiSuggestion => options.aiSuggestion.isMinimal,
    HomeDisplaySectionKind.countdowns => options.countdowns.isMinimal,
    HomeDisplaySectionKind.agenda => options.agenda.isMinimal,
    HomeDisplaySectionKind.timeline => options.timeline.isMinimal,
    HomeDisplaySectionKind.pomodoro => options.pomodoro.isMinimal,
    HomeDisplaySectionKind.finance => options.finance.isMinimal,
    HomeDisplaySectionKind.habits => options.habits.isMinimal,
    HomeDisplaySectionKind.screenTime => options.screenTime.isMinimal,
    HomeDisplaySectionKind.math => options.math.isMinimal,
  };

  bool isSimplified(HomeSectionDisplayOptions options) => !isStandard(options);

  int simplifiedCount(HomeSectionDisplayOptions options) => switch (this) {
    HomeDisplaySectionKind.aiSuggestion =>
      options.aiSuggestion.simplifiedItemCount,
    HomeDisplaySectionKind.countdowns => options.countdowns.simplifiedItemCount,
    HomeDisplaySectionKind.agenda => options.agenda.simplifiedItemCount,
    HomeDisplaySectionKind.timeline => options.timeline.simplifiedItemCount,
    HomeDisplaySectionKind.pomodoro => options.pomodoro.simplifiedItemCount,
    HomeDisplaySectionKind.finance => options.finance.simplifiedItemCount,
    HomeDisplaySectionKind.habits => options.habits.simplifiedItemCount,
    HomeDisplaySectionKind.screenTime => options.screenTime.simplifiedItemCount,
    HomeDisplaySectionKind.math => options.math.simplifiedItemCount,
  };

  HomeSectionDisplayOptions applyPreset(
    HomeSectionDisplayOptions options, {
    required bool minimal,
  }) => switch (this) {
    HomeDisplaySectionKind.aiSuggestion => options.copyWith(
      aiSuggestion: minimal
          ? DailyAiSuggestionDisplayOptions.minimal
          : DailyAiSuggestionDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.countdowns => options.copyWith(
      countdowns: minimal
          ? CountdownDisplayOptions.minimal
          : CountdownDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.agenda => options.copyWith(
      agenda: minimal
          ? AgendaDisplayOptions.minimal
          : AgendaDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.timeline => options.copyWith(
      timeline: minimal
          ? TimelineDisplayOptions.minimal
          : TimelineDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.pomodoro => options.copyWith(
      pomodoro: minimal
          ? PomodoroDisplayOptions.minimal
          : PomodoroDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.finance => options.copyWith(
      finance: minimal
          ? FinanceDisplayOptions.minimal
          : FinanceDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.habits => options.copyWith(
      habits: minimal
          ? HabitDisplayOptions.minimal
          : HabitDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.screenTime => options.copyWith(
      screenTime: minimal
          ? ScreenTimeDisplayOptions.minimal
          : ScreenTimeDisplayOptions.standard,
    ),
    HomeDisplaySectionKind.math => options.copyWith(
      math: minimal ? MathDisplayOptions.minimal : MathDisplayOptions.standard,
    ),
  };
}

class _HomeSectionOptionItem {
  final String keyName;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool Function(HomeSectionDisplayOptions options) getValue;
  final HomeSectionDisplayOptions Function(
    HomeSectionDisplayOptions options,
    bool value,
  )
  setValue;

  const _HomeSectionOptionItem({
    required this.keyName,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.getValue,
    required this.setValue,
  });
}

/// Reusable toggle panel for customizing a specific home dashboard section.
class HomeSectionDisplayOptionsPanel extends StatelessWidget {
  final HomeDisplaySectionKind kind;
  final HomeSectionDisplayOptions options;
  final ValueChanged<HomeSectionDisplayOptions> onChanged;
  final bool showHeaderSwitch;

  const HomeSectionDisplayOptionsPanel({
    super.key,
    required this.kind,
    required this.options,
    required this.onChanged,
    this.showHeaderSwitch = true,
  });

  static List<_HomeSectionOptionItem> _itemsFor(HomeDisplaySectionKind kind) {
    return switch (kind) {
      HomeDisplaySectionKind.countdowns => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '使用温和主题色替代红/绿高饱和紧急高亮',
          icon: Icons.palette_outlined,
          getValue: (o) => o.countdowns.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(countdowns: o.countdowns.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showTeamFilterTabs',
          title: '团队筛选栏',
          subtitle: '顶部的「全部 / 团队」快捷切换标签',
          icon: Icons.filter_list_rounded,
          getValue: (o) => o.countdowns.showTeamFilterTabs,
          setValue: (o, v) => o.copyWith(
            countdowns: o.countdowns.copyWith(showTeamFilterTabs: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showTeamAttribution',
          title: '团队归属',
          subtitle: '倒数日卡片内的团队与创建人标识',
          icon: Icons.groups_outlined,
          getValue: (o) => o.countdowns.showTeamAttribution,
          setValue: (o, v) => o.copyWith(
            countdowns: o.countdowns.copyWith(showTeamAttribution: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showTargetDate',
          title: '目标日期',
          subtitle: '卡片底部的具体目标年月日文本',
          icon: Icons.calendar_today_outlined,
          getValue: (o) => o.countdowns.showTargetDate,
          setValue: (o, v) =>
              o.copyWith(countdowns: o.countdowns.copyWith(showTargetDate: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showUrgentPulse',
          title: '临期呼吸光晕',
          subtitle: '临近重要日的红色闪烁外发光效果',
          icon: Icons.flare_rounded,
          getValue: (o) => o.countdowns.showUrgentPulse,
          setValue: (o, v) =>
              o.copyWith(countdowns: o.countdowns.copyWith(showUrgentPulse: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showDeleteButton',
          title: '卡片删除按钮',
          subtitle: '卡片右上角快捷关闭按钮（仍可点击卡片编辑删除）',
          icon: Icons.close_rounded,
          getValue: (o) => o.countdowns.showDeleteButton,
          setValue: (o, v) => o.copyWith(
            countdowns: o.countdowns.copyWith(showDeleteButton: v),
          ),
        ),
      ],
      HomeDisplaySectionKind.aiSuggestion => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '建议圆点与状态统一采用温和主题色',
          icon: Icons.palette_outlined,
          getValue: (o) => o.aiSuggestion.useMutedColors,
          setValue: (o, v) => o.copyWith(
            aiSuggestion: o.aiSuggestion.copyWith(useMutedColors: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showRippleBorder',
          title: '流光动效边框',
          subtitle: '卡片外圈的 AI 彩色呼吸流光边框',
          icon: Icons.blur_on_rounded,
          getValue: (o) => o.aiSuggestion.showRippleBorder,
          setValue: (o, v) => o.copyWith(
            aiSuggestion: o.aiSuggestion.copyWith(showRippleBorder: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showCountBadge',
          title: '数量角标',
          subtitle: '标题栏右侧的「N 项」数量胶囊',
          icon: Icons.pin_outlined,
          getValue: (o) => o.aiSuggestion.showCountBadge,
          setValue: (o, v) => o.copyWith(
            aiSuggestion: o.aiSuggestion.copyWith(showCountBadge: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showSummary',
          title: 'AI 总结导语',
          subtitle: '卡片顶部的整段 AI 概览文字',
          icon: Icons.subject_rounded,
          getValue: (o) => o.aiSuggestion.showSummary,
          setValue: (o, v) =>
              o.copyWith(aiSuggestion: o.aiSuggestion.copyWith(showSummary: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showPriorityBadge',
          title: '优先级标签',
          subtitle: '每条建议右侧的「优先 / 建议 / 顺便」徽章',
          icon: Icons.label_outline_rounded,
          getValue: (o) => o.aiSuggestion.showPriorityBadge,
          setValue: (o, v) => o.copyWith(
            aiSuggestion: o.aiSuggestion.copyWith(showPriorityBadge: v),
          ),
        ),
        _HomeSectionOptionItem(
          keyName: 'showReason',
          title: '建议理由说明',
          subtitle: '每条建议下方的原因与时段解释文字',
          icon: Icons.notes_rounded,
          getValue: (o) => o.aiSuggestion.showReason,
          setValue: (o, v) =>
              o.copyWith(aiSuggestion: o.aiSuggestion.copyWith(showReason: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showFooterActions',
          title: '底部操作栏',
          subtitle: '底部的「重新生成」与「和 AI 细聊今日安排」',
          icon: Icons.call_made_rounded,
          getValue: (o) => o.aiSuggestion.showFooterActions,
          setValue: (o, v) => o.copyWith(
            aiSuggestion: o.aiSuggestion.copyWith(showFooterActions: v),
          ),
        ),
      ],
      HomeDisplaySectionKind.agenda => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '弱化红/橙/紫等来源与提醒区分色，统一使用温和主题色',
          icon: Icons.palette_outlined,
          getValue: (o) => o.agenda.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showOverviewBar',
          title: '规划与专注概览',
          subtitle: '顶部「规划时长 · 有效专注」汇总条',
          icon: Icons.timelapse_rounded,
          getValue: (o) => o.agenda.showOverviewBar,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showOverviewBar: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showAttentionBanner',
          title: '需处理提醒条',
          subtitle: '逾期或待处理安排的红色提醒栏',
          icon: Icons.warning_amber_rounded,
          getValue: (o) => o.agenda.showAttentionBanner,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showAttentionBanner: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showEndedSummary',
          title: '已结束折叠条',
          subtitle: '「已结束 / 已完成 N 项」折叠入口',
          icon: Icons.unfold_more_rounded,
          getValue: (o) => o.agenda.showEndedSummary,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showEndedSummary: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showAccentBar',
          title: '左侧色条',
          subtitle: '日程卡片左侧的状态竖条',
          icon: Icons.view_sidebar_outlined,
          getValue: (o) => o.agenda.showAccentBar,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showAccentBar: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showSourceBadge',
          title: '来源标签',
          subtitle: '标题右侧的「课程 / 规划 / 日历 / 待办」徽章',
          icon: Icons.label_outline_rounded,
          getValue: (o) => o.agenda.showSourceBadge,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showSourceBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showDetail',
          title: '详情副标题',
          subtitle: '地点、教室或补充说明行',
          icon: Icons.notes_rounded,
          getValue: (o) => o.agenda.showDetail,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showDetail: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showStatusLine',
          title: '进行状态行',
          subtitle: '「正在专注 / 已完成 / 漏做」等状态文字',
          icon: Icons.info_outline_rounded,
          getValue: (o) => o.agenda.showStatusLine,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showStatusLine: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showFooterActions',
          title: '底部操作与提醒',
          subtitle: '冲突提示、未关联专注与「全部安排」按钮',
          icon: Icons.call_made_rounded,
          getValue: (o) => o.agenda.showFooterActions,
          setValue: (o, v) =>
              o.copyWith(agenda: o.agenda.copyWith(showFooterActions: v)),
        ),
      ],
      HomeDisplaySectionKind.timeline => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '使用统一主题色节点，关闭多彩发光圆点',
          icon: Icons.palette_outlined,
          getValue: (o) => o.timeline.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(timeline: o.timeline.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showHeaderSpan',
          title: '活跃时段概览',
          subtitle: '卡片顶部的今日足迹计数与活跃时间跨度',
          icon: Icons.route_rounded,
          getValue: (o) => o.timeline.showHeaderSpan,
          setValue: (o, v) =>
              o.copyWith(timeline: o.timeline.copyWith(showHeaderSpan: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showTimestamp',
          title: '节点时间戳',
          subtitle: '每条足迹左侧的精确时间点',
          icon: Icons.schedule_rounded,
          getValue: (o) => o.timeline.showTimestamp,
          setValue: (o, v) =>
              o.copyWith(timeline: o.timeline.copyWith(showTimestamp: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showCategoryBadge',
          title: '分类徽章',
          subtitle: '「完成待办 / 习惯打卡 / 专注收获」彩色胶囊',
          icon: Icons.label_outline_rounded,
          getValue: (o) => o.timeline.showCategoryBadge,
          setValue: (o, v) =>
              o.copyWith(timeline: o.timeline.copyWith(showCategoryBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showBottomAction',
          title: '底部报告入口',
          subtitle: '卡片底部的「查看完整时间轴」按钮',
          icon: Icons.arrow_forward_rounded,
          getValue: (o) => o.timeline.showBottomAction,
          setValue: (o, v) =>
              o.copyWith(timeline: o.timeline.copyWith(showBottomAction: v)),
        ),
      ],
      HomeDisplaySectionKind.pomodoro => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '专注环形与趋势胶囊采用温和主题色',
          icon: Icons.palette_outlined,
          getValue: (o) => o.pomodoro.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showFocusRing',
          title: '目标进度圆环',
          subtitle: '左侧的今日 2 小时专注目标环形进度圈',
          icon: Icons.donut_large_rounded,
          getValue: (o) => o.pomodoro.showFocusRing,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(showFocusRing: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showTrendBadge',
          title: '较昨日对比标签',
          subtitle: '右侧的专注时长涨跌百分比胶囊',
          icon: Icons.trending_up_rounded,
          getValue: (o) => o.pomodoro.showTrendBadge,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(showTrendBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showMetricChips',
          title: '统计指标胶囊',
          subtitle: '完成次数、均次、最长与全站日均胶囊',
          icon: Icons.workspaces_outline,
          getValue: (o) => o.pomodoro.showMetricChips,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(showMetricChips: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showHourlyChart',
          title: '24 小时分布图',
          subtitle: '卡片中部的时段专注柱状图',
          icon: Icons.bar_chart_rounded,
          getValue: (o) => o.pomodoro.showHourlyChart,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(showHourlyChart: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showRecordsList',
          title: '专注明细列表',
          subtitle: '底部的单次番茄专注记录列表',
          icon: Icons.list_alt_rounded,
          getValue: (o) => o.pomodoro.showRecordsList,
          setValue: (o, v) =>
              o.copyWith(pomodoro: o.pomodoro.copyWith(showRecordsList: v)),
        ),
      ],
      HomeDisplaySectionKind.finance => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '使用中性文字色代替支出红色强调',
          icon: Icons.palette_outlined,
          getValue: (o) => o.finance.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(finance: o.finance.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showExpense',
          title: '净支出指标',
          subtitle: '本月净支出金额展示',
          icon: Icons.arrow_upward_rounded,
          getValue: (o) => o.finance.showExpense,
          setValue: (o, v) =>
              o.copyWith(finance: o.finance.copyWith(showExpense: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showIncome',
          title: '收入指标',
          subtitle: '本月收入金额展示',
          icon: Icons.arrow_downward_rounded,
          getValue: (o) => o.finance.showIncome,
          setValue: (o, v) =>
              o.copyWith(finance: o.finance.copyWith(showIncome: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showBalance',
          title: '本月结余指标',
          subtitle: '本月收支结余金额展示',
          icon: Icons.account_balance_outlined,
          getValue: (o) => o.finance.showBalance,
          setValue: (o, v) =>
              o.copyWith(finance: o.finance.copyWith(showBalance: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showLatestTransaction',
          title: '最近一笔账单',
          subtitle: '卡片底部的最新或待发生账单摘要',
          icon: Icons.receipt_long_outlined,
          getValue: (o) => o.finance.showLatestTransaction,
          setValue: (o, v) =>
              o.copyWith(finance: o.finance.copyWith(showLatestTransaction: v)),
        ),
      ],
      HomeDisplaySectionKind.habits => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '卡片与进度条采用温和主题色',
          icon: Icons.palette_outlined,
          getValue: (o) => o.habits.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showSummaryBadge',
          title: '今日达标徽章',
          subtitle: '标题栏右侧的「X/Y 达标」数量胶囊',
          icon: Icons.verified_outlined,
          getValue: (o) => o.habits.showSummaryBadge,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showSummaryBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showIconBadge',
          title: '习惯图标',
          subtitle: '卡片左侧的表情图标圆标',
          icon: Icons.emoji_emotions_outlined,
          getValue: (o) => o.habits.showIconBadge,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showIconBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showSubtitle',
          title: '目标与进度说明',
          subtitle: '名称下方的周期、进度与预留时段说明',
          icon: Icons.short_text_rounded,
          getValue: (o) => o.habits.showSubtitle,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showSubtitle: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showProgressBar',
          title: '习惯进度条',
          subtitle: '习惯卡片内的进度条',
          icon: Icons.linear_scale_rounded,
          getValue: (o) => o.habits.showProgressBar,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showProgressBar: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showStatusBadge',
          title: '状态胶囊',
          subtitle: '卡片右上角「已达标 / 进行中」标签',
          icon: Icons.label_outline_rounded,
          getValue: (o) => o.habits.showStatusBadge,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showStatusBadge: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showStampWatermark',
          title: '达成水印印章',
          subtitle: '已达成习惯右下角的「已达成」印章装饰',
          icon: Icons.approval_outlined,
          getValue: (o) => o.habits.showStampWatermark,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showStampWatermark: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showQuickActions',
          title: '快捷打卡按钮',
          subtitle: '卡片底部的打卡、+1 或开始专注按钮',
          icon: Icons.touch_app_outlined,
          getValue: (o) => o.habits.showQuickActions,
          setValue: (o, v) =>
              o.copyWith(habits: o.habits.copyWith(showQuickActions: v)),
        ),
      ],
      HomeDisplaySectionKind.screenTime => [
        _HomeSectionOptionItem(
          keyName: 'showSyncTime',
          title: '同步时间提示',
          subtitle: '「今日总计」下方的最后更新时间',
          icon: Icons.update_rounded,
          getValue: (o) => o.screenTime.showSyncTime,
          setValue: (o, v) =>
              o.copyWith(screenTime: o.screenTime.copyWith(showSyncTime: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showDeviceChart',
          title: '设备分布饼图',
          subtitle: '左侧的手机/平板/电脑使用时长分布图',
          icon: Icons.devices_outlined,
          getValue: (o) => o.screenTime.showDeviceChart,
          setValue: (o, v) =>
              o.copyWith(screenTime: o.screenTime.copyWith(showDeviceChart: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showAppChart',
          title: 'Top 应用饼图',
          subtitle: '右侧的热门应用使用时长分布图',
          icon: Icons.apps_rounded,
          getValue: (o) => o.screenTime.showAppChart,
          setValue: (o, v) =>
              o.copyWith(screenTime: o.screenTime.copyWith(showAppChart: v)),
        ),
      ],
      HomeDisplaySectionKind.math => [
        _HomeSectionOptionItem(
          keyName: 'useMutedColors',
          title: '素雅配色',
          subtitle: '状态图标采用温和主题色替代绿/橙高亮',
          icon: Icons.palette_outlined,
          getValue: (o) => o.math.useMutedColors,
          setValue: (o, v) =>
              o.copyWith(math: o.math.copyWith(useMutedColors: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showStatusIcon',
          title: '完成状态图标',
          subtitle: '左侧的测验完成状态圆形图标',
          icon: Icons.check_circle_outline_rounded,
          getValue: (o) => o.math.showStatusIcon,
          setValue: (o, v) =>
              o.copyWith(math: o.math.copyWith(showStatusIcon: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showBestTime',
          title: '最佳战绩指标',
          subtitle: '底部的最快用时展示',
          icon: Icons.bolt_rounded,
          getValue: (o) => o.math.showBestTime,
          setValue: (o, v) =>
              o.copyWith(math: o.math.copyWith(showBestTime: v)),
        ),
        _HomeSectionOptionItem(
          keyName: 'showAccuracy',
          title: '总正确率指标',
          subtitle: '底部的历史正确率展示',
          icon: Icons.percent_rounded,
          getValue: (o) => o.math.showAccuracy,
          setValue: (o, v) =>
              o.copyWith(math: o.math.copyWith(showAccuracy: v)),
        ),
      ],
    };
  }

  static String masterSwitchSubtitle(
    HomeDisplaySectionKind kind,
    HomeSectionDisplayOptions options,
  ) {
    if (kind.isStandard(options)) {
      return '关闭 · 展示${kind.label}全部信息';
    }
    if (kind.isMinimal(options)) {
      return '已开启 · 仅保留核心信息';
    }
    return '已开启 · 已简化 ${kind.simplifiedCount(options)} 项，可按需微调';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final items = _itemsFor(kind);
    final isSimplified = kind.isSimplified(options);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeaderSwitch) ...[
          SwitchListTile(
            key: ValueKey('section_display_master_${kind.name}'),
            dense: true,
            visualDensity: VisualDensity.compact,
            secondary: Icon(
              isSimplified ? Icons.spa_outlined : Icons.view_agenda_outlined,
              color: isSimplified
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            title: const Text('简洁模式'),
            subtitle: Text(masterSwitchSubtitle(kind, options)),
            value: isSimplified,
            onChanged: (enabled) =>
                onChanged(kind.applyPreset(options, minimal: enabled)),
          ),
          const Divider(height: 1),
        ],
        for (final item in items)
          SwitchListTile(
            key: ValueKey('section_display_${kind.name}_${item.keyName}'),
            dense: true,
            visualDensity: VisualDensity.compact,
            secondary: Icon(item.icon, color: colorScheme.onSurfaceVariant),
            title: Text(item.title),
            subtitle: Text(item.subtitle),
            value: item.getValue(options),
            onChanged: (value) => onChanged(item.setValue(options, value)),
          ),
      ],
    );
  }
}
