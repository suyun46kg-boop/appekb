/// Ссылки, которыми делятся пользователи.
///
/// Пока на ekbkyrgyz.site нет страницы объявления (/l/<id>) и не настроены
/// Universal Links / App Links, делимся умной ссылкой на скачивание —
/// она уже работает и сама открывает App Store или Google Play.
/// Когда страница появится (этап 3), включите [kListingLinksLive].
library;

const bool kListingLinksLive = false;

/// Счётчик «Отправьте 5 людям — будет первым в ленте» показываем только
/// когда сервер считает открытия ссылок (этап 3).
const bool kBoostCounterLive = false;

const String kAppDownloadLink = 'https://ekbkyrgyz.site/app';

String ekbListingShareLink(String listingId) => kListingLinksLive
    ? 'https://ekbkyrgyz.site/l/$listingId'
    : kAppDownloadLink;

/// Текст сообщения: заголовок, цена и ссылка (раньше ссылки не было).
String ekbListingShareText({
  required String title,
  required String price,
  required String listingId,
  String? description,
}) {
  final head = price.trim().isEmpty ? title : '$title — $price';
  final desc = (description ?? '').trim();
  return [
    head,
    if (desc.isNotEmpty) desc,
    ekbListingShareLink(listingId),
  ].join('\n');
}
