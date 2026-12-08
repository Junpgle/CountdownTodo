import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 异常来源与上下文记录条目。
@immutable
class AppErrorRecord {
  const AppErrorRecord({
    required this.timestamp,
    required this.source,
    required this.error,
    this.stackTrace,
  });

  final DateTime timestamp;
  final String source;
  final Object error;
  final StackTrace? stackTrace;
}

/// 全局崩溃与局部渲染防线：捕获未处理异常并防止局部错误拖垮整页。
abstract final class AppErrorBoundary {
  static const int maxRecordedErrors = 200;
  static final List<AppErrorRecord> _recentErrors = <AppErrorRecord>[];

  static bool _installed = false;
  static bool _handlingError = false;

  /// 最近记录的异常环形缓冲区快照（最多保留 200 条）。
  static List<AppErrorRecord> get recentErrors =>
      List<AppErrorRecord>.unmodifiable(_recentErrors);

  /// 记录一条异常到定长环形缓冲区。
  static void recordError(
    Object error,
    StackTrace? stack, {
    required String source,
  }) {
    if (_recentErrors.length >= maxRecordedErrors) {
      _recentErrors.removeAt(0);
    }
    _recentErrors.add(
      AppErrorRecord(
        timestamp: DateTime.now(),
        source: source,
        error: error,
        stackTrace: stack,
      ),
    );
  }

  /// 安装全局 FlutterError、PlatformDispatcher 与 ErrorWidget 异常兜底。
  static void install() {
    if (_installed) return;
    _installed = true;

    final previousFlutterOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (!_handlingError) {
        _handlingError = true;
        try {
          recordError(
            details.exception,
            details.stack,
            source: 'flutter',
          );
        } finally {
          _handlingError = false;
        }
      }
      if (previousFlutterOnError != null) {
        previousFlutterOnError(details);
      } else if (kDebugMode) {
        FlutterError.presentError(details);
      }
    };

    final previousPlatformOnError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      if (!_handlingError) {
        _handlingError = true;
        try {
          recordError(error, stack, source: 'platform');
          if (kDebugMode) {
            debugPrint('[AppErrorBoundary] Uncaught platform error: $error');
            debugPrintStack(stackTrace: stack);
          }
        } finally {
          _handlingError = false;
        }
      }
      if (previousPlatformOnError != null) {
        try {
          return previousPlatformOnError(error, stack);
        } catch (_) {}
      }
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      if (kDebugMode) {
        return ErrorWidget(details.exception);
      }
      return const _SafeFallbackErrorWidget();
    };
  }

  @visibleForTesting
  static void clearRecordedErrorsForTesting() {
    _recentErrors.clear();
  }
}

class _SafeFallbackErrorWidget extends StatelessWidget {
  const _SafeFallbackErrorWidget();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x14808080),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline,
            size: 18,
            color: Color(0xFF757575),
          ),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              '页面局部加载异常，请刷新重试',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xFF616161),
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
