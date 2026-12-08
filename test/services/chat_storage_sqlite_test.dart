@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:countdown_todo/models/chat_message.dart';
import 'package:countdown_todo/services/chat_storage_service.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:countdown_todo/services/storage/storage_key_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DatabaseFactory previousFactory;
  TargetPlatform? previousPlatform;

  setUp(() async {
    previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    try {
      previousFactory = databaseFactory;
    } on StateError {
      previousFactory = databaseFactoryFfiNoIsolate;
    }
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('cdt_chat_sqlite_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tempDir.path,
        );
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.closeDatabase();
    ChatStorageService.resetForTesting();
  });

  tearDown(() async {
    await DatabaseHelper.instance.closeDatabase();
    ChatStorageService.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    databaseFactory = previousFactory;
    debugDefaultTargetPlatformOverride = previousPlatform;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('migrates legacy SharedPreferences sessions/histories to SQLite and cleans Prefs', () async {
    const username = 'chat-mig-user';
    const sessionId = 'legacy-session-1';
    final sessionsKey = StorageKeyScope.scoped('chat_sessions', username);
    final historyKey = StorageKeyScope.scoped(
      'chat_history_$sessionId',
      username,
    );

    final legacySession = ChatSession(
      id: sessionId,
      title: '历史对话',
      createdAt: DateTime.fromMillisecondsSinceEpoch(10000),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(20000),
    );
    final legacyMessages = [
      ChatMessage(
        id: 'm1',
        role: ChatRole.user,
        content: '你好',
        timestamp: DateTime.fromMillisecondsSinceEpoch(10001),
      ),
      ChatMessage(
        id: 'm2',
        role: ChatRole.assistant,
        content: '你好！有什么可以帮你的？',
        timestamp: DateTime.fromMillisecondsSinceEpoch(10002),
      ),
    ];

    SharedPreferences.setMockInitialValues({
      'current_login_user': username,
      sessionsKey: jsonEncode([legacySession.toJson()]),
      historyKey: jsonEncode(legacyMessages.map((m) => m.toJson()).toList()),
    });

    final loadedSessions = await ChatStorageService.loadSessions();
    expect(loadedSessions, hasLength(1));
    expect(loadedSessions.first.id, sessionId);
    expect(loadedSessions.first.title, '历史对话');

    final loadedHistory = await ChatStorageService.loadHistory(sessionId);
    expect(loadedHistory, hasLength(2));
    expect(loadedHistory[0].content, '你好');
    expect(loadedHistory[1].content, '你好！有什么可以帮你的？');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(sessionsKey), isNull);
    expect(prefs.getString(historyKey), isNull);
  });

  test('supports CRUD, O(1) updateMessage, and paged loadRecentHistory on SQLite', () async {
    const username = 'chat-crud-user';
    SharedPreferences.setMockInitialValues({'current_login_user': username});

    final session = await ChatStorageService.createSession(title: '新对话');
    final messages = List<ChatMessage>.generate(
      12,
      (i) => ChatMessage(
        id: 'msg-$i',
        role: i.isEven ? ChatRole.user : ChatRole.assistant,
        content: 'content-$i',
        timestamp: DateTime.fromMillisecondsSinceEpoch(1000 + i),
      ),
    );
    await ChatStorageService.saveHistory(messages, session.id);

    final updated = await ChatStorageService.updateMessage(
      messages[5].copyWith(content: 'updated-5'),
      sessionId: session.id,
    );
    expect(updated, isTrue);

    final recentPage1 = await ChatStorageService.loadRecentHistory(
      sessionId: session.id,
      limit: 4,
      offset: 0,
    );
    expect(recentPage1.map((m) => m.id), ['msg-8', 'msg-9', 'msg-10', 'msg-11']);

    final recentPage2 = await ChatStorageService.loadRecentHistory(
      sessionId: session.id,
      limit: 4,
      offset: 4,
    );
    expect(recentPage2.map((m) => m.id), ['msg-4', 'msg-5', 'msg-6', 'msg-7']);
    expect(recentPage2[1].content, 'updated-5');

    await ChatStorageService.updateSessionTitle(session.id, '重命名对话');
    expect((await ChatStorageService.loadSessions()).single.title, '重命名对话');

    await ChatStorageService.deleteSession(session.id);
    expect(await ChatStorageService.loadSessions(), isEmpty);
    expect(await ChatStorageService.loadHistory(session.id), isEmpty);
  });
}
