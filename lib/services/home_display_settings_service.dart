import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/home_section_display_options.dart';
import '../models/todo_display_options.dart';
import '../storage_service.dart';
import 'storage/storage_key_scope.dart';
import 'todo_display_settings_service.dart';

/// Persists and broadcasts display customization options for non-todo home sections.
class HomeDisplaySettingsService {
  const HomeDisplaySettingsService._();

  static const String _baseKey = 'home_section_display_options';

  static final ValueNotifier<HomeSectionDisplayOptions> notifier =
      ValueNotifier<HomeSectionDisplayOptions>(
        HomeSectionDisplayOptions.standard,
      );

  static bool get isAnySimplified =>
      TodoDisplaySettingsService.notifier.value.isSimplified ||
      notifier.value.isSimplified;

  static int get totalSimplifiedItemCount =>
      TodoDisplaySettingsService.notifier.value.simplifiedItemCount +
      notifier.value.simplifiedItemCount;

  static Future<HomeSectionDisplayOptions> load({String? username}) async {
    final prefs = await StorageService.prefs;
    final key = await _scopedKey(username: username);
    final raw = prefs.getString(key);
    var loaded = HomeSectionDisplayOptions.standard;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = HomeSectionDisplayOptions.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        loaded = HomeSectionDisplayOptions.standard;
      }
    }
    notifier.value = loaded;
    return loaded;
  }

  static Future<void> save(
    HomeSectionDisplayOptions options, {
    String? username,
  }) async {
    notifier.value = options;
    final prefs = await StorageService.prefs;
    final key = await _scopedKey(username: username);
    await prefs.setString(key, jsonEncode(options.toJson()));
  }

  static Future<void> update(
    HomeSectionDisplayOptions Function(HomeSectionDisplayOptions current)
    transform, {
    String? username,
  }) {
    return save(transform(notifier.value), username: username);
  }

  static Future<void> reset({String? username}) {
    return save(HomeSectionDisplayOptions.standard, username: username);
  }

  static Future<void> loadAll({String? username}) async {
    await Future.wait([
      TodoDisplaySettingsService.load(username: username),
      load(username: username),
    ]);
  }

  static Future<void> applyGlobalMinimal({String? username}) async {
    await Future.wait([
      TodoDisplaySettingsService.save(
        TodoDisplayOptions.minimal,
        username: username,
      ),
      save(HomeSectionDisplayOptions.minimal, username: username),
    ]);
  }

  static Future<void> resetAll({String? username}) async {
    await Future.wait([
      TodoDisplaySettingsService.reset(username: username),
      reset(username: username),
    ]);
  }

  static Future<String> _scopedKey({String? username}) async {
    final prefs = await StorageService.prefs;
    final resolvedUsername = (username != null && username.isNotEmpty)
        ? username
        : prefs.getString(StorageService.keyCurrentUser);
    return StorageKeyScope.scoped(_baseKey, resolvedUsername);
  }
}
