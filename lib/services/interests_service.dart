import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '/backend/category_utils.dart';

/// Интересы человека — только на этом телефоне, без сервера.
/// Запоминаем корневые категории последних просмотров (объявления и
/// страницы категорий) и по ним показываем на главной подборку «Сизге».
abstract final class InterestsService {
  static const _key = 'interest_views_v1';

  /// Сколько последних просмотров учитываем.
  static const keepLast = 40;

  static List<int>? _cache;

  static Future<List<int>> recentViews() async {
    if (_cache != null) return _cache!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final list = raw == null ? const [] : jsonDecode(raw) as List;
      return _cache ??= list.whereType<num>().map((n) => n.toInt()).toList();
    } catch (_) {
      return _cache ??= <int>[];
    }
  }

  /// Человек открыл объявление или категорию [categoryId] (подкатегория
  /// приводится к корневой, если она известна).
  static Future<void> recordView(int? categoryId) async {
    final root = CategoryParents.rootOf(categoryId) ?? categoryId;
    if (root == null || root <= 0) return;
    final views = [root, ...await recentViews()];
    _cache = views.take(keepLast).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(_cache));
    } catch (_) {}
  }

  /// При выходе из аккаунта: интересы не должны достаться следующему.
  static Future<void> clear() async {
    _cache = <int>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}

/// Главные интересы: категории, которые встречаются в последних просмотрах
/// не реже [minViews] раз; чаще — выше, при равенстве — что смотрели позже.
List<int> topInterests(List<int> recentViews, {int max = 2, int minViews = 3}) {
  final count = <int, int>{};
  final lastSeen = <int, int>{};
  for (var i = 0; i < recentViews.length; i++) {
    final c = recentViews[i];
    count[c] = (count[c] ?? 0) + 1;
    lastSeen.putIfAbsent(c, () => i); // список — от новых к старым
  }
  final ids = count.keys.where((c) => count[c]! >= minViews).toList()
    ..sort((a, b) {
      final byCount = count[b]!.compareTo(count[a]!);
      return byCount != 0 ? byCount : lastSeen[a]!.compareTo(lastSeen[b]!);
    });
  return ids.take(max).toList();
}
