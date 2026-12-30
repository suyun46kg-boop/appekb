import '/backend/supabase/database/tables/listings.dart';
import 'sabr_query.dart';

/// Категории из базы (sql/categories_subcategories.sql).
const int kSabrHousingCategory = 3;
const int kSabrHousingWantedCategory = 302; // «квартира нужна» — ищут, не сдают
const int kSabrJobCategory = 2;
const int kSabrResumeCategory = 202; // резюме — ищут работу, не предлагают
const int kSabrPartTimeCategory = 5;

/// Объявление + то, что мы поняли из его текста (считаем один раз).
class SabrItem {
  SabrItem(this.row)
      : text = sabrNormalize('${row.title ?? ''} ${row.description ?? ''}'),
        housingType = classifyHousing(row.title, row.description);

  final ListingsRow row;

  /// Название и описание, нормализованные для поиска слов.
  final String text;
  final HousingType? housingType;

  String get id => row.id ?? '';

  /// Цена в рублях или null, если «договорная» (0 / пусто).
  double? get price {
    final p = row.price;
    return p == null || p <= 0 ? null : p;
  }
}

/// Что показать под ответом.
class SabrResults {
  const SabrResults({required this.items, this.districtEmpty = false});

  final List<SabrItem> items;

  /// Просили район, но в нём пусто: [items] — из других районов.
  final bool districtEmpty;
}

bool _matchesBase(SabrItem item, SabrQuery q, {bool ignorePrice = false}) {
  // ignorePrice: на будущее, когда снова включим фильтр по сумме.
  final category = item.row.categoryId;
  switch (q.topic) {
    case SabrTopic.housing:
      if (category == kSabrHousingWantedCategory) return false;
      if (q.housingType != null && item.housingType != q.housingType) {
        return false;
      }
    case SabrTopic.job:
      if (category == kSabrResumeCategory) return false;
      if (q.jobHousing && !mentionsJobHousing(item.text)) return false;
      if (q.jobNoExperience && !mentionsNoExperience(item.text)) return false;
      if (q.jobMeals && !mentionsMeals(item.text)) return false;
    case SabrTopic.taxi:
    case SabrTopic.auto:
    case SabrTopic.services:
    case SabrTopic.sell:
    case SabrTopic.other:
      break;
  }
  // Цену 3 месяца не фильтруем (решение из брифа).
  if (!ignorePrice && q.maxPrice != null) {
    // Зарезервировано: сейчас пропускаем все цены.
  }
  return true;
}

/// Отобрать из уже скачанного [pool] то, что подходит под [q]. Сети нет —
/// чипы под ответом меняют выдачу мгновенно.
SabrResults sabrFilter(List<SabrItem> pool, SabrQuery q) {
  final matches = [
    for (final item in pool)
      if (_matchesBase(item, q)) item,
  ];
  final district = q.district;
  if (district == null) return SabrResults(items: _newestFirst(matches));

  final inDistrict = [
    for (final item in matches)
      if (district.mentionedIn(item.text)) item,
  ];
  if (inDistrict.isNotEmpty) {
    return SabrResults(items: _newestFirst(inDistrict));
  }
  return SabrResults(items: _newestFirst(matches), districtEmpty: true);
}

List<SabrItem> _newestFirst(List<SabrItem> items) {
  final next = [...items];
  next.sort((a, b) => (b.row.createdAt ?? DateTime(0))
      .compareTo(a.row.createdAt ?? DateTime(0)));
  return next;
}

/// Суммы для чипов «До N ₽» — по ценам самих объявлений, а не «с потолка»:
/// примерно треть и две трети подходящих вариантов. Мало цен — чипов нет.
List<int> sabrBudgetPresets(List<SabrItem> pool, SabrQuery q) {
  final district = q.district;
  var candidates = [
    for (final item in pool)
      if (_matchesBase(item, q, ignorePrice: true) && item.price != null) item,
  ];
  if (district != null) {
    final inDistrict = [
      for (final item in candidates)
        if (district.mentionedIn(item.text)) item,
    ];
    if (inDistrict.isNotEmpty) candidates = inDistrict;
  }
  if (candidates.length < 4) return const [];

  final prices = [for (final item in candidates) item.price!]..sort();
  int roundUp(double value) {
    final step = value < 10000 ? 500 : 1000;
    return (value / step).ceil() * step;
  }

  final low = roundUp(prices[(prices.length - 1) ~/ 3]);
  final high = roundUp(prices[(prices.length - 1) * 2 ~/ 3]);
  final top = prices.last;
  return [
    // Чип, под который подходит всё, бесполезен.
    if (low < top) low,
    if (high != low && high < top) high,
  ];
}
