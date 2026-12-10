import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../services/app_memory_monitor.dart';
import '../services/liquid_glass_effect_service.dart';

/// Theme-aware card surface. Content and actions remain caller-owned.
class ManagementCard extends StatelessWidget {
  const ManagementCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 18,
    this.backgroundColor,
    this.borderColor,
    this.clipBehavior = Clip.none,
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: margin,
      color: backgroundColor ?? scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: BorderSide(
          color: borderColor ?? scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: clipBehavior,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Action row that wraps naturally on narrow screens or with large text.
/// Buttons retain their own callbacks, enabled states and confirmation flows.
class ManagementActionBar extends StatelessWidget {
  const ManagementActionBar({
    super.key,
    required this.children,
    this.alignment = WrapAlignment.end,
    this.crossAxisAlignment = WrapCrossAlignment.start,
    this.spacing = 8,
    this.runSpacing = 8,
  });

  final List<Widget> children;
  final WrapAlignment alignment;
  final WrapCrossAlignment crossAxisAlignment;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignment,
    crossAxisAlignment: crossAxisAlignment,
    spacing: spacing,
    runSpacing: runSpacing,
    children: children,
  );
}

class ManagementFilterOption<T> {
  const ManagementFilterOption({required this.value, required this.label});
  final T value;
  final String label;
}

/// Controlled, single-selection filter. The caller owns selection and data.
class ManagementFilterBar<T> extends StatelessWidget {
  const ManagementFilterBar({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<ManagementFilterOption<T>> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        ChoiceChip(
          key: ValueKey(option.value),
          label: Text(option.label),
          selected: option.value == value,
          onSelected: onChanged == null
              ? null
              : (_) => onChanged!(option.value),
        ),
    ],
  );
}

/// Full-page or inline retry feedback; never starts requests on its own.
class ManagementLoadError extends StatelessWidget {
  const ManagementLoadError({
    super.key,
    required this.title,
    this.description,
    required this.onRetry,
    this.inline = false,
  });

  final String title;
  final String? description;
  final VoidCallback? onRetry;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (inline) {
      return Card(
        margin: const EdgeInsets.only(bottom: 16),
        elevation: 0,
        color: scheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: TextStyle(color: scheme.onErrorContainer)),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(
                  description!,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ],
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onErrorContainer,
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('重新加载'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        ManagementEmptyState(
          icon: Icons.cloud_off_outlined,
          title: title,
          description: description ?? '',
        ),
        Center(
          child: FilledButton.tonalIcon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('重新加载'),
          ),
        ),
      ],
    );
  }
}

/// Scrollable body for a bounded-height Scaffold or Expanded.
///
/// Keeps app bars, data loading, navigation and persistence in the caller.
/// See docs/ui/management_components.md for composition examples.
class ManagementPage extends StatelessWidget {
  const ManagementPage({
    super.key,
    required this.children,
    this.maxWidth = 960,
    this.topPadding = 0,
  }) : itemCount = null,
       itemBuilder = null,
       findChildIndexCallback = null,
       slivers = null;

  const ManagementPage.builder({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.findChildIndexCallback,
    this.maxWidth = 960,
    this.topPadding = 0,
  }) : children = const [],
       slivers = null,
       assert(itemCount != null),
       assert(itemBuilder != null);

  const ManagementPage.slivers({
    super.key,
    required this.slivers,
    this.maxWidth = 960,
    this.topPadding = 0,
  }) : children = const [],
       itemCount = null,
       itemBuilder = null,
       findChildIndexCallback = null,
       assert(slivers != null);

  final List<Widget> children;
  final int? itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final ChildIndexGetter? findChildIndexCallback;
  final List<Widget>? slivers;
  final double maxWidth;
  final double topPadding;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final inset = ((constraints.maxWidth - maxWidth) / 2).clamp(
          16.0,
          double.infinity,
        );
        final pageSlivers = slivers;
        if (pageSlivers != null) {
          final horizontalPadding = EdgeInsets.symmetric(horizontal: inset);
          return CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            scrollCacheExtent: ScrollCacheExtent.pixels(
              AppMemoryMonitor.listCacheExtent,
            ),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: topPadding + 16)),
              for (final sliver in pageSlivers)
                SliverPadding(padding: horizontalPadding, sliver: sliver),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        }
        final padding = EdgeInsets.fromLTRB(inset, topPadding + 16, inset, 32);
        final builder = itemBuilder;
        if (builder != null) {
          return ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            scrollCacheExtent: ScrollCacheExtent.pixels(
              AppMemoryMonitor.listCacheExtent,
            ),
            padding: padding,
            itemCount: itemCount!,
            itemBuilder: builder,
            findChildIndexCallback: findChildIndexCallback,
          );
        }
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: ScrollCacheExtent.pixels(
            AppMemoryMonitor.listCacheExtent,
          ),
          padding: padding,
          children: children,
        );
      },
    ),
  );
}

class ManagementIntro extends StatelessWidget {
  const ManagementIntro({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ManagementSearchField extends StatefulWidget {
  const ManagementSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  State<ManagementSearchField> createState() => _ManagementSearchFieldState();
}

class _ManagementSearchFieldState extends State<ManagementSearchField> {
  late bool _hasText;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.isNotEmpty;
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ManagementSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      _hasText = widget.controller.text.isNotEmpty;
      widget.controller.addListener(_handleControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  void _handleControllerChanged() {
    final hasText = widget.controller.text.isNotEmpty;
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<LiquidGlassEffectConfiguration>(
    valueListenable: LiquidGlassEffectService.configurationListenable,
    builder: (context, configuration, _) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      if (configuration.enabled) {
        final isDark = scheme.brightness == Brightness.dark;
        final enhanced = configuration.mode == LiquidGlassEffectMode.enhanced;
        return GlassTextField.search(
          controller: widget.controller,
          placeholder: widget.hintText,
          onChanged: widget.onChanged,
          prefixIcon: Icon(
            Icons.search_rounded,
            color: scheme.onSurfaceVariant,
          ),
          suffixIcon: !_hasText
              ? null
              : Semantics(
                  label: '清空搜索',
                  child: const Icon(Icons.close_rounded),
                ),
          onSuffixTap: !_hasText
              ? null
              : () {
                  widget.controller.clear();
                  widget.onChanged('');
                },
          textStyle: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface,
          ),
          placeholderStyle: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
          ),
          height: 56,
          settings: LiquidGlassSettings(
            bodyMode: GlassBodyMode.clear,
            glassColor: scheme.primary.withValues(alpha: isDark ? 0.12 : 0.1),
            thickness: enhanced ? 20 : 16,
            blur: enhanced ? 12 : 9,
            chromaticAberration: 0.0015,
            lightIntensity: isDark ? 0.48 : 0.58,
            ambientStrength: isDark ? 0.08 : 0.1,
            backerColor: scheme.surface.withValues(
              alpha: liquidGlassBackerOpacity(
                isDark ? 0.5 : 0.58,
                configuration,
              ),
            ),
          ),
          useOwnLayer: true,
          quality: liquidGlassQualityForMode(configuration.mode),
        );
      }

      return TextField(
        controller: widget.controller,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: !_hasText
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  onPressed: () {
                    widget.controller.clear();
                    widget.onChanged('');
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
          filled: true,
          fillColor: scheme.surfaceContainerLow,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      );
    },
  );
}

class ManagementEmptyState extends StatelessWidget {
  const ManagementEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
    child: Column(
      children: [
        Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}
