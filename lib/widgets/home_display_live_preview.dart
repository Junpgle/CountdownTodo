import 'package:flutter/material.dart';

import '../models/home_section_display_options.dart';
import '../models/todo_display_options.dart';
import 'home_section_display_options_sheet.dart';

enum HomeDisplayPreviewSection {
  todos,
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

extension HomeDisplayPreviewSectionX on HomeDisplayPreviewSection {
  String get label => switch (this) {
    HomeDisplayPreviewSection.todos => '待办清单',
    HomeDisplayPreviewSection.aiSuggestion => '今日 AI 建议',
    HomeDisplayPreviewSection.countdowns => '重要日 / 倒数日',
    HomeDisplayPreviewSection.agenda => '今日安排',
    HomeDisplayPreviewSection.timeline => '个人时间轴',
    HomeDisplayPreviewSection.pomodoro => '最近专注',
    HomeDisplayPreviewSection.finance => '本月记账',
    HomeDisplayPreviewSection.habits => '今日习惯',
    HomeDisplayPreviewSection.screenTime => '屏幕时间',
    HomeDisplayPreviewSection.math => '数学测验',
  };

  IconData get icon => switch (this) {
    HomeDisplayPreviewSection.todos => Icons.checklist_rounded,
    HomeDisplayPreviewSection.aiSuggestion => Icons.auto_awesome_rounded,
    HomeDisplayPreviewSection.countdowns => Icons.event_outlined,
    HomeDisplayPreviewSection.agenda => Icons.event_note_rounded,
    HomeDisplayPreviewSection.timeline => Icons.timeline_rounded,
    HomeDisplayPreviewSection.pomodoro => Icons.adjust_rounded,
    HomeDisplayPreviewSection.finance => Icons.account_balance_wallet_outlined,
    HomeDisplayPreviewSection.habits => Icons.auto_awesome_outlined,
    HomeDisplayPreviewSection.screenTime => Icons.timer_outlined,
    HomeDisplayPreviewSection.math => Icons.functions,
  };

  HomeDisplaySectionKind? get sectionKind => switch (this) {
    HomeDisplayPreviewSection.todos => null,
    HomeDisplayPreviewSection.aiSuggestion =>
      HomeDisplaySectionKind.aiSuggestion,
    HomeDisplayPreviewSection.countdowns => HomeDisplaySectionKind.countdowns,
    HomeDisplayPreviewSection.agenda => HomeDisplaySectionKind.agenda,
    HomeDisplayPreviewSection.timeline => HomeDisplaySectionKind.timeline,
    HomeDisplayPreviewSection.pomodoro => HomeDisplaySectionKind.pomodoro,
    HomeDisplayPreviewSection.finance => HomeDisplaySectionKind.finance,
    HomeDisplayPreviewSection.habits => HomeDisplaySectionKind.habits,
    HomeDisplayPreviewSection.screenTime => HomeDisplaySectionKind.screenTime,
    HomeDisplayPreviewSection.math => HomeDisplaySectionKind.math,
  };
}

/// Renders an interactive-free, live-updating preview of any home section.
class HomeDisplayLivePreview extends StatelessWidget {
  final HomeDisplayPreviewSection section;
  final TodoDisplayOptions todoOptions;
  final HomeSectionDisplayOptions sectionOptions;

  const HomeDisplayLivePreview({
    super.key,
    required this.section,
    required this.todoOptions,
    required this.sectionOptions,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 14,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                '实时预览 · ${section.label}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          IgnorePointer(
            child: switch (section) {
              HomeDisplayPreviewSection.todos => _TodoPreview(
                options: todoOptions,
              ),
              HomeDisplayPreviewSection.aiSuggestion => _AiSuggestionPreview(
                options: sectionOptions.aiSuggestion,
              ),
              HomeDisplayPreviewSection.countdowns => _CountdownPreview(
                options: sectionOptions.countdowns,
              ),
              HomeDisplayPreviewSection.agenda => _AgendaPreview(
                options: sectionOptions.agenda,
              ),
              HomeDisplayPreviewSection.timeline => _TimelinePreview(
                options: sectionOptions.timeline,
              ),
              HomeDisplayPreviewSection.pomodoro => _PomodoroPreview(
                options: sectionOptions.pomodoro,
              ),
              HomeDisplayPreviewSection.finance => _FinancePreview(
                options: sectionOptions.finance,
              ),
              HomeDisplayPreviewSection.habits => _HabitPreview(
                options: sectionOptions.habits,
              ),
              HomeDisplayPreviewSection.screenTime => _ScreenTimePreview(
                options: sectionOptions.screenTime,
              ),
              HomeDisplayPreviewSection.math => _MathPreview(
                options: sectionOptions.math,
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _PreviewChip extends StatelessWidget {
  final String label;
  final bool selected;

  const _PreviewChip({required this.label, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: selected
            ? colorScheme.primary
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? colorScheme.onPrimary : colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _TodoPreview extends StatelessWidget {
  final TodoDisplayOptions options;

  const _TodoPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasSecondary =
        options.showTeamAttribution ||
        options.showDueDate ||
        options.showRemark ||
        options.showRecurrenceProgress;
    final statusColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.tertiary;
    final progressColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.secondary;
    final cardBorderColor = options.showAiHighlight
        ? colorScheme.primary.withValues(alpha: 0.7)
        : (options.showTeamAttribution
              ? colorScheme.primary.withValues(alpha: 0.28)
              : colorScheme.outlineVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (options.showTeamFilterTabs) ...[
          const Row(
            children: [
              _PreviewChip(label: '全部', selected: true),
              SizedBox(width: 6),
              _PreviewChip(label: '项目组'),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (options.showOverdueBanner) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color:
                  (options.useMutedColors
                          ? colorScheme.surfaceContainerHigh
                          : colorScheme.errorContainer)
                      .withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_fix_high_rounded,
                  size: 13,
                  color: options.useMutedColors
                      ? colorScheme.onSurfaceVariant
                      : colorScheme.error,
                ),
                const SizedBox(width: 6),
                Text(
                  '1 条逾期任务待整理',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: options.useMutedColors
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: cardBorderColor,
              width: options.showAiHighlight ? 1.5 : 1,
            ),
          ),
          child: Stack(
            children: [
              if (options.showProgressBar)
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.58,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            progressColor.withValues(alpha: 0.2),
                            progressColor.withValues(alpha: 0.06),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: hasSecondary ? 9 : 7,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (options.showTeamAttribution)
                      Container(
                        width: 4,
                        height: 30,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: colorScheme.outline,
                          width: 1.5,
                        ),
                      ),
                    ),
                    if (options.showDragHandle) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.drag_indicator_rounded,
                        size: 15,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '准备期末汇报材料',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (options.showRecurrenceProgress) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.repeat_rounded,
                                  size: 11,
                                  color: colorScheme.primary,
                                ),
                              ],
                              if (options.showStatusBadge) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '今天截止',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (options.showTeamAttribution) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '项目组 · 张三',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                          if (options.showDueDate) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 11,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '12/06 20:00前完成',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (options.showRemark) ...[
                            const SizedBox(height: 2),
                            Text(
                              '补充 Q4 数据图表',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                            ),
                          ],
                          if (options.showRecurrenceProgress) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                for (var i = 0; i < 4; i++)
                                  Container(
                                    width: 10,
                                    height: 4,
                                    margin: const EdgeInsets.only(right: 3),
                                    decoration: BoxDecoration(
                                      color: i < 2
                                          ? colorScheme.primary
                                          : colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                Text(
                                  '2/4',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CountdownPreview extends StatelessWidget {
  final CountdownDisplayOptions options;

  const _CountdownPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final urgentBg = options.useMutedColors
        ? colorScheme.surface
        : colorScheme.errorContainer.withValues(alpha: 0.45);
    final urgentAccent = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.error;

    Widget buildCard({
      required String title,
      required String days,
      required String date,
      required bool urgent,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: urgent ? urgentBg : colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: urgent && !options.useMutedColors
                  ? colorScheme.error.withValues(alpha: 0.35)
                  : colorScheme.outlineVariant,
            ),
            boxShadow: urgent && options.showUrgentPulse
                ? [
                    BoxShadow(
                      color:
                          (options.useMutedColors
                                  ? colorScheme.primary
                                  : colorScheme.error)
                              .withValues(alpha: 0.28),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ]
                : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (options.showDeleteButton)
                    Icon(
                      Icons.close,
                      size: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                ],
              ),
              if (options.showTeamAttribution) ...[
                const SizedBox(height: 2),
                Text(
                  '毕业组 · 李四',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    days,
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.0,
                      fontWeight: FontWeight.bold,
                      color: urgent ? urgentAccent : colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '天',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (options.showTargetDate) ...[
                const SizedBox(height: 2),
                Text(
                  '目标日: $date',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (options.showTeamFilterTabs) ...[
          const Row(
            children: [
              _PreviewChip(label: '全部', selected: true),
              SizedBox(width: 6),
              _PreviewChip(label: '毕业组'),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            buildCard(
              title: '期末答辩',
              days: '3',
              date: '2026-12-09',
              urgent: true,
            ),
            const SizedBox(width: 8),
            buildCard(
              title: '寒假放假',
              days: '18',
              date: '2026-12-24',
              urgent: false,
            ),
          ],
        ),
      ],
    );
  }
}

class _AgendaPreview extends StatelessWidget {
  final AgendaDisplayOptions options;

  const _AgendaPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.tertiary;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (options.showOverviewBar)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.timelapse_rounded,
                    size: 13,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '规划 7小时 · 有效专注 2时35分',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          if (options.showAttentionBanner)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: options.useMutedColors
                    ? colorScheme.surfaceContainerHigh
                    : colorScheme.errorContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 13,
                    color: options.useMutedColors
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.error,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '需处理 1 · 实验流程整理',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: options.useMutedColors
                            ? colorScheme.onSurface
                            : colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (options.showEndedSummary)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.65,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '已结束 / 已完成 1 项',
                style: TextStyle(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Row(
            children: [
              if (options.showAccentBar)
                Container(
                  width: 3.5,
                  height: 32,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '09:00',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  Text('10:30', style: TextStyle(fontSize: 10)),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '高等数学',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (options.showSourceBadge)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '课程',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (options.showDetail)
                      Text(
                        '教三 201',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (options.showStatusLine)
                      Text(
                        '时段进行中',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (options.showFooterActions) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 13,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  '全部安排',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AiSuggestionPreview extends StatelessWidget {
  final DailyAiSuggestionDisplayOptions options;

  const _AiSuggestionPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final priorityColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.error;
    final isCompactCard =
        !options.showSummary &&
        !options.showFooterActions &&
        !options.showReason;

    final innerCard = Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: isCompactCard ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: options.showRippleBorder
            ? null
            : Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (options.showCountBadge) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '4 项',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (options.showSummary) ...[
            Text(
              '专注节奏很好，记得在空档留出喘息时间。',
              style: TextStyle(fontSize: 11.5, color: colorScheme.onSurface),
            ),
            const Divider(height: 12),
          ],
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: priorityColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  '上午推进实验环境调试',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              if (options.showPriorityBadge)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '优先',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: priorityColor,
                    ),
                  ),
                ),
            ],
          ),
          if (options.showReason) ...[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                '09:05-12:00 规划进行中，趁状态好先跑通基础',
                style: TextStyle(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (options.showFooterActions) ...[
            const Divider(height: 14),
            Row(
              children: [
                Text(
                  '重新生成',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  '和 AI 细聊今日安排 →',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (!options.showRippleBorder) return innerCard;

    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15.5),
        gradient: LinearGradient(
          colors: [
            colorScheme.primary,
            colorScheme.tertiary,
            colorScheme.secondary,
          ],
        ),
      ),
      child: innerCard,
    );
  }
}

class _TimelinePreview extends StatelessWidget {
  final TimelineDisplayOptions options;

  const _TimelinePreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showMeta = options.showTimestamp || options.showCategoryBadge;

    Widget row(String time, String badge, String content, Color dotAccent) {
      final nodeColor = options.useMutedColors
          ? colorScheme.primary
          : dotAccent;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: nodeColor,
                shape: BoxShape.circle,
                boxShadow: options.useMutedColors
                    ? const []
                    : [
                        BoxShadow(
                          color: nodeColor.withValues(alpha: 0.35),
                          blurRadius: 4,
                          spreadRadius: 0.5,
                        ),
                      ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showMeta)
                    Row(
                      children: [
                        if (options.showTimestamp)
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        if (options.showTimestamp && options.showCategoryBadge)
                          const SizedBox(width: 6),
                        if (options.showCategoryBadge)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: nodeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: nodeColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                  Text(content, style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (options.showHeaderSpan) ...[
            Text(
              '今日 3 项足迹 · 活跃时段 08:30–15:20',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const Divider(height: 14),
          ],
          row('14:20', '完成待办', '整理高数错题本', colorScheme.tertiary),
          row('15:20', '专注收获', '完成一次 25 分钟番茄', colorScheme.secondary),
          if (options.showBottomAction) ...[
            const SizedBox(height: 4),
            Text(
              '查看完整时间轴',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PomodoroPreview extends StatelessWidget {
  final PomodoroDisplayOptions options;

  const _PomodoroPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final trendColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.tertiary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (options.showFocusRing) ...[
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colorScheme.primary, width: 4),
                  ),
                  child: const Text(
                    '88%',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '1小时 45分钟',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (options.showTrendBadge) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: trendColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '+25m',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: trendColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (options.showMetricChips) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: [
                          Text(
                            '3 次完成',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '· 均次 35分钟',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (options.showHourlyChart) ...[
            const Divider(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final h in [8.0, 18.0, 12.0, 22.0, 10.0, 15.0])
                  Expanded(
                    child: Container(
                      height: h,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (options.showRecordsList) ...[
            const Divider(height: 16),
            Text(
              '14:00–14:45 · 毕业论文阅读 (45分钟)',
              style: TextStyle(
                fontSize: 11.5,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FinancePreview extends StatelessWidget {
  final FinanceDisplayOptions options;

  const _FinancePreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final expenseColor = options.useMutedColors
        ? colorScheme.onSurface
        : colorScheme.error;
    final incomeColor = options.useMutedColors
        ? colorScheme.onSurface
        : colorScheme.primary;

    final metrics = <Widget>[
      if (options.showExpense)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '净支出',
                style: TextStyle(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '¥642.50',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: expenseColor,
                ),
              ),
            ],
          ),
        ),
      if (options.showIncome)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '收入',
                style: TextStyle(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '¥1,200.00',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: incomeColor,
                ),
              ),
            ],
          ),
        ),
      if (options.showBalance)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '本月结余',
                style: TextStyle(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const Text(
                '¥557.50',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (metrics.isNotEmpty)
            Row(children: metrics)
          else
            Text(
              '点击查看本月账单',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          if (options.showLatestTransaction) ...[
            const Divider(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text('校园食堂 · 最近一笔', style: TextStyle(fontSize: 11.5)),
                ),
                Text(
                  '-¥18.50',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: expenseColor,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HabitPreview extends StatelessWidget {
  final HabitDisplayOptions options;

  const _HabitPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.tertiary;
    final isCompactCard = !options.showProgressBar && !options.showQuickActions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (options.showSummaryBadge) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '2/3 达标',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: isCompactCard ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Stack(
            children: [
              if (options.showStampWatermark)
                Positioned(
                  right: 4,
                  bottom: 0,
                  child: Text(
                    '已达成',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: statusColor.withValues(alpha: 0.14),
                    ),
                  ),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (options.showIconBadge) ...[
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: options.useMutedColors
                                ? colorScheme.surfaceContainerHighest
                                : statusColor.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Text(
                            '📚',
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '每日阅读 30 分钟',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (options.showSubtitle)
                              Text(
                                '每天 · 30 / 30 分钟',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (options.showStatusBadge)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '已完成',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (options.showProgressBar) ...[
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: 1.0,
                      minHeight: 4,
                      color: statusColor,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                    ),
                  ],
                  if (options.showQuickActions) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '已打卡',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSecondaryContainer,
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
  }
}

class _ScreenTimePreview extends StatelessWidget {
  final ScreenTimeDisplayOptions options;

  const _ScreenTimePreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '今日总计',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (options.showSyncTime)
                    Text(
                      '更新: 15:20',
                      style: TextStyle(
                        fontSize: 10,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              Text(
                '3小时 20分',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
          if (options.showDeviceChart || options.showAppChart) ...[
            const Divider(height: 16),
            Row(
              children: [
                if (options.showDeviceChart)
                  Expanded(
                    child: Column(
                      children: [
                        Icon(
                          Icons.pie_chart_outline_rounded,
                          size: 28,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(height: 4),
                        const Text('设备分布', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                if (options.showAppChart)
                  Expanded(
                    child: Column(
                      children: [
                        Icon(
                          Icons.donut_small_outlined,
                          size: 28,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(height: 4),
                        const Text('Top 应用', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MathPreview extends StatelessWidget {
  final MathDisplayOptions options;

  const _MathPreview({required this.options});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconColor = options.useMutedColors
        ? colorScheme.primary
        : colorScheme.tertiary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (options.showStatusIcon) ...[
                Icon(Icons.check_circle, size: 18, color: iconColor),
                const SizedBox(width: 8),
              ],
              const Expanded(
                child: Text(
                  '今日已完成 2 次测验',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (options.showBestTime || options.showAccuracy) ...[
            const Divider(height: 16),
            Row(
              children: [
                if (options.showBestTime)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '最佳战绩',
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '18秒',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (options.showAccuracy)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '总正确率',
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Text(
                          '95.0%',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
