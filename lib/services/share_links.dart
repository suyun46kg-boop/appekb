/// Ссылки, которыми делятся пользователи.
///
/// Пока на ekbkyrgyz.site нет страницы объявления (/l/<id>) и не настроены
/// Universal Links / App Links, делимся умной ссылкой на скачивание —
/// она уже работает и сама открывает App Store или Google Play.
/// Когда страница появится (этап 3), включите [kListingLinksLive].
library;

const bool kListingLinksLive = false;

const String kAppDownloadLink = 'https://ekbkyrgyz.site/app';

/// Пока страницы объявления нет — ссылка на скачивание с номером
/// объявления: страница /app засчитывает открывшего её друга в
/// «Отправьте 5 друзьям» (site/app/index.html), s — источник в статистике.
String ekbListingShareLink(String listingId) => kListingLinksLive
    ? 'https://ekbkyrgyz.site/l/$listingId'
    : '$kAppDownloadLink/?s=share&l=$listingId';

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

/// Текст приглашения друга в приложение (кнопка «Пригласить друга» в
/// профиле). Ссылка — на скачивание, как решил владелец.
String ekbInviteText(String languageCode) => languageCode == 'ru'
    ? 'Привет! Попробуй EKBKG — объявления кыргызов Екатеринбурга: '
        'работа, жильё, купить-продать, такси — всё в одном месте.\n'
        'Скачать: $kAppDownloadLink'
    : 'Салам! EKBKG тиркемесин колдонуп көр — Екатеринбургдагы '
        'кыргыздардын жарнамалары: жумуш, батир, алуу-сатуу, такси — '
        'баары бир жерде.\n'
        'Жүктөп ал: $kAppDownloadLink';
