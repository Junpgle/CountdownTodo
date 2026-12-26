import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/ai_context_mode.dart';
import '../models/ai_tool_budget.dart';
import '../models/chat_message.dart';
import 'ai_action_parser.dart';
import 'database_helper.dart';
import 'legacy_ai_prompt_sanitizer.dart';
import 'storage/user_session_storage.dart';
import 'storage/storage_key_scope.dart';
import 'secure_storage_service.dart';
import '../utils/text_utils.dart';
import '../utils/time_utils.dart';

class ChatSession {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;

  ChatSession({
    String? id,
    required this.title,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    return ChatSession(
      id: json['id'] as String,
      title: json['title'] as String,
      createdAt: AppTimeFormats.localFromServerTimestamp(
        json['createdAt'] as int,
      ),
      updatedAt: AppTimeFormats.localFromServerTimestamp(
        json['updatedAt'] as int,
      ),
    );
  }
}

class ChatStorageService {
  static Future<void> _sessionCreationQueue = Future<void>.value();
  static ChatSession? _pendingEmptySession;
  static final Set<String> _migratedScopes = <String>{};

  @visibleForTesting
  static void resetForTesting() {
    _migratedScopes.clear();
    _pendingEmptySession = null;
  }

  static const String _sessionsKey = 'chat_sessions';
  static const String _activeSessionKey = 'chat_active_session';
  static const String _customPromptKey = 'chat_custom_prompt';
  static const String _promptProtocolVersionKey =
      'chat_prompt_protocol_version';
  static const int promptProtocolVersion = 2;
  static const String _promptEnabledKey = 'chat_prompt_enabled';
  static const String _chatModelKey = 'chat_model';
  static const String _chatApiKeyKey = 'chat_api_key';
  static const String _chatApiUrlKey = 'chat_api_url';
  static const String _chatProviderKey = 'chat_provider';
  static const String _deepThinkingKey = 'chat_deep_thinking';
  static const String _smartContextKey = 'chat_smart_context';
  static const String _contextModeKey = 'chat_context_mode';
  static const String _showContextPreviewKey = 'chat_show_context_preview';
  static const String _injectMoreContextKey = 'chat_inject_more_context';
  static const String _toolBudgetKey = 'chat_tool_budget';

  // 🚀 私有助手：获取隔离的存储 Key
  static Future<String> _getScopedKey(String baseKey) async {
    final username = await UserSessionStorage.getCurrentUsername();
    return StorageKeyScope.scoped(baseKey, username);
  }

  static Future<String> _getUserScope() async {
    final username = (await UserSessionStorage.getCurrentUsername())?.trim();
    if (username == null || username.isEmpty) return 'guest';
    return username;
  }

  static Future<Database?> _tryGetDatabase() async {
    if (kIsWeb) return null;
    try {
      return await DatabaseHelper.instance.database;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _migratePrefsToSqliteIfNeeded(
    Database db,
    String userScope,
  ) async {
    final migrationKey = '${db.path}|$userScope';
    if (_migratedScopes.contains(migrationKey)) return;
    _migratedScopes.add(migrationKey);

    try {
      final prefs = await SharedPreferences.getInstance();
      final scopedSessionsKey = await _getScopedKey(_sessionsKey);
      String? sessionsStr = prefs.getString(scopedSessionsKey);

      final String? username = await UserSessionStorage.getCurrentUsername();
      if ((sessionsStr == null || sessionsStr.isEmpty) &&
          username != null &&
          username.isNotEmpty) {
        final markerKey = '${_sessionsKey}_${username}_migrated';
        if (!(prefs.getBool(markerKey) ?? false)) {
          sessionsStr = prefs.getString(_sessionsKey);
        }
      }

      if (sessionsStr == null || sessionsStr.isEmpty) return;

      final decodedSessions = jsonDecode(sessionsStr);
      if (decodedSessions is! List) return;

      final sessions = <ChatSession>[];
      final historiesBySessionId = <String, List<ChatMessage>>{};
      final keysToRemove = <String>{scopedSessionsKey};
      if (prefs.containsKey(_sessionsKey) &&
          prefs.getString(_sessionsKey) == sessionsStr) {
        keysToRemove.add(_sessionsKey);
      }

      for (final item in decodedSessions) {
        if (item is! Map) continue;
        try {
          final session = ChatSession.fromJson(Map<String, dynamic>.from(item));
          sessions.add(session);
          final hKey = await _getScopedKey(_historyKey(session.id));
          final historyStr = prefs.getString(hKey);
          if (historyStr != null && historyStr.isNotEmpty) {
            keysToRemove.add(hKey);
            final decodedHistory = jsonDecode(historyStr);
            if (decodedHistory is List) {
              final msgs = <ChatMessage>[];
              for (final rawMsg in decodedHistory) {
                if (rawMsg is Map) {
                  msgs.add(
                    ChatMessage.fromJson(Map<String, dynamic>.from(rawMsg)),
                  );
                }
              }
              historiesBySessionId[session.id] = msgs;
            }
          }
        } catch (_) {}
      }

      await db.transaction((txn) async {
        for (final session in sessions) {
          await txn.insert('ai_chat_sessions', {
            'user_scope': userScope,
            'id': session.id,
            'title': session.title,
            'created_at': session.createdAt.millisecondsSinceEpoch,
            'updated_at': session.updatedAt.millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          final msgs = historiesBySessionId[session.id];
          if (msgs == null || msgs.isEmpty) continue;
          final existingCountRow = await txn.rawQuery(
            'SELECT COUNT(*) AS cnt FROM ai_chat_messages WHERE user_scope = ? AND session_id = ?',
            [userScope, session.id],
          );
          final existingCount =
              (existingCountRow.first['cnt'] as num?)?.toInt() ?? 0;
          if (existingCount > 0) continue;
          final batch = txn.batch();
          for (var i = 0; i < msgs.length; i++) {
            final msg = msgs[i];
            batch.insert('ai_chat_messages', {
              'user_scope': userScope,
              'session_id': session.id,
              'seq': i,
              'message_id': msg.id,
              'payload_json': jsonEncode(msg.toJson()),
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
          await batch.commit(noResult: true);
        }
      });

      for (final key in keysToRemove) {
        await prefs.remove(key);
      }
      if (username != null && username.isNotEmpty) {
        await prefs.setBool('${_sessionsKey}_${username}_migrated', true);
      }
    } catch (_) {}
  }

  static const String _defaultPrompt = '''你是一个智能效率助手。结合用户本轮请求和提供的上下文，用简洁的中文回答。下一步建议允许为0条，默认不显示；只有本轮确有自然、相关且具体的后续时，才由你即时生成，不得使用固定问题清单或为了填充建议栏追加通用问题。

【当前时间】
{now}

【待办上下文】
{todos}

【回复要求】
- 使用简洁、清楚的中文和Markdown；后续建议必须由本轮对话和实际结果生成。
- 日期、事项类型和操作范围以本轮请求及系统提供的数据为准；缺少关键信息时先追问。
- 不要声称尚未完成或仍待确认的操作已经保存。''';

  static const String _currentPromptProtocol = '''
【CDT 当前聊天协议 v2 | CDT_CHAT_PROTOCOL_V2】
- 普通待办只能使用create_todo，时间字段使用timeMode=unscheduled/dateOnly/deadline和dueDate；不要把普通待办表示成时间区间。
- 把已有待办安排到用户可调整的执行时段时，必须使用create_plan_block并携带上下文中的真实todoId；不得复制创建同名待办。
- 输出结构化动作时必须使用CDT Actions v2信封，并为每个对象提供action字段。
- 不得输出任何旧版动作标记、旧版规划动作名或缺少action字段的todos/updates对象。
- 周期性事项类型不明确时先询问用户选择习惯或循环待办，不生成创建动作。''';

  static String get defaultPrompt => '$_defaultPrompt\n$_currentPromptProtocol';

  /// Removes the appended text protocol when a provider uses native tools.
  /// Older user prompts may still contain the v2 section after migration.
  static String removeCurrentTextProtocol(String prompt) {
    return prompt.replaceFirst(_rxCached26_1, '').trim();
  }

  static String ensureCurrentPromptProtocol(String prompt) {
    final value = prompt.trim();
    if (value.isEmpty) return defaultPrompt;
    final sanitized = LegacyAiPromptSanitizer.sanitize(
      prompt,
      fallback: _defaultPrompt,
    );
    if (sanitized.contains('CDT_CHAT_PROTOCOL_V2')) return sanitized;
    return '$sanitized\n$_currentPromptProtocol';
  }

  static String _historyKey(String sessionId) => 'chat_history_$sessionId';

  static Future<List<ChatSession>> loadSessions() async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final rows = await db.query(
        'ai_chat_sessions',
        columns: ['id', 'title', 'created_at', 'updated_at'],
        where: 'user_scope = ?',
        whereArgs: [userScope],
        orderBy: 'updated_at DESC',
      );
      return rows
          .map(
            (row) => ChatSession(
              id: row['id'] as String,
              title: row['title'] as String,
              createdAt: AppTimeFormats.localFromServerTimestamp(
                (row['created_at'] as num).toInt(),
              ),
              updatedAt: AppTimeFormats.localFromServerTimestamp(
                (row['updated_at'] as num).toInt(),
              ),
            ),
          )
          .toList();
    }

    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_sessionsKey);
    String? sessionsStr = prefs.getString(scopedKey);

    // 迁移检查：如果用户隔离 Key 为空，尝试从全局 Key 迁移（仅一次）
    if (sessionsStr == null || sessionsStr.isEmpty) {
      final String? username = await UserSessionStorage.getCurrentUsername();
      if (username != null && username.isNotEmpty) {
        final markerKey = "${_sessionsKey}_${username}_migrated";
        if (!(prefs.getBool(markerKey) ?? false)) {
          sessionsStr = prefs.getString(_sessionsKey);
          if (sessionsStr != null) {
            await prefs.setString(scopedKey, sessionsStr);
            await prefs.setBool(markerKey, true);
          }
        }
      }
    }

    if (sessionsStr == null || sessionsStr.isEmpty) {
      return [];
    }
    try {
      final List<dynamic> jsonList = jsonDecode(sessionsStr);
      return jsonList
          .map((json) => ChatSession.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  static Future<void> saveSessions(List<ChatSession> sessions) async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final keptIds = sessions.map((s) => s.id).toSet();
      await db.transaction((txn) async {
        if (keptIds.isEmpty) {
          await txn.delete(
            'ai_chat_sessions',
            where: 'user_scope = ?',
            whereArgs: [userScope],
          );
        } else {
          final existingRows = await txn.query(
            'ai_chat_sessions',
            columns: ['id'],
            where: 'user_scope = ?',
            whereArgs: [userScope],
          );
          final batch = txn.batch();
          for (final row in existingRows) {
            final existingId = row['id'] as String;
            if (!keptIds.contains(existingId)) {
              batch.delete(
                'ai_chat_sessions',
                where: 'user_scope = ? AND id = ?',
                whereArgs: [userScope, existingId],
              );
            }
          }
          for (final s in sessions) {
            batch.insert('ai_chat_sessions', {
              'user_scope': userScope,
              'id': s.id,
              'title': s.title,
              'created_at': s.createdAt.millisecondsSinceEpoch,
              'updated_at': s.updatedAt.millisecondsSinceEpoch,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        }
      });
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_sessionsKey);
    final jsonList = sessions.map((s) => s.toJson()).toList();
    await prefs.setString(scopedKey, jsonEncode(jsonList));
  }

  static Future<void> clearAllSessions() async {
    final db = await _tryGetDatabase();
    final prefs = await SharedPreferences.getInstance();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      await db.transaction((txn) async {
        await txn.delete(
          'ai_chat_messages',
          where: 'user_scope = ?',
          whereArgs: [userScope],
        );
        await txn.delete(
          'ai_chat_sessions',
          where: 'user_scope = ?',
          whereArgs: [userScope],
        );
      });
      final aKey = await _getScopedKey(_activeSessionKey);
      await prefs.remove(aKey);
      _pendingEmptySession = null;
      return;
    }

    final sessions = await loadSessions();
    for (final s in sessions) {
      final hKey = await _getScopedKey(_historyKey(s.id));
      await prefs.remove(hKey);
    }
    final sKey = await _getScopedKey(_sessionsKey);
    final aKey = await _getScopedKey(_activeSessionKey);
    await prefs.remove(sKey);
    await prefs.remove(aKey);
    _pendingEmptySession = null;
  }

  static Future<String?> getActiveSessionId() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_activeSessionKey);
    return prefs.getString(scopedKey);
  }

  static Future<void> setActiveSessionId(String sessionId) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_activeSessionKey);
    await prefs.setString(scopedKey, sessionId);
  }

  static Future<ChatSession> createSession({String? title}) async {
    return _withSessionCreationLock(() => _createSession(title: title));
  }

  static Future<ChatSession> _createSession({String? title}) async {
    final sessions = await loadSessions();
    final newSession = ChatSession(title: title ?? '新对话');
    sessions.insert(0, newSession);
    await saveSessions(sessions);
    await setActiveSessionId(newSession.id);
    return newSession;
  }

  /// Opens the assistant with an unsaved empty session and prunes any
  /// persisted empty sessions so empty conversations are not kept in history.
  static Future<ChatSession> openEmptySession() async {
    return _withSessionCreationLock(() async {
      await _deleteEmptySessionsLocked();
      final activeId = await getActiveSessionId();
      final pending = _pendingEmptySession;
      if (pending != null &&
          pending.id == activeId &&
          (await loadHistory(pending.id)).isEmpty) {
        return pending;
      }
      final draft = ChatSession(title: '新对话');
      _pendingEmptySession = draft;
      await setActiveSessionId(draft.id);
      return draft;
    });
  }

  /// Batch-deletes all persisted sessions that have no messages.
  static Future<int> deleteEmptySessions({String? excludeSessionId}) {
    return _withSessionCreationLock(
      () => _deleteEmptySessionsLocked(excludeSessionId: excludeSessionId),
    );
  }

  static Future<int> _deleteEmptySessionsLocked({
    String? excludeSessionId,
  }) async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final sessions = await loadSessions();
      if (sessions.isEmpty) return 0;

      final nonEmptyRows = await db.rawQuery(
        'SELECT DISTINCT session_id FROM ai_chat_messages WHERE user_scope = ?',
        [userScope],
      );
      final nonEmptyIds = nonEmptyRows
          .map((row) => row['session_id'] as String)
          .toSet();

      final kept = <ChatSession>[];
      final removedIds = <String>[];
      for (final session in sessions) {
        if (session.id == excludeSessionId ||
            nonEmptyIds.contains(session.id)) {
          kept.add(session);
        } else {
          removedIds.add(session.id);
        }
      }

      if (removedIds.isNotEmpty) {
        await db.transaction((txn) async {
          const chunkSize = 400;
          for (
            var offset = 0;
            offset < removedIds.length;
            offset += chunkSize
          ) {
            final end = offset + chunkSize < removedIds.length
                ? offset + chunkSize
                : removedIds.length;
            final chunk = removedIds.sublist(offset, end);
            final placeholders = List.filled(chunk.length, '?').join(',');
            await txn.delete(
              'ai_chat_sessions',
              where: 'user_scope = ? AND id IN ($placeholders)',
              whereArgs: [userScope, ...chunk],
            );
          }
        });
        final prefs = await SharedPreferences.getInstance();
        final activeId = await getActiveSessionId();
        if (activeId != null && !kept.any((s) => s.id == activeId)) {
          if (excludeSessionId != null) {
            await setActiveSessionId(excludeSessionId);
          } else if (kept.isNotEmpty) {
            await setActiveSessionId(kept.first.id);
          } else {
            final aKey = await _getScopedKey(_activeSessionKey);
            await prefs.remove(aKey);
          }
        }
      }
      return removedIds.length;
    }

    final prefs = await SharedPreferences.getInstance();
    final sessions = await loadSessions();
    if (sessions.isEmpty) return 0;

    final kept = <ChatSession>[];
    var removedCount = 0;
    for (final session in sessions) {
      if (session.id == excludeSessionId) {
        kept.add(session);
        continue;
      }
      final history = await loadHistory(session.id);
      if (history.isEmpty) {
        final hKey = await _getScopedKey(_historyKey(session.id));
        await prefs.remove(hKey);
        removedCount++;
      } else {
        kept.add(session);
      }
    }

    if (removedCount > 0) {
      await saveSessions(kept);
      final activeId = await getActiveSessionId();
      if (activeId != null && !kept.any((s) => s.id == activeId)) {
        if (excludeSessionId != null) {
          await setActiveSessionId(excludeSessionId);
        } else if (kept.isNotEmpty) {
          await setActiveSessionId(kept.first.id);
        } else {
          final aKey = await _getScopedKey(_activeSessionKey);
          await prefs.remove(aKey);
        }
      }
    }
    return removedCount;
  }

  static Future<T> _withSessionCreationLock<T>(
    Future<T> Function() action,
  ) async {
    final previous = _sessionCreationQueue;
    final release = Completer<void>();
    _sessionCreationQueue = release.future;
    await previous;
    try {
      return await action();
    } finally {
      release.complete();
    }
  }

  static Future<void> deleteSession(String sessionId) async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      await db.transaction((txn) async {
        await txn.delete(
          'ai_chat_messages',
          where: 'user_scope = ? AND session_id = ?',
          whereArgs: [userScope, sessionId],
        );
        await txn.delete(
          'ai_chat_sessions',
          where: 'user_scope = ? AND id = ?',
          whereArgs: [userScope, sessionId],
        );
      });
      final sessions = await loadSessions();
      final activeId = await getActiveSessionId();
      if (activeId == sessionId && sessions.isNotEmpty) {
        await setActiveSessionId(sessions.first.id);
      } else if (sessions.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final aKey = await _getScopedKey(_activeSessionKey);
        await prefs.remove(aKey);
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final sessions = await loadSessions();
    sessions.removeWhere((s) => s.id == sessionId);
    await saveSessions(sessions);
    final hKey = await _getScopedKey(_historyKey(sessionId));
    await prefs.remove(hKey);
    final activeId = await getActiveSessionId();
    if (activeId == sessionId && sessions.isNotEmpty) {
      await setActiveSessionId(sessions.first.id);
    } else if (sessions.isEmpty) {
      final aKey = await _getScopedKey(_activeSessionKey);
      await prefs.remove(aKey);
    }
  }

  static Future<void> updateSessionTitle(String sessionId, String title) async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final updated = await db.update(
        'ai_chat_sessions',
        {'title': title, 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'user_scope = ? AND id = ?',
        whereArgs: [userScope, sessionId],
      );
      if (updated == 0) {
        throw Exception('Session not found');
      }
      return;
    }

    final sessions = await loadSessions();
    final session = sessions.firstWhere(
      (s) => s.id == sessionId,
      orElse: () => throw Exception('Session not found'),
    );
    session.title = title;
    session.updatedAt = DateTime.now();
    await saveSessions(sessions);
  }

  static ChatMessage? _decodeMessageRow(
    String payloadJson, {
    required void Function(ChatMessage cleaned) onCleaned,
  }) {
    try {
      final raw = jsonDecode(payloadJson);
      if (raw is! Map) return null;
      var message = ChatMessage.fromJson(Map<String, dynamic>.from(raw));
      if (message.role == ChatRole.assistant) {
        final cleanedContent = AiActionParser.cleanActionContent(
          message.content,
        );
        if (cleanedContent != message.content) {
          message = message.copyWith(content: cleanedContent);
          onCleaned(message);
        }
      }
      return message;
    } catch (_) {
      return null;
    }
  }

  static Future<List<ChatMessage>> loadHistory([String? sessionId]) async {
    final sid = sessionId ?? await getActiveSessionId();
    if (sid == null) return [];

    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final rows = await db.query(
        'ai_chat_messages',
        columns: ['seq', 'payload_json'],
        where: 'user_scope = ? AND session_id = ?',
        whereArgs: [userScope, sid],
        orderBy: 'seq ASC',
      );
      if (rows.isEmpty) return [];

      final history = <ChatMessage>[];
      final cleanedUpdates = <int, ChatMessage>{};
      for (final row in rows) {
        final payloadJson = row['payload_json'] as String? ?? '';
        final seq = (row['seq'] as num).toInt();
        final msg = _decodeMessageRow(
          payloadJson,
          onCleaned: (cleaned) => cleanedUpdates[seq] = cleaned,
        );
        if (msg != null) {
          history.add(msg);
        }
      }
      if (cleanedUpdates.isNotEmpty) {
        await db.transaction((txn) async {
          final batch = txn.batch();
          for (final entry in cleanedUpdates.entries) {
            batch.update(
              'ai_chat_messages',
              {'payload_json': jsonEncode(entry.value.toJson())},
              where: 'user_scope = ? AND session_id = ? AND seq = ?',
              whereArgs: [userScope, sid, entry.key],
            );
          }
          await batch.commit(noResult: true);
        });
      }
      return history;
    }

    final prefs = await SharedPreferences.getInstance();
    final hKey = await _getScopedKey(_historyKey(sid));
    final historyStr = prefs.getString(hKey);
    if (historyStr == null || historyStr.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(historyStr);
      if (decoded is! List) return [];

      final history = <ChatMessage>[];
      var changed = false;
      for (var index = 0; index < decoded.length; index++) {
        final rawMessage = decoded[index];
        // Drop each decoded map as soon as its model has been created. Long
        // histories otherwise keep every map alive beside the full model list.
        decoded[index] = null;
        var message = ChatMessage.fromJson(rawMessage as Map<String, dynamic>);
        if (message.role == ChatRole.assistant) {
          final cleanedContent = AiActionParser.cleanActionContent(
            message.content,
          );
          if (cleanedContent != message.content) {
            changed = true;
            message = message.copyWith(content: cleanedContent);
          }
        }
        history.add(message);
      }
      decoded.clear();
      if (changed) await saveHistory(history, sid);
      return history;
    } catch (e) {
      return [];
    }
  }

  /// 按时间正序返回最近一段消息，避免长对话全量反序列化。
  static Future<List<ChatMessage>> loadRecentHistory({
    String? sessionId,
    int limit = 50,
    int offset = 0,
  }) async {
    final sid = sessionId ?? await getActiveSessionId();
    if (sid == null) return [];

    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;

    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final rows = await db.query(
        'ai_chat_messages',
        columns: ['seq', 'payload_json'],
        where: 'user_scope = ? AND session_id = ?',
        whereArgs: [userScope, sid],
        orderBy: 'seq DESC',
        limit: safeLimit,
        offset: safeOffset,
      );
      if (rows.isEmpty) return [];

      final messages = <ChatMessage>[];
      for (var i = rows.length - 1; i >= 0; i--) {
        final payloadJson = rows[i]['payload_json'] as String? ?? '';
        final msg = _decodeMessageRow(payloadJson, onCleaned: (_) {});
        if (msg != null) {
          messages.add(msg);
        }
      }
      return messages;
    }

    final full = await loadHistory(sid);
    if (full.isEmpty || safeOffset >= full.length) return [];
    final end = full.length - safeOffset;
    final start = (end - safeLimit).clamp(0, end);
    return full.sublist(start, end);
  }

  static Future<void> saveHistory(
    List<ChatMessage> history, [
    String? sessionId,
  ]) async {
    final sid = sessionId ?? await getActiveSessionId();
    if (sid == null || sid.isEmpty) return;

    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      if (history.isEmpty) {
        await db.delete(
          'ai_chat_messages',
          where: 'user_scope = ? AND session_id = ?',
          whereArgs: [userScope, sid],
        );
        await _removeSessionEntry(sid);
        return;
      }

      await db.transaction((txn) async {
        await txn.delete(
          'ai_chat_messages',
          where: 'user_scope = ? AND session_id = ?',
          whereArgs: [userScope, sid],
        );
        final batch = txn.batch();
        for (var i = 0; i < history.length; i++) {
          final msg = history[i];
          batch.insert('ai_chat_messages', {
            'user_scope': userScope,
            'session_id': sid,
            'seq': i,
            'message_id': msg.id,
            'payload_json': jsonEncode(msg.toJson()),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
      });
      await _ensureSessionSaved(sid);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final hKey = await _getScopedKey(_historyKey(sid));
    if (history.isEmpty) {
      await prefs.remove(hKey);
      await _removeSessionEntry(sid);
      return;
    }
    final jsonList = history.map((msg) => msg.toJson()).toList();
    await prefs.setString(hKey, jsonEncode(jsonList));
    await _ensureSessionSaved(sid);
  }

  static Future<void> _ensureSessionSaved(String sid) {
    return _withSessionCreationLock(() async {
      final sessions = await loadSessions();
      if (sessions.any((s) => s.id == sid)) return;
      final pending = _pendingEmptySession;
      final session = (pending != null && pending.id == sid)
          ? pending
          : ChatSession(id: sid, title: '新对话');
      if (pending != null && pending.id == sid) {
        _pendingEmptySession = null;
      }
      sessions.insert(0, session);
      await saveSessions(sessions);
      await setActiveSessionId(sid);
    });
  }

  static Future<void> _removeSessionEntry(String sid) {
    return _withSessionCreationLock(() async {
      final sessions = await loadSessions();
      final before = sessions.length;
      sessions.removeWhere((s) => s.id == sid);
      if (sessions.length != before) {
        await saveSessions(sessions);
      }
    });
  }

  static Future<void> addMessage(
    ChatMessage message, {
    String? sessionId,
  }) async {
    final sid = sessionId ?? await getActiveSessionId();
    if (sid == null) return;
    final history = await loadHistory(sid);
    history.add(message);
    await saveHistory(history, sid);
    if (history.length == 2 && message.role == ChatRole.assistant) {
      final sessions = await loadSessions();
      final session = sessions
          .where((session) => session.id == sid)
          .firstOrNull;
      if (session != null && session.title == '新对话') {
        final firstUserMsg = history.firstWhere(
          (m) => m.role == ChatRole.user,
          orElse: () => message,
        );
        final fallbackTitle = firstUserMsg.content.trim();
        if (fallbackTitle.isNotEmpty) {
          session.title = AppTextUtils.truncate(
            fallbackTitle,
            20,
            ellipsis: '...',
          );
          session.updatedAt = DateTime.now();
          await saveSessions(sessions);
        }
      }
    }
  }

  static Future<bool> updateMessage(
    ChatMessage message, {
    required String sessionId,
  }) async {
    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      final updated = await db.update(
        'ai_chat_messages',
        {'payload_json': jsonEncode(message.toJson())},
        where: 'user_scope = ? AND session_id = ? AND message_id = ?',
        whereArgs: [userScope, sessionId, message.id],
      );
      if (updated > 0) return true;
    }

    final history = await loadHistory(sessionId);
    final index = history.indexWhere((item) => item.id == message.id);
    if (index == -1) return false;
    history[index] = message;
    await saveHistory(history, sessionId);
    return true;
  }

  static Future<void> clearHistory() async {
    final sid = await getActiveSessionId();
    if (sid == null || sid.isEmpty) return;

    final db = await _tryGetDatabase();
    if (db != null) {
      final userScope = await _getUserScope();
      await _migratePrefsToSqliteIfNeeded(db, userScope);
      await db.delete(
        'ai_chat_messages',
        where: 'user_scope = ? AND session_id = ?',
        whereArgs: [userScope, sid],
      );
      await _removeSessionEntry(sid);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final hKey = await _getScopedKey(_historyKey(sid));
    await prefs.remove(hKey);
    await _removeSessionEntry(sid);
  }

  static Future<String> getCustomPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_customPromptKey);
    final stored = prefs.getString(scopedKey);
    if (stored == null || stored.trim().isEmpty) return defaultPrompt;
    final migrated = ensureCurrentPromptProtocol(stored);
    final versionKey = await _getScopedKey(_promptProtocolVersionKey);
    if (migrated != stored ||
        prefs.getInt(versionKey) != promptProtocolVersion) {
      await prefs.setString(scopedKey, migrated);
      await prefs.setInt(versionKey, promptProtocolVersion);
    }
    return migrated;
  }

  static Future<void> saveCustomPrompt(String prompt) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_customPromptKey);
    if (prompt.trim().isEmpty) {
      await prefs.remove(scopedKey);
      await prefs.remove(await _getScopedKey(_promptProtocolVersionKey));
    } else {
      await prefs.setString(scopedKey, ensureCurrentPromptProtocol(prompt));
      await prefs.setInt(
        await _getScopedKey(_promptProtocolVersionKey),
        promptProtocolVersion,
      );
    }
  }

  static Future<bool> isPromptEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_promptEnabledKey);
    return prefs.getBool(scopedKey) ?? true;
  }

  static Future<void> setPromptEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_promptEnabledKey);
    await prefs.setBool(scopedKey, enabled);
  }

  static Future<void> resetPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_customPromptKey);
    await prefs.remove(scopedKey);
    await prefs.remove(await _getScopedKey(_promptProtocolVersionKey));
  }

  static Future<Map<String, String>?> getChatConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final mKey = await _getScopedKey(_chatModelKey);
    final kKey = await _getScopedKey(_chatApiKeyKey);
    final uKey = await _getScopedKey(_chatApiUrlKey);
    final pKey = await _getScopedKey(_chatProviderKey);

    String? model = prefs.getString(mKey);
    String? legacyApiKey = prefs.getString(kKey);
    String? apiKey = await SecureStorageService.read(kKey);
    String? apiUrl = prefs.getString(uKey);
    String? provider = prefs.getString(pKey);

    // 迁移检查
    if (model == null) {
      final String? username = await UserSessionStorage.getCurrentUsername();
      if (username != null && username.isNotEmpty) {
        final markerKey = "${_chatModelKey}_${username}_migrated";
        if (!(prefs.getBool(markerKey) ?? false)) {
          model = prefs.getString(_chatModelKey);
          legacyApiKey = prefs.getString(_chatApiKeyKey);
          apiUrl = prefs.getString(_chatApiUrlKey);
          if (model != null) {
            await prefs.setString(mKey, model);
            if (apiUrl != null) await prefs.setString(uKey, apiUrl);
            await prefs.setBool(markerKey, true);
          }
        }
      }
    }

    if (legacyApiKey != null && legacyApiKey.isNotEmpty) {
      final migrated = apiKey != null && apiKey.isNotEmpty
          ? true
          : await SecureStorageService.write(kKey, legacyApiKey);
      if (apiKey == null || apiKey.isEmpty) apiKey = legacyApiKey;
      if (migrated) {
        await prefs.remove(kKey);
        await prefs.remove(_chatApiKeyKey);
      }
    }

    if (model == null || model.isEmpty) return null;
    return {
      'model': model,
      'apiKey': apiKey ?? '',
      'apiUrl':
          apiUrl ?? 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      'provider': provider ?? '',
    };
  }

  static Future<void> saveChatConfig({
    required String model,
    required String apiKey,
    String? apiUrl,
    String? provider,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final mKey = await _getScopedKey(_chatModelKey);
    final kKey = await _getScopedKey(_chatApiKeyKey);
    final uKey = await _getScopedKey(_chatApiUrlKey);
    final pKey = await _getScopedKey(_chatProviderKey);

    if (model.isEmpty) {
      await prefs.remove(mKey);
      await SecureStorageService.delete(kKey);
      await prefs.remove(kKey);
      await prefs.remove(uKey);
      await prefs.remove(pKey);
    } else {
      await prefs.setString(mKey, model);
      if (apiKey.isNotEmpty) {
        await SecureStorageService.write(kKey, apiKey);
        await prefs.remove(kKey);
      }
      if (apiUrl != null && apiUrl.isNotEmpty) {
        await prefs.setString(uKey, apiUrl);
      }
      if (provider != null && provider.isNotEmpty) {
        await prefs.setString(pKey, provider);
      }
    }
  }

  static Future<void> clearChatConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final mKey = await _getScopedKey(_chatModelKey);
    final kKey = await _getScopedKey(_chatApiKeyKey);
    final uKey = await _getScopedKey(_chatApiUrlKey);
    final pKey = await _getScopedKey(_chatProviderKey);
    await prefs.remove(mKey);
    await SecureStorageService.delete(kKey);
    await prefs.remove(kKey);
    await prefs.remove(uKey);
    await prefs.remove(pKey);
  }

  static Future<bool> isDeepThinkingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_deepThinkingKey);
    return prefs.getBool(scopedKey) ?? true;
  }

  static Future<void> setDeepThinkingEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_deepThinkingKey);
    await prefs.setBool(scopedKey, enabled);
  }

  static Future<bool> isSmartContextEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_smartContextKey);
    return prefs.getBool(scopedKey) ?? true;
  }

  static Future<AiContextMode> getContextMode() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_contextModeKey);
    return AiContextMode.fromStorage(prefs.getString(scopedKey));
  }

  static Future<void> setContextMode(AiContextMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_contextModeKey);
    await prefs.setString(scopedKey, mode.name);
  }

  static Future<void> setSmartContextEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_smartContextKey);
    await prefs.setBool(scopedKey, enabled);
  }

  static Future<bool> shouldShowContextPreview() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_showContextPreviewKey);
    return prefs.getBool(scopedKey) ?? false;
  }

  static Future<void> setShowContextPreview(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_showContextPreviewKey);
    await prefs.setBool(scopedKey, enabled);
  }

  static Future<bool> shouldInjectMoreContext() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_injectMoreContextKey);
    return prefs.getBool(scopedKey) ?? false;
  }

  static Future<void> setInjectMoreContext(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_injectMoreContextKey);
    await prefs.setBool(scopedKey, enabled);
  }

  static Future<AiToolBudget> getToolBudget() async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_toolBudgetKey);
    return AiToolBudget.fromStorage(prefs.getString(scopedKey));
  }

  static Future<void> setToolBudget(AiToolBudget budget) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = await _getScopedKey(_toolBudgetKey);
    await prefs.setString(scopedKey, budget.toStorageString());
  }

  static Future<void> resetToolBudget() => setToolBudget(AiToolBudget.standard);
}

// Cached RegExp patterns
final RegExp _rxCached26_1 = RegExp(
  r'(?:^|\n)【CDT 当前聊天协议 v\d+ \| CDT_CHAT_PROTOCOL_V\d+】[\s\S]*$',
);
