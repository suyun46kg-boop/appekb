import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Locally stored "liked" listings. Favorites live only on the device
/// (SharedPreferences), the same way across every screen that shows a
/// heart icon (home grid, search, category, listing page, favorites tab).
class FavoritesService {
  FavoritesService._();

  static const _prefsKey = 'favorite_listing_ids';

  static Set<String>? _cache;

  /// Меняется при каждом лайке/снятии лайка — все сердечки на экранах
  /// (лента под страницей объявления, поиск, категория) обновляются.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<Set<String>> _load() async {
    if (_cache != null) return _cache!;
    final prefs = await SharedPreferences.getInstance();
    // Пока ждали, другой вызов мог уже загрузить (и изменить) набор —
    // не затираем его старым списком.
    return _cache ??= (prefs.getStringList(_prefsKey) ?? []).toSet();
  }

  static Future<void> _save(Set<String> ids) async {
    _cache = ids;
    revision.value++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, ids.toList());
  }

  /// Ответ без ожидания, если набор уже в памяти; иначе null.
  static bool? isFavoriteNow(String id) => _cache?.contains(id);

  static Future<bool> isFavorite(String id) async {
    final ids = await _load();
    return ids.contains(id);
  }

  /// Toggles favorite state for [id] and returns the new state.
  static Future<bool> toggle(String id) async {
    final ids = await _load();
    final nowFavorite = !ids.contains(id);
    if (nowFavorite) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    await _save(ids);
    return nowFavorite;
  }

  static Future<void> remove(String id) async {
    final ids = await _load();
    if (ids.remove(id)) {
      await _save(ids);
    }
  }

  static Future<List<String>> getIds() async {
    final ids = await _load();
    return ids.toList();
  }
}
