import 'package:flutter/material.dart';

import '../../../models/home_section_display_options.dart';
import '../../../models/todo_display_options.dart';
import '../../../services/home_display_settings_service.dart';
import '../../../services/todo_display_settings_service.dart';
import '../../../widgets/floating_glass_control.dart';
import '../../../widgets/home_display_live_preview.dart';
import '../../../widgets/home_section_display_options_sheet.dart';
import '../../../widgets/optional_liquid_glass_surface.dart';
import '../../../widgets/todo_display_options_sheet.dart';

/// Dedicated settings page for customizing home display details with a pinned live preview.
class HomeDisplayCustomizationPage extends StatefulWidget {
  final bool isEmbedded;

  const HomeDisplayCustomizationPage({super.key, this.isEmbedded = false});

  @override
  State<HomeDisplayCustomizationPage> createState() =>
      _HomeDisplayCustomizationPageState();
}

class _HomeDisplayCustomizationPageState
    extends State<HomeDisplayCustomizationPage> {
  HomeDisplayPreviewSection _selectedSection = HomeDisplayPreviewSection.todos;

  @override
  void initState() {
    super.initState();
    HomeDisplaySettingsService.loadAll();
  }

  static String _globalMinimalSubtitle(
    TodoDisplayOptions todoOptions,
    HomeSectionDisplayOptions sectionOptions,
  ) {
    final isAllStandard = todoOptions.isStandard && sectionOptions.isStandard;
    if (isAllStandard) {
      return '关闭 · 展示首页全部板块与细节';
    }
    final isAllMinimal = todoOptions.isMinimal && sectionOptions.isMinimal;
    if (isAllMinimal) {
      return '已开启 · 全部板块均切换为极简模式';
    }
    final total =
        todoOptions.simplifiedItemCount + sectionOptions.simplifiedItemCount;
    return '已开启 · 已简化 $total 项，可按板块自由微调';
  }

  Widget _buildGlobalSwitch(
    ColorScheme colorScheme,
    TodoDisplayOptions todoOptions,
    HomeSectionDisplayOptions sectionOptions,
  ) {
    final anySimplified =
        todoOptions.isSimplified || sectionOptions.isSimplified;
    return SwitchListTile(
      key: const ValueKey('home_layout_global_minimal_switch'),
      dense: true,
      visualDensity: VisualDensity.compact,
      secondary: Icon(
        anySimplified ? Icons.spa_outlined : Icons.view_agenda_outlined,
        color: anySimplified
            ? colorScheme.primary
            : colorScheme.onSurfaceVariant,
      ),
      title: const Text('全首页简洁模式'),
      subtitle: Text(_globalMinimalSubtitle(todoOptions, sectionOptions)),
      value: anySimplified,
      onChanged: (enabled) => enabled
          ? HomeDisplaySettingsService.applyGlobalMinimal()
          : HomeDisplaySettingsService.resetAll(),
    );
  }

  Widget _buildSectionChips({required bool wrap}) {
    final chips = [
      for (final section in HomeDisplayPreviewSection.values)
        ChoiceChip(
          key: ValueKey('home_layout_preview_chip_${section.name}'),
          avatar: Icon(section.icon, size: 16),
          label: Text(section.label),
          selected: _selectedSection == section,
          onSelected: (_) => setState(() => _selectedSection = section),
        ),
    ];
    if (wrap) {
      return Wrap(spacing: 8, runSpacing: 8, children: chips);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++)
            Padding(
              padding: EdgeInsets.only(right: i == chips.length - 1 ? 0 : 8),
              child: chips[i],
            ),
        ],
      ),
    );
  }

  Widget _buildSelectedSectionPanel(
    TodoDisplayOptions todoOptions,
    HomeSectionDisplayOptions sectionOptions,
  ) {
    final kind = _selectedSection.sectionKind;
    if (kind == null) {
      return TodoDisplayOptionsPanel(
        key: const ValueKey('home_layout_custom_panel_todos'),
        options: todoOptions,
        onChanged: TodoDisplaySettingsService.save,
      );
    }
    return HomeSectionDisplayOptionsPanel(
      key: ValueKey('home_layout_custom_panel_${_selectedSection.name}'),
      kind: kind,
      options: sectionOptions,
      onChanged: HomeDisplaySettingsService.save,
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    TodoDisplayOptions todoOptions,
    HomeSectionDisplayOptions sectionOptions, {
    required double topInset,
    required bool isAllStandard,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, topInset, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OptionalLiquidGlassCard(
                    highContrast: true,
                    borderRadius: 12,
                    fallbackDecoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: _buildGlobalSwitch(
                        colorScheme,
                        todoOptions,
                        sectionOptions,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildSectionChips(wrap: true),
                  const SizedBox(height: 12),
                  HomeDisplayLivePreview(
                    key: const ValueKey('home_layout_live_preview'),
                    section: _selectedSection,
                    todoOptions: todoOptions,
                    sectionOptions: sectionOptions,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 6,
            child: OptionalLiquidGlassCard(
              highContrast: true,
              borderRadius: 12,
              fallbackDecoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_selectedSection.label} · 展示项设置',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.primary,
                                  ),
                            ),
                          ),
                          if (widget.isEmbedded)
                            _buildResetButton(
                              isAllStandard: isAllStandard,
                              asTextButton: true,
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    _buildSelectedSectionPanel(todoOptions, sectionOptions),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNarrowLayout(
    BuildContext context,
    TodoDisplayOptions todoOptions,
    HomeSectionDisplayOptions sectionOptions, {
    required double topInset,
    required bool isAllStandard,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, topInset, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.isEmbedded) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildResetButton(
                    isAllStandard: isAllStandard,
                    asTextButton: true,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              _buildSectionChips(wrap: false),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: screenSize.height * 0.34,
                ),
                child: SingleChildScrollView(
                  child: HomeDisplayLivePreview(
                    key: const ValueKey('home_layout_live_preview'),
                    section: _selectedSection,
                    todoOptions: todoOptions,
                    sectionOptions: sectionOptions,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              OptionalLiquidGlassCard(
                highContrast: true,
                borderRadius: 12,
                fallbackDecoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      _buildGlobalSwitch(
                        colorScheme,
                        todoOptions,
                        sectionOptions,
                      ),
                      const Divider(height: 1),
                      _buildSelectedSectionPanel(todoOptions, sectionOptions),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResetButton({
    required bool isAllStandard,
    required bool asTextButton,
  }) {
    final onPressed = isAllStandard
        ? null
        : () => HomeDisplaySettingsService.resetAll();
    if (asTextButton) {
      return TextButton.icon(
        key: const ValueKey('home_display_customization_reset'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        ),
        icon: const Icon(Icons.restore_outlined, size: 18),
        label: const Text('恢复默认'),
      );
    }
    return IconButton(
      key: const ValueKey('home_display_customization_reset'),
      style: floatingGlassPlainIconButtonStyle(),
      tooltip: '恢复默认',
      onPressed: onPressed,
      icon: const Icon(Icons.restore_outlined),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = widget.isEmbedded
        ? 12.0
        : floatingGlassSettingsContentTopInset(context);
    return Scaffold(
      extendBodyBehindAppBar: !widget.isEmbedded,
      appBar: widget.isEmbedded
          ? null
          : FloatingGlassAppBar(
              flexibleSpace: const FloatingGlassTopBarBackground(),
              title: const Text('首页简洁与显示自定义'),
              actions: [
                ListenableBuilder(
                  listenable: Listenable.merge([
                    TodoDisplaySettingsService.notifier,
                    HomeDisplaySettingsService.notifier,
                  ]),
                  builder: (context, _) {
                    final isAllStandard =
                        TodoDisplaySettingsService.notifier.value.isStandard &&
                        HomeDisplaySettingsService.notifier.value.isStandard;
                    return _buildResetButton(
                      isAllStandard: isAllStandard,
                      asTextButton: false,
                    );
                  },
                ),
              ],
            ),
      body: floatingGlassSettingsBody(
        context,
        standalone: !widget.isEmbedded,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            TodoDisplaySettingsService.notifier,
            HomeDisplaySettingsService.notifier,
          ]),
          builder: (context, _) {
            final todoOptions = TodoDisplaySettingsService.notifier.value;
            final sectionOptions = HomeDisplaySettingsService.notifier.value;
            final isAllStandard =
                todoOptions.isStandard && sectionOptions.isStandard;
            return LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 660;
                return isWide
                    ? _buildWideLayout(
                        context,
                        todoOptions,
                        sectionOptions,
                        topInset: topInset,
                        isAllStandard: isAllStandard,
                      )
                    : _buildNarrowLayout(
                        context,
                        todoOptions,
                        sectionOptions,
                        topInset: topInset,
                        isAllStandard: isAllStandard,
                      );
              },
            );
          },
        ),
      ),
    );
  }
}
