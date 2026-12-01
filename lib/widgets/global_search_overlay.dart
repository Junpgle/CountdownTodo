import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../models.dart';
import '../models/search_scope.dart';
import '../services/search_service.dart';
import '../services/global_search_extra_service.dart';
import '../services/liquid_glass_effect_service.dart';
import '../storage_service.dart';
import '../utils/app_image_filters.dart';
import '../utils/app_platform.dart';
import '../utils/theme_color_tokens.dart';
import 'app_skeleton.dart';
import 'app_state_views.dart';
import 'optional_liquid_glass_backdrop.dart';
import 'platform_backdrop_filter.dart';

import 'dart:async';

import '../utils/app_dialogs.dart';

// ──────────────────────────────────────────────────────────────────────────────
// 类型元数据：名称、图标、颜色
// ──────────────────────────────────────────────────────────────────────────────
class _TypeMeta {
  final String label;
  final IconData icon;
  const _TypeMeta(this.label, this.icon);
}

class _SearchSectionLayoutItem {
  final Widget widget;
  final double estimatedHeight;

  const _SearchSectionLayoutItem({
    required this.widget,
    required this.estimatedHeight,
  });
}

class _TextMatch {
  final int start;
  final int end;
  const _TextMatch(this.start, this.end);
}

const _typeMeta = <SearchResultType, _TypeMeta>{
  SearchResultType.todo: _TypeMeta('待办事项', Icons.check_circle_outline),
  SearchResultType.todoGroup: _TypeMeta('待办文件夹', Icons.folder_rounded),
  SearchResultType.course: _TypeMeta('课程', Icons.school_rounded),
  SearchResultType.countdown: _TypeMeta('倒计时', Icons.timer_outlined),
  SearchResultType.tag: _TypeMeta('专注标签', Icons.label_rounded),
  SearchResultType.habit: _TypeMeta('习惯', Icons.track_changes_rounded),
  SearchResultType.challenge: _TypeMeta('挑战', Icons.auto_awesome_rounded),
  SearchResultType.app: _TypeMeta('屏幕使用', Icons.smartphone_rounded),
  SearchResultType.log: _TypeMeta('时间日志', Icons.history_edu_rounded),
  SearchResultType.finance: _TypeMeta('记账', Icons.receipt_long_rounded),
  SearchResultType.journal: _TypeMeta('私密日记', Icons.auto_stories_outlined),
  SearchResultType.fixedSchedule: _TypeMeta(
    '固定日程',
    Icons.event_available_outlined,
  ),
  SearchResultType.planBlock: _TypeMeta('规划块', Icons.view_timeline_outlined),
  SearchResultType.team: _TypeMeta('团队', Icons.groups_rounded),
  SearchResultType.chat: _TypeMeta('AI 对话', Icons.forum_outlined),
  SearchResultType.habitCheckIn: _TypeMeta('习惯打卡', Icons.task_alt_rounded),
  SearchResultType.challengeTask: _TypeMeta(
    '挑战任务',
    Icons.auto_awesome_outlined,
  ),
  SearchResultType.challengeTemplate: _TypeMeta(
    '挑战模板',
    Icons.auto_awesome_motion_rounded,
  ),
  SearchResultType.setting: _TypeMeta('设置', Icons.settings_rounded),
  SearchResultType.action: _TypeMeta('快捷操作', Icons.bolt_rounded),
  SearchResultType.recommend: _TypeMeta('猜你想搜', Icons.auto_awesome_outlined),
  SearchResultType.history: _TypeMeta('搜索历史', Icons.history_rounded),
};

// 分组显示顺序
const _groupOrder = [
  SearchResultType.recommend,
  SearchResultType.history,
  SearchResultType.todo,
  SearchResultType.todoGroup,
  SearchResultType.countdown,
  SearchResultType.course,
  SearchResultType.habit,
  SearchResultType.challenge,
  SearchResultType.tag,
  SearchResultType.app,
  SearchResultType.log,
  SearchResultType.fixedSchedule,
  SearchResultType.planBlock,
  SearchResultType.finance,
  SearchResultType.journal,
  SearchResultType.habitCheckIn,
  SearchResultType.challengeTask,
  SearchResultType.challengeTemplate,
  SearchResultType.team,
  SearchResultType.chat,
  SearchResultType.setting,
  SearchResultType.action,
];

// ──────────────────────────────────────────────────────────────────────────────
// 主 Widget
// ──────────────────────────────────────────────────────────────────────────────
typedef GlobalSearchCallback = Future<List<SearchResult>> Function(
  String query, {
  required SearchScope scope,
  required bool recordHistory,
});

class GlobalSearchOverlay extends StatefulWidget {
  const GlobalSearchOverlay({super.key, this.search, this.warmupRemote});

  /// Optional adapters also allow isolated previews without personal data.
  final GlobalSearchCallback? search;
  final Future<void> Function()? warmupRemote;

  @override
  State<GlobalSearchOverlay> createState() => _GlobalSearchOverlayState();
}

class _GlobalSearchOverlayState extends State<GlobalSearchOverlay>
    with SingleTickerProviderStateMixin {
  static final RegExp _highlightTermSeparator = RegExp(r'[\s,，;；]+');

  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final FocusNode _keyboardFocusNode = FocusNode();
  final GlobalKey _contentBoundaryKey = GlobalKey();
  final GlobalKey _searchInputKey = GlobalKey();
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  List<SearchResult> _results = [];
  List<SearchResult>? _groupedResultsSource;
  Map<SearchResultType, List<SearchResult>>? _groupedResultsCache;
  bool _isSearching = false;
  String _currentQuery = '';
  String? _cachedHighlightQuery;
  List<String> _cachedHighlightTerms = const <String>[];
  final Map<String, List<_TextMatch>> _highlightMatchesCache = {};
  SearchScope _scope = SearchScope.all;
  int _requestSequence = 0;
  String? _lastRecordedQuery;
  bool _searchFailed = false;
  Timer? _debounce;
  Timer? _focusTimer;

  // 记录每个类型是否已展开（默认只显示前 3 条）
  final Map<SearchResultType, bool> _expanded = {};
  final Map<String, GlobalKey> _resultKeys = {};
  bool _resultRouteOpen = false;

  Color _typeColor(SearchResultType type, ColorScheme colorScheme) {
    return switch (type) {
      SearchResultType.todo => colorScheme.primary,
      SearchResultType.todoGroup => colorScheme.secondary,
      SearchResultType.course => colorScheme.cdtSuccess,
      SearchResultType.countdown => colorScheme.error,
      SearchResultType.tag => colorScheme.tertiary,
      SearchResultType.habit => colorScheme.cdtSuccess,
      SearchResultType.challenge => colorScheme.secondary,
      SearchResultType.app => colorScheme.secondary,
      SearchResultType.log => colorScheme.primary,
      SearchResultType.finance => colorScheme.tertiary,
      SearchResultType.journal => colorScheme.secondary,
      SearchResultType.fixedSchedule => colorScheme.primary,
      SearchResultType.planBlock => colorScheme.secondary,
      SearchResultType.team => colorScheme.tertiary,
      SearchResultType.chat => colorScheme.primary,
      SearchResultType.habitCheckIn => colorScheme.cdtSuccess,
      SearchResultType.challengeTask => colorScheme.secondary,
      SearchResultType.challengeTemplate => colorScheme.secondary,
      SearchResultType.setting => colorScheme.onSurfaceVariant,
      SearchResultType.action => colorScheme.primary,
      SearchResultType.recommend => colorScheme.secondary,
      SearchResultType.history => colorScheme.outline,
    };
  }

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeAnimation = _animController.drive(CurveTween(curve: Curves.easeIn));
    _animController.forward();

    _focusTimer = Timer(const Duration(milliseconds: 50), () {
      _focusTimer = null;
      if (!mounted) return;
      _inputFocusNode.requestFocus();
      _onQueryChanged(_controller.text); // 保留初始化期间已经输入的内容
    });
    _warmupRemoteResults();
  }

  Future<void> _warmupRemoteResults() async {
    if (widget.warmupRemote != null) {
      await widget.warmupRemote!();
    } else {
      final username = await StorageService.getLoginSession() ?? 'default';
      await GlobalSearchExtraService.warmupRemote(username);
    }
    if (mounted && !_resultRouteOpen && _currentQuery.trim().isNotEmpty) {
      _executeSearch(_currentQuery, recordHistory: false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _inputFocusNode.dispose();
    _keyboardFocusNode.dispose();
    _debounce?.cancel();
    _focusTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  // ────────────────────────────────── 搜索 ──────────────────────────────────

  void _replaceResults(List<SearchResult> results) {
    _results = results;
    _groupedResultsSource = null;
    _groupedResultsCache = null;
    _highlightMatchesCache.clear();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    // Invalidate immediately, including the 300ms debounce window.
    ++_requestSequence;
    setState(() {
      _currentQuery = query;
      _replaceResults([]);
      _expanded.clear();
      _searchFailed = false;
      _isSearching = query.trim().isNotEmpty;
    });
    if (query.trim().isEmpty) {
      _lastRecordedQuery = null;
      _executeSearch('');
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _executeSearch(query),
    );
  }

  void _selectScope(SearchScope scope) {
    if (_scope == scope) return;
    _debounce?.cancel();
    ++_requestSequence;
    setState(() {
      _scope = scope;
      _replaceResults([]);
      _expanded.clear();
      _searchFailed = false;
    });
    // A scope change may precede the pending debounce. Record that query once.
    _executeSearch(_currentQuery);
  }

  Future<void> _executeSearch(String query, {bool recordHistory = true}) async {
    final request = ++_requestSequence;
    final scope = _scope;
    final normalized = query.trim().toLowerCase();
    final shouldRecord =
        recordHistory &&
        normalized.isNotEmpty &&
        normalized != _lastRecordedQuery;
    if (shouldRecord) _lastRecordedQuery = normalized;

    if (normalized.isEmpty && scope != SearchScope.all) {
      setState(() {
        _replaceResults([]);
        _isSearching = false;
        _searchFailed = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchFailed = false;
    });
    final customSearch = widget.search;
    bool isCurrent() =>
        mounted &&
        !_resultRouteOpen &&
        request == _requestSequence &&
        query == _currentQuery &&
        scope == _scope;
    try {
      final results =
          await (customSearch?.call(
                query,
                scope: scope,
                recordHistory: shouldRecord,
              ) ??
              SearchService.instance.search(
                query,
                scope: scope,
                recordHistory: shouldRecord,
                shouldContinue: isCurrent,
              ));
      if (!isCurrent()) return;
      final scopedResults = customSearch == null
          ? results
          : results.where((item) => scope.includes(item.type)).toList();
      setState(() {
        _replaceResults(scopedResults);
        _isSearching = false;
        _expanded.clear();
        final ids = _results.map((result) => result.id).toSet();
        _resultKeys.removeWhere((id, _) => !ids.contains(id));
      });
    } catch (error) {
      if (!isCurrent()) return;
      setState(() {
        _replaceResults([]);
        _isSearching = false;
        _searchFailed = true;
      });
    }
  }

  // ────────────────────────────────── 交互 ──────────────────────────────────

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _close();
    }
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    _animController.reverse().then((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _handleResultClick(SearchResult result) async {
    final data = result.extraData;
    final action = data?['action'] as String?;

    // 🚀 特殊处理：如果是应用查询建议，不关闭蒙层，而是更新搜索框
    if (action == 'apply_query' || action == 'ai_query') {
      final q = data?['query'] as String?;
      if (q != null) {
        _controller.text = q;
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: q.length),
        );
        _onQueryChanged(q);
        return;
      }
    }

    if (_resultRouteOpen) return;
    setState(() => _resultRouteOpen = true);
    FocusManager.instance.primaryFocus?.unfocus();
    final sourceKey = _resultKeys[result.id];
    if (sourceKey == null) {
      setState(() => _resultRouteOpen = false);
      return;
    }
    try {
      await SearchNavigationHandler.handle(
        context,
        result,
        sourceKey: sourceKey,
      );
    } catch (error) {
      if (mounted) {
        AppSnackBars.showSnackBar(
          context,
          SnackBar(content: Text('打开搜索结果失败：$error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _resultRouteOpen = false);
        _executeSearch(_currentQuery, recordHistory: false);
      }
    }
  }

  // ────────────────────────────────── 分组 ──────────────────────────────────

  /// 将扁平结果按 type 分组，保留 _groupOrder 顺序
  Map<SearchResultType, List<SearchResult>> _groupResults() {
    final cached = _groupedResultsCache;
    if (cached != null && identical(_groupedResultsSource, _results)) {
      return cached;
    }

    final map = <SearchResultType, List<SearchResult>>{};
    for (var r in _results) {
      map.putIfAbsent(r.type, () => []).add(r);
    }
    // 按 _groupOrder 排序
    final ordered = <SearchResultType, List<SearchResult>>{};
    for (var t in _groupOrder) {
      if (map.containsKey(t)) ordered[t] = map[t]!;
    }
    // 追加未知类型
    for (var entry in map.entries) {
      if (!ordered.containsKey(entry.key)) ordered[entry.key] = entry.value;
    }
    _groupedResultsSource = _results;
    return _groupedResultsCache = ordered;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Build
  // ──────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCompact = size.shortestSide < 600;
    final hasResultsPanel =
        _results.isNotEmpty ||
        _isSearching ||
        _searchFailed ||
        _currentQuery.trim().isNotEmpty ||
        _scope != SearchScope.all;

    // 🚀 电脑端（非 Compact）面板使用全不透明色
    final panelColor = isDark
        ? colorScheme.surfaceContainerLow.withValues(
            alpha: isCompact ? 0.96 : 1.0,
          )
        : colorScheme.surface.withValues(alpha: isCompact ? 0.98 : 1.0);

    // 桌面平台 (Windows/Linux/macOS) 窗口本身是透明的，
    // BackdropFilter 会模糊桌面而非 App 内容，必须改用纯色覆盖方案。
    final bool isDesktop = !kIsWeb && AppPlatform.isDesktop;

    // 移动端/Web 磨砂遮罩色
    final mobileBackdropColor = isDark
        ? colorScheme.scrim.withValues(alpha: 0.26)
        : colorScheme.surface.withValues(alpha: 0.16);

    // 桌面端：叠在不透明 Scaffold 背景上的半透明遮罩
    final desktopOverlayColor = colorScheme.scrim.withValues(
      alpha: isDark ? 0.55 : 0.30,
    );

    return Scaffold(
      // 桌面端必须是不透明背景，防止透出操作系统桌面
      backgroundColor: isDesktop
          ? Theme.of(context).colorScheme.surface
          : Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: KeyboardListener(
        focusNode: _keyboardFocusNode,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: [
            // 背景遮罩
            GestureDetector(
              onTap: _close,
              child: isDesktop
                  ? Container(color: desktopOverlayColor)
                  : OptionalLiquidGlassBackdropScope(
                      isSolidBackground: false,
                      child: PlatformBackdropFilter(
                        filter: AppImageFilters.blur15,
                        child: Container(color: mobileBackdropColor),
                      ),
                    ),
            ),
            // ── 内容 ──
            SafeArea(
              child: AnimatedBuilder(
                animation: _animController,
                child: RepaintBoundary(
                  key: _contentBoundaryKey,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isCompact ? size.width : 1180,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final maxHeight = constraints.maxHeight;
                          final topMargin =
                              isCompact &&
                                  (keyboardInset > 0 || _resultRouteOpen)
                              ? 16.0
                              : 60.0;
                          const horizontalMargin = 20.0;
                          const bottomMargin = 20.0;
                          const minPanelHeight = 200.0;
                          final keyboardAdjustedMaxHeight =
                              (maxHeight - keyboardInset).clamp(0.0, maxHeight);
                          final availableHeight =
                              (keyboardAdjustedMaxHeight -
                                      topMargin -
                                      bottomMargin)
                                  .clamp(0.0, maxHeight);
                          final panelHeight = availableHeight < minPanelHeight
                              ? availableHeight
                              : availableHeight.clamp(
                                  minPanelHeight,
                                  maxHeight,
                                );

                          return Container(
                            margin: EdgeInsets.fromLTRB(
                              horizontalMargin,
                              topMargin,
                              horizontalMargin,
                              bottomMargin,
                            ),
                            padding: const EdgeInsets.all(16),
                            constraints: BoxConstraints(maxHeight: panelHeight),
                            decoration: BoxDecoration(
                              color: panelColor,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colorScheme.shadow.withValues(
                                    alpha: isDark ? 0.25 : 0.12,
                                  ),
                                  blurRadius: 36,
                                  offset: const Offset(0, 18),
                                ),
                              ],
                            ),
                            child: LayoutBuilder(
                              builder: (context, contentConstraints) {
                                final header = [
                                  KeyedSubtree(
                                    key: _searchInputKey,
                                    child: _buildSearchInput(
                                      colorScheme,
                                      isDark,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildSearchScopeHint(colorScheme, isDark),
                                  const SizedBox(height: 12),
                                ];
                                // On landscape with a keyboard, keep all controls
                                // reachable by scrolling instead of overflowing.
                                if (contentConstraints.maxHeight < 240) {
                                  return SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ...header,
                                        if (hasResultsPanel)
                                          SizedBox(
                                            height: 200,
                                            child: _buildResultsPanel(
                                              colorScheme,
                                              isDark,
                                              size,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                }
                                return Column(
                                  mainAxisSize: hasResultsPanel
                                      ? MainAxisSize.max
                                      : MainAxisSize.min,
                                  children: [
                                    ...header,
                                    if (hasResultsPanel)
                                      Expanded(
                                        child: _buildResultsPanel(
                                          colorScheme,
                                          isDark,
                                          size,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                builder: (context, child) {
                  if (_animController.value >= 0.999) {
                    return child!;
                  }
                  return FadeTransition(opacity: _fadeAnimation, child: child);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 搜索框
  // ──────────────────────────────────────────────────────────────────────────

  Widget _buildSearchInput(ColorScheme colorScheme, bool isDark) {
    final glassConfiguration = LiquidGlassEffectService.configuration;
    if (glassConfiguration.enabled) {
      final enhanced =
          glassConfiguration.mode == LiquidGlassEffectMode.enhanced;
      return GlassTextField.search(
        controller: _controller,
        focusNode: _inputFocusNode,
        placeholder: _scope == SearchScope.all
            ? '多关键词搜全应用'
            : '在${_scope.label}中搜索',
        onChanged: _onQueryChanged,
        prefixIcon: Icon(
          Icons.search_rounded,
          color: colorScheme.primary,
          size: 24,
        ),
        suffixIcon: Semantics(
          label: '清空搜索',
          button: true,
          child: const Icon(Icons.close_rounded),
        ),
        onSuffixTap: () {
          _controller.clear();
          _onQueryChanged('');
        },
        textStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        placeholderStyle: TextStyle(
          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
        ),
        height: 64,
        shape: const LiquidRoundedRectangle(borderRadius: 24),
        settings: LiquidGlassSettings(
          bodyMode: GlassBodyMode.clear,
          glassColor: colorScheme.primary.withValues(
            alpha: isDark ? 0.14 : 0.11,
          ),
          thickness: enhanced ? 22 : 18,
          blur: enhanced ? 10 : 8,
          chromaticAberration: enhanced ? 0.004 : 0.002,
          lightIntensity: isDark ? 0.56 : 0.62,
          ambientStrength: isDark ? 0.12 : 0.14,
          backerColor: colorScheme.surface.withValues(
            alpha: liquidGlassBackerOpacity(
              isDark ? 0.56 : 0.68,
              glassConfiguration,
            ),
          ),
        ),
        useOwnLayer: true,
        // This search surface enters with a route animation, so avoid the
        // premium texture-capture path reserved for static glass surfaces.
        quality: GlassQuality.standard,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.15),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: TextField(
        controller: _controller,
        focusNode: _inputFocusNode,
        onChanged: _onQueryChanged,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        decoration: InputDecoration(
          hintText: _scope == SearchScope.all
              ? '多关键词搜全应用'
              : '在${_scope.label}中搜索',
          hintStyle: TextStyle(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: colorScheme.primary,
            size: 24,
          ),
          suffixIcon: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: '清空搜索',
            onPressed: () {
              _controller.clear();
              _onQueryChanged('');
            },
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 20),
        ),
      ),
    );
  }

  Widget _buildSearchScopeHint(ColorScheme colorScheme, bool isDark) {
    final moreSelected = !SearchScope.common.contains(_scope);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final scope in SearchScope.common)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('search_scope_${scope.name}'),
                    label: Text(scope.label),
                    selected: _scope == scope,
                    onSelected: (_) => _selectScope(scope),
                  ),
                ),
              PopupMenuButton<SearchScope>(
                key: const ValueKey('search_scope_more'),
                tooltip: '更多搜索范围',
                initialValue: moreSelected ? _scope : null,
                onSelected: _selectScope,
                itemBuilder: (context) => [
                  for (final scope in SearchScope.values)
                    if (!SearchScope.common.contains(scope))
                      CheckedPopupMenuItem(
                        value: scope,
                        checked: _scope == scope,
                        child: Text(scope.label),
                      ),
                ],
                child: Chip(
                  avatar: Icon(
                    moreSelected ? Icons.check : Icons.expand_more_rounded,
                    size: 18,
                  ),
                  label: Text(moreSelected ? _scope.label : '更多'),
                  backgroundColor: moreSelected
                      ? colorScheme.secondaryContainer
                      : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Flexible(
              child: Text(
                '搜索范围：${_scope.label}',
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
            if (_isSearching)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: AppLoadingIndicator(size: 14),
              ),
          ],
        ),
      ],
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 结果面板（分组）
  // ──────────────────────────────────────────────────────────────────────────

  Widget _buildResultsPanel(
    ColorScheme colorScheme,
    bool isDark,
    Size screenSize,
  ) {
    return AppSkeletonSwitcher(
      isLoading: _results.isEmpty && _isSearching,
      skeletonBuilder: (_) => _buildSearchSkeleton(isDark, screenSize),
      childBuilder: (_) {
        if (_results.isEmpty && !_isSearching) {
          return _buildEmptyState(colorScheme, isDark);
        }

        final dateQueryHint = _extractDateQueryHint();

        final groups = _groupResults();
        final sections = <_SearchSectionLayoutItem>[];

        for (var entry in groups.entries) {
          final type = entry.key;
          final items = entry.value;
          final meta =
              _typeMeta[type] ?? const _TypeMeta('其他', Icons.help_outline);
          final isExpanded = _expanded[type] ?? false;
          final displayItems = isExpanded ? items : items.take(3).toList();
          final hasMore = items.length > 3 && !isExpanded;
          final estimatedHeight =
              58 + (displayItems.length * 86.0) + (hasMore ? 38 : 0);

          sections.add(
            _SearchSectionLayoutItem(
              widget: _buildSection(
                type: type,
                meta: meta,
                items: displayItems,
                hasMore: hasMore,
                totalCount: items.length,
                colorScheme: colorScheme,
                isDark: isDark,
              ),
              estimatedHeight: estimatedHeight,
            ),
          );
        }

        final isCompact = screenSize.shortestSide < 600;

        return LayoutBuilder(
          builder: (context, constraints) {
            final banner = dateQueryHint == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? colorScheme.surfaceContainerHighest
                            : colorScheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colorScheme.primary.withValues(
                            alpha: isDark ? 0.18 : 0.12,
                          ),
                        ),
                      ),
                      child: Text(
                        dateQueryHint,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? colorScheme.onSurface
                              : colorScheme.primary,
                        ),
                      ),
                    ),
                  );

            final useTwoColumns = !isCompact && constraints.maxWidth >= 960;
            if (!useTwoColumns) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    banner,
                    ...sections.map((section) => section.widget),
                  ],
                ),
              );
            }

            final gutter = 12.0;
            final columnWidth = (constraints.maxWidth - gutter) / 2;
            final leftColumn = <Widget>[];
            final rightColumn = <Widget>[];
            double leftHeight = 0;
            double rightHeight = 0;

            for (final section in sections) {
              final wrapped = SizedBox(
                width: columnWidth,
                child: section.widget,
              );
              if (leftHeight <= rightHeight) {
                leftColumn.add(wrapped);
                leftHeight += section.estimatedHeight;
              } else {
                rightColumn.add(wrapped);
                rightHeight += section.estimatedHeight;
              }
            }

            Widget buildColumn(List<Widget> children) {
              if (children.isEmpty) return const SizedBox.shrink();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i != children.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            }

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  banner,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: columnWidth,
                        child: buildColumn(leftColumn),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: columnWidth,
                        child: buildColumn(rightColumn),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String? _extractDateQueryHint() {
    for (final result in _results) {
      final hint = result.extraData?['date_query_hint']?.toString().trim();
      if (hint != null && hint.isNotEmpty) return hint;
    }
    return null;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 分类区块
  // ──────────────────────────────────────────────────────────────────────────

  Widget _buildSection({
    required SearchResultType type,
    required _TypeMeta meta,
    required List<SearchResult> items,
    required bool hasMore,
    required int totalCount,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    final typeColor = _typeColor(type, colorScheme);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── 分类标题栏 ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: isDark ? 0.15 : 0.06),
              ),
              child: Row(
                children: [
                  Icon(meta.icon, color: typeColor, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    meta.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: typeColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$totalCount',
                      style: TextStyle(
                        fontSize: 11,
                        color: typeColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // ── 条目列表 ──
            ...items.asMap().entries.map((entry) {
              final index = entry.key;
              final item = entry.value;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: colorScheme.cdtDivider,
                    ),
                  _buildResultTile(item, typeColor, colorScheme, isDark),
                ],
              );
            }),
            // ── 展开更多 ──
            if (hasMore)
              InkWell(
                onTap: () => setState(() => _expanded[type] = true),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: colorScheme.cdtDivider),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: typeColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '查看全部 $totalCount 项',
                        style: TextStyle(
                          fontSize: 12,
                          color: typeColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 单条搜索结果 Tile
  // ──────────────────────────────────────────────────────────────────────────

  Widget _buildResultTile(
    SearchResult item,
    Color typeColor,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final isCompleted = item.extraData?['is_completed'] == 1;

    return Material(
      key: _resultKeys.putIfAbsent(item.id, GlobalKey.new),
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleResultClick(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 图标 ──
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  item.icon,
                  color: isCompleted ? colorScheme.cdtDisabled : typeColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              // ── 文本 ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Keep the full settings path below the title so long
                    // paths cannot squeeze the title out on narrow screens.
                    _highlightText(
                      item.title,
                      _currentQuery,
                      TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: isCompleted
                            ? colorScheme.cdtDisabled
                            : colorScheme.onSurface,
                        decoration: isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                      colorScheme.primary,
                    ),
                    if (item.breadcrumb != null)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.breadcrumb!,
                          style: TextStyle(
                            fontSize: 10,
                            color: typeColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    // 副标题
                    if (item.subtitle != null && item.subtitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: _highlightText(
                          item.subtitle!,
                          _currentQuery,
                          TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.78,
                            ),
                          ),
                          colorScheme.primary,
                        ),
                      ),
                    // 待办额外信息标签
                    if (item.type == SearchResultType.todo)
                      _buildTodoTags(item, colorScheme),
                  ],
                ),
              ),
              // ── 右侧箭头 ──
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 待办专属的小标签行（已完成、团队、截止等）
  Widget _buildTodoTags(SearchResult item, ColorScheme colorScheme) {
    final tags = <Widget>[];
    final data = item.extraData ?? {};

    if (data['is_completed'] == 1) {
      tags.add(_chip('已完成', colorScheme.cdtSuccess));
    }
    if (data['is_skipped'] == 1) {
      tags.add(_chip('已跳过本期', colorScheme.tertiary));
    }
    if (data['team_name'] != null && (data['team_name'] as String).isNotEmpty) {
      tags.add(_chip('📌 ${data['team_name']}', colorScheme.secondary));
    }

    if (tags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Wrap(spacing: 6, children: tags),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 关键词高亮
  // ──────────────────────────────────────────────────────────────────────────

  List<String> _highlightTermsFor(String query) {
    if (_cachedHighlightQuery == query) return _cachedHighlightTerms;

    _cachedHighlightQuery = query;
    _cachedHighlightTerms = query
        .split(_highlightTermSeparator)
        .map((term) => term.trim().toLowerCase())
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    return _cachedHighlightTerms;
  }

  List<_TextMatch> _highlightMatchesFor(String text, List<String> terms) {
    final cached = _highlightMatchesCache[text];
    if (cached != null) return cached;

    final lower = text.toLowerCase();
    final matches = <_TextMatch>[];
    for (final term in terms) {
      var start = 0;
      while (true) {
        final index = lower.indexOf(term, start);
        if (index == -1) break;
        matches.add(_TextMatch(index, index + term.length));
        start = index + term.length;
      }
    }

    if (matches.isEmpty) {
      return _highlightMatchesCache[text] = const <_TextMatch>[];
    }

    matches.sort((a, b) => a.start.compareTo(b.start));
    final merged = <_TextMatch>[];
    for (final match in matches) {
      if (merged.isEmpty || match.start > merged.last.end) {
        merged.add(match);
      } else if (match.end > merged.last.end) {
        merged[merged.length - 1] = _TextMatch(merged.last.start, match.end);
      }
    }
    return _highlightMatchesCache[text] = merged;
  }

  Widget _highlightText(
    String text,
    String query,
    TextStyle style,
    Color highlightColor,
  ) {
    final terms = _highlightTermsFor(query);

    if (terms.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    final merged = _highlightMatchesFor(text, terms);
    if (merged.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    final highlightStyle = style.copyWith(
      color: highlightColor,
      fontWeight: FontWeight.w900,
      backgroundColor: highlightColor.withValues(alpha: 0.1),
    );
    final List<TextSpan> spans = [];
    int start = 0;
    for (final m in merged) {
      if (m.start > start) {
        spans.add(TextSpan(text: text.substring(start, m.start), style: style));
      }
      spans.add(
        TextSpan(text: text.substring(m.start, m.end), style: highlightStyle),
      );
      start = m.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start), style: style));
    }
    return RichText(
      text: TextSpan(children: spans, style: style),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 空状态
  // ──────────────────────────────────────────────────────────────────────────

  Widget _buildEmptyState(ColorScheme colorScheme, bool isDark) {
    final emptyQuery = _currentQuery.trim().isEmpty;
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark
              ? colorScheme.surfaceContainerHighest
              : colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: AppEmptyState(
          icon: _searchFailed ? Icons.error_outline : Icons.search_off_rounded,
          title: _searchFailed
              ? '搜索暂时不可用'
              : emptyQuery
              ? '输入关键词，在${_scope.label}中搜索'
              : '在${_scope.label}中未找到“${_currentQuery.trim()}”',
          message: _searchFailed
              ? '请重试当前范围的搜索'
              : emptyQuery
              ? '可搜索多个关键词，也可以输入日期'
              : '试试其他关键词或搜索范围',
          actionLabel: _searchFailed
              ? '重试'
              : !emptyQuery && _scope != SearchScope.all
              ? '搜索全部'
              : null,
          onAction: _searchFailed
              ? () => _executeSearch(_currentQuery, recordHistory: false)
              : () => _selectScope(SearchScope.all),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }

  // 🚀 搜索结果骨架屏
  Widget _buildSearchSkeleton(bool isDark, Size screenSize) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest
        .withValues(alpha: isDark ? 0.42 : 0.55);

    return ListView(
      children: List.generate(
        4,
        (i) => Container(
          height: 70,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}
