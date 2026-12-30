/// Одно видео к объявлению (категория Авто).
///
/// Колонка `listings.video` применена (supabase/listing_video.sql).
/// Флаг включён: форма Авто показывает видео и пишет ссылку в `video`.
/// Можно выключить сборкой с --dart-define=EKB_LISTING_VIDEO=false.
const bool kListingVideoEnabled =
    bool.fromEnvironment('EKB_LISTING_VIDEO', defaultValue: true);

/// Максимальный размер ролика после сжатия.
const int kMaxListingVideoBytes = 40 * 1024 * 1024;

/// Исходник с телефона может быть больше: его сожмём до загрузки.
const int kMaxListingVideoSourceBytes = 250 * 1024 * 1024;

/// Уже лёгкий ролик повторно не жмём.
const int kListingVideoSkipCompressBytes = 8 * 1024 * 1024;

/// Длинная сторона после сжатия: 720p.
const int kListingVideoMaxLongSide = 1280;

/// Максимальная длительность ролика для объявления.
const Duration kMaxListingVideoDuration = Duration(seconds: 60);

/// Нужно ли сжимать ролик перед загрузкой.
bool listingVideoShouldCompress({
  required int bytes,
  required String path,
  double? width,
  double? height,
}) {
  final name = path.split(RegExp(r'[\\/]')).last.toLowerCase();
  final isMp4 = name.endsWith('.mp4');
  if (!isMp4) return true;
  if (bytes > kListingVideoSkipCompressBytes) return true;
  if (width != null && height != null) {
    final longSide = width > height ? width : height;
    if (longSide > kListingVideoMaxLongSide) return true;
  }
  return false;
}

String listingVideoUrl(String? video) => (video ?? '').trim();

/// Кадр из видео для карточек лежит рядом с роликом: `….mp4` → `….mp4.jpg`.
/// Он же пишется в `listings.img`, поэтому карточки показывают видео первым
/// без отдельной колонки на сервере.
String listingVideoPosterUrl(String? video) {
  final clip = listingVideoUrl(video);
  return clip.isEmpty ? '' : '$clip.jpg';
}

final _posterPattern = RegExp(r'\.(mp4|mov)\.jpg$', caseSensitive: false);

/// true — картинка это кадр из видео, а не фото продавца.
bool isListingVideoPoster(String? url) =>
    _posterPattern.hasMatch((url ?? '').trim().split('?').first);

/// Порядок слайдов: сначала видео, затем фото.
List<({String url, bool isVideo})> listingMediaSequence({
  required List<String> photos,
  String? video,
}) {
  final items = <({String url, bool isVideo})>[
    for (final url in photos) (url: url, isVideo: false),
  ];
  final clip = listingVideoUrl(video);
  if (clip.isEmpty) return items;
  items.insert(0, (url: clip, isVideo: true));
  return items;
}
