import 'package:flutter/foundation.dart';

/// 内存裁剪级别：用于向各全局缓存分发精细化的释放信号。
enum MemoryTrimLevel {
  /// 应用退入后台或被隐藏：建议清理可廉价重建的临时缓存与过期索引。
  background,

  /// 系统触发低内存告警：建议立即清空非必要内存缓存。
  pressure,

  /// 用户手动触发内存清理：释放全部可清理缓存以回收内存。
  manualClean,
}

typedef MemoryTrimCallback = void Function(MemoryTrimLevel level);

/// 全局内存压力缓存注册表，统一协调各模块缓存释放与内存水位控制。
abstract final class MemoryPressureRegistry {
  static final Map<String, MemoryTrimCallback> _callbacks =
      <String, MemoryTrimCallback>{};

  @visibleForTesting
  static int get registeredCount => _callbacks.length;

  /// 按唯一标识注册（或替换）缓存清理回调。
  static void register(String id, MemoryTrimCallback callback) {
    _callbacks[id] = callback;
  }

  /// 注销指定缓存清理回调。
  static void unregister(String id) {
    _callbacks.remove(id);
  }

  /// 分发内存裁剪通知并返回成功执行的回调数量。
  static int trim(MemoryTrimLevel level) {
    if (_callbacks.isEmpty) return 0;
    final snapshot = List<MemoryTrimCallback>.of(_callbacks.values);
    var invoked = 0;
    for (final callback in snapshot) {
      try {
        callback(level);
        invoked++;
      } catch (_) {}
    }
    return invoked;
  }

  @visibleForTesting
  static void resetForTesting() {
    _callbacks.clear();
  }
}
