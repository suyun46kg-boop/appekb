/// Скидка 50% на рекламу у автоблогера «Азия Авто» — на экране после
/// подачи объявления о продаже машины
/// (макет design/post-publish/auto-blogger-50.html).
library;

const String kAutoAdWhatsApp = '79964942099';
const String kAutoAdPromoCode = 'AVTO50';
const String kAutoAdBloggerName = 'Азия Авто';
const String kAutoAdPhoto = 'assets/images/auto_blogger.jpg';

/// Только продажа машин: «Авто» (1, без подкатегории) и «Легковые» (101).
/// Запчастям, аренде, таксопаркам и мастерам текст «Продайте машину
/// быстрее» не подходит.
bool showsAutoAdOffer(int? categoryId) => categoryId == 1 || categoryId == 101;

/// Чат WhatsApp с готовым сообщением. Текст владельца — на обоих языках один.
Uri autoAdWhatsAppUri(String? carTitle) {
  final car = (carTitle ?? '').trim();
  final text = [
    'Ассалому алейкум! EKBKG ден жазып жатам, машина реклама кылыш керек.',
    if (car.isNotEmpty) 'Машина: $car',
    'Промокод: $kAutoAdPromoCode',
  ].join('\n');
  return Uri.parse(
      'https://wa.me/$kAutoAdWhatsApp?text=${Uri.encodeComponent(text)}');
}
