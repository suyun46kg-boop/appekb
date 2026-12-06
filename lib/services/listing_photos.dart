/// Несколько фото в объявлении (до 5).
///
/// Выключено, пока в базе нет колонки `listings.images`
/// (supabase/listing_images.sql). Порядок включения:
///   1. применить этот SQL к базе;
///   2. поменять defaultValue ниже на true и выпустить обновление
///      (или собрать с --dart-define=EKB_MULTI_PHOTO=true для проверки).
/// Пока выключено, приложение пишет только одно фото в `img`, как раньше.
/// Показ нескольких фото работает и при выключенном флаге: если у
/// объявления в базе есть `images`, страница объявления их пролистает.
const bool kMultiPhotoEnabled =
    bool.fromEnvironment('EKB_MULTI_PHOTO', defaultValue: false);

/// Сколько всего фото можно добавить (обложка + ещё 4).
const int kMaxListingPhotos = 5;

/// Все фото объявления по порядку: обложка (`img`) первой, затем остальные
/// из `images`, без пустых и повторов, не больше [kMaxListingPhotos].
List<String> listingPhotoUrls(String? img, List<String>? images) {
  final result = <String>[];
  void add(String? url) {
    final u = (url ?? '').trim();
    if (u.isEmpty || result.contains(u)) return;
    if (result.length < kMaxListingPhotos) result.add(u);
  }

  add(img);
  for (final url in images ?? const <String>[]) {
    add(url);
  }
  return result;
}
