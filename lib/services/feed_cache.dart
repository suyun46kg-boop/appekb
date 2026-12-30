import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the first page of the home feed on the device, so the next launch
/// can show it instantly while fresh listings load in the background.
abstract final class FeedCache {
  static const _key = 'home_feed_first_page_v1';

  static List<dynamic>? _items;

  /// Items saved last time, or null if there are none (first launch).
  static List<dynamic>? get items => _items;

  /// Reads the saved page into memory. Call once at startup.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.isNotEmpty) {
        _items = decoded;
      }
    } catch (e) {
      debugPrint('feed cache load failed: $e');
    }
  }

  static Future<void> save(List<dynamic> items) async {
    if (items.isEmpty) {
      await clear();
      return;
    }
    _items = items;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(items));
    } catch (e) {
      debugPrint('feed cache save failed: $e');
    }
  }

  /// Сервер вернул пустую первую страницу — старые карточки больше не держим.
  static Future<void> clear() async {
    _items = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (e) {
      debugPrint('feed cache clear failed: $e');
    }
  }
}
