import '/backend/supabase/supabase.dart';
import '/services/moderation_service.dart';
import 'sabr_query.dart';
import 'sabr_results.dart';

/// Помощник Dos Ai. Открывается с планеты в шапке главной.
/// Выключить: `--dart-define=EKB_SABR_AI=false` или поменять defaultValue.
const bool kSabrAiEnabled =
    bool.fromEnvironment('EKB_SABR_AI', defaultValue: true);

/// Загрузка объявлений для ответа. Сервер не меняется: используется та же
/// функция `search_listings`, что и на странице поиска.
abstract final class SabrEngine {
  static const _timeout = Duration(seconds: 12);

  /// Запас объявлений под запрос. Тип, район, сумму и условия потом
  /// отбирает [sabrFilter] на телефоне.
  static Future<List<SabrItem>> fetchPool(SabrQuery q) async {
    final district = q.district;
    final List<List<ListingsRow>> pages;
    switch (q.topic) {
      case SabrTopic.housing:
        pages = await Future.wait([
          _search(category: kSabrHousingCategory, limit: 100),
          // Свежих может не хватить на редкий район — добираем по названию.
          if (district != null)
            _search(
                category: kSabrHousingCategory, text: district.stem, limit: 60),
        ]);
      case SabrTopic.job:
        pages = await Future.wait([
          _search(category: kSabrJobCategory, limit: 100),
          _search(category: kSabrPartTimeCategory, limit: 60),
          if (district != null)
            _search(category: kSabrJobCategory, text: district.stem, limit: 60),
        ]);
      case SabrTopic.taxi:
      case SabrTopic.auto:
      case SabrTopic.services:
      case SabrTopic.sell:
      case SabrTopic.other:
        final terms = q.terms.take(3).map(sabrSearchStem).toList();
        pages = await Future.wait([
          for (final term in terms)
            _search(text: term, sort: 'newest', limit: 40),
          if (terms.isEmpty && district != null)
            _search(text: district.stem, limit: 60),
        ]);
    }

    final blocked = await ModerationService.getBlockedUserIds();
    final byId = <String, SabrItem>{};
    for (final page in pages) {
      for (final row in page) {
        final id = row.id;
        if (id == null || id.isEmpty) continue;
        final seller = row.userId ?? '';
        if (seller.isNotEmpty && blocked.contains(seller)) continue;
        byId.putIfAbsent(id, () => SabrItem(row));
      }
    }
    final items = byId.values.toList();

    items.sort((a, b) => (b.row.createdAt ?? DateTime(0))
        .compareTo(a.row.createdAt ?? DateTime(0)));
    return items;
  }

  static Future<List<ListingsRow>> _search({
    String text = '',
    int? category,
    String sort = 'newest',
    required int limit,
  }) async {
    final data = await SupaFlow.client.rpc(
      'search_listings',
      params: {
        'search_text': _sanitize(text),
        'min_price': null,
        'max_price': null,
        'city_filter': null,
        'category_filter': category,
        'sort_option': sort,
        'limit_count': limit,
        'offset_count': 0,
      },
    ).timeout(_timeout) as List;
    return [
      for (final item in data)
        ListingsTable().createRow(item as Map<String, dynamic>),
    ];
  }

  /// `%` и `_` в `ilike` — подстановочные знаки, в запрос их не пускаем.
  static String _sanitize(String text) =>
      text.replaceAll(RegExp(r'[\\%_]'), '').trim();
}

/// Слово без окончания, чтобы «машину» нашло «машина», а «велосипеды» —
/// «велосипед».
String sabrSearchStem(String word) {
  if (word.length >= 7) return word.substring(0, word.length - 2);
  if (word.length >= 5) return word.substring(0, word.length - 1);
  return word;
}
