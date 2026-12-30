import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'push_notification_service.dart';

/// Root category ids the user wants push notifications for.
///
/// Stored locally and mirrored to `device_tokens.category_ids`, which the
/// `notify-new-listing` function uses to pick recipients.
abstract final class CategorySubscriptions {
  static const _prefsKey = 'category_subscriptions';
  static const _optOutKey = 'category_interest_opt_outs';

  static Future<Set<int>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_prefsKey) ?? const <String>[])
          .map(int.tryParse)
          .whereType<int>()
          .toSet();
    } catch (_) {
      return <int>{};
    }
  }

  /// Categories the user turned off (bell / settings). Auto interest skips them.
  static Future<Set<int>> loadOptOuts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_optOutKey) ?? const <String>[])
          .map(int.tryParse)
          .whereType<int>()
          .toSet();
    } catch (_) {
      return <int>{};
    }
  }

  static Future<void> _saveOptOuts(Set<int> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _optOutKey,
        (ids.toList()..sort()).map((id) => '$id').toList(),
      );
    } catch (_) {}
  }

  static Future<void> save(Set<int> ids) async {
    final previous = await load();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefsKey,
        (ids.toList()..sort()).map((id) => '$id').toList(),
      );
    } catch (_) {
      return;
    }

    final removed = previous.difference(ids);
    final added = ids.difference(previous);
    if (removed.isNotEmpty || added.isNotEmpty) {
      final optOuts = await loadOptOuts();
      optOuts.addAll(removed);
      optOuts.removeAll(added);
      await _saveOptOuts(optOuts);
    }

    unawaited(PushNotificationService.syncDeviceToken());
  }

  static Future<void> toggle(int id, {required bool subscribed}) async {
    final ids = await load();
    subscribed ? ids.add(id) : ids.remove(id);
    await save(ids);
  }
}
