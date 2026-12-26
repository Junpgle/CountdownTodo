import 'dart:convert';

import 'package:countdown_todo/services/huawei_watch_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wear frames stay within 1 KiB and reassemble escaped Unicode', () {
    final snapshot = {
      'todo': List.generate(20, (i) => {'id': '$i', 'title': '📚中文"\\\n' * 12}),
      'course': [],
      'countdown': [],
    };
    final frames = watchFrames(snapshot, 'a' * 36);
    expect(frames.length, greaterThan(1));
    for (final (index, frame) in frames.indexed) {
      expect(utf8.encode(jsonEncode(frame)).length, lessThanOrEqualTo(1024));
      expect(frame['i'], index);
      expect(frame['count'], frames.length);
      expect(frame['s'], 'a' * 36);
    }
    expect(jsonDecode(frames.map((frame) => frame['body']).join()), snapshot);
  });
}
