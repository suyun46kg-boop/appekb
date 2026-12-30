import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/category_utils.dart';
import '/backend/supabase/supabase.dart';
import 'category_subscriptions.dart';
import 'push_notification_service.dart';

/// Short-lived (3 days) push interest for a root category.
///
/// Strong signals (search with category filter, contact, favorite, share) or
/// three listing views in the same root category in one session. Permanent
/// bell subscriptions and explicit opt-outs are left alone.
///
/// Active ids are also merged into `device_tokens.category_ids` on token sync,
/// so the existing `notify-new-listing` function delivers without a redeploy.
abstract final class CategoryInterests {
  static const duration = Duration(days: 3);
  static const viewsThreshold = 3;
  static const _prefsKey = 'category_interests_v1';

  /// Root category → listing ids opened this process.
  static final Map<int, Set<String>> _sessionViews = <int, Set<String>>{};

  /// Avoid hammering upsert when several strong actions fire at once.
  static final Map<int, DateTime> _lastUpsertAt = <int, DateTime>{};
  static const _upsertCooldown = Duration(minutes: 10);

  /// Search / contact / favorite / share — one signal is enough.
  static void recordStrong(int? categoryId) {
    unawaited(_record(categoryId));
  }

  /// Opens of distinct listings; records interest when [viewsThreshold] is hit.
  static void noteListingView({
    required String listingId,
    int? categoryId,
  }) {
    unawaited(_noteListingView(listingId: listingId, categoryId: categoryId));
  }

  /// Non-expired root category ids (for merging into device token sync).
  static Future<Set<int>> activeIds() async {
    final map = await _loadLocal();
    final now = DateTime.now().toUtc();
    final active = <int>{};
    var changed = false;
    for (final entry in map.entries) {
      if (entry.value.isAfter(now)) {
        active.add(entry.key);
      } else {
        changed = true;
      }
    }
    if (changed) {
      await _saveLocal({
        for (final id in active) id: map[id]!,
      });
    }
    return active;
  }

  static Future<void> _noteListingView({
    required String listingId,
    int? categoryId,
  }) async {
    final root = await _resolveRoot(categoryId);
    if (root == null) return;

    final id = listingId.trim();
    if (id.isEmpty) return;

    final seen = _sessionViews.putIfAbsent(root, () => <String>{});
    if (!seen.add(id)) return;
    if (seen.length == viewsThreshold) {
      await _record(root);
    }
  }

  static Future<void> _record(int? categoryId) async {
    if (kIsWeb) return;

    final root = categoryId != null && kCategoryIconAssets.containsKey(categoryId)
        ? categoryId
        : await _resolveRoot(categoryId);
    if (root == null) return;

    try {
      if (!await PushNotificationService.isPermissionGranted()) return;

      final permanent = await CategorySubscriptions.load();
      if (permanent.contains(root)) return;

      final optedOut = await CategorySubscriptions.loadOptOuts();
      if (optedOut.contains(root)) return;

      final last = _lastUpsertAt[root];
      if (last != null &&
          DateTime.now().difference(last) < _upsertCooldown) {
        return;
      }

      final expires = DateTime.now().toUtc().add(duration);
      final local = await _loadLocal();
      local[root] = expires;
      await _saveLocal(local);

      await PushNotificationService.initialize();
      final token = await FirebaseMessaging.instance
          .getToken()
          .timeout(const Duration(seconds: 5));
      if (token == null || token.isEmpty) {
        // Local interest is enough for the next successful token sync.
        unawaited(PushNotificationService.syncDeviceToken());
        _lastUpsertAt[root] = DateTime.now();
        return;
      }

      final now = DateTime.now().toUtc();
      final row = {
        'fcm_token': token,
        'category_id': root,
        'user_id': currentUserUid.isEmpty ? null : currentUserUid,
        'expires_at': expires.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      try {
        await SupaFlow.client
            .from('category_interests')
            .upsert(row, onConflict: 'fcm_token,category_id')
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('category_interests upsert skipped: $e');
      }

      // Merge into device_tokens.category_ids for the live notify-new-listing.
      await PushNotificationService.syncDeviceToken();
      _lastUpsertAt[root] = DateTime.now();
    } catch (e) {
      // Interest is optional, never break UX.
      debugPrint('category interest skipped: $e');
    }
  }

  static Future<Map<int, DateTime>> _loadLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <int, DateTime>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse('${entry.key}');
        final exp = DateTime.tryParse('${entry.value}')?.toUtc();
        if (id != null && exp != null) out[id] = exp;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveLocal(Map<int, DateTime> map) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = <String, String>{
        for (final e in map.entries) '${e.key}': e.value.toIso8601String(),
      };
      await prefs.setString(_prefsKey, jsonEncode(encoded));
    } catch (_) {}
  }

  static Future<int?> _resolveRoot(int? categoryId) async {
    if (categoryId == null) return null;
    final known = CategoryParents.rootOf(categoryId);
    if (known != null) return known;
    await CategoryParents.ensureLoadedAsync();
    return CategoryParents.rootOf(categoryId);
  }
}
