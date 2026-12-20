import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'app_platform.dart';

const Duration _workerIdleTimeout = Duration(seconds: 30);

Isolate? _workerIsolate;
SendPort? _workerSendPort;
ReceivePort? _mainReceivePort;
StreamSubscription<dynamic>? _mainReceiveSub;
ReceivePort? _workerExitPort;
StreamSubscription<dynamic>? _workerExitSub;
Future<SendPort>? _startingWorker;
Completer<SendPort>? _startingHandshake;
int _workerEpoch = 0;
int _nextRequestId = 0;
final Map<int, Completer<dynamic>> _pendingRequests =
    <int, Completer<dynamic>>{};
Timer? _idleShutdownTimer;
bool _disposeWhenIdle = false;

Future<dynamic> decodeJsonInWorker(String source) =>
    _runWorkerTask(isEncode: false, payload: source);

Future<String> encodeJsonInWorker(Object? value) async {
  final result = await _runWorkerTask(isEncode: true, payload: value);
  return result as String;
}

void disposeAsyncJsonWorker({bool onlyIfIdle = true}) {
  _idleShutdownTimer?.cancel();
  _idleShutdownTimer = null;
  if (onlyIfIdle && (_pendingRequests.isNotEmpty || _startingWorker != null)) {
    _disposeWhenIdle = true;
    return;
  }
  _disposeWhenIdle = false;
  _shutdownWorkerNow();
}

Future<dynamic> _runWorkerTask({
  required bool isEncode,
  required Object? payload,
}) async {
  _idleShutdownTimer?.cancel();
  _idleShutdownTimer = null;
  _disposeWhenIdle = false;

  final port = await _ensureWorkerPort();
  final id = ++_nextRequestId;
  final completer = Completer<dynamic>();
  _pendingRequests[id] = completer;

  try {
    port.send(<Object?>[id, isEncode, payload]);
  } catch (e, st) {
    _pendingRequests.remove(id);
    if (!completer.isCompleted) {
      completer.completeError(e, st);
    }
    _onRequestFinished();
  }
  return completer.future;
}

Future<SendPort> _ensureWorkerPort() {
  final existing = _workerSendPort;
  if (existing != null) {
    return Future<SendPort>.value(existing);
  }
  final inflight = _startingWorker;
  if (inflight != null) {
    return inflight;
  }
  final starting = _spawnWorker();
  _startingWorker = starting;
  return starting;
}

Future<SendPort> _spawnWorker() {
  final epoch = ++_workerEpoch;
  final mainPort = ReceivePort();
  final exitPort = ReceivePort();
  final handshake = Completer<SendPort>();

  _mainReceivePort = mainPort;
  _workerExitPort = exitPort;
  _startingHandshake = handshake;

  _mainReceiveSub = mainPort.listen((message) {
    if (epoch != _workerEpoch) return;
    if (message is SendPort) {
      if (identical(_startingHandshake, handshake)) {
        _startingHandshake = null;
      }
      if (!handshake.isCompleted) {
        _workerSendPort = message;
        handshake.complete(message);
      }
      return;
    }
    if (message is List<Object?> && message.length >= 3) {
      final id = message[0] as int;
      final ok = message[1] as bool;
      final completer = _pendingRequests.remove(id);
      if (completer != null && !completer.isCompleted) {
        if (ok) {
          completer.complete(message[2]);
        } else {
          completer.completeError(_reconstructWorkerError(message));
        }
      }
      _onRequestFinished();
    }
  });

  _workerExitSub = exitPort.listen((_) {
    if (epoch != _workerEpoch) return;
    if (!handshake.isCompleted) {
      handshake.completeError(
        StateError('Async JSON worker exited before handshake'),
      );
    }
    _failAllPending(StateError('Async JSON worker exited unexpectedly'));
    _resetWorkerState();
  });

  Isolate.spawn<SendPort>(
    _jsonWorkerMain,
    mainPort.sendPort,
    onExit: exitPort.sendPort,
    debugName: 'AsyncJsonWorker',
  ).then(
    (spawned) {
      if (epoch != _workerEpoch) {
        spawned.kill(priority: Isolate.immediate);
        mainPort.close();
        exitPort.close();
        return;
      }
      _workerIsolate = spawned;
    },
    onError: (Object e, StackTrace st) {
      if (!handshake.isCompleted) {
        handshake.completeError(e, st);
      }
      if (epoch == _workerEpoch) {
        _resetWorkerState();
      }
    },
  );

  return handshake.future.whenComplete(() {
    if (identical(_startingHandshake, handshake)) {
      _startingHandshake = null;
    }
    if (epoch == _workerEpoch) {
      _startingWorker = null;
    }
  });
}

void _onRequestFinished() {
  if (_pendingRequests.isNotEmpty) return;
  if (_disposeWhenIdle) {
    _disposeWhenIdle = false;
    _shutdownWorkerNow();
    return;
  }
  if (!AppPlatform.isFlutterTest) {
    _idleShutdownTimer?.cancel();
    _idleShutdownTimer = Timer(_workerIdleTimeout, () {
      _idleShutdownTimer = null;
      if (_pendingRequests.isEmpty) {
        _shutdownWorkerNow();
      }
    });
  }
}

void _shutdownWorkerNow() {
  _workerEpoch++;
  final handshake = _startingHandshake;
  _startingHandshake = null;
  _startingWorker = null;
  if (handshake != null && !handshake.isCompleted) {
    handshake.completeError(StateError('Async JSON worker disposed'));
  }
  if (_pendingRequests.isNotEmpty) {
    _failAllPending(StateError('Async JSON worker disposed'));
  }
  final isolate = _workerIsolate;
  _resetWorkerState();
  isolate?.kill(priority: Isolate.immediate);
}

void _failAllPending(Object error) {
  if (_pendingRequests.isEmpty) return;
  final pending = List<Completer<dynamic>>.of(_pendingRequests.values);
  _pendingRequests.clear();
  for (final completer in pending) {
    if (!completer.isCompleted) {
      completer.completeError(error);
    }
  }
}

void _resetWorkerState() {
  _idleShutdownTimer?.cancel();
  _idleShutdownTimer = null;
  _workerSendPort = null;
  _workerIsolate = null;
  final mainSub = _mainReceiveSub;
  _mainReceiveSub = null;
  if (mainSub != null) {
    unawaited(mainSub.cancel());
  }
  final exitSub = _workerExitSub;
  _workerExitSub = null;
  if (exitSub != null) {
    unawaited(exitSub.cancel());
  }
  _mainReceivePort?.close();
  _mainReceivePort = null;
  _workerExitPort?.close();
  _workerExitPort = null;
}

Object _reconstructWorkerError(List<Object?> message) {
  final kind = message.length > 2 ? message[2] : null;
  if (kind == 'FormatException') {
    final msg = message.length > 3 ? (message[3]?.toString() ?? '') : '';
    final source = message.length > 4 ? message[4] : null;
    final offset = message.length > 5 ? (message[5] as int?) : null;
    return FormatException(msg, source, offset);
  }
  final msg = message.length > 3
      ? (message[3]?.toString() ?? 'Async JSON worker error')
      : 'Async JSON worker error';
  return StateError(msg);
}

void _jsonWorkerMain(SendPort mainPort) {
  final workerPort = ReceivePort();
  mainPort.send(workerPort.sendPort);
  workerPort.listen((message) {
    if (message is! List<Object?> || message.length < 3) return;
    final id = message[0] as int;
    final isEncode = message[1] as bool;
    final payload = message[2];
    try {
      final Object? result = isEncode
          ? jsonEncode(payload)
          : jsonDecode(payload as String);
      mainPort.send(<Object?>[id, true, result]);
    } on FormatException catch (e) {
      mainPort.send(<Object?>[
        id,
        false,
        'FormatException',
        e.message,
        e.source,
        e.offset,
      ]);
    } catch (e) {
      mainPort.send(<Object?>[id, false, 'Error', e.toString()]);
    }
  });
}
