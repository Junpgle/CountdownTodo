import 'package:flutter/material.dart';

import '../models/todo_display_options.dart';

class _TodoDisplayOptionItem {
  final String keyName;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool Function(TodoDisplayOptions options) getValue;
  final TodoDisplayOptions Function(TodoDisplayOptions options, bool value)
  setValue;

  const _TodoDisplayOptionItem({
    required this.keyName,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.getValue,
    required this.setValue,
  });
}

/// Reusable toggle panel for customizing home todo list display options.
class TodoDisplayOptionsPanel extends StatelessWidget {
  final TodoDisplayOptions options;
  final ValueChanged<TodoDisplayOptions> onChanged;
  final bool showHeaderSwitch;

  const TodoDisplayOptionsPanel({
    super.key,
    required this.options,
    required this.onChanged,
    this.showHeaderSwitch = true,
  });

  static final List<_TodoDisplayOptionItem> _items = [
    _TodoDisplayOptionItem(
      keyName: 'useMutedColors',
      title: '素雅配色',
      subtitle: '减少红、橙、绿等彩色强调，使用温和主题色',
      icon: Icons.palette_outlined,
      getValue: (o) => o.useMutedColors,
      setValue: (o, v) => o.copyWith(useMutedColors: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showProgressBar',
      title: '进度条背景',
      subtitle: '卡片与文件夹的时间进度渐变背景',
      icon: Icons.gradient_rounded,
      getValue: (o) => o.showProgressBar,
      setValue: (o, v) => o.copyWith(showProgressBar: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showTeamAttribution',
      title: '团队归属',
      subtitle: '团队标签、左侧色条与独立任务进度',
      icon: Icons.groups_outlined,
      getValue: (o) => o.showTeamAttribution,
      setValue: (o, v) => o.copyWith(showTeamAttribution: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showDueDate',
      title: '截止日期',
      subtitle: '任务下方的具体截止时间行',
      icon: Icons.schedule_rounded,
      getValue: (o) => o.showDueDate,
      setValue: (o, v) => o.copyWith(showDueDate: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showStatusBadge',
      title: '状态徽章',
      subtitle: '标题右侧的「今天截止 / N天后 / 已逾期」标签',
      icon: Icons.label_outline_rounded,
      getValue: (o) => o.showStatusBadge,
      setValue: (o, v) => o.copyWith(showStatusBadge: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showRemark',
      title: '备注内容',
      subtitle: '卡片内预览备注文字',
      icon: Icons.notes_rounded,
      getValue: (o) => o.showRemark,
      setValue: (o, v) => o.copyWith(showRemark: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showRecurrenceProgress',
      title: '循环进度',
      subtitle: '循环图标与打卡进度条',
      icon: Icons.repeat_rounded,
      getValue: (o) => o.showRecurrenceProgress,
      setValue: (o, v) => o.copyWith(showRecurrenceProgress: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showAiHighlight',
      title: 'AI 识别流光边框',
      subtitle: 'AI 创建待办的彩色边框效果',
      icon: Icons.auto_awesome_outlined,
      getValue: (o) => o.showAiHighlight,
      setValue: (o, v) => o.copyWith(showAiHighlight: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showDragHandle',
      title: '拖拽排序手柄',
      subtitle: '卡片左侧的长按拖拽图标',
      icon: Icons.drag_indicator_rounded,
      getValue: (o) => o.showDragHandle,
      setValue: (o, v) => o.copyWith(showDragHandle: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showTeamFilterTabs',
      title: '团队筛选栏',
      subtitle: '列表顶部的「全部 / 团队」快捷切换',
      icon: Icons.filter_list_rounded,
      getValue: (o) => o.showTeamFilterTabs,
      setValue: (o, v) => o.copyWith(showTeamFilterTabs: v),
    ),
    _TodoDisplayOptionItem(
      keyName: 'showOverdueBanner',
      title: '逾期整理横幅',
      subtitle: '逾期分组顶部的快速整理提示条',
      icon: Icons.auto_fix_high_rounded,
      getValue: (o) => o.showOverdueBanner,
      setValue: (o, v) => o.copyWith(showOverdueBanner: v),
    ),
  ];

  static String masterSwitchSubtitle(TodoDisplayOptions options) {
    if (options.isStandard) {
      return '关闭 · 展示全部待办信息';
    }
    if (options.isMinimal) {
      return '已开启 · 仅保留勾选框与标题';
    }
    return '已开启 · 已简化 ${options.simplifiedItemCount} 项，可按需微调';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeaderSwitch) ...[
          SwitchListTile(
            key: const ValueKey('todo_display_master_switch'),
            dense: true,
            visualDensity: VisualDensity.compact,
            secondary: Icon(
              options.isSimplified
                  ? Icons.spa_outlined
                  : Icons.view_agenda_outlined,
              color: options.isSimplified
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            title: const Text('简洁模式'),
            subtitle: Text(masterSwitchSubtitle(options)),
            value: options.isSimplified,
            onChanged: (enabled) {
              onChanged(
                enabled
                    ? TodoDisplayOptions.minimal
                    : TodoDisplayOptions.standard,
              );
            },
          ),
          const Divider(height: 1),
        ],
        for (final item in _items)
          SwitchListTile(
            key: ValueKey('todo_display_option_${item.keyName}'),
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
