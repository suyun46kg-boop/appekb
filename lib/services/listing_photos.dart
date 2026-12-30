import 'listing_video.dart';

/// Несколько фото в объявлении (до 5).
///
/// Колонка `listings.images` применена (supabase/listing_images.sql).
/// Флаг включён: новое приложение пишет до 5 фото в `images` (+ обложка в
/// `img`). Старые сборки по-прежнему пишут только `img`; триггер в SQL
/// держит `images` в согласии с `img`. Можно выключить сборкой с
/// --dart-define=EKB_MULTI_PHOTO=false.
const bool kMultiPhotoEnabled =
    bool.fromEnvironment('EKB_MULTI_PHOTO', defaultValue: true);

/// Сколько всего фото можно добавить (обложка + ещё 4).
const int kMaxListingPhotos = 5;

/// Все фото объявления по порядку: обложка (`img`) первой, затем остальные
/// из `images`, без пустых и повторов, не больше [kMaxListingPhotos].
/// Кадр из видео в `img` — не фото продавца, его пропускаем.
List<String> listingPhotoUrls(String? img, List<String>? images) {
  final result = <String>[];
  void add(String? url) {
    final u = (url ?? '').trim();
    if (u.isEmpty || result.contains(u) || isListingVideoPoster(u)) return;
    if (result.length < kMaxListingPhotos) result.add(u);
  }

  add(img);
  for (final url in images ?? const <String>[]) {
    add(url);
  }
  return result;
}
