-- Несколько фото в объявлении (до 5).
-- Обложка остаётся в listings.img (её показывают лента, поиск, карточки),
-- все фото по порядку (обложка первой) — в listings.images.
-- Колонка необязательная: старые объявления и старые версии приложения
-- продолжают работать только с img.
-- Права и RLS наследуются от таблицы listings (владелец меняет свои строки).

alter table public.listings
  add column if not exists images text[];

-- Не больше 5 фото на объявление.
alter table public.listings
  drop constraint if exists listings_images_max5;
alter table public.listings
  add constraint listings_images_max5
  check (images is null or cardinality(images) <= 5);

-- После применения: в lib/services/listing_photos.dart поставить
-- defaultValue у kMultiPhotoEnabled на true и выпустить обновление.
