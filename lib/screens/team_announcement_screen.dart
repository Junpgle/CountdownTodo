import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../models.dart';
import '../utils/app_dialogs.dart';
import '../utils/json_value_parser.dart';
import '../widgets/app_sheet_widgets.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/app_state_views.dart';
import '../widgets/floating_glass_control.dart';
import '../utils/time_utils.dart';

class TeamAnnouncementScreen extends StatefulWidget {
  final Team team;
  const TeamAnnouncementScreen({super.key, required this.team});

  @override
  State<TeamAnnouncementScreen> createState() => _TeamAnnouncementScreenState();
}

class _TeamAnnouncementScreenState extends State<TeamAnnouncementScreen> {
  bool _isLoading = true;
  List<TeamAnnouncement> _announcements = [];

  @override
  void initState() {
    super.initState();
    _loadAnnouncements();
  }

  Future<void> _loadAnnouncements() async {
    setState(() => _isLoading = true);
    try {
      final list = await ApiService.fetchTeamAnnouncements(widget.team.uuid);
      if (mounted) {
        setState(() {
          _announcements = list
              .map((e) => TeamAnnouncement.fromJson(e))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAsRead(String uuid) async {
    final res = await ApiService.markAnnouncementAsRead(uuid);
    if (res['success'] == true) {
      _loadAnnouncements();
    }
  }

  Future<void> _deleteAnnouncement(String uuid) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: '确认撤回',
      message: '确定要撤回这条公告吗？撤回后所有成员将无法查看。',
      confirmLabel: '确定撤回',
      destructive: true,
    );

    if (!confirmed || !mounted) return;
    final res = await ApiService.deleteTeamAnnouncement(uuid);
    if (!mounted) return;
    if (res['success'] == true) {
      _loadAnnouncements();
      AppSnackBars.showSnackBar(
        context,
        const SnackBar(content: Text('公告已撤回')),
      );
    }
  }

  void _showCreateAnnouncementDialog() {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateTeamAnnouncementSheet(
        teamUuid: widget.team.uuid,
        onPublished: _loadAnnouncements,
      ),
    );
  }

  void _showAnnouncementStats(TeamAnnouncement announcement) async {
    showAppDialog(
      context: context,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final res = await ApiService.fetchAnnouncementStats(announcement.uuid);
    if (!mounted) return;
    Navigator.pop(context); // close loading

    if (res['success'] == true) {
      final readRateValue = res['read_rate'];
      final readRate = readRateValue is num
          ? readRateValue.toDouble()
          : double.tryParse(readRateValue?.toString() ?? '') ?? 0;
      final readMembers = res['read_members'] is List
          ? res['read_members'] as List
          : const <dynamic>[];

      showAppModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSheetDragHandle(margin: EdgeInsets.only(bottom: 16)),
              const Text(
                '阅读率统计',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStatItem('已读人数', '${res['read_count']}'),
                  _buildStatItem('总人数', '${res['total_members']}'),
                  _buildStatItem(
                    '阅读率',
                    '${(readRate * 100).toStringAsFixed(1)}%',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                '已读成员列表',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: readMembers.isEmpty
                    ? const SizedBox(
                        height: 48,
                        child: Center(child: Text('暂无已读成员')),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemExtent: 56.0,
                        itemCount: readMembers.length,
                        itemBuilder: (context, index) {
                          final member = readMembers[index] is Map
                              ? (readMembers[index] as Map)
                                    .cast<String, dynamic>()
                              : const <String, dynamic>{};
                          final readAt = JsonValueParser.toInt(
                            member['read_at'],
                            fallback: DateTime.now().millisecondsSinceEpoch,
                          );
                          final time = AppTimeFormats.dateFormatter(
                            'MM-dd HH:mm',
                          ).format(DateTime.fromMillisecondsSinceEpoch(readAt));
                          return RepaintBoundary(
                            key: ValueKey(member['username'] ?? index),
                            child: ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.person, size: 16),
                              ),
                              title: Text(
                                member['username']?.toString() ?? '未知成员',
                              ),
                              trailing: Text(
                                time,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.secondary,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAdmin = widget.team.userRole == TeamRole.admin;
    final topBarHeight = floatingGlassTopBarHeight(context);

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF121212)
          : const Color(0xFFF7F8FA),
      extendBodyBehindAppBar: true,
      appBar: FloatingGlassAppBar(
        title: Text(
          '${widget.team.name} 公告',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        flexibleSpace: const FloatingGlassTopBarBackground(),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAnnouncements,
          ),
        ],
      ),
      body: FloatingGlassTopBarContentFade(
        topBarHeight: topBarHeight,
        child: AppSkeletonSwitcher(
          isLoading: _isLoading,
          skeletonBuilder: (_) => AppSkeletonListPage(
            topPadding: topBarHeight + 8,
            itemCount: 4,
            itemHeight: 108,
          ),
          childBuilder: (_) => _announcements.isEmpty
              ? _buildEmptyState(isDark)
              : RefreshIndicator(
                  onRefresh: _loadAnnouncements,
                  child: ListView.builder(
                    padding: EdgeInsets.fromLTRB(16, topBarHeight + 12, 16, 12),
                    findChildIndexCallback: (Key key) {
                      if (key is ValueKey<String>) {
                        final uuid = key.value;
                        final index = _announcements.indexWhere(
                          (a) => a.uuid == uuid,
                        );
                        return index != -1 ? index : null;
                      }
                      return null;
                    },
                    itemCount: _announcements.length,
                    itemBuilder: (context, index) => _buildAnnouncementCard(
                      _announcements[index],
                      isDark,
                      isAdmin,
                    ),
                  ),
                ),
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingGlassActionButton.extended(
              onPressed: _showCreateAnnouncementDialog,
              backgroundColor: Theme.of(context).colorScheme.secondary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('发布公告'),
            )
          : null,
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return AppEmptyState(
      icon: Icons.campaign_outlined,
      iconSize: 64,
      iconColor: Theme.of(context).colorScheme.onSurfaceVariant
          .withValues(alpha: 0.35),
      title: '暂无团队公告',
    );
  }

  Widget _buildAnnouncementCard(
    TeamAnnouncement ann,
    bool isDark,
    bool isAdmin,
  ) {
    final timeStr = AppTimeFormats.dateFormatter('yyyy-MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(ann.createdAt));
    final expiryStr = ann.expiresAt != null
        ? AppTimeFormats.dateFormatter('MM-dd HH:mm')
              .format(DateTime.fromMillisecondsSinceEpoch(ann.expiresAt!))
        : '永久';

    return RepaintBoundary(
      key: ValueKey<String>(ann.uuid),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: ann.isPriority
              ? Border.all(
                  color: Colors.orange.withValues(alpha: 0.5),
                  width: 2,
                )
              : null,
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            if (ann.isPriority)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    '重要',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Text(
                                ann.title,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!ann.isRead)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '未读',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.person_rounded,
                        size: 14,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        ann.creatorName ?? '管理员',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.access_time_rounded,
                        size: 14,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      if (ann.expiresAt != null) ...[
                        const SizedBox(width: 12),
                        Icon(
                          Icons.timer_off_outlined,
                          size: 14,
                          color: Colors.orange.shade300,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '到期: $expiryStr',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade300,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Divider(height: 1),
                  ),
                  Text(
                    ann.content,
                    style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white70 : Colors.black87,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isAdmin) ...[
                    TextButton.icon(
                      onPressed: () => _showAnnouncementStats(ann),
                      icon: const Icon(Icons.bar_chart_rounded, size: 18),
                      label: const Text('统计'),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .secondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => _deleteAnnouncement(ann.uuid),
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('撤回'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (!ann.isRead)
                    ElevatedButton.icon(
                      onPressed: () => _markAsRead(ann.uuid),
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text('确认已读'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.secondary
                            .withValues(alpha: 0.1),
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .secondary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    )
                  else
                    TextButton.icon(
                      onPressed: null,
                      icon: const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: Colors.green,
                      ),
                      label: const Text(
                        '已读',
                        style: TextStyle(color: Colors.green),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateTeamAnnouncementSheet extends StatefulWidget {
  final String teamUuid;
  final VoidCallback onPublished;

  const _CreateTeamAnnouncementSheet({
    required this.teamUuid,
    required this.onPublished,
  });

  @override
  State<_CreateTeamAnnouncementSheet> createState() =>
      _CreateTeamAnnouncementSheetState();
}

class _CreateTeamAnnouncementSheetState
    extends State<_CreateTeamAnnouncementSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  bool _isPosting = false;
  bool _isPriority = false;
  int? _selectedExpiryHours; // null means never

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        top: 12,
        left: 24,
        right: 24,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSheetDragHandle(margin: EdgeInsets.only(bottom: 20)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondary
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.campaign_rounded,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    '发布新公告',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    '重要置顶',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                  LiquidGlassSwitch(
                    value: _isPriority,
                    activeColor: Theme.of(context).colorScheme.secondary,
                    onChanged: (val) => setState(() => _isPriority = val),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            '有效期设置',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('永久'),
                selected: _selectedExpiryHours == null,
                onSelected: (_) => setState(() => _selectedExpiryHours = null),
              ),
              ChoiceChip(
                label: const Text('1天'),
                selected: _selectedExpiryHours == 24,
                onSelected: (_) => setState(() => _selectedExpiryHours = 24),
              ),
              ChoiceChip(
                label: const Text('3天'),
                selected: _selectedExpiryHours == 72,
                onSelected: (_) => setState(() => _selectedExpiryHours = 72),
              ),
              ChoiceChip(
                label: const Text('7天'),
                selected: _selectedExpiryHours == 168,
                onSelected: (_) => setState(() => _selectedExpiryHours = 168),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              labelText: '公告标题',
              hintText: '输入一个吸引人的标题...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              filled: true,
              fillColor: Colors.grey.withValues(alpha: 0.05),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _contentController,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: '公告内容',
              hintText: '详细描述公告信息...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              filled: true,
              fillColor: Colors.grey.withValues(alpha: 0.05),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isPriority
                    ? Colors.orange
                    : Theme.of(context).colorScheme.secondary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              onPressed: _isPosting
                  ? null
                  : () async {
                      if (_titleController.text.isEmpty ||
                          _contentController.text.isEmpty) {
                        AppSnackBars.showSnackBar(
                          context,
                          const SnackBar(content: Text('标题和内容不能为空')),
                        );
                        return;
                      }
                      setState(() => _isPosting = true);
                      int? expiresAt;
                      if (_selectedExpiryHours != null) {
                        expiresAt = DateTime.now()
                            .add(Duration(hours: _selectedExpiryHours!))
                            .millisecondsSinceEpoch;
                      }
                      final res = await ApiService.createTeamAnnouncement(
                        widget.teamUuid,
                        _titleController.text,
                        _contentController.text,
                        isPriority: _isPriority,
                        expiresAt: expiresAt,
                      );
                      if (!mounted || !context.mounted) return;
                      if (res['success'] == true) {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(context);
                        widget.onPublished();
                        AppSnackBars.showSnackBarFromMessenger(
                          messenger,
                          const SnackBar(
                            content: Text('公告已发布 🚀'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      } else {
                        AppSnackBars.showSnackBar(
                          context,
                          SnackBar(content: Text(res['error'] ?? '发布失败')),
                        );
                        setState(() => _isPosting = false);
                      }
                    },
              child: _isPosting
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(
                      _isPriority ? '发布重要公告' : '立即发布',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
