import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../storage_service.dart';
import 'course_service.dart';
import 'pomodoro_service.dart';

/// One foreground pairing session. Only IDs from its acknowledged snapshot
/// are eligible for writes, and only while their phone revision still matches.
class HuaweiWatchSync {
  static const _bridge = MethodChannel('cdt/huawei_watch');
  final _versions = <String, int>{};
  String? _user;
  String? _session;
  Completer<bool>? _permission;
  Completer<void>? _ack;
  int _sequence = 0;
  bool _writing = false;
  bool _closed = false;
  bool _connected = false;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_permission?.isCompleted == false) _permission!.complete(false);
    if (_ack?.isCompleted == false) _ack!.completeError(StateError('closed'));
    _permission = null;
    _ack = null;
    _connected = false;
    if (_user == null) return;
    _session = null;
    _bridge.setMethodCallHandler(null);
    await _bridge.invokeMethod<void>('close');
  }

  Future<void> _send(Map<String, dynamic> data) async {
    if (_closed) throw StateError('closed');
    final code = await _bridge.invokeMethod<int>('send', jsonEncode(data));
    if (code != 207) {
      throw FormatException('发送失败（$code），请检查手表应用和签名');
    }
  }

  Future<String> connect() async {
    final user = await StorageService.getCurrentUsername();
    if (user == null || user.isEmpty) throw const FormatException('请先登录');
    if (_closed) throw StateError("closed");
    if (_writing) throw const FormatException('正在保存待办，请稍后重试');
    _session = null;
    _user = user;
    _versions.clear();
    _sequence = 0;
    _bridge.setMethodCallHandler(_receive);
    final name = await _bridge
        .invokeMethod<String>('connect')
        .timeout(const Duration(seconds: 50));
    if (_closed) throw StateError('closed');
    if (name == null || name.trim().isEmpty) {
      throw const FormatException('无法识别手表名称，请检查配对后重试');
    }
    _connected = true;
    return name;
  }

  Future<void> sync() async {
    final user = _user;
    if (!_connected ||
        user == null ||
        user != await StorageService.getCurrentUsername() ||
        _closed) {
      throw const FormatException('连接或账号已变更，请重新连接');
    }
    if (_writing) throw const FormatException('正在保存待办，请稍后重试');
    _session = null;
    _versions.clear();
    _sequence = 0;
    final session = const Uuid().v4();
    final permission = _permission = Completer<bool>();
    _session = session;
    _ack = null;
    try {
      await _send({'t': 'ask', 's': session});
      if (!await permission.future.timeout(const Duration(seconds: 45))) {
        throw const FormatException('手表未允许本次同步，请在手表首页重新确认。');
      }
    } on TimeoutException {
      throw const FormatException('等候授权超时，请更新手表应用并停留在首页后重试。');
    } finally {
      _permission = null;
      _session = null;
    }
    if (_closed || user != await StorageService.getCurrentUsername()) {
      throw const FormatException('连接或账号已变更，请重新连接');
    }
    final state = await _snapshot(user);
    if (_closed || user != await StorageService.getCurrentUsername()) {
      throw StateError('user changed');
    }
    _session = session;
    final ack = _ack = Completer<void>();
    try {
      final frames = watchFrames(state, session);
      if (frames.length > 64) throw const FormatException('数据过大，无法发送');
      for (final frame in frames) {
        await _send(frame);
      }
      await ack.future.timeout(const Duration(seconds: 12));
    } catch (_) {
      _ack = null;
      _session = null;
      rethrow;
    }
  }

  Future<void> _receive(MethodCall call) async {
    if (_closed || call.method != 'receive' || _session == null) return;
    final dynamic message;
    try {
      message = jsonDecode(call.arguments as String);
    } catch (_) {
      return;
    }
    if (message is! Map || message['s'] != _session) return;
    if (message['t'] == 'permission' && _permission?.isCompleted == false) {
      _permission!.complete(message['allow'] == true);
      return;
    }
    if (message['t'] == 'ack') {
      if (_ack?.isCompleted == false) _ack!.complete();
      return;
    }
    final id = message['id'];
    final done = message['done'];
    final seq = message['n'];
    if (message['t'] != 'set' ||
        _ack?.isCompleted != true ||
        _writing ||
        id is! String ||
        !_versions.containsKey(id) ||
        done is! bool ||
        seq is! int ||
        seq <= _sequence) {
      return;
    }
    _sequence = seq;
    _writing = true;
    final session = _session;
    final user = _user!;
    bool ok = false;
    try {
      final todo = await StorageService.getTodoByUuid(user, id);
      if (todo != null &&
          !todo.isDeleted &&
          !todo.isSkipped &&
          !todo.hasConflict &&
          todo.updatedAt == _versions[id] &&
          await StorageService.getCurrentUsername() == user &&
          session == _session) {
        if (todo.isDone != done) {
          todo.isDone = done;
          todo.markAsChanged();
          await StorageService.updateSingleTodo(user, todo);
        }
        final saved = await StorageService.getTodoByUuid(user, id);
        if (saved != null &&
            saved.isDone == done &&
            !saved.isDeleted &&
            session == _session) {
          _versions[id] = saved.updatedAt;
          ok = true;
        }
      }
    } catch (_) {
      ok = false;
    } finally {
      _writing = false;
    }
    if (!_closed && session == _session) {
      try {
        await _send({'s': session, 't': 'result', 'n': seq, 'ok': ok});
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>> _snapshot(String user) async {
    final todos = await StorageService.getTodos(user);
    final countdowns = await StorageService.getCountdowns(user);
    final courses = await CourseService.getAllCourses(user);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final until = AppTimeFormats.date(
      DateTime(now.year, now.month, now.day + 7),
    );
    final start = AppTimeFormats.date(today);
    final run = await PomodoroService.loadRunState();
    final upcoming =
        countdowns
            .where((c) => !c.isDeleted && !c.targetDate.isBefore(today))
            .toList()
          ..sort((a, b) => a.targetDate.compareTo(b.targetDate));
    final upcomingCourses =
        courses
            .where(
              (c) =>
                  c.date.compareTo(start) >= 0 && c.date.compareTo(until) < 0,
            )
            .toList()
          ..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
          });
    String short(String? value) =>
        String.fromCharCodes((value ?? '').runes.take(36));
    String time(int hhmm) => AppTimeFormats.hourMinute(hhmm ~/ 100, hhmm % 100);
    return {
      'todo': todos
          .where(
            (t) => !t.isDone && !t.isDeleted && !t.isSkipped && !t.hasConflict,
          )
          .take(20)
          .map((t) {
            _versions[t.id] = t.updatedAt;
            return {
              'id': t.id,
              'title': short(t.title),
              'description': short(t.remark),
              'endDate': t.dueDate?.millisecondsSinceEpoch,
            };
          })
          .toList(),
      'countdown': [
        for (final c in upcoming.take(12))
          {
            'title': short(c.title),
            'targetDate': c.targetDate.millisecondsSinceEpoch,
          },
      ],
      'course': [
        for (final c in upcomingCourses.take(40))
          {
            'name': short(c.courseName),
            'date': c.date,
            'teacher': short(c.teacherName),
            'location': short(c.roomName),
            'startTime': time(c.startTime),
            'endTime': time(c.endTime),
          },
      ],
      if (run != null &&
          (run.phase == PomodoroPhase.focusing ||
              run.phase == PomodoroPhase.breaking))
        'focus': {
          'rest': run.phase == PomodoroPhase.breaking,
          'end': run.targetEndMs,
          'paused': run.isPaused,
          'at': run.pausedAtMs > 0
              ? run.pausedAtMs
              : now.millisecondsSinceEpoch,
          'up':
              run.mode == TimerMode.countUp &&
              run.phase == PomodoroPhase.focusing,
          'start': run.sessionStartMs + run.accumulatedMs,
          'title': short(run.todoTitle),
        },
    };
  }
}

// Bound frames by encoded bytes, including JSON escaping. Never split a rune.
List<Map<String, dynamic>> watchFrames(
  Map<String, dynamic> data,
  String session,
) {
  final chunks = <String>[];
  var buffer = StringBuffer();
  var size = 0;
  for (final rune in jsonEncode(data).runes) {
    final char = String.fromCharCode(rune);
    final bytes = utf8.encode(jsonEncode(char)).length - 2;
    if (size + bytes > 850) {
      chunks.add(buffer.toString());
      buffer = StringBuffer();
      size = 0;
    }
    buffer.write(char);
    size += bytes;
  }
  chunks.add(buffer.toString());
  return [
    for (var i = 0; i < chunks.length; i++)
      {
        't': 'part',
        's': session,
        'i': i,
        'count': chunks.length,
        'body': chunks[i],
      },
  ];
}
