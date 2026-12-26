import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/huawei_watch_sync.dart';
import '../widgets/app_detail_widgets.dart';
import '../widgets/app_state_views.dart';

enum _Stage { idle, connecting, review, sending, synced, failed }

class HuaweiWatchScreen extends StatefulWidget {
  const HuaweiWatchScreen({super.key, this.createSync});

  @visibleForTesting
  final HuaweiWatchSync Function()? createSync;

  @override
  State<HuaweiWatchScreen> createState() => _HuaweiWatchScreenState();
}

class _HuaweiWatchScreenState extends State<HuaweiWatchScreen> {
  HuaweiWatchSync? _sync;
  _Stage _stage = _Stage.idle;
  String _device = '';
  String _error = '';

  void _release() {
    final sync = _sync;
    _sync = null;
    if (sync != null) unawaited(sync.close());
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _disconnect() {
    _release();
    setState(() => _stage = _Stage.idle);
  }

  Future<void> _perform() async {
    if (_stage == _Stage.connecting || _stage == _Stage.sending) return;
    final connect = _stage == _Stage.idle || _stage == _Stage.failed;
    final sync = connect
        ? (widget.createSync?.call() ?? HuaweiWatchSync())
        : _sync!;
    _sync = sync;
    setState(() => _stage = connect ? _Stage.connecting : _Stage.sending);
    try {
      if (connect) {
        final name = await sync.connect();
        if (!mounted || _sync != sync) return;
        setState(() {
          _device = name;
          _stage = _Stage.review;
        });
      } else {
        await sync.sync();
        if (!mounted || _sync != sync) return;
        setState(() => _stage = _Stage.synced);
      }
      return;
    } on PlatformException catch (e) {
      _error = e.message ?? '请检查华为运动健康的设备管理权限';
    } on TimeoutException {
      _error = connect ? '连接超时，请检查华为运动健康是否在运行。' : '未收到手表确认，请打开手表应用后重试。';
    } on FormatException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = '连接已中断，请检查登录和配对状态。';
    }
    if (!mounted || _sync != sync) return;
    _release();
    setState(() => _stage = _Stage.failed);
  }

  Widget _item(IconData icon, String title, String detail) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: Text(detail),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final busy = _stage == _Stage.connecting || _stage == _Stage.sending;
    final review = _stage == _Stage.review;
    final synced = _stage == _Stage.synced;
    final failed = _stage == _Stage.failed;
    final paired = review || synced || _stage == _Stage.sending;
    final (title, subtitle, button) = switch (_stage) {
      _Stage.idle => ('连接华为手表', '通过 Wear Engine 查找手表，确认设备后再发送数据。', '同意并查找手表'),
      _Stage.connecting => ('正在查找手表', '如出现华为授权提示，请选择是否允许访问设备基础信息。', '正在连接'),
      _Stage.review => (_device, '请核对手表名称。尚未发送个人数据。', '确认并同步'),
      _Stage.sending => (_device, '请在手表首页点击“允许本次”，等待同步完成。', '等待手表确认'),
      _Stage.synced => (_device, '手表已确认接收。保持本页打开，即可在手表上完成或撤销待办。', '再次同步'),
      _Stage.failed => ('未完成同步', _error, '重新查找手表'),
    };
    return AppDetailScreen(
      appBarTitle: '华为手表',
      icon: failed
          ? Icons.error_outline
          : synced
          ? Icons.check_circle_outline
          : Icons.watch_outlined,
      color: failed ? colors.error : colors.primary,
      iconSize: 48,
      titleSize: 21,
      title: title,
      headerSubtitle: subtitle,
      padding: const EdgeInsets.all(16),
      sections: [
        if (!paired)
          AppDetailSection(
            title: '设备访问说明',
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              _item(
                Icons.bluetooth_connected,
                '设备基础信息',
                '查询已配对手表的名称和连接状态，用于选择同步设备。不读取心率、运动或睡眠数据。',
              ),
              _item(
                Icons.devices_outlined,
                '连接前准备',
                '请在华为运动健康中只连接目标手表，允许其后台运行，并在表上打开 CountDownTodo Lite。',
              ),
            ],
          ),
        if (paired)
          AppDetailSection(
            title: '同步到手表的内容',
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              _item(
                Icons.checklist_rounded,
                '未完成待办',
                '最多 20 条，含任务标识、标题、备注和截止时间。允许手表回写完成状态。',
              ),
              _item(Icons.event_outlined, '倒计时', '最多 12 个，含标题和目标日期。'),
              _item(
                Icons.school_outlined,
                '课程表',
                '未来 7 天最多 40 节，含课程、时间、教室和教师。',
              ),
              _item(Icons.timer_outlined, '番茄钟', '仅显示当前计时和关联待办标题。切换阶段后需重新同步。'),
            ],
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: busy ? null : _perform,
          icon: busy
              ? const AppLoadingIndicator()
              : Icon(paired ? Icons.sync : Icons.bluetooth_searching),
          label: Text(button),
        ),
        if (busy)
          TextButton(
            onPressed: _disconnect,
            child: Text(_stage == _Stage.connecting ? '取消查找' : '取消同步'),
          ),
        if (!busy)
          TextButton(
            onPressed: paired ? _disconnect : () => Navigator.maybePop(context),
            child: Text(
              synced
                  ? '断开连接'
                  : review
                  ? '取消并断开'
                  : '暂不连接',
            ),
          ),
        Text(
          paired
              ? '断开或离开本页后停止接收手表操作。可在手表首页点击同步时间清除手机数据。断开连接不会撤销系统授权。'
              : '使用手表同步是可选的。若需管理授权，请在华为运动健康的“我的”中查看“设置”下的“设备能力开放”。',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}
