import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/huawei_watch_sync.dart';
import '../widgets/app_detail_widgets.dart';

class HuaweiWatchScreen extends StatefulWidget {
  const HuaweiWatchScreen({super.key});
  @override
  State<HuaweiWatchScreen> createState() => _HuaweiWatchScreenState();
}

class _HuaweiWatchScreenState extends State<HuaweiWatchScreen> {
  final _sync = HuaweiWatchSync();
  bool _busy = false;
  String _status = '打开手表上的 CountDownTodo 首页';
  @override
  void dispose() {
    unawaited(_sync.close());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _status = '正在连接并等待手表确认…';
    });
    String status;
    try {
      await _sync.sync();
      status = '手表已确认接收。保持本页打开可回写待办';
    } on PlatformException catch (e) {
      status = e.message ?? '连接失败';
    } on TimeoutException {
      status = '未收到手表确认，请检查连接和签名后重试';
    } on FormatException catch (e) {
      status = e.message;
    } catch (_) {
      status = '同步中断，请确认登录状态后重试';
    }
    if (mounted) {
      setState(() {
        _status = status;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AppDetailScreen(
    appBarTitle: '华为手表',
    icon: Icons.watch_outlined,
    title: 'Wear Engine',
    headerSubtitle: _status,
    sections: [
      const Text(
        '请在华为运动健康中仅连接目标手表。同步会发送最多 20 条未完成待办及备注、12 个倒计时、未来七天最多 40 节课和当前番茄钟状态。',
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _busy ? null : _start,
        icon: const Icon(Icons.sync),
        label: Text(_busy ? '同步中' : '连接并同步'),
      ),
      const SizedBox(height: 16),
      const Text('手表退出应用后需重新同步。番茄钟仅显示同步时的状态，手机暂停或切换阶段后请再次同步。离开本页会停止接收手表操作。'),
    ],
  );
}
