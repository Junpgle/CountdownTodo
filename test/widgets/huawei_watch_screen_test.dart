import 'dart:async';

import 'package:countdown_todo/screens/huawei_watch_screen.dart';
import 'package:countdown_todo/services/huawei_watch_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Watch implements HuaweiWatchSync {
  final device = Completer<String>();
  final ack = Completer<void>();
  int connections = 0;
  int sends = 0;
  bool closed = false;

  @override
  Future<String> connect() {
    connections++;
    return device.future;
  }

  @override
  Future<void> sync() {
    sends++;
    return ack.future;
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

Future<void> _showWatch(WidgetTester tester, _Watch Function() factory) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: HuaweiWatchScreen(createSync: factory)),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
}

void main() {
  test('sync requires a connection', () async {
    await expectLater(HuaweiWatchSync().sync(), throwsFormatException);
  });

  testWidgets('review and cancel never send data', (tester) async {
    final watch = _Watch()..device.complete('GT 6 Pro');
    await _showWatch(tester, () => watch);
    expect(watch.connections, 0);
    await tap(tester, '同意并查找手表');
    await tester.pumpAndSettle();
    expect(find.text('GT 6 Pro'), findsWidgets);
    await tap(tester, '取消并断开');
    expect(watch.sends, 0);
    expect(watch.closed, isTrue);
  });

  testWidgets('cancel ignores late connection', (tester) async {
    final watch = _Watch();
    await _showWatch(tester, () => watch);
    await tap(tester, '同意并查找手表');
    await tap(tester, '取消查找');
    watch.device.complete('GT 6 Pro');
    await tester.pumpAndSettle();
    expect(find.text('同意并查找手表'), findsOneWidget);
    expect(watch.closed, isTrue);
    expect(watch.sends, 0);
  });

  testWidgets('retry requires confirmation and waits for receipt', (
    tester,
  ) async {
    final first = _Watch();
    final watch = _Watch()..device.complete('GT 6 Pro');
    await _showWatch(tester, () => first.closed ? watch : first);
    await tap(tester, '同意并查找手表');
    first.device.completeError(const FormatException('未配对'));
    await tester.pumpAndSettle();
    expect(find.text('未配对'), findsWidgets);
    await tap(tester, '重新查找手表');
    await tester.pumpAndSettle();
    expect(watch.sends, 0);
    await tap(tester, '确认并同步');
    expect(watch.sends, 1);
    expect(find.text('再次同步'), findsNothing);
    watch.ack.complete();
    await tester.pumpAndSettle();
    expect(find.text('再次同步'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(watch.closed, isTrue);
  });

  testWidgets('cancel while sending closes sync and ignores late ack', (
    tester,
  ) async {
    final watch = _Watch()..device.complete('GT 6 Pro');
    await _showWatch(tester, () => watch);
    await tap(tester, '同意并查找手表');
    await tester.pumpAndSettle();
    await tap(tester, '确认并同步');
    expect(find.text('取消同步'), findsOneWidget);
    await tap(tester, '取消同步');
    expect(watch.closed, isTrue);
    expect(find.text('同意并查找手表'), findsOneWidget);
    watch.ack.complete();
    await tester.pumpAndSettle();
    expect(find.text('同意并查找手表'), findsOneWidget);
    expect(find.text('再次同步'), findsNothing);
  });
}
