import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'async_json_worker_web.dart'
    if (dart.library.isolate) 'async_json_worker_io.dart'
    as worker;

/// Payloads at or above 16 KB are decoded in a background worker isolate so
/// background sync and history loads do not stall the UI thread.
const int kAsyncJsonOffloadThresholdBytes = 16 * 1024;
const int kAsyncJsonEncodeOffloadMinItems = 64;

Future<dynamic> decodeJsonOffload(String source) async {
  if (kIsWeb || source.length < kAsyncJsonOffloadThresholdBytes) {
    return jsonDecode(source);
  }
  return worker.decodeJsonInWorker(source);
}

Future<String> encodeJsonOffload(
  Object? value, {
  int? estimatedItemCount,
}) async {
  if (kIsWeb ||
      estimatedItemCount == null ||
      estimatedItemCount < kAsyncJsonEncodeOffloadMinItems) {
    return jsonEncode(value);
  }
  return worker.encodeJsonInWorker(value);
}

/// 关闭常驻 JSON Worker Isolate（[onlyIfIdle] 为 true 时仅在无挂起任务后释放）。
void disposeAsyncJsonWorker({bool onlyIfIdle = true}) =>
    worker.disposeAsyncJsonWorker(onlyIfIdle: onlyIfIdle);
