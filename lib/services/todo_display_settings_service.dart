import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/todo_display_options.dart';
import '../storage_service.dart';
import 'storage/storage_key_scope.dart';

/// Persists and broadcasts home todo display customization options per account.
class TodoDisplaySettingsService {
  const TodoDisplaySettingsService._();

  static const String _baseKey = 'home_todo_display_options';

  static final ValueNotifier<TodoDisplayOptions> notifier =
      ValueNotifier<TodoDisplayOptions>(TodoDisplayOptions.standard);

  static Future<TodoDisplayOptions> load({String? username}) async {
    final prefs = await StorageService.prefs;
    final key = await _scopedKey(username: username);
    final raw = prefs.getString(key);
    var loaded = TodoDisplayOptions.standard;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = TodoDisplayOptions.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        loaded = TodoDisplayOptions.standard;
      }
    }
    notifier.value = loaded;
    return loaded;
  }

  static Future<void> save(
    TodoDisplayOptions options, {
    String? username,
  }) async {
    notifier.value = options;
    final prefs = await StorageService.prefs;
    final key = await _scopedKey(username: username);
    await prefs.setString(key, jsonEncode(options.toJson()));
  }

  static Future<void> reset({String? username}) {
    return save(TodoDisplayOptions.standard, username: username);
  }

  static Future<String> _scopedKey({String? username}) async {
    final prefs = await StorageService.prefs;
    final resolvedUsername = (username != null && username.isNotEmpty)
        ? username
        : prefs.getString(StorageService.keyCurrentUser);
    return StorageKeyScope.scoped(_baseKey, resolvedUsername);
  }
}
